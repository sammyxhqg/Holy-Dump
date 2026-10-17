--!strict
-- Bosskampf gegen Kürbert (Client), Laternental H-5. Zeichnet Kürbert und Grusella aus dem
-- Zustand am Arena-Anker (Attribute, siehe KuerbertService) und spielt die Angriffe, die der
-- Server mit Startzeit schickt: Schockwelle beim Stampfen, rollende Kürbisse auf leuchtenden
-- Bahnen, geworfene Kürbisse mit glühendem Landeplatz. Für die eigene Figur prüft der Client
-- selbst, ob ein Angriff trifft (wie bei den Hindernissen), und meldet Treffer auf Kürbert.
--
--   Trefferstelle (Attribut Weak): ein glühender Kern vor ihm (kniend) oder oben im Kopf
--   (offener Deckel). Im Schatten (Shadowed) zählt nur, wer mit brennender Laterne darauf
--   springt (HollowController.isLit) – sonst prallt man ab und Pip erinnert an die Laterne.
--   Grusella kreist auf ihrem Besen (Server-Zeit: alle sehen sie gleich) und ruft.
-- Fehlen die Figuren (ReplicatedStorage.Characters.Kuerbert / Grusella), stehen grobe
-- Platzhalter da – der Kampf läuft trotzdem.
-- Die Boss-Leiste (BossBar) liest BossController.Store, hier mit bossId = "Kuerbert".

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Boss = require(Shared.Config.Boss)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local Cutscenes = require(Shared.Config.Cutscenes)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local Locale = require(Shared.Locale)
local MovementController = require(Shared.Client.Controllers.MovementController)
local Net = require(Shared.Net)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Theme = require(Shared.Theme)

local AtmosphereController = require(script.Parent.AtmosphereController)
local BossController = require(script.Parent.BossController)
local HollowController = require(script.Parent.HollowController)
local LevelController = require(script.Parent.LevelController)
local LevelReady = require(script.Parent.Parent.LevelReady)

local Config = Boss.Kuerbert
local Colors = Config.Colors
local BOSS_ID = "Kuerbert"

type Running = { update: (dt: number, clock: number) -> boolean, cleanup: () -> () }
-- Figur: Actor (Pose aus Config.ActorRigs) oder Platzhalter mit eigenen Haltungen
type Limb = { part: BasePart, rest: CFrame }
type Figure = {
	actor: Actor.Actor?,
	model: Model,
	limbs: { [string]: Limb }, -- nur beim Platzhalter
	position: Vector3,
	yaw: number,
	pose: string,
	poseAt: number,
}

local KuerbertController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local anchor: BasePart? = nil
local origin = CFrame.identity
local figure: Figure? = nil
local witch: Figure? = nil
local effects: Folder? = nil
local running: { Running } = {}
local connections: { RBXScriptConnection } = {}
local weakMarker: BasePart? = nil
local bubble: BillboardGui? = nil
local bubbleLabel: TextLabel? = nil
local bubbleUntil = 0
local lastStrike = 0 -- eigener Sprung auf die Trefferstelle (entprellt)
local hintShown: { [string]: boolean } = {}
local shakeStrength, shakeStart, shakeTime = 0, 0, 0
local overridePose: string? = nil
local overrideUntil = 0

-- Abläufe: der Server nennt nur die Haltung (Pose) und schickt die Angriffe; Ansatz, Schlag
-- und Nachfedern taktet der Client. Eine Folge { Haltung, Dauer } läuft vor der Server-Haltung.
type Beat = { pose: string, time: number }
local sequence: { Beat }? = nil
local sequenceStart = 0
local serverPose = ""
local spentPose: string? = nil -- Server-Haltung, deren Schlag schon gespielt ist: Kampfstand zeigen
local pendingLead: string? = nil -- Auftakt, der wartet, bis er stehen geblieben ist
local bossVelocity = Vector3.zero
local handRest: Vector3? = nil -- rechte Faust relativ zum Arm-Teil (Kürbis in der Hand)
local handPart: BasePart? = nil

-- vor diesen Server-Haltungen erst ein Auftakt (Ausholen, Luft holen, Wanken)
local LEAD_IN: { [string]: { Beat } } = {
	Roar = { { pose = "RoarInhale", time = 0.5 } },
	Calm = { { pose = "Hurt", time = 0.5 }, { pose = "Dizzy", time = 1.1 } },
}
-- Server-Haltungen, deren Bewegung erst die Angriffe zeigen (Wurf, Rollen): bis dahin Kampfstand
local SHOWN_AS: { [string]: string } = { Throw = "Guard" }
-- Stoß beim Wechsel in eine Haltung (Körper: Studs/s, Grad/s)
local KICKS: { [string]: { Vector3 } } = {
	StompDown = { Vector3.new(0, -14, -2), Vector3.new(-40, 0, 0) },
	Dizzy = { Vector3.new(0, -9, 0), Vector3.new(-50, 0, 30) },
	Throw = { Vector3.new(0, -4, -8), Vector3.new(-30, 120, 0) },
	Bowl = { Vector3.new(0, -6, -6), Vector3.new(-40, 60, 0) },
	Roar = { Vector3.new(0, 5, 0), Vector3.new(50, 0, 0) },
}
local WINDUP = 0.42 -- Wurf: so lange holt er aus, bevor der Kürbis die Hand verlässt

local function now(): number
	return workspace:GetServerTimeNow()
end

local function world(offset: Vector3): Vector3
	return origin:PointToWorldSpace(offset)
end

local function container(): Folder
	local existing = effects
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "SF_KuerbertEffects"
	folder.Parent = workspace
	effects = folder
	return folder
end

