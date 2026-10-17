--!strict
-- Geisterglas (Tag GhostGlass): blasse, durchscheinende Platten. Fest und leuchtend nur im
-- Licht der EIGENEN Laterne (Config.HollowMechanics.Glass) – jeder Client entscheidet für
-- seine Figur, darum sieht im Koop jeder sein eigenes Glas.
-- Nie plötzlich weg: verlöscht das Licht, bleibt die Platte FadeTime Sekunden fest und
-- flackert; wer darauf steht, bekommt StandGrace dazu (endet, sobald er heruntergeht).
--
-- Das markierte Teil ist die Kollision (vom Baukasten unsichtbar und nicht fest gebaut),
-- die Teile darunter sind die Optik; ein PointLight darin leuchtet, solange es fest ist.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local HollowMechanics = require(Shared.Config.HollowMechanics)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Glass
local LightRadius = HollowMechanics.Lantern.LightRadius

type State = "Off" | "On" | "Fading"
type Pane = {
	part: BasePart,
	visuals: { BasePart },
	light: Light?,
	state: State,
	fadeStart: number,
	fadeUntil: number,
	extended: boolean, -- StandGrace schon gegeben
	look: number, -- zuletzt gesetzte Optik: 0 aus, 1 an, 2 Flackern hell, 3 Flackern dunkel
}

local Glass = {}

local panes: { [Instance]: Pane } = {}
local elapsed = 0

local function apply(pane: Pane, look: number)
	if pane.look == look then
		return
	end
	pane.look = look
	local solid = look ~= 0
	pane.part.CanCollide = solid
	for _, part in pane.visuals do
		local base = Common.base(part)
		part.Transparency = if look == 0
			then math.max(base, Config.OffTransparency)
			elseif look == 3 then math.min(1, (base + Config.OffTransparency) * 0.5)
			else math.min(base, Config.OnTransparency + base * 0.5)
	end
	local light = pane.light
	if light then
		light.Enabled = look == 1 or look == 2
	end
end

function Glass.add(instance: Instance)
	if not instance:IsA("BasePart") or panes[instance] then
		return
	end
	local visuals = {}
	for _, part in instance:GetDescendants() do
		if part:IsA("BasePart") then
			Common.base(part)
			table.insert(visuals, part)
		end
	end
	local pane: Pane = {
		part = instance,
		visuals = visuals,
		light = instance:FindFirstChildWhichIsA("Light", true),
		state = "Off",
		fadeStart = 0,
		fadeUntil = 0,
		extended = false,
		look = -1,
	}
	panes[instance] = pane
	apply(pane, 0)
end

function Glass.remove(instance: Instance)
	panes[instance] = nil
end

function Glass.clear()
	table.clear(panes)
end

-- Alles aus (Wiedereinstieg): Laterne ist aus, das Glas auch
function Glass.reset()
	for _, pane in panes do
		pane.state = "Off"
		apply(pane, 0)
	end
end

-- Ist ein Punkt im Licht der eigenen Laterne? (Laterne bei Pip oder an der Figur)
local function inLight(frame: Common.Frame, part: BasePart): boolean
	if not frame.lit then
		return false
	end
	return Common.boxDistance(part, frame.light) <= LightRadius
		or Common.boxDistance(part, frame.position) <= LightRadius
end

function Glass.update(frame: Common.Frame)
	local clock = frame.clock
	elapsed += frame.dt
	local measure = elapsed >= Config.Interval
	if measure then
		elapsed = 0
	end
	for _, pane in panes do
		if not pane.part.Parent then
			continue
		end
		local state = pane.state
		if measure then
			local lit = inLight(frame, pane.part)
			if lit then
				if state ~= "On" then
					pane.state = "On"
					if state == "Off" then
						AudioController.playAt("HwGlassOn", pane.part.Position, 1, 60)
					end
				end
			elseif state == "On" then
				pane.state = "Fading"
				pane.fadeStart = clock
				pane.fadeUntil = clock + Config.FadeTime
				pane.extended = false
			end
		end
		if pane.state == "Fading" then
			local standing = frame.root ~= nil and Common.standsOnBox(pane.part, frame.position, 0.8)
			if standing and not pane.extended then
				-- wer darauf steht, bekommt mehr Zeit (endet früher, wenn er geht)
				pane.extended = true
				pane.fadeUntil =
					math.max(pane.fadeUntil, pane.fadeStart + Config.FadeTime + Config.StandGrace)
			elseif not standing and pane.extended then
				pane.extended = false
				pane.fadeUntil =
					math.min(pane.fadeUntil, math.max(clock + 0.35, pane.fadeStart + Config.FadeTime))
			end
			if clock >= pane.fadeUntil then
				pane.state = "Off"
				AudioController.playAt("HwGlassOff", pane.part.Position, 1, 50)
				apply(pane, 0)
			else
				-- flackert schneller, je näher das Ende
				local left = pane.fadeUntil - clock
				local speed = if left < 0.6 then 16 else 8
				apply(pane, if math.floor(clock * speed) % 2 == 0 then 2 else 3)
			end
		elseif pane.state == "On" then
			apply(pane, 1)
		else
			apply(pane, 0)
		end
	end
end

return Glass
