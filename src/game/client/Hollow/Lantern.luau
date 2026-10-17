--!strict
-- Laternenlicht: an einem Laternenpfosten (Tag LanternPost) zündet die eigene Laterne für
-- Duration Sekunden. Pip trägt sie als kleinen leuchtenden Kürbis; in den letzten Sekunden
-- flackert sie, dann verlöscht sie. Nachfüllen geht an jedem Pfosten.
-- Ihr Licht macht Geisterglas fest (Glass) und vertreibt Schüchterlinge (Ghosts).
-- Mitspieler sehen die Laterne auch: der Server spiegelt die Leuchtdauer an der Figur
-- (Attribut Lantern.Attribute), hier wird daraus ein Kürbis neben ihnen.
-- Die Laterne hängt an einem Griff und pendelt: fliegt Pip los oder bremst, bleibt sie zurück
-- und schwingt gedämpft aus (Pendel-Feder), statt starr mitzufahren.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local HollowMechanics = require(Shared.Config.HollowMechanics)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Lantern

type Post = { part: BasePart, duration: number, lastLit: number, glow: BasePart?, light: PointLight? }
type Carried = {
	model: Instance,
	primary: BasePart,
	light: PointLight?,
	glows: { BasePart },
	body: { BasePart }, -- übrige Teile (Schale, Stiel)
	-- Pendel: Auslenkung des Kürbisses unter dem Griff (Studs, waagrecht) und ihr Tempo
	swing: Vector3,
	swingSpeed: Vector3,
	grip: Vector3?, -- letzter Griffpunkt
	gripVelocity: Vector3,
}

local Lantern = {}

-- Für die Anzeige (HUD-Ring) und andere Module: os.clock(), bis wann sie leuchtet
Lantern.litUntil = 0
Lantern.duration = Config.Duration
-- wird bei jeder Änderung aufgerufen (HollowController schreibt den Store)
Lantern.changed = nil :: ((litUntil: number, duration: number) -> ())?

local posts: { [Instance]: Post } = {}
local own: Carried? = nil
local others: { [Player]: Carried } = {}
local template: Instance? = nil -- kleine Kürbislaterne aus dem Level (Baukasten), sonst Kugel
local wasLit = false

local function notify()
	local callback = Lantern.changed
	if callback then
		callback(Lantern.litUntil, Lantern.duration)
	end
end

-- Getragene Laterne bauen: Vorlage aus dem Level oder eine leuchtende Kugel
local function makeCarried(name: string): Carried
	local source = template
	local model: Instance? = nil
	local primary: BasePart? = nil
	if source and source.Parent then
		local copy = source:Clone()
		Common.showTemplate(copy)
		primary = if copy:IsA("BasePart") then copy else copy:FindFirstChildWhichIsA("BasePart", true)
		model = copy
	end
	if not model or not primary then
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * 1.1
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanQuery = false
		ball.CanTouch = false
		ball.CastShadow = false
		ball.Material = Enum.Material.Neon
		ball.Color = Config.Color
		model, primary = ball, ball
	end
	local holder = model :: Instance
	holder.Name = name
	local light = Instance.new("PointLight")
	light.Color = Config.Color
	light.Range = Config.Range
	light.Brightness = Config.Brightness
	light.Shadows = false
	light.Parent = primary
	local glows, body = {}, {}
	for _, part in Common.parts(holder) do
		Common.base(part)
		table.insert(if part.Material == Enum.Material.Neon then glows else body, part)
	end
	holder.Parent = Common.folder()
	return {
		model = holder,
		primary = primary :: BasePart,
		light = light,
		glows = glows,
		body = body,
		swing = Vector3.zero,
		swingSpeed = Vector3.zero,
		grip = nil,
		gripVelocity = Vector3.zero,
	}
end

local function place(carried: Carried, cframe: CFrame)
	local model = carried.model
	if model:IsA("Model") then
		model:PivotTo(cframe)
	elseif model:IsA("BasePart") then
		model.CFrame = cframe
	end
end

local HANG = 0.9 -- Länge vom Griff bis zur Mitte des Kürbisses
local PENDULUM = 5.2 -- Eigenfrequenz (Bogenmaß/s): ein Schwung dauert gut eine Sekunde
local Y_AXIS = Vector3.yAxis