local function glowPart(size: Vector3, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.Parent = container()
	return part
end

local function disc(center: Vector3, radius: number, color: Color3, transparency: number): Part
	local part = glowPart(Vector3.new(0.3, radius * 2, radius * 2), color, transparency)
	part.Shape = Enum.PartType.Cylinder
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	return part
end

local function root(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function feet(part: BasePart): number
	return part.Position.Y - 3
end

local function floorY(): number
	return origin.Position.Y
end

local function alive(): boolean
	local state = LevelController.Store:get()
	return not state.result and not state.fading and not state.bubble
end

local lastDeath = 0
local function die()
	local clock = os.clock()
	if clock - lastDeath < 1.5 or not alive() then
		return
	end
	lastDeath = clock
	Net.event(Net.Events.Died):FireServer("Boss")
end

local function run(update: (dt: number, clock: number) -> boolean, cleanup: () -> ())
	table.insert(running, { update = update, cleanup = cleanup })
end

local function clearRunning()
	for _, entry in running do
		entry.cleanup()
	end
	table.clear(running)
	local folder = effects
	if folder then
		folder:ClearAllChildren()
	end
	weakMarker = nil
end

local function shake(strength: number, time: number)
	shakeStrength, shakeStart, shakeTime = strength, os.clock(), time
end

local function applyShake()
	if shakeStrength <= 0 then
		return
	end
	local t = (os.clock() - shakeStart) / shakeTime
	if t >= 1 then
		shakeStrength = 0
		return
	end
	local amount = shakeStrength * (1 - t) ^ 2
	local clock = os.clock()
	camera.CFrame *= CFrame.new(math.noise(clock * 31, 1.7) * amount, math.noise(clock * 37, 9.3) * amount, 0)
end

-- Funkenstoß (Kürbis-Splitter, Lichter)
local function burst(position: Vector3, color: Color3, count: number, speed: number)
	local holder = glowPart(Vector3.one, color, 1)
	holder.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.8
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(0.8, 0)
	emitter.Lifetime = NumberRange.new(0.4, 0.9)
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -30, 0)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(math.max(4, math.floor(count * GraphicsController.getPreset().ParticleRate)))
	Debris:AddItem(holder, 1.5)
end

---------------------------------------------------------------------------
-- Figuren
---------------------------------------------------------------------------

local function block(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	neon: boolean?
): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Shape = shape or Enum.PartType.Block
	part.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = model
	return part
end

-- Platzhalter Kürbert (~22 hoch): Heu-Körper, Kürbiskopf mit Deckel, glühender Kern
local function placeholderKuerbert(): Model
	local model = Instance.new("Model")
	model.Name = "KuerbertPlaceholder"
	local hay = Color3.fromRGB(214, 168, 78)
	local pumpkin = Color3.fromRGB(240, 120, 30)
	local rootPart = block(model, "Root", Vector3.one, CFrame.identity, hay)
	rootPart.Transparency = 1
	model.PrimaryPart = rootPart
	block(model, "LegL", Vector3.new(2.6, 8, 2.6), CFrame.new(-2.4, 4, 0), hay)
	block(model, "LegR", Vector3.new(2.6, 8, 2.6), CFrame.new(2.4, 4, 0), hay)
	block(model, "Body", Vector3.new(8, 7, 5), CFrame.new(0, 11.2, 0), Color3.fromRGB(110, 70, 150))
	block(model, "Core", Vector3.one * 3, CFrame.new(0, 11.5, -2.4), Colors.Core, Enum.PartType.Ball, true)
	block(model, "ArmL", Vector3.new(2.2, 8, 2.2), CFrame.new(-5.6, 10.5, 0), hay)
	block(model, "ArmR", Vector3.new(2.2, 8, 2.2), CFrame.new(5.6, 10.5, 0), hay)
	block(model, "Head", Vector3.new(9, 7, 9), CFrame.new(0, 18, 0), pumpkin, Enum.PartType.Ball)
	block(model, "Lid", Vector3.new(4, 1.4, 4), CFrame.new(0, 21.6, 0), Color3.fromRGB(80, 110, 40))
	block(
		model,
		"Face",
		Vector3.new(5, 2, 0.4),
		CFrame.new(0, 18, -4.4),
		Color3.fromRGB(255, 220, 120),
		nil,
		true
	)
	return model
end

-- Platzhalter Grusella auf dem Besen: Umhang, Hut, Besen
local function placeholderWitch(): Model
	local model = Instance.new("Model")
	model.Name = "GrusellaPlaceholder"
	local violet = Color3.fromRGB(96, 60, 160)
	local rootPart = block(model, "Root", Vector3.one, CFrame.identity, violet)
	rootPart.Transparency = 1
	model.PrimaryPart = rootPart
	block(model, "Stick", Vector3.new(0.4, 0.4, 7), CFrame.new(0, -0.6, 0), Color3.fromRGB(120, 78, 44))
	block(model, "Straw", Vector3.new(1.4, 1.4, 2), CFrame.new(0, -0.6, 4), Color3.fromRGB(220, 170, 80))
	block(model, "Cape", Vector3.new(2, 2.6, 1.6), CFrame.new(0, 1, 0.4), violet)
	block(
		model,
		"Face",
		Vector3.new(1.4, 1.4, 1.4),
		CFrame.new(0, 2.9, 0),
		Color3.fromRGB(190, 230, 170),
		Enum.PartType.Ball
	)
	block(model, "Hat", Vector3.new(2.6, 0.3, 2.6), CFrame.new(0, 3.6, 0), Color3.fromRGB(40, 24, 70))
	block(
		model,
		"HatTip",
		Vector3.new(1.2, 2.4, 1.2),
		CFrame.new(0.3, 4.9, 0.2) * CFrame.Angles(0, 0, -0.3),
		Color3.fromRGB(40, 24, 70)
	)
	return model
end

local function newFigure(name: string, build: () -> Model, position: Vector3): Figure
	local actor = if Actor.exists(name) then Actor.new(name, position, 0) else nil
	if actor then
		return {
			actor = actor,
			model = actor.model,
			limbs = {},
			position = position,
			yaw = 0,
			pose = "",
			poseAt = 0,
		}
	end
	local model = build()
	local limbs = {}
	local pivot = model:GetPivot()
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			limbs[part.Name] = { part = part, rest = pivot:ToObjectSpace(part.CFrame) }
		end
	end
	model.Parent = container()
	return { actor = nil, model = model, limbs = limbs, position = position, yaw = 0, pose = "", poseAt = 0 }
end

local function destroyFigure(target: Figure?)
	if not target then
		return
	end
	if target.actor then
		target.actor:destroy()
	else
		target.model:Destroy()
	end
end

local function setPose(target: Figure, pose: string)
	if target.pose == pose then
		return
	end
	target.pose = pose
	target.poseAt = os.clock()
	local actor = target.actor
	if actor and actor.rig and actor.rig.Poses[pose] then
		actor:pose(pose)
		local kick = target == figure and KICKS[pose]
		if kick then
			actor:kick(nil, kick[1], kick[2])
		end
	end
end

-- Folge von Haltungen abspielen (danach wieder die Server-Haltung)
local function choreo(beats: { Beat })
	sequence = beats
	sequenceStart = os.clock()
end

-- rechte Faust (dort hält er den Kürbis), sonst über ihm
local function handPosition(): Vector3
	local part, rest = handPart, handRest
	if part and rest and part.Parent then
		return part.CFrame:PointToWorldSpace(rest)
	end
	local body = figure
	return if body then body.position + Vector3.new(0, 16, 0) else world(Vector3.new(0, 16, 0))
end

-- Platzhalter: einfache Haltungen (Arme, Beine, Kopf, Deckel), jeden Frame neu gesetzt
local function placeholderLimbs(target: Figure, clock: number)
	local pivot = CFrame.new(target.position) * CFrame.Angles(0, target.yaw, 0)
	local pose = target.pose
	local since = clock - target.poseAt
	local lean = if pose == "Dizzy" then 0.45 elseif pose == "Calm" or pose == "Sleep" then 0.2 else 0
	local drop = if pose == "Dizzy" then 5 elseif pose == "Calm" or pose == "Sleep" then 4 else 0
	local body = pivot * CFrame.new(0, -drop, 0) * CFrame.Angles(-lean, 0, 0)
	for name, limb in target.limbs do
		local rest = limb.rest
		local offset = CFrame.identity
		if name == "LegR" and pose == "Stomp" then
			offset = CFrame.new(0, math.max(0, 3 - since * 2), -1)
		elseif (name == "ArmL" or name == "ArmR") and (pose == "Roar" or pose == "Throw") then
			offset = CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, if name == "ArmL" then -0.5 else 0.5)
		elseif name == "Lid" and (pose == "Dizzy" or pose == "Hurt") then
			offset = CFrame.new(0, 3 + math.sin(clock * 6) * 0.4, 0) * CFrame.Angles(0.4, 0, 0)
		elseif name == "ArmL" or name == "ArmR" then
			offset = CFrame.Angles(math.sin(clock * 1.4 + (if name == "ArmL" then 0 else 1.6)) * 0.12, 0, 0)
		end
		local frame = if name == "LegL" or name == "LegR" then pivot else body
		if pose == "Hurt" then
			frame *= CFrame.new(math.sin(clock * 40) * 0.3, 0, 0)
		end
		limb.part.CFrame = frame * rest * offset
	end
