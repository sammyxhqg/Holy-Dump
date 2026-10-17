--!strict
-- Spukglocke (Tag SpookBell) und Glockenblöcke (Tag BellBlock). Die Phase gehört allen:
-- sie steht je Gruppe am Level-Model (HollowService). Dieser Teil
--   * meldet, wenn die eigene Figur in die Glocke springt, auf ihren Knopf stampft oder
--     sie berührt (der Server schaltet um),
--   * lässt die Glocke schwingen und läuten, sobald der Server sie geläutet hat (Attribut
--     RungAt) – mit einer Welle aus Licht in der neuen Farbe,
--   * zeigt die Blöcke: fest und hell in ihrer Phase, geisterhaft und nicht fest sonst;
--     Blink Sekunden vor dem Wechsel blinken die, die gleich wechseln.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local HollowCore = require(Shared.Gameplay.HollowCore)
local HollowMechanics = require(Shared.Config.HollowMechanics)
local LevelTags = require(Shared.Config.LevelTags)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Bell

type BellEntry = {
	part: BasePart,
	group: string,
	body: BasePart?, -- schwingender Glockenkörper (Optik)
	bodyRest: CFrame?,
	hinge: CFrame, -- Aufhängung (HollowBell: 6.55 über dem Fuß, schwingt um X)
	bodyOffset: CFrame, -- Glockenkörper relativ zur Aufhängung
	swingAt: number,
	connection: RBXScriptConnection,
	inside: boolean, -- die eigene Figur ist gerade an der Glocke
}
type Block = {
	part: BasePart,
	group: string,
	phase: string,
	visuals: { BasePart },
	light: Light?,
	look: number, -- 0 aus, 1 an, 2 Blinken hell, 3 Blinken dunkel
	solid: boolean?,
}
type GroupState = { phase: string, blinking: boolean, shown: string?, position: Vector3? }

local Bells = {}

local bells: { [Instance]: BellEntry } = {}
local blocks: { [Instance]: Block } = {}
local groups: { [string]: GroupState } = {}
local lastSent = 0

local function groupState(name: string): GroupState
	local state = groups[name]
	if not state then
		state = { phase = Config.Default, blinking = false, shown = nil, position = nil }
		groups[name] = state
	end
	return state
end

local function ripple(position: Vector3, color: Color3)
	local ring = Instance.new("Part")
	ring.Name = "BellRipple"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.2, 2, 2)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.3
	ring.Parent = Common.folder()
	local tween = TweenService:Create(
		ring,
		TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.2, 46, 46), Transparency = 1 }
	)
	tween.Completed:Once(function()
		ring:Destroy()
	end)
	tween:Play()
end

-- Der Server hat geläutet: schwingen, klingen, Welle in der neuen Farbe
local function onRung(entry: BellEntry)
	entry.swingAt = os.clock()
	local level = Common.level()
	local phase = if level then (HollowCore.bellTarget(level, entry.group)) else Config.Default
	AudioController.playAt("HwBell", entry.part.Position, 1, 160)
	ripple(entry.part.Position - Vector3.new(0, 2, 0), Config.Colors[phase] or Color3.new(1, 1, 1))
	local root = Common.player.Character and Common.player.Character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and (root.Position - entry.part.Position).Magnitude < 20 then
		HapticsController.pulse(0.4, 0.15)
	end
end