-- Laterne am Griff aufhängen: der Griff zieht, der Kürbis pendelt nach. yaw = Blickrichtung
local function hang(carried: Carried, grip: Vector3, yaw: number, dt: number, clock: number)
	local last = carried.grip
	carried.grip = grip
	if not last or (grip - last).Magnitude > 20 or dt <= 0 then
		carried.swing, carried.swingSpeed, carried.gripVelocity = Vector3.zero, Vector3.zero, Vector3.zero
	else
		local velocity = carried.gripVelocity:Lerp((grip - last) / dt, 1 - math.exp(-16 * dt))
		local accel = (velocity - carried.gripVelocity) / dt
		carried.gripVelocity = velocity
		-- Pendel (waagrecht): zurück zur Mitte, gedämpft; die Beschleunigung des Griffs schiebt
		-- den Kürbis in die Gegenrichtung
		local push = Vector3.new(accel.X, 0, accel.Z) * (HANG / 9.8)
		local swing = carried.swing
		local omega2 = PENDULUM * PENDULUM
		carried.swingSpeed += (-omega2 * swing - 2 * 0.14 * PENDULUM * carried.swingSpeed - push * omega2 * 0.35) * dt
		swing += carried.swingSpeed * dt
		if swing.Magnitude > HANG * 0.6 then
			swing = swing.Unit * HANG * 0.6
			carried.swingSpeed *= 0.5
		end
		carried.swing = swing
	end
	local offset = carried.swing
		- Y_AXIS * math.sqrt(math.max(0.05, HANG * HANG - carried.swing.Magnitude ^ 2))
	local up = -offset.Unit
	local axis = Y_AXIS:Cross(up)
	local tilt = if axis.Magnitude > 1e-4
		then CFrame.fromAxisAngle(axis.Unit, math.acos(math.clamp(up.Y, -1, 1)))
		else CFrame.identity
	-- dreht sich am Griff ein wenig hin und her
	local twist = yaw + math.sin(clock * 1.3) * 0.25
	place(carried, CFrame.new(grip + offset) * tilt * CFrame.Angles(0, twist, 0))
end

-- flicker: 1 = ruhig, kleiner = dunkler; withLight = mit Lichtquelle (Mitspieler auf
-- niedriger Grafikstufe ohne)
local function setLook(carried: Carried, flicker: number, withLight: boolean)
	local light = carried.light
	if light then
		light.Enabled = withLight
		light.Brightness = Config.Brightness * flicker
	end
	for _, part in carried.glows do
		local target = math.min(1, Common.base(part) + (1 - flicker) * 0.6)
		if part.Transparency ~= target then
			part.Transparency = target
		end
	end
end

local function drop(carried: Carried?)
	if carried then
		carried.model:Destroy()
	end
end

---------------------------------------------------------------------------
-- Pfosten
---------------------------------------------------------------------------

function Lantern.add(instance: Instance)
	if not instance:IsA("BasePart") or posts[instance] then
		return
	end
	local glow = Common.glowPart(instance, { "HlLanternLight", "HlLanternGlow", "Glow" })
	posts[instance] = {
		part = instance,
		duration = Common.attr(instance, "Duration", Config.Duration),
		lastLit = 0,
		glow = glow,
		light = glow and glow:FindFirstChildOfClass("PointLight"),
	}
	if not template then
		local found = instance:FindFirstChild("PipLantern", true)
		if found then
			template = found
		end
	end
end

function Lantern.remove(instance: Instance)
	posts[instance] = nil
end

function Lantern.clear()
	table.clear(posts)
	template = nil
	drop(own)
	own = nil
	for player, carried in others do
		drop(carried)
		others[player] = nil
	end
	Lantern.reset(true)
end

-- Laterne aus (Wiedereinstieg, Levelstart); quiet = ohne Verlöschen-Klang
function Lantern.reset(quiet: boolean?)
	local was = Lantern.litUntil > os.clock()
	Lantern.litUntil = 0
	wasLit = false
	if was and not quiet then
		AudioController.play("HwLanternFade")
	end
	notify()
end

function Lantern.isLit(): boolean
	return Lantern.litUntil > os.clock()
end