end

local function placeFigure(target: Figure, clock: number)
	local actor = target.actor
	if actor then
		actor.position = target.position
		actor.yaw = target.yaw
	else
		placeholderLimbs(target, clock)
	end
end

---------------------------------------------------------------------------
-- Grusella: Sprechblase
---------------------------------------------------------------------------

local function sayWitch(key: string)
	local target = witch
	if not target then
		return
	end
	local adornee = target.model.PrimaryPart or target.model:FindFirstChildWhichIsA("BasePart", true)
	if not adornee then
		return
	end
	if not bubble or not bubble.Parent then
		local gui = Instance.new("BillboardGui")
		gui.Name = "SF_GrusellaSays"
		gui.Size = UDim2.fromOffset(300, 70)
		gui.StudsOffset = Vector3.new(0, 7, 0)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.MaxDistance = 400
		gui.ResetOnSpawn = false
		local frame = Instance.new("Frame")
		frame.BackgroundColor3 = Color3.fromRGB(46, 26, 78)
		frame.BackgroundTransparency = 0.1
		frame.Size = UDim2.fromScale(1, 1)
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 16)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = Colors.Pumpkin
		stroke.Thickness = 2
		stroke.Parent = frame
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, -18, 1, -8)
		label.Position = UDim2.fromOffset(9, 4)
		label.FontFace = Theme.Fonts.BodyBold
		label.TextSize = 17
		label.TextWrapped = true
		label.TextColor3 = Color3.fromRGB(255, 236, 210)
		label.Parent = frame
		gui.Parent = player:WaitForChild("PlayerGui")
		bubble, bubbleLabel = gui, label
	end
	local gui = bubble :: BillboardGui
	gui.Adornee = adornee
	gui.Enabled = true
	(bubbleLabel :: TextLabel).Text = Locale.get(AppStore:get().language, key)
	bubbleUntil = os.clock() + 4
	AudioController.playAt("HwWitchMagic", adornee.Position, 1.1, 300)
	if target.actor and target.pose ~= "RideSad" then
		-- droht vom Besen aus mit der Faust (sie bleibt sitzen)
		setPose(target, "RideTaunt")
		task.delay(1.8, function()
			if witch == target and target.pose == "RideTaunt" then
				setPose(target, "Ride")
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Angriffe
---------------------------------------------------------------------------

-- Stampfen: Ring läuft über den Boden, man springt drüber
local function stompWave(at: number, center: Vector3)
	-- der Fuß kracht herunter, danach Kampfstand (die Server-Haltung bleibt noch "Stomp")
	spentPose = "Stomp"
	choreo({ { pose = "StompDown", time = 0.55 } })
	local guard = Config.Guard
	local count = 32
	local pieces: { Part } = {}
	for index = 1, count do
		pieces[index] = glowPart(Vector3.new(1, 1.4, 0.8), Colors.Pumpkin, 0.1)
	end
	AudioController.playAt("HwKuerbertStomp", center, nil, 400)
	shake(0.9, 0.5)
	HapticsController.pulse(0.5, 0.2)
	burst(center + Vector3.new(0, 1, 0), Colors.Pumpkin, 30, 30)
	local base = Vector3.new(center.X, floorY(), center.Z)
	run(function()
		local radius = (now() - at) * guard.RingSpeed
		if radius > guard.RingRange then
			return false
		end
		local fade = math.clamp(radius / guard.RingRange, 0, 1)
		local length = 2 * math.pi * math.max(radius, 1) / count * 1.1
		for index = 1, count do
			local piece = pieces[index]
			piece.Size = Vector3.new(length, 1.4, 0.8)
			piece.Transparency = 0.1 + fade * 0.7
			piece.CFrame = CFrame.new(base)
				* CFrame.Angles(0, index / count * math.pi * 2, 0)
				* CFrame.new(0, 0.8, -radius)
		end
		local part = root()
		if part then
			local delta = part.Position - base
			local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
			local height = feet(part) - base.Y
			if math.abs(flat - radius) < guard.RingBand and height < guard.RingHeight and height > -3 then
				die()
			end
		end
		return true
	end, function()
		for _, piece in pieces do
			piece:Destroy()
		end
	end)
end

-- Bahnen leuchten auf (gleich rollen dort Kürbisse)
local function laneWarning(lanes: { any }, time: number)
	local stripes: { Part } = {}
	for _, lane in lanes do
		local from, to = lane[1], lane[2]
		if typeof(from) == "Vector3" and typeof(to) == "Vector3" then
			local length = (to - from).Magnitude
			local stripe = glowPart(Vector3.new(4.6, 0.2, length), Colors.Warning, 0.6)
			local flatFrom = Vector3.new(from.X, floorY() + 0.25, from.Z)
			local flatTo = Vector3.new(to.X, floorY() + 0.25, to.Z)
			stripe.CFrame = CFrame.lookAt((flatFrom + flatTo) / 2, flatTo)
			table.insert(stripes, stripe)
		end
	end
	local start = os.clock()
	run(function(_, clock)
		local t = (clock - start) / time
		if t >= 1 then
			return false
		end
		local pulse = 0.5 + 0.5 * math.sin(clock * (10 + t * 16))
		for _, stripe in stripes do
			stripe.Transparency = 0.75 - pulse * 0.35
		end
		return true
	end, function()
		for _, stripe in stripes do
			stripe:Destroy()
		end
	end)
end

-- Rollende Kürbisse: Position aus Startzeit und Tempo; von oben zerschmettern, sonst Treffer
local function rollPumpkins(at: number, lanes: { any }, speed: number, radius: number)
	local balls: { { part: BasePart, from: Vector3, direction: Vector3, length: number, smashed: boolean } } =
		{}
	local template = anchor and anchor:FindFirstChild("RollTemplate")
	for _, lane in lanes do
		local from, to = lane[1], lane[2]
		if typeof(from) == "Vector3" and typeof(to) == "Vector3" then
			local part: BasePart
			if template and template:IsA("Model") then
				local copy = template:Clone()
				for _, child in copy:GetDescendants() do
					if child:IsA("BasePart") then
						local shown = child:GetAttribute("ShownTransparency")
						child.Transparency = if type(shown) == "number" then shown else 0
						child.Anchored = true
						child.CanCollide = false
					end
				end
				copy.Parent = container()
				part = (copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true)) :: BasePart
				-- (Modell als Ganzes bewegen: Primärteil trägt alle per Pivot)
				part:SetAttribute("HwModel", true)
			else
				local ball = glowPart(Vector3.one * radius * 2, Colors.Pumpkin, 0)
				ball.Shape = Enum.PartType.Ball
				ball.Material = Enum.Material.SmoothPlastic
				part = ball
			end
			local delta = to - from
			table.insert(balls, {
				part = part,
				from = from,
				direction = delta.Unit,
				length = delta.Magnitude,
				smashed = false,
			})
		end
	end
	AudioController.playAt("HwPumpkinRoll", world(Vector3.zero), 1, 200)
	run(function()
		local travelled = (now() - at) * speed
		local any = false
		local part = root()
		for _, ball in balls do
			if ball.smashed or travelled > ball.length then
				continue
			end
			any = true
			local position = ball.from + ball.direction * math.max(0, travelled)
			local frame = CFrame.lookAt(position, position + ball.direction)
				* CFrame.Angles(-travelled / radius, 0, 0)
			local model = ball.part.Parent
			if ball.part:GetAttribute("HwModel") and model and model:IsA("Model") then
				model:PivotTo(frame)
			else
				ball.part.CFrame = frame
			end
			if part and travelled > 0 and (part.Position - position).Magnitude < radius + 2.4 then
				local fromAbove = feet(part) > position.Y + 1 and part.AssemblyLinearVelocity.Y < 4
				if fromAbove or MovementController.isPounding() then
					ball.smashed = true
					local holder = ball.part.Parent
					if holder and holder:IsA("Model") and ball.part:GetAttribute("HwModel") then
						holder:Destroy()
					else
						ball.part:Destroy()
					end
					burst(position, Colors.Pumpkin, 18, 20)
					AudioController.playAt("HwPumpkinSmash", position, 1, 120)
					MovementController.launch(14)
				else
					die()
				end
			end
		end
		return any
	end, function()
		for _, ball in balls do
			local holder = ball.part.Parent
			if holder and holder:IsA("Model") and ball.part:GetAttribute("HwModel") then
				holder:Destroy()
			elseif ball.part.Parent then
				ball.part:Destroy()
			end
		end
	end)
