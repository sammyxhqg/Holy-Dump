--!strict
-- Bosskampf (Client). Zeichnet Umbra als lokale Figur (Shared.Client.Actor) aus dem
-- Zustand am Arena-Anker (Attribute, siehe BossService) und spielt die Angriffe, die
-- der Server mit Startzeit schickt: Schockwelle, Schattenwelle, Plattform-Hieb.
-- Für die eigene Figur prüft der Client selbst, ob ein Angriff trifft, und meldet
-- den Tod – wie bei den Hindernissen. Dazu: Musik je Phase, Lichtstimmung,
-- steigende Dunkelheit, Sternenregen nach dem Sieg, Zustand für die Boss-Leiste.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Boss = require(Shared.Config.Boss)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local Cutscenes = require(Shared.Config.Cutscenes)
local Net = require(Shared.Net)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Store = require(Shared.Util.Store)

local AtmosphereController = require(script.Parent.AtmosphereController)
local LevelReady = require(script.Parent.Parent.LevelReady)

local Config = Boss.Umbra
local Layout = Config.Layout
local Colors = Config.Colors

export type BossState = {
	active: boolean, -- Leiste sichtbar
	phase: number,
	hits: number,
	maxHits: number,
	vulnerable: boolean,
	announce: number, -- zählt hoch, wenn der Phasenname groß gezeigt werden soll
}

local BossController = {}

BossController.Store = Store.new({
	active = false,
	phase = 0,
	hits = 0,
	maxHits = 0,
	vulnerable = false,
	announce = 0,
} :: BossState)

type Running = { update: (dt: number, time: number) -> boolean, cleanup: () -> () }

local player = Players.LocalPlayer
local anchor: BasePart? = nil
local origin = CFrame.identity
local actor: Actor.Actor? = nil
local highlight: Highlight? = nil
local effects: Folder? = nil
local running: { Running } = {}
local darkness: BasePart? = nil
local lastDeath = 0
local currentPose: string? = nil
local connections: { RBXScriptConnection } = {}
local starRain: BasePart? = nil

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
	folder.Name = "SF_BossEffects"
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

local function burst(position: Vector3, color: Color3, count: number, speed: number?)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_star or ""
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.5, 1.1)
	emitter.Speed = NumberRange.new((speed or 26) * 0.5, speed or 26)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 2
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(count)
	Debris:AddItem(holder, 2)
end