function Bells.add(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local group = HollowCore.group(instance)
	if instance:HasTag(LevelTags.SpookBell) then
		if bells[instance] then
			return
		end
		local holder = instance.Parent
		local body = holder
			and (holder:FindFirstChild("HlBell", true) or holder:FindFirstChild("BellBody", true))
		local entry: BellEntry
		entry = {
			part = instance,
			group = group,
			body = if body and body:IsA("BasePart") then body else nil,
			bodyRest = if body and body:IsA("BasePart") then body.CFrame else nil,
			-- die Kugel sitzt 5.6 über dem Fuß, die Aufhängung 6.55
			hinge = instance.CFrame * CFrame.new(0, 0.95, 0),
			bodyOffset = if body and body:IsA("BasePart")
				then (instance.CFrame * CFrame.new(0, 0.95, 0)):ToObjectSpace(body.CFrame)
				else CFrame.identity,
			swingAt = -math.huge,
			inside = false,
			connection = instance:GetAttributeChangedSignal("RungAt"):Connect(function()
				onRung(entry)
			end),
		}
		bells[instance] = entry
		groupState(group)
	elseif instance:HasTag(LevelTags.BellBlock) then
		if blocks[instance] then
			return
		end
		local visuals = {}
		for _, part in instance:GetDescendants() do
			if part:IsA("BasePart") then
				Common.base(part)
				table.insert(visuals, part)
			end
		end
		blocks[instance] = {
			part = instance,
			group = group,
			phase = Common.attr(instance, "Phase", Config.Default),
			visuals = visuals,
			light = instance:FindFirstChildWhichIsA("Light", true),
			look = -1,
		}
		local state = groupState(group)
		state.position = state.position or instance.Position
	end
end

function Bells.remove(instance: Instance)
	local entry = bells[instance]
	if entry then
		entry.connection:Disconnect()
		bells[instance] = nil
	end
	blocks[instance] = nil
end

function Bells.clear()
	for _, entry in bells do
		entry.connection:Disconnect()
	end
	table.clear(bells)
	table.clear(blocks)
	table.clear(groups)
end

local function applyBlock(block: Block, look: number)
	if block.look == look then
		return
	end
	block.look = look
	for _, part in block.visuals do
		local base = Common.base(part)
		part.Transparency = if look == 0
			then math.max(base, Config.OffTransparency)
			elseif look == 3 then math.min(1, (base + Config.OffTransparency) * 0.5)
			else base
	end
	local light = block.light
	if light then
		light.Enabled = look == 1
	end
end

function Bells.update(frame: Common.Frame)
	local level = Common.level()
	if not level then
		return
	end
	local now, clock = frame.now, frame.clock

	-- Phase jeder Gruppe einmal je Frame (nicht je Block)
	for name, state in groups do
		local phase, blinking = HollowCore.bellPhase(level, name, now)
		state.phase, state.blinking = phase, blinking
		if state.shown ~= phase then
			if state.shown ~= nil then
				local position = state.position
				if position and (position - frame.camera.Position).Magnitude < 160 then
					AudioController.playAt("HwBlockSwitch", position, 1, 160)
				end
			end
			state.shown = phase
		end
	end

	-- Blöcke: fest in ihrer Phase; wer gleich wechselt, blinkt (bleibt dabei, wie er ist)
	local blink = math.floor(clock * 10) % 2 == 0
	for _, block in blocks do
		local state = groups[block.group]
		if not state then
			continue
		end
		-- (beim Blinken bleiben aktive fest und inaktive durchlässig – nur die Optik blinkt)
		local active = block.phase == state.phase
		local look = if not state.blinking
			then (if active then 1 else 0)
			elseif blink then (if active then 1 else 3)
			else (if active then 2 else 0)
		applyBlock(block, look)
		if block.solid ~= active then
			block.solid = active
			block.part.CanCollide = active
		end
	end

	-- Glocken: schwingen nach dem Läuten; die eigene Figur läutet durch Berühren
	for _, entry in bells do
		local body, rest = entry.body, entry.bodyRest
		if body and rest then
			local since = clock - entry.swingAt
			if since < 2.4 then
				local angle = math.sin(since * 11) * math.exp(-since * 2.2) * 0.45
				-- Drehpunkt oben am Glockenkörper
				body.CFrame = entry.hinge * CFrame.Angles(angle, 0, 0) * entry.bodyOffset
			elseif since < 2.6 then
				body.CFrame = rest
			end
		end
		-- läutet beim Hineinkommen (wer darunter stehen bleibt, läutet nicht immer wieder)
		local reach = Config.TouchRadius + entry.part.Size.X * 0.5
		local inside = frame.alive
			and frame.root ~= nil
			and (frame.position - entry.part.Position).Magnitude <= reach
		if inside and not entry.inside and clock - lastSent > Config.Cooldown * 0.5 then
			lastSent = clock
			Common.send("Bell", entry.part)
		end
		entry.inside = inside
	end
end

return Bells