end

-- Geworfener Kürbis: Bogen von der Hand zum Landeplatz, der so lange glüht
-- Er holt erst aus (der Kürbis liegt in seiner Faust), dann fliegt er im Bogen von der Hand
-- zum Landeplatz und schlägt zur Server-Zeit at ein.
local function thrownPumpkin(from: Vector3, to: Vector3, at: number, radius: number)
	local held = figure ~= nil and figure.actor ~= nil
	local release = os.clock() + (if held then WINDUP else 0)
	local flight = math.max(0.35, at - now() - (if held then WINDUP else 0))
	local marker = disc(to + Vector3.new(0, 0.3, 0), radius, Colors.Warning, 0.55)
	local ball = glowPart(Vector3.one * 3.4, Colors.Pumpkin, 0)
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.SmoothPlastic
	local start = release
	local launch = from
	local spin = Vector3.new(math.random() * 2 - 1, 1, math.random() * 2 - 1).Unit
	run(function(_, clock)
		if clock < release then
			-- noch in der Hand
			ball.CFrame = CFrame.new(handPosition())
			marker.Transparency = 0.7 - (0.5 + 0.5 * math.sin(clock * 8)) * 0.35
			return true
		end
		if start == release then
			launch = if held then handPosition() else from
			start = release + 1e-6
		end
		local t = (clock - release) / flight
		if t >= 1 then
			-- Einschlag
			burst(to + Vector3.new(0, 1, 0), Colors.Pumpkin, 26, 26)
			AudioController.playAt("HwPumpkinSmash", to, 0.85, 200)
			shake(0.4, 0.25)
			local part = root()
			if part then
				local delta = part.Position - to
				if Vector3.new(delta.X, 0, delta.Z).Magnitude < radius and feet(part) - to.Y < 4 then
					die()
				end
			end
			return false
		end
		-- Bogen (quadratische Bézier-Kurve) mit dem Scheitel über der Mitte
		local top = (launch + to) / 2 + Vector3.new(0, 14 + (launch - to).Magnitude * 0.12, 0)
		local position = launch:Lerp(top, t):Lerp(top:Lerp(to, t), t)
		ball.CFrame = CFrame.new(position) * CFrame.fromAxisAngle(spin, t * 9)
		marker.Transparency = 0.7 - (0.5 + 0.5 * math.sin(clock * (8 + t * 20))) * 0.35
		return true
	end, function()
		marker:Destroy()
		ball:Destroy()
	end)