local function root(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Füße der eigenen Figur (Wurzel sitzt gut 3 Studs darüber)
local function feet(part: BasePart): number
	return part.Position.Y - 3
end

local function die()
	local time = os.clock()
	if time - lastDeath < 1.5 then
		return
	end
	lastDeath = time
	Net.event(Net.Events.Died):FireServer("Boss")
end

local function run(update: (dt: number, time: number) -> boolean, cleanup: () -> ())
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
end

---------------------------------------------------------------------------
-- Angriffe
---------------------------------------------------------------------------

-- Schockwelle des Schwerthiebs: Ring läuft über den Boden, man springt drüber
local function shockwave(at: number, center: Vector3)
	local guard = Config.Guard
	local segments: { Part } = {}
	local count = 36
	for index = 1, count do
		segments[index] = glowPart(Vector3.new(1, 1.4, 1.6), Colors.Glow, 0.15)
	end
	AudioController.play("Impact")
	burst(center + Vector3.new(0, 1, 0), Colors.Glow, 24)
	run(function()
		local radius = (now() - at) * guard.RingSpeed
		if radius > guard.RingRange then
			return false
		end
		local fade = math.clamp(radius / guard.RingRange, 0, 1)
		local length = 2 * math.pi * math.max(radius, 1) / count * 1.08
		for index, part in segments do
			local angle = index / count * math.pi * 2
			part.Size = Vector3.new(length, 1.4, 1.6)
			part.Transparency = 0.15 + fade * 0.7
			part.CFrame = CFrame.new(center + Vector3.new(0, 0.8, 0))
				* CFrame.Angles(0, angle, 0)
				* CFrame.new(0, 0, -radius)
		end
		local part = root()
		if part then
			local delta = part.Position - center
			local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
			local height = feet(part) - center.Y
			local onFloor = (part.Position - origin.Position).Magnitude < Layout.FloorRadius + 12
			if
				onFloor
				and math.abs(flat - radius) < guard.RingBand
				and height < guard.RingHeight
				and height > -3
			then
				die()
			end
		end
		return true
	end, function()
		for _, part in segments do
			part:Destroy()
		end
	end)
end

-- Bahn, über die gleich eine Schattenwelle fegt
local function laneWarning(from: Vector3, to: Vector3, time: number)
	local dark = Config.Dark
	local middle = (from + to) / 2
	local strip = glowPart(Vector3.new(dark.WaveWidth, 0.25, (to - from).Magnitude), Colors.Warning, 0.6)
	strip.CFrame = CFrame.lookAt(middle + Vector3.new(0, 0.35, 0), to + Vector3.new(0, 0.35, 0))
	local started = os.clock()
	AudioController.play("DarkZap")
	run(function()
		local elapsed = os.clock() - started
		-- pulsiert schneller, je näher die Welle ist
		local pulse = math.sin(elapsed * (6 + elapsed * 8)) * 0.5 + 0.5
		strip.Transparency = 0.45 + pulse * 0.4
		return elapsed < time
	end, function()
		strip:Destroy()
	end)
end

local function shadowWave(at: number, from: Vector3, to: Vector3)
	local dark = Config.Dark
	local direction = (to - from).Unit
	local length = (to - from).Magnitude
	local wall = glowPart(Vector3.new(dark.WaveWidth, dark.WaveHeight, dark.WaveBand * 2), Colors.Shadow, 0.1)
	local crest = glowPart(Vector3.new(dark.WaveWidth, 0.5, dark.WaveBand * 2 + 0.6), Colors.Glow, 0.2)
	AudioController.play("Whoosh")
	run(function()
		local along = (now() - at) * dark.WaveSpeed
		if along > length then
			return false
		end
		local position = from + direction * along
		wall.CFrame = CFrame.lookAt(
			position + Vector3.new(0, dark.WaveHeight / 2, 0),
			position + direction + Vector3.new(0, dark.WaveHeight / 2, 0)
		)
		crest.CFrame = wall.CFrame * CFrame.new(0, dark.WaveHeight / 2, 0)
		local part = root()
		if part then
			local delta = part.Position - from
			local own = delta:Dot(direction)
			local side = (Vector3.new(delta.X, 0, delta.Z) - direction * own).Magnitude
			local height = feet(part) - from.Y
			if
				math.abs(own - along) < dark.WaveBand + 1
				and side < dark.WaveWidth / 2
				and height < dark.WaveHeight
				and height > -6
			then
				die()
			end
		end
		return true
	end, function()
		wall:Destroy()
		crest:Destroy()
	end)
end

type Platform = { center: Vector3, size: Vector3, round: boolean }

-- Plattform (Nordstück oder Aufstieg), über der eine Position liegt
local function platformAt(position: Vector3): Platform?
	local localPosition = origin:PointToObjectSpace(position)
	local best: Platform? = nil
	local function consider(center: Vector3, size: Vector3, round: boolean)
		local dx = math.abs(localPosition.X - center.X)
		local dz = math.abs(localPosition.Z - center.Z)
		local inside = if round
			then Vector3.new(dx, 0, dz).Magnitude < size.X / 2 + 2
			else dx < size.X / 2 + 2 and dz < size.Z / 2 + 2
		if
			inside
			and center.Y <= localPosition.Y + 1
			and (not best or center.Y > origin:PointToObjectSpace(best.center).Y)
		then
			best = { center = world(center), size = size, round = round }
		end
	end
	local shard = Layout.Shards.N
	consider(shard, Vector3.new(Layout.ShardRadius * 2, 0, Layout.ShardRadius * 2), true)
	for _, piece in Layout.Climb do
		consider(piece.Position, piece.Size, false)
	end
	return best
end

local function platformMarker(platform: Platform, color: Color3): Part
	if platform.round then
		return disc(platform.center + Vector3.new(0, 0.3, 0), platform.size.X / 2, color, 0.5)
	end
	local part = glowPart(Vector3.new(platform.size.X, 0.3, platform.size.Z), color, 0.5)
	part.CFrame = CFrame.new(platform.center + Vector3.new(0, 0.3, 0)) * origin.Rotation
	return part
end

local function platformWarning(position: Vector3, time: number)
	local platform = platformAt(position)
	if not platform then
		return
	end
	local marker = platformMarker(platform, Colors.Warning)
	local started = os.clock()
	AudioController.play("DarkZap")
	run(function()
		local elapsed = os.clock() - started
		marker.Transparency = 0.35 + (math.sin(elapsed * (8 + elapsed * 10)) * 0.5 + 0.5) * 0.45
		return elapsed < time
	end, function()
		marker:Destroy()
	end)
end

local function platformSlam(position: Vector3)
	local platform = platformAt(position)
	AudioController.play("Impact")
	if not platform then
		return
	end
	burst(platform.center + Vector3.new(0, 1, 0), Colors.Glow, 40, 34)
	local flash = platformMarker(platform, Colors.Glow)
	flash.Transparency = 0.1
	Debris:AddItem(flash, 0.25)
	local part = root()
	if not part then
		return
	end
	local mine = platformAt(part.Position)
	local height = feet(part) - platform.center.Y
	if
		mine
		and (mine.center - platform.center).Magnitude < 0.5
		and height < Config.Eater.SlamHeight
		and height > -2
	then
		die()
	end
end

-- sichere Stücke leuchten, während der Boden bricht
local function safeMarkers(pieces: { Vector3 }, time: number)
	local markers: { Part } = {}
	for _, center in pieces do
		table.insert(
			markers,
			disc(world(center) + Vector3.new(0, 0.35, 0), Layout.ShardRadius, Colors.Safe, 0.4)
		)
	end
	local started = os.clock()
	run(function()
		local elapsed = os.clock() - started
		local pulse = math.sin(elapsed * 7) * 0.5 + 0.5
		for _, marker in markers do
			marker.Transparency = 0.3 + pulse * 0.4
		end
		return elapsed < time
	end, function()
		for _, marker in markers do
			marker:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Figur, Dunkelheit, Sternenregen
---------------------------------------------------------------------------

local function ensureActor(): Actor.Actor?
	local existing = actor
	if existing and not existing.destroyed then
		return existing
	end
	local a = anchor
	if not a then
		return nil
	end
	local target = a:GetAttribute("Target")
	local created = Actor.new(
		Config.Actor,
		if typeof(target) == "Vector3" then target else world(Config.Guard.Stand),
		math.pi
	)
	if not created then
		return nil
	end
	created.bobAmount = 0.35
	created.bobSpeed = 1.4
	local glow = Instance.new("Highlight")
	glow.FillColor = Colors.Lantern
	glow.OutlineColor = Colors.Lantern
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = created.model
	highlight = glow
	actor = created
	currentPose = nil
	return created
end

local function ensureDarkness(): BasePart
	local existing = darkness
	if existing and existing.Parent then
		return existing
	end
	local part = Instance.new("Part")
	part.Name = "SF_BossDarkness"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(12, 6, 26)
	part.Transparency = 0.08
	part.Size = Vector3.new(900, 2, 900)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = AssetIds.Images.fx_puff or ""
	smoke.Color = ColorSequence.new(Color3.fromRGB(60, 30, 110), Color3.fromRGB(14, 8, 30))
	smoke.LightInfluence = 0
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new(9, 16)
	smoke.Lifetime = NumberRange.new(2.5, 4)
	smoke.Speed = NumberRange.new(4, 9)
	smoke.SpreadAngle = Vector2.new(75, 75)
	smoke.Rate = 26
	-- Rauch nur rund um die Figur (die Fläche selbst ist riesig)
	local source = Instance.new("Attachment")
	source.Name = "Smoke"
	source.Parent = part
	smoke.Parent = source
	part.Parent = workspace
	darkness = part
	return part
end

local function startStarRain(center: Vector3)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(90, 1, 90)
	part.Position = center + Vector3.new(0, 55, 0)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_star or ""
	emitter.Color = ColorSequence.new(Colors.Lantern, Color3.fromRGB(255, 255, 255))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(1.4, 0.4)
	emitter.Lifetime = NumberRange.new(3, 4.5)
	emitter.Speed = NumberRange.new(18, 30)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Rate = 70
	emitter.Parent = part
	part.Parent = workspace
	starRain = part
end

local function stopStarRain()
	local part = starRain
	if part then
		part:Destroy()
		starRain = nil
	end
end

---------------------------------------------------------------------------
-- Zustand vom Server
---------------------------------------------------------------------------

local function syncStore()
	local a = anchor
	if not a then
		BossController.Store:set({ active = false })
		return
	end
	local state = a:GetAttribute("State")
	BossController.Store:set({
		active = state == "Fight",
		phase = a:GetAttribute("Phase") or 0,
		hits = a:GetAttribute("Hits") or 0,
		maxHits = a:GetAttribute("MaxHits") or 0,
		vulnerable = a:GetAttribute("Vulnerable") == true,
	})
end

local function playIntro()
	local id = Config.IntroCutscene
	local seen = ProgressStore:get().snapshot.Cutscenes[id]
	if Cutscenes.ById[id] and not seen then
		CutscenePlayer.play(id)
	else
		-- schon gesehen: nur kurz der Name, dann geht es los
		BossController.Store:set({ announce = BossController.Store:get().announce + 1, phase = 1 })
		AudioController.play("NoxRoar")
		task.wait(2.2)
	end
	Net.event(Net.Events.BossAction):FireServer("IntroDone")
end

local function onEvent(payload: { [string]: any })
	local kind = payload.Type
	local a = anchor
	if not a then
		return
	end
	if kind == "Intro" then
		task.spawn(playIntro)
	elseif kind == "Phase" then
		local index = payload.Phase :: number
		local def = Config.Phases[index]
		if def then
			AudioController.setMusicOverride(def.Music, 1.2)
		end
		BossController.Store:set({ announce = BossController.Store:get().announce + 1, phase = index })
		CompanionController.react(if index == 1 then "Angry" else "Scared")
	elseif kind == "Telegraph" then
		if payload.Kind == "Wave" then
			laneWarning(payload.From, payload.To, payload.Time)
		elseif payload.Kind == "Platform" then
			platformWarning(payload.Position, payload.Time)
		else
			AudioController.play("DarkZap", if payload.Kind == "Slam" then 0.8 else 1.2)
		end
	elseif kind == "Slam" then
		shockwave(payload.At, payload.Origin)
	elseif kind == "Wave" then
		shadowWave(payload.At, payload.From, payload.To)
	elseif kind == "PlatformSlam" then
		platformSlam(payload.Position)
	elseif kind == "Throw" then
		AudioController.play("Whoosh", 0.8)
	elseif kind == "Reflect" then
		AudioController.play("Snap")
		burst(payload.Position, Colors.Lantern, 26)
	elseif kind == "Staggered" or kind == "Landed" then
		AudioController.play("Sparkle")
		CompanionController.react("Happy")
	elseif kind == "Hit" then
		AudioController.play("SkyCrack")
		AudioController.play("Fanfare", 1.3)
		local figure = actor
		if figure then
			figure:play("Shake", 0.8)
			burst(figure.position + Vector3.new(0, 9 * figure.scale, 0), Colors.Lantern, 60, 40)
		end
	elseif kind == "Recover" or kind == "Flinch" then
		AudioController.play("NoxRoar", 1.15)
	elseif kind == "Break" then
		AudioController.play("SkyCrack")
		local pieces = {}
		for _, center in Layout.Shards do
			table.insert(pieces, center)
		end
		safeMarkers(pieces, payload.Time)
	elseif kind == "Broken" then
		AudioController.play("SkyShatter")
		AtmosphereController.setOverride(Config.DarkLook :: any, 1.2)
		burst(origin.Position, Colors.Glow, 80, 60)
	elseif kind == "Collapse" then
		AudioController.play("SkyCrack")
		AudioController.play("NoxRoar", 0.8)
		safeMarkers({ Layout.Shards.N }, payload.Time)
	elseif kind == "Collapsed" then
		AudioController.play("SkyShatter")
	elseif kind == "Defeated" then
		clearRunning()
		AudioController.setMusicOverride("", 0.6)
		AudioController.play("SkyShatter")
		AudioController.play("Fanfare")
		AtmosphereController.setOverride(nil, 2.5)
		local figure = actor
		if figure then
			local chest = figure.position + Vector3.new(0, 11 * figure.scale, 0)
			burst(chest, Colors.Lantern, 160, 70)
			burst(chest, Color3.new(1, 1, 1), 80, 110)
			figure:play("Shake", 1.4)
			task.delay(1.4, function()
				if actor == figure and not figure.destroyed then
					figure:pop(18, Colors.Lantern)
					figure:setVisible(false)
				end
			end)
		end
		local part = root()
		startStarRain(if part then part.Position else origin.Position)
		CompanionController.react("Happy", 4)
	elseif kind == "Reset" then
		clearRunning()
		stopStarRain()
		AudioController.setMusicOverride(nil, 0.8)
		AtmosphereController.setOverride(nil, 1)
		local figure = actor
		if figure and not figure.destroyed then
			figure:setVisible(true)
		end
	end
end

local function update(dt: number)
	local a = anchor
	if not a or not a.Parent then
		return
	end
	local figure = ensureActor()
	if figure then
		local target = a:GetAttribute("Target")
		if typeof(target) == "Vector3" then
			local alpha = 1 - math.exp(-dt * 2.6)
			figure.position = figure.position:Lerp(target, alpha)
		end
		local face = a:GetAttribute("Face")
		if typeof(face) == "Vector3" then
			local delta = face - figure.position
			if Vector3.new(delta.X, 0, delta.Z).Magnitude > 0.5 then
				local wanted = math.atan2(-delta.X, -delta.Z)
				local difference = (wanted - figure.yaw + math.pi) % (2 * math.pi) - math.pi
				figure.yaw += difference * (1 - math.exp(-dt * 5))
			end
		end
		local scale = a:GetAttribute("Scale")
		if type(scale) == "number" and math.abs(scale - figure.scale) > 0.01 then
			figure:setScale(figure.scale + (scale - figure.scale) * (1 - math.exp(-dt * 1.4)))
		end
		local pose = a:GetAttribute("Pose")
		if type(pose) == "string" and pose ~= currentPose then
			currentPose = pose
			figure:pose(pose)
		end
		-- offene Laterne: die Figur pulsiert golden
		local glow = highlight
		if glow then
			local open = a:GetAttribute("Vulnerable") == true
			local pulse = math.sin(os.clock() * 9) * 0.5 + 0.5
			glow.FillTransparency = if open then 0.45 + pulse * 0.3 else 1
			glow.OutlineTransparency = if open then 0 else 1
		end
	end

	local height = a:GetAttribute("Darkness")
	if type(height) == "number" then
		local plane = ensureDarkness()
		local part = root()
		local center = if part then part.Position else origin.Position
		plane.Position = Vector3.new(center.X, height - 1, center.Z)
		local smoke = plane:FindFirstChild("Smoke")
		if smoke and smoke:IsA("Attachment") then
			smoke.WorldPosition = Vector3.new(center.X, height, center.Z)
		end
	elseif darkness then
		darkness:Destroy()
		darkness = nil
	end

	local time = os.clock()
	for index = #running, 1, -1 do
		local entry = running[index]
		if not entry.update(dt, time) then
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
	stopStarRain()
	local figure = actor
	if figure then
		figure:destroy()
		actor = nil
	end
	if darkness then
		darkness:Destroy()
		darkness = nil
	end
	anchor = nil
	BossController.Store:set({ active = false, phase = 0 })
end

local function bind(level: Model)
	unbind()
	for _, instance in CollectionService:GetTagged(Config.Tags.Anchor) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(level) then
			anchor = instance
			break
		end
	end
	local a = anchor
	if not a then
		return
	end
	origin = CFrame.new(a.Position) * a.CFrame.Rotation
	for _, name in { "State", "Phase", "Hits", "MaxHits", "Vulnerable" } do
		table.insert(connections, a:GetAttributeChangedSignal(name):Connect(syncStore))
	end
	syncStore()
	ensureActor()
end

function BossController.start()
	LevelReady.onReady(bind)
	Net.event(Net.Events.Boss).OnClientEvent:Connect(onEvent)
	RunService.RenderStepped:Connect(update)
end

return BossController