-- Rest-Anteil 0..1 (für den HUD-Ring)
function Lantern.remaining(): number
	local left = Lantern.litUntil - os.clock()
	return math.clamp(left / math.max(Lantern.duration, 0.1), 0, 1)
end

local function light(post: Post, clock: number)
	post.lastLit = clock
	local fresh = Lantern.litUntil - clock < post.duration - 1
	Lantern.litUntil = clock + post.duration
	Lantern.duration = post.duration
	if fresh then
		AudioController.playAt("HwLanternLit", post.part.Position, 1, 90)
		HapticsController.pulse(0.3, 0.1, true)
		if not wasLit then
			CompanionController.react("Happy", 1.2)
		end
		-- der Pfosten gibt sein Licht kurz an Pip ab
		local lamp = post.light
		if lamp then
			local base = lamp:GetAttribute("HwBrightness")
			if type(base) ~= "number" then
				base = lamp.Brightness
				lamp:SetAttribute("HwBrightness", base)
			end
			lamp.Brightness = (base :: number) * 2.5
			TweenService:Create(lamp, TweenInfo.new(0.8), { Brightness = base }):Play()
		end
	end
	Common.send("Lantern", post.part)
	notify()
end

---------------------------------------------------------------------------
-- Jeden Frame
---------------------------------------------------------------------------

local function flickerAt(left: number, clock: number): number
	if left > Config.WarnTime then
		return 1
	end
	-- je näher das Ende, desto schneller und tiefer das Flackern
	local urgency = 1 - left / Config.WarnTime
	local speed = 8 + urgency * 14
	return 0.55 + 0.45 * (if math.sin(clock * speed) > -0.2 then 1 else 0.25)
end

function Lantern.update(frame: Common.Frame)
	local clock = frame.clock
	-- an einem Pfosten nachfüllen
	if frame.alive and frame.root then
		for _, post in posts do
			if
				clock - post.lastLit > Config.Relight
				and Common.boxDistance(post.part, frame.position) <= Config.TouchRadius
			then
				light(post, clock)
			end
		end
	end

	local left = Lantern.litUntil - clock
	local lit = left > 0
	if wasLit and not lit then
		AudioController.play("HwLanternFade")
		notify()
	end
	wasLit = lit
	frame.lit = lit

	-- Pip trägt sie (ohne Pip: über der rechten Schulter)
	local carrier = CompanionController.getPosition()
	local root = frame.root
	local spot = if carrier
		then carrier - Vector3.new(0, 1.1, 0)
		elseif root then root.Position + root.CFrame.RightVector * 1.8 + Vector3.new(0, 1.4, 0)
		else frame.position
	frame.light = spot

	if lit then
		local carried = own
		if not carried or not carried.model.Parent then
			carried = makeCarried("SF_OwnLantern")
			own = carried
		end
		local look = if root then root.CFrame.LookVector else Vector3.new(0, 0, -1)
		hang(carried, spot + Y_AXIS * HANG, math.atan2(-look.X, -look.Z), frame.dt, clock)
		setLook(carried, flickerAt(left, clock), true)
	elseif own then
		drop(own)
		own = nil
	end

	-- Laternen der Mitspieler
	local now = frame.now
	for _, other in frame.players do
		if other == Common.player then
			continue
		end
		local character = other.Character
		local until_ = character and character:GetAttribute(Config.Attribute)
		local otherRoot = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local carried = others[other]
		if type(until_) == "number" and until_ > now and otherRoot then
			if not carried or not carried.model.Parent then
				carried = makeCarried("SF_PeerLantern")
				others[other] = carried
			end
			local cf = otherRoot.CFrame
			local look = cf.LookVector
			hang(
				carried :: Carried,
				cf.Position + cf.RightVector * 2.4 + Vector3.new(0, 2 + HANG, 0),
				math.atan2(-look.X, -look.Z),
				frame.dt,
				clock
			)
			setLook(
				carried :: Carried,
				flickerAt(until_ - now, clock),
				GraphicsController.getPreset().DecorLights
			)
		elseif carried then
			drop(carried)
			others[other] = nil
		end
	end
	for other, carried in others do
		if not other.Parent then
			drop(carried)
			others[other] = nil
		end
	end
end

return Lantern