end

-- Unter dem Fuß glüht der Boden, bevor er stampft
local function stompWarning(center: Vector3, time: number)
	local marker = disc(Vector3.new(center.X, floorY() + 0.25, center.Z), 7, Colors.Warning, 0.6)
	local start = os.clock()
	AudioController.playAt("HwKuerbertGrowl", center, 1, 300)
	run(function(_, clock)
		local t = (clock - start) / time
		if t >= 1 then
			return false
		end
		marker.Transparency = 0.75 - (0.5 + 0.5 * math.sin(clock * (8 + t * 18))) * 0.35
		return true
	end, function()
		marker:Destroy()
	end)
end

-- Der Steinring bebt, dann bricht er (Phase 3)
local function ringWarning(time: number)
	local layout = Config.Layout
	local band = disc(world(Vector3.new(0, 0.3, 0)), layout.RingRadius, Colors.Glow, 0.7)
	local inner = disc(world(Vector3.new(0, 0.35, 0)), layout.InnerRadius, Colors.Core, 0.6)
	AudioController.play("HwThunder")
	local start = os.clock()
	run(function(_, clock)
		local t = (clock - start) / time
		if t >= 1 then
			return false
		end
		band.Transparency = 0.8 - (0.5 + 0.5 * math.sin(clock * 12)) * 0.3
		shake(0.25 + t * 0.4, 0.2)
		return true
	end, function()
		band:Destroy()
		inner:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Trefferstelle
---------------------------------------------------------------------------

local function ensureMarker(): BasePart
	local existing = weakMarker
	if existing and existing.Parent then
		return existing
	end
	local part = glowPart(Vector3.one * 4, Colors.Core, 0.2)
	part.Name = "KuerbertCoreGlow"
	part.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = Colors.Core
	light.Range = 18
	light.Brightness = 2
	light.Parent = part
	weakMarker = part
	return part
end

-- Jeden Frame, solange er verwundbar ist: Kern zeigen und den eigenen Sprung prüfen
local function updateWeak(a: BasePart, clock: number)
	local open = a:GetAttribute("Vulnerable") == true
	local center = a:GetAttribute("Weak")
	local marker = weakMarker
	if not open or typeof(center) ~= "Vector3" then
		if marker then
			marker:Destroy()
			weakMarker = nil
		end
		return
	end
	local radius = a:GetAttribute("WeakRadius")
	local r = if type(radius) == "number" then radius else 3.4
	local shadowed = a:GetAttribute("Shadowed") == true
	local lit = HollowController.isLit()
	local glowing = not shadowed or lit
	local part = ensureMarker()
	local pulse = 0.5 + 0.5 * math.sin(clock * 6)
	part.Position = center
	part.Size = Vector3.one * r * (1.1 + pulse * 0.12)
	part.Color = if glowing then Colors.Core else Colors.Shadow
	part.Transparency = if glowing then 0.15 else 0.45
	local light = part:FindFirstChildOfClass("PointLight")
	if light then
		light.Enabled = glowing
	end

	local body = root()
	if not body or not alive() or clock - lastStrike < 0.7 then
		return
	end
	local delta = body.Position - center
	local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local height = feet(body) - center.Y
	local falling = body.AssemblyLinearVelocity.Y < 2
	if
		flat < r + 1.6
		and height > -r * 0.6
		and height < r + 1.5
		and (falling or MovementController.isPounding())
	then
		lastStrike = clock
		if shadowed and not lit then
			-- im Schatten prallt man ab: Pip erinnert an die Laterne
			MovementController.launch(Config.ShadowBounce)
			AudioController.play("HwGlassOff")
			if not hintShown.lantern then
				hintShown.lantern = true
				CompanionController.say("pip.kuerbert.lantern", 4)
			end
		else
			MovementController.launch(Config.HitBounce)
			Net.event(Net.Events.BossAction):FireServer("Hit", center)
			HapticsController.pulse(0.7, 0.2)
		end
	end
end

---------------------------------------------------------------------------
-- Zustand vom Server
---------------------------------------------------------------------------

local function syncStore()
	local a = anchor
	if not a then
		return
	end
	BossController.Store:set({
		bossId = BOSS_ID,
		active = a:GetAttribute("State") == "Fight",
		phase = a:GetAttribute("Phase") or 0,
		hits = a:GetAttribute("Hits") or 0,
		maxHits = a:GetAttribute("MaxHits") or 0,
		vulnerable = a:GetAttribute("Vulnerable") == true,
	})
end

local function announce(phase: number)
	BossController.Store:set({ announce = BossController.Store:get().announce + 1, phase = phase })
end

local function playIntro(force: boolean?)
	local id = Config.IntroCutscene
	local seen = id and ProgressStore:get().snapshot.Cutscenes[id]
	local played = false
	if id and Cutscenes.ById[id] and (force or not seen) then
		local ok, result = pcall(CutscenePlayer.play, id)
		played = ok and result == true
		if not ok then
			warn(`[Kürbert] Intro-Cutscene: {result}`)
		end
		if not played then
			-- konnte nicht spielen: trotzdem fertig melden (SceneService), weiter mit dem Erwachen
			Net.event(Net.Events.CutsceneVote):FireServer(id, "Done")
		end
	end
	if not played then
		-- kurzes Erwachen: Kürbert brüllt, der Name erscheint
		local ok, err = pcall(function()
			announce(1)
			choreo({ { pose = "RoarInhale", time = 0.5 }, { pose = "Roar", time = 1.6 } })
			AudioController.play("HwKuerbertGrowl")
			shake(0.7, 1.2)
		end)
		if not ok then
			warn(`[Kürbert] Intro: {err}`)
		end
		task.wait(2.2)
	end
	-- immer melden: der Server wartet sonst bis zur Zeitgrenze
	Net.event(Net.Events.BossAction):FireServer("IntroDone")
end

-- die gestohlenen Lichter fliegen aus ihm heraus in den Himmel
local function releaseLights(center: Vector3)
	local count = math.max(8, math.floor(28 * GraphicsController.getPreset().ParticleRate))
	for index = 1, count do
		local light = glowPart(Vector3.one * 0.9, if index % 3 == 0 then Colors.Glow else Colors.Core, 0)
		light.Shape = Enum.PartType.Ball
		light.Position = center
		local angle = index / count * math.pi * 2
		local target = center
			+ Vector3.new(
				math.cos(angle) * (20 + index % 5 * 6),
				40 + index % 7 * 8,
				math.sin(angle) * (20 + index % 4 * 6)
			)
		local tween = TweenService:Create(
			light,
			TweenInfo.new(2.2 + (index % 5) * 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = target, Transparency = 1 }
		)
		task.delay(index * 0.05, function()
			if light.Parent then
				tween:Play()
			end
		end)
		Debris:AddItem(light, 4.5)
	end
end

local function onEvent(payload: { [string]: any })
	if type(payload) ~= "table" or payload.Boss ~= BOSS_ID then
		return
	end
	local a = anchor
	if not a then
		return
	end
	local kind = payload.Type
	if kind == "Intro" then
		task.spawn(playIntro, payload.Play == true)
	elseif kind == "Phase" then
		local index = payload.Phase :: number
		local def = Config.Phases[index]
		if def then
			AudioController.setMusicOverride(def.Music, 1.4)
		end
		announce(index)
		CompanionController.react(if index == 1 then "Angry" else "Scared")
		if index > 1 then
			AudioController.play("HwKuerbertGrowl", 0.9)
			shake(0.9, 1.2)
		end
		if index == 2 and not hintShown.head then
			hintShown.head = true
			task.delay(3, function()
				CompanionController.say("pip.kuerbert.head", 5)
			end)
		end
	elseif kind == "Telegraph" then
		local time = if type(payload.Time) == "number" then payload.Time else 1.2
		if payload.Kind == "Stomp" and typeof(payload.Origin) == "Vector3" then
			stompWarning(payload.Origin, time)
		elseif payload.Kind == "Roll" and type(payload.Lanes) == "table" then
			laneWarning(payload.Lanes, time)
			-- holt tief aus, solange die Bahnen glühen
			choreo({ { pose = "RollWindup", time = time + 0.4 } })
		end
	elseif kind == "Stomp" and typeof(payload.Origin) == "Vector3" and type(payload.At) == "number" then
		stompWave(payload.At, payload.Origin)
	elseif kind == "Roll" and type(payload.Lanes) == "table" and type(payload.At) == "number" then
		spentPose = "Throw"
		choreo({ { pose = "Bowl", time = 0.7 } })
		rollPumpkins(
			payload.At,
			payload.Lanes,
			if type(payload.Speed) == "number" then payload.Speed else Config.Guard.RollSpeed,
			if type(payload.Radius) == "number" then payload.Radius else Config.Guard.RollRadius
		)
	elseif kind == "Throw" and typeof(payload.From) == "Vector3" and typeof(payload.To) == "Vector3" then
		-- (im Koop kommen mehrere Würfe auf einmal: nur einmal ausholen)
		local current = sequence
		if not (current and current[1].pose == "ThrowWindup" and os.clock() - sequenceStart < 0.3) then
			spentPose = "Throw"
			choreo({ { pose = "ThrowWindup", time = WINDUP }, { pose = "Throw", time = 0.65 } })
		end
		thrownPumpkin(
			payload.From,
			payload.To,
			if type(payload.At) == "number" then payload.At else now() + 1.2,
			if type(payload.Radius) == "number" then payload.Radius else Config.Tower.ThrowRadius
		)
	elseif kind == "Kneel" or kind == "Lid" then
		AudioController.play("HwOrganSting")
		if kind == "Kneel" and payload.Shadowed and not hintShown.kneel then
			hintShown.kneel = true
			CompanionController.say("pip.kuerbert.kneel", 4.5)
		end
	elseif kind == "Hit" then
		local position = if typeof(payload.Position) == "Vector3"
			then payload.Position
			else world(Vector3.zero)
		AudioController.play("HwKuerbertHurt")
		burst(position, Colors.Core, 40, 36)
		shake(0.8, 0.5)
		overridePose = "Hurt"
		overrideUntil = os.clock() + 1.4
		sequence = nil
		-- Rückstoß: reißt ihn nach hinten, der Deckel springt hoch
		local body = figure
		local actor = body and body.actor
		if actor then
			actor:kick(nil, Vector3.new(0, 6, 12), Vector3.new(140, 0, -50))
			actor:kick("Lid", Vector3.new(0, 18, 0), Vector3.new(160, 0, 0))
			actor:kick("ArmL", nil, Vector3.new(0, 0, -200))
			actor:kick("ArmR", nil, Vector3.new(0, 0, 200))
		end
		CompanionController.react("Happy", 1.4)
	elseif kind == "Heal" then
		AudioController.play("HwKuerbertGrowl", 1.15)
	elseif kind == "Break" then
		ringWarning(if type(payload.Time) == "number" then payload.Time else 3)
	elseif kind == "Broken" then
		AudioController.play("HwLightSuck")
		AtmosphereController.setOverride(Config.DarkLook :: any, 1.4)
		shake(1, 0.8)
		if not hintShown.glass then
			hintShown.glass = true
			task.delay(1.5, function()
				CompanionController.say("pip.kuerbert.glass", 5)
			end)
		end
	elseif kind == "Taunt" and type(payload.Key) == "string" then
		sayWitch(payload.Key)
	elseif kind == "Defeated" then
		clearRunning()
		AudioController.setMusicOverride("", 0.8)
		AudioController.play("HwKuerbertDown")
		task.delay(1.2, function()
			AudioController.play("HwHappyEnd")
		end)
		AtmosphereController.setOverride(nil, 3)
		shake(1.2, 1.2)
		local center = if typeof(payload.Position) == "Vector3"
			then payload.Position + Vector3.new(0, 11, 0)
			else world(Vector3.new(0, 11, 0))
		releaseLights(center)
		CompanionController.react("Happy", 4)
		local target = witch
		if target then
			setPose(target, "RideSad")
		end
	elseif kind == "Reset" then
		clearRunning()
		sequence, spentPose, pendingLead = nil, nil, nil
		table.clear(hintShown)
		AudioController.setMusicOverride(nil, 0.8)
		AtmosphereController.setOverride(nil, 1)
	end
end

---------------------------------------------------------------------------
-- Jeden Frame
---------------------------------------------------------------------------

-- Grusellas Flugbahn um die Burg zur Server-Zeit t (alle sehen sie gleich): ein Kreis, der
-- atmet – mal weiter draußen, mal näher, mit Sturzflügen und wechselndem Tempo
local function witchPath(t: number, done: boolean): Vector3
	local w = Config.Witch
	local center = origin.Position
	if done then
		-- nach dem Sieg: langsam und tief, ganz nah bei Kürbert
		local angle = math.rad(t * w.Speed * 0.5)
		return center + Vector3.new(math.cos(angle) * 14, 8 + math.sin(t * 0.9) * 0.6, math.sin(angle) * 14)
	end
	local angle = math.rad(t * w.Speed + math.sin(t * 0.37) * 18)
	local radius = w.Radius + math.sin(t * 0.29) * 6
	local height = w.Height + math.sin(t * 0.61) * 3.5 + math.sin(t * 1.7) * 0.6
	return center + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
end

local function update(dt: number)
	local a = anchor
	if not a or not a.Parent then
		return
	end
	local clock = os.clock()
	local body = figure
	if body then
		-- zum neuen Stand gehen: weich anfahren und abbremsen (Feder), nicht gleiten
		local target = a:GetAttribute("Target")
		local moving = false
		if typeof(target) == "Vector3" then
			local away = body.position - target
			if away.Magnitude > 60 then
				body.position = target
				bossVelocity = Vector3.zero
			else
				local omega = 2.2
				bossVelocity += (-2 * omega * bossVelocity - omega * omega * away) * dt
				if bossVelocity.Magnitude > 13 then
					bossVelocity = bossVelocity.Unit * 13
				end
				body.position += bossVelocity * dt
			end
			moving = bossVelocity.Magnitude > 2.5
		end
		-- beim Gehen schaut er dorthin, wohin er geht; sonst zum Ziel des Servers
		local face = a:GetAttribute("Face")
		local look = if moving
			then body.position + bossVelocity
			elseif typeof(face) == "Vector3" then face
			else nil
		if look then
			local delta = look - body.position
			if Vector3.new(delta.X, 0, delta.Z).Magnitude > 0.5 then
				local wanted = math.atan2(-delta.X, -delta.Z)
				local difference = (wanted - body.yaw + math.pi) % (2 * math.pi) - math.pi
				body.yaw += difference * (1 - math.exp(-dt * 4))
			end
		end

		-- Haltung: Treffer > laufende Folge > Server-Haltung (mit Auftakt)
		local pose = a:GetAttribute("Pose")
		local current = if type(pose) == "string" then pose else "Idle"
		if current ~= serverPose then
			serverPose = current
			spentPose = nil
			pendingLead = if LEAD_IN[current] then current else nil
		end
		local lead = pendingLead
		if lead and not moving and not (overridePose and clock < overrideUntil) then
			pendingLead = nil
			if lead == serverPose then
				choreo(LEAD_IN[lead])
			end
		end
		local wanted: string
		local beats = sequence
		if overridePose and clock < overrideUntil then
			wanted = overridePose
		else
			wanted = ""
			if beats then
				local elapsed = clock - sequenceStart
				for _, beat in beats do
					if elapsed < beat.time then
						wanted = beat.pose
						break
					end
					elapsed -= beat.time
				end
				if wanted == "" then
					sequence = nil
				end
			end
			if wanted == "" then
				wanted = if moving or pendingLead
					then "Idle"
					elseif current == spentPose then "Guard"
					else SHOWN_AS[current] or current
			end
		end
		setPose(body, wanted)
		placeFigure(body, clock)

		-- niemand läuft durch ihn hindurch: sanft hinausschieben (außer oben auf dem Kopf)
		local part = root()
		if part then
			local delta = part.Position - body.position
			local flat = Vector3.new(delta.X, 0, delta.Z)
			if flat.Magnitude < 4.5 and delta.Y < 16 and flat.Magnitude > 0.05 then
				MovementController.setWind(flat.Unit * 26)
			end
		end
	end

	-- Grusella kreist um die Burg (Server-Zeit: alle sehen sie gleich)
	local broom = witch
	if broom then
		local done = a:GetAttribute("State") == "Done"
		local t = now()
		local wanted = witchPath(t, done)
		broom.position = broom.position:Lerp(wanted, 1 - math.exp(-dt * 2.5))
		-- Blick in Flugrichtung (ein Stück voraus auf der Bahn); Schräglage macht das Actor-Rig
		local ahead = witchPath(t + 0.25, done) - wanted
		if Vector3.new(ahead.X, 0, ahead.Z).Magnitude > 0.05 then
			broom.yaw = math.atan2(-ahead.X, -ahead.Z)
		end
		if not done and broom.pose ~= "RideTaunt" and broom.pose ~= "Ride" then
			setPose(broom, "Ride")
		end
		placeFigure(broom, clock)
	end
	local gui = bubble
	if gui and gui.Enabled and clock > bubbleUntil then
		gui.Enabled = false
	end

	updateWeak(a, clock)

	for index = #running, 1, -1 do
		local entry = running[index]
		if not entry.update(dt, clock) then
			entry.cleanup()
			table.remove(running, index)
		end
	end
end

local function unbind()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearRunning()
	destroyFigure(figure)
	destroyFigure(witch)
	figure, witch = nil, nil
	if bubble then
		bubble:Destroy()
		bubble, bubbleLabel = nil, nil
	end
	if anchor then
		BossController.Store:set({ active = false, phase = 0, bossId = "Umbra" })
	end
	anchor = nil
end

local function bind(level: Model)
	unbind()
	local found: BasePart? = nil
	for _, instance in CollectionService:GetTagged(Config.Tags.Anchor) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(level) then
			found = instance
			break
		end
	end
	if not found or Boss.idFor(level:GetAttribute("LevelId"), found) ~= BOSS_ID then
		return
	end
	local a = found :: BasePart
	anchor = a
	origin = CFrame.new(a.Position) * a.CFrame.Rotation
	for _, name in { "State", "Phase", "Hits", "MaxHits", "Vulnerable" } do
		table.insert(connections, a:GetAttributeChangedSignal(name):Connect(syncStore))
	end
	syncStore()
	local target = a:GetAttribute("Target")
	local created = newFigure(
		Config.Actor,
		placeholderKuerbert,
		if typeof(target) == "Vector3" then target else world(Config.Guard.Stand)
	)
	figure = created
	witch = newFigure(
		Config.Companion,
		placeholderWitch,
		world(Vector3.new(0, Config.Witch.Height, Config.Witch.Radius))
	)
	bossVelocity = Vector3.zero
	sequence, spentPose, pendingLead, serverPose = nil, nil, nil, ""
	handPart, handRest = nil, nil
	local actor = created.actor
	if actor then
		-- rechte Faust (Ruhehaltung, Modell-Raum) relativ zum Arm-Teil merken
		local arm = actor.model:FindFirstChild("KuerbertArmR")
		local rootPart = actor.model.PrimaryPart
		if arm and arm:IsA("BasePart") and rootPart then
			handPart = arm
			handRest =
				arm.CFrame:PointToObjectSpace(rootPart.CFrame:PointToWorldSpace(Vector3.new(5.1, 3.6, -1.1)))
		end
		-- jeder Schritt bebt: Staub unter dem Fuß, die Kamera wackelt (je näher, desto mehr)
		actor.onStep = function(side: number, strength: number)
			local body = figure
			if not body or body.actor ~= actor then
				return
			end
			local foot = body.position
				+ CFrame.Angles(0, body.yaw, 0):VectorToWorldSpace(Vector3.new(side * 2.7, 0.4, -0.8))
			burst(foot, Color3.fromRGB(150, 120, 90), 8, 9)
			AudioController.playAt("HwKuerbertStomp", foot, 1.35, 140)
			local part = root()
			local near = if part then math.clamp(1 - (part.Position - foot).Magnitude / 70, 0, 1) else 0.5
			shake(0.35 * strength * near, 0.25)
		end
	end
end

function KuerbertController.start()
	LevelReady.onReady(bind)
	Net.event(Net.Events.Boss).OnClientEvent:Connect(onEvent)
	RunService.RenderStepped:Connect(update)
	RunService:BindToRenderStep("SF_KuerbertShake", Enum.RenderPriority.Camera.Value + 6, applyShake)
end

return KuerbertController
