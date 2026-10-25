--!strict
-- Himmelsbeben auf dem Client: alles, was man von der Sternenuhr sieht und spürt. Der Server
-- (src/arena/server/Modes/Skyquake.luau) entscheidet; hier steht:
--   * die Insel bewegt sich ruckelfrei aus der Serverzeit (SkyquakeCore): Kern, Kränze,
--     Uhrzeiger, Inselchen und Brücken – je Gruppe nur die verankerte Wurzel (angeschweißte
--     Teile folgen), mit Winkel-Tempo, damit Figuren mitfahren wie auf Drehscheiben
--   * Himmelsdrehung: Uhrzeiger fegt und zeigt auf das Kommende, Grollen, Wackeln, dann dreht
--     sich die Insel – die Kamera dreht mit, der Himmel wirbelt, große Ansage
--   * Ereignisse: Rutschen beim Kippen, wenig Schwerkraft, Einschlagkreise mit fallenden
--     Meteoren, Risse und abstürzende Segmente, auftauchende Inselchen mit Kraftsternen
--   * Geist-Stern: wer gefallen ist, schwebt um die Insel und tippt auf sie – eine Sternschnuppe
--     fällt dort (Absicht "Ghost"); alle Geister treiben als Sterne unter der Insel
--   * Widget: Uhr mit Countdown-Ring zur nächsten Drehung, Kranz aus Porträts der Überlebenden
--     (Gefallene werden grau, mit Puff), Hinweise unten (Geist, Kraftstern)

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local React = require(ReplicatedStorage.Packages.React)
local Config = require(Shared.Config.Arena)
local Core = require(Shared.Gameplay.SkyquakeCore)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useMotion = require(Shared.UI.Hooks.useMotion)
local InputController = require(Shared.Client.Controllers.InputController)
local MovementController = require(Shared.Client.Controllers.MovementController)

local StadiumController = require(script.Parent.Parent.StadiumController)
local Types = require(script.Parent.Types)

local GameControllers = script.Parent.Parent.Parent:WaitForChild("Client"):WaitForChild("Controllers")
local CameraController = require(GameControllers.CameraController)

local e = React.createElement

local settings = Config.Skyquake
local player = Players.LocalPlayer
local UP = Vector3.new(0, 1, 0)
local TAU = math.pi * 2
local PARK = CFrame.new(0, -2000, 0) -- weggeräumte Gruppen (abgestürzt, Inselchen fort)
local PINK = Theme.Colors.Pink
local VIOLET = Theme.Colors.Violet
local DANGER = Theme.Colors.Danger
local FALL_TIME = 1.8 -- so lange stürzt ein Segment sichtbar ab
local WOBBLE = 1.4 -- so lange wackelt es vor dem Absturz
local SINK = 1 -- so lange sinkt ein Inselchen davon

type Group = {
	Model: Model,
	Root: BasePart,
	Kind: string, -- "Core" | "Ring" | "Hand" | "Islet" | "Bridge"
	Ring: number,
	Seg: number,
	Islet: number,
	Key: string?,
	Parts: { BasePart },
	Solids: { BasePart },
	Pivot: Vector3, -- Mitte des Segments im Ring-Rahmen (Wackeln, Absturz)
	Spin: Vector3,
	Fade: number,
}

type Telegraph = {
	Kind: string, -- "Meteor" | "GhostShot"
	Local: Vector3,
	At: number,
	Start: number,
	Radius: number,
	Ring: Part,
	Fill: Part,
	Flyer: Model?,
	From: Vector3?,
}

local Mode = {} :: Types.Module

local ctx: Types.Ctx? = nil
local level: Model? = nil
local geometry: Core.Geometry? = nil
local center = Vector3.zero
local groups: { Group } = {}
local roots: { BasePart } = {}
local frames: { CFrame } = {}
local points: { { Part: BasePart, Group: number, Local: Vector3 } } = {}
local pointParts: { BasePart } = {}
local pointFrames: { CFrame } = {}
local templates: Instance? = nil

local motion = Core.motion(3) -- danach rechnet die Insel (live = latest, Wiederholung: aus dem Verlauf)
local latest = motion -- zuletzt vom Server
local pose = Core.newPose(3)
local lastYaw = 0
local still = false -- nichts bewegt sich: die Teile stehen schon richtig

local broken: { [string]: boolean } = {}
local cracks: { [string]: { FallAt: number, Highlight: Highlight? } } = {}
local islets: { [number]: IsletRun } = {}
local isletOn: { [number]: boolean } = {} -- für locate (Rutschen)
local telegraphs: { Telegraph } = {}
local ghosts: { [number]: Model } = {}
local stars: { [number]: Model } = {}
local auras: { [number]: Instance } = {}
local light: { From: number, Until: number, Scale: number }? = nil
local gravityOn = false
local playing = false
local isGhost = false
local ghostReady = 0
local ghostYaw = 0
local ghostAim: Part? = nil
local skyBase: Vector3? = nil
local skyTurn = 0
local live: { [string]: any } = {}
local jumpWas = false
local finalShown = false
local lastPad = false

-- Wiederholung (Arena-Highlight): die Insel rechnet sich ohnehin aus der Zeit (ctx.now() liefert
-- dann die Spielzeit der Wiederholung). Was nicht aus der Zeit folgt, merkt sich der Modus hier
-- als Verlauf (Serverzeit) und baut es beim Abspielen für jede vergangene Zeit neu:
--   Bewegung der Insel (jede Ansage bringt neue Tweens), abstürzende Segmente, Inselchen mit
--   Kraftsternen, Einschläge (Meteore, Sternschnuppen) und wann wer zum Geist-Stern wurde.
type Shot = { Kind: string, Local: Vector3, At: number, Start: number, Radius: number, By: number? }
type IsletRun = { Index: number, From: number, Until: number, Blink: number, Taken: number? }
type Fx = { Born: number, Life: number, Parts: { Instance }, Update: (age: number, u: number) -> () }

local motionLog: { { At: number, Motion: Core.Motion } } = {}
local fallLog: { [string]: number } = {} -- Segment -> Absturz (-math.huge: schon vor dem Beitritt weg)
local isletLog: { IsletRun } = {}
local shotLog: { Shot } = {}
local outLog: { [number]: number } = {} -- Id -> Serverzeit, ab der er Geist-Stern ist

local replay: {
	Highlight: { [string]: any },
	At: number, -- Spielzeit des Moments
	Spawned: { [number]: boolean }, -- Einschläge aus shotLog, die schon fliegen
	Crumbled: { [string]: boolean },
	Glows: { [string]: Highlight },
	Ghosts: { [number]: boolean }, -- schon als Geist erschienen (Puff nur einmal)
	Fx: { Fx },
	Jolt: number?, -- Spielzeit des Insel-Rucks (Moment)
}? =
	nil

local function now(): number
	local current = ctx
	return if current then current.now() else workspace:GetServerTimeNow()
end

local function context(): Types.Ctx
	return ctx :: Types.Ctx
end

---------------------------------------------------------------------------
-- Insel einlesen
---------------------------------------------------------------------------

local function scan(map: Model): boolean
	local island = map:FindFirstChild("QuakeIsland")
	local geo = Core.read(map)
	if not island or not geo then
		return false
	end
	geometry = geo
	center = geo.Center
	motion = Core.motion(#geo.Rings)
	pose = Core.newPose(#geo.Rings)
	templates = map:FindFirstChild("QuakeTemplates")
	table.clear(groups)
	table.clear(roots)
	table.clear(frames)
	table.clear(points)
	table.clear(pointParts)
	table.clear(pointFrames)
	for _, holder in island:GetChildren() do
		local root = holder:FindFirstChild("QuakeRoot")
		if not holder:IsA("Model") or not root or not root:IsA("BasePart") then
			continue
		end
		local kind = (holder:GetAttribute("QuakeGroup") :: string?) or "Core"
		local ring = (holder:GetAttribute("QuakeRing") :: number?) or 0
		local group: Group = {
			Model = holder,
			Root = root,
			Kind = kind,
			Ring = if kind == "Ring" then ring else 0,
			Seg = (holder:GetAttribute("QuakeSeg") :: number?) or 0,
			Islet = (holder:GetAttribute("QuakeIslet") :: number?) or 0,
			Key = nil,
			Parts = {},
			Solids = {},
			Pivot = Vector3.zero,
			Spin = Vector3.zero,
			Fade = 0,
		}
		if kind == "Ring" then
			group.Key = `{ring}:{group.Seg}`
			local def = geo.Rings[ring]
			if def then
				local angle = Core.segmentAngle(def, group.Seg)
				group.Pivot = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (def.Inner + def.Outer) / 2
			end
		end
		for _, part in holder:GetDescendants() do
			if not part:IsA("BasePart") or part == root then
				continue
			end
			if part:HasTag("SF_StarPoint") then
				local offset = part:GetAttribute("QuakeLocal")
				table.insert(points, {
					Part = part,
					Group = #groups + 1, -- (die Gruppe kommt gleich dazu)
					Local = if typeof(offset) == "Vector3" then offset else part.Position - center,
				})
				table.insert(pointParts, part)
				table.insert(pointFrames, part.CFrame)
			else
				table.insert(group.Parts, part)
				if part:GetAttribute("QuakeSolid") == true then
					table.insert(group.Solids, part)
				end
			end
		end
		table.insert(groups, group)
		table.insert(roots, root)
		table.insert(frames, root.CFrame)
	end
	return #groups > 0
end

-- ausblenden (0 = ganz da, 1 = weg) – nur für diesen Client
local function fade(group: Group, value: number)
	if math.abs(group.Fade - value) < 0.01 then
		return
	end
	group.Fade = value
	for _, part in group.Parts do
		part.LocalTransparencyModifier = value
	end
end

---------------------------------------------------------------------------
-- Insel bewegen (vor jeder Physik-Runde)
---------------------------------------------------------------------------

-- Inselchen i zur Zeit t: live der aktuelle Lauf, in der Wiederholung der aus dem Verlauf
local function isletAt(index: number, t: number): IsletRun?
	if not replay then
		return islets[index]
	end
	for _, run in isletLog do
		if run.Index == index and t >= run.From - 0.05 and t <= run.Until + SINK then
			return run
		end
	end
	return nil
end

-- Segment mit Riss: wackelt vor fallAt immer heftiger, fällt danach und kippt nach außen weg
local function crackFrame(
	group: Group,
	base: CFrame,
	spin: Vector3,
	fallAt: number,
	t: number
): (CFrame, Vector3)
	local untilFall = fallAt - t
	local pivot = CFrame.new(group.Pivot)
	if untilFall > 0 then
		local strength = math.clamp(1 - untilFall / WOBBLE, 0, 1)
		if strength <= 0 then
			return base, spin
		end
		local wobble =
			CFrame.Angles(math.sin(t * 31) * 0.02 * strength, 0, math.sin(t * 27 + 1) * 0.025 * strength)
		return base * pivot * wobble * pivot:Inverse() + UP * (math.sin(t * 40) * 0.12 * strength), spin
	end
	local fall = -untilFall
	if fall > FALL_TIME then
		return PARK, Vector3.zero
	end
	local outward = Vector3.new(group.Pivot.X, 0, group.Pivot.Z).Unit
	local tumble = CFrame.fromAxisAngle(Vector3.new(outward.Z, 0, -outward.X), fall * 1.1)
	return base * pivot * CFrame.new(outward * fall * 4 - UP * (14 * fall * fall)) * tumble * pivot:Inverse(),
		Vector3.zero
end

local function frameOf(group: Group, t: number): (CFrame, Vector3)
	local kind = group.Kind
	if kind == "Ring" then
		local base = pose.Rings[group.Ring] or pose.Island
		local spin = pose.RingSpin[group.Ring] or pose.IslandSpin
		local key = group.Key :: string
		if replay then
			-- Wiederholung: wann das Segment fiel, steht im Verlauf
			local fallAt = fallLog[key]
			if fallAt then
				return crackFrame(group, base, spin, fallAt, t)
			end
			return base, spin
		end
		local crack = cracks[key]
		if broken[key] and not crack then
			return PARK, Vector3.zero
		end
		if crack then
			return crackFrame(group, base, spin, crack.FallAt, t)
		end
		return base, spin
	elseif kind == "Hand" then
		return pose.Hand, Vector3.zero
	elseif kind == "Islet" or kind == "Bridge" then
		local state = isletAt(group.Islet, t)
		if not state or t < state.From - 0.05 or t > state.Until + SINK then
			return PARK, Vector3.zero
		end
		local rise = math.clamp((t - state.From) / settings.Bridges.Rise, 0, 1)
		local sink = math.clamp((t - state.Until) / SINK, 0, 1)
		local depth = (1 - (1 - (1 - rise) ^ 3)) * 40 + sink * sink * 40
		return pose.Island * CFrame.new(0, -depth, 0), pose.IslandSpin
	end
	return pose.Island, pose.IslandSpin
end

-- Bewegung, die zur Zeit t galt (Verlauf; davor die erste bekannte)
local function motionAt(t: number): Core.Motion
	local found = motionLog[1]
	if not found then
		return latest
	end
	for index = #motionLog, 1, -1 do
		local entry = motionLog[index]
		if entry.At <= t then
			found = entry
			break
		end
	end
	return found.Motion
end

-- Ruck der ganzen Insel im Moment der Wiederholung (gedämpftes Zittern um die Mitte)
local function jolt(t: number)
	local state = replay
	local from = state and state.Jolt
	if not from or t < from then
		return
	end
	local age = t - from
	if age > 0.9 then
		return
	end
	local fade = math.exp(-age * 5)
	local shake = CFrame.new(center)
			* CFrame.Angles(math.sin(age * 38) * 0.012 * fade, 0, math.sin(age * 31 + 1.3) * 0.014 * fade)
			* CFrame.new(-center)
		- UP * (0.35 * fade * math.abs(math.sin(age * 22)))
	pose.Island = shake * pose.Island
	pose.Hand = shake * pose.Hand
	for index, frame in pose.Rings do
		pose.Rings[index] = shake * frame
	end
end

local function updateIsland(t: number)
	if not geometry then
		return
	end
	motion = if replay then motionAt(t) else latest
	Core.pose(motion, center, t, pose)
	if replay then
		jolt(t)
		still = false
	end
	-- ruhig? (dann nicht jedes Bild alle Teile setzen)
	local busy = replay ~= nil
		or t >= motion.Yaw.T0 - 0.1 and t <= motion.Yaw.T1 + 0.1
		or t >= motion.Tilt.T0 - 0.1 and t <= motion.Tilt.T1 + 0.1
		or t >= motion.Hand.T0 - 0.1 and t <= motion.Hand.T1 + 0.1
		or next(cracks) ~= nil
		or next(islets) ~= nil
	for _, tween in motion.Rings do
		if t >= tween.T0 - 0.1 and t <= tween.T1 + 0.1 then
			busy = true
		end
	end
	if not busy and still then
		return
	end
	still = not busy
	for index, group in groups do
		local frame, spin = frameOf(group, t)
		frames[index] = frame
		if spin ~= group.Spin then
			group.Spin = spin
			-- (Wurzel in der Inselmitte: die Fläche dreht sich um sie, kein eigenes Tempo)
			group.Root.AssemblyAngularVelocity = spin
			group.Root.AssemblyLinearVelocity = Vector3.zero
		end
		-- Inselchen und Brücken: blinken vor dem Verschwinden, ein- und ausblenden
		if group.Kind == "Islet" or group.Kind == "Bridge" then
			local state = isletAt(group.Islet, t)
			local value = 1
			if state and t >= state.From - 0.05 and t <= state.Until + SINK then
				value = math.clamp(1 - (t - state.From) / (settings.Bridges.Rise * 0.6), 0, 1)
				if t > state.Until - state.Blink and t < state.Until then
					value = if math.floor(t * 8) % 2 == 0 then 0.55 else 0
				elseif t >= state.Until then
					value = math.clamp((t - state.Until) / SINK, 0, 1)
				end
			end
			fade(group, value)
		elseif group.Kind == "Ring" then
			local key = group.Key :: string
			if replay then
				local fallAt = fallLog[key]
				fade(
					group,
					if fallAt and t > fallAt then math.clamp((t - fallAt) / FALL_TIME, 0, 1) ^ 2 else 0
				)
			else
				local crack = cracks[key]
				if crack and t > crack.FallAt then
					fade(group, math.clamp((t - crack.FallAt) / FALL_TIME, 0, 1) ^ 2)
				end
			end
		end
	end
	workspace:BulkMoveTo(roots, frames, Enum.BulkMoveMode.FireCFrameChanged)
	-- Sternpunkte (der Server setzt sie seltener; hier gleiten sie mit – auch beim Absturz)
	for index, point in points do
		pointFrames[index] = CFrame.new(frames[point.Group]:PointToWorldSpace(point.Local))
	end
	if #pointParts > 0 then
		workspace:BulkMoveTo(pointParts, pointFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	-- abgestürzte Segmente nicht mehr bewegen; vorbeigezogene Inselchen vergessen
	-- (nicht in der Wiederholung: dort ist t Vergangenheit)
	if replay then
		return
	end
	for key, crack in cracks do
		if t > crack.FallAt + FALL_TIME + 0.1 then
			if crack.Highlight then
				crack.Highlight:Destroy()
			end
			cracks[key] = nil
			broken[key] = true
		end
	end
	for index, state in islets do
		if t > state.Until + SINK + 0.1 then
			islets[index] = nil
			isletOn[index] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Kamera und Himmel: drehen mit der Insel
---------------------------------------------------------------------------

local skySupported = pcall(function()
	return Instance.new("Sky").SkyboxOrientation
end)

local function sky(): Sky?
	return Lighting:FindFirstChildOfClass("Sky")
end

local function turnWorld(t: number)
	local yaw = Core.value(motion.Yaw, t)
	local delta = yaw - lastYaw
	lastYaw = yaw
	if math.abs(delta) < 1e-6 then
		return
	end
	local current = ctx
	-- (in der Wiederholung führt der Regisseur die Kamera: die echte Spielkamera bleibt, wie sie ist)
	if playing and not replay and not isGhost and current and not current.reduceMotion() then
		CameraController.turn(math.deg(delta))
	end
	if isGhost and not replay then
		-- (Angles(0, d, 0) dreht den Polarwinkel um -d)
		ghostYaw -= delta
	end
	-- der Sternenhimmel wirbelt doppelt so weit (die Sterne ziehen sichtbar vorbei)
	local skybox = sky()
	if skybox and skySupported then
		if not skyBase then
			skyBase = skybox.SkyboxOrientation
		end
		skyTurn -= math.deg(delta) * 2
		local base = skyBase :: Vector3
		skybox.SkyboxOrientation = Vector3.new(base.X, (base.Y + skyTurn) % 360, base.Z)
	end
end

-- leichtes Mitneigen der Kamera beim Kippen (nach der Spielkamera)
local function rollCamera()
	local current = ctx
	if not playing or replay or isGhost or not current or current.reduceMotion() then
		return
	end
	local downhill = pose.Downhill
	if downhill.Magnitude < 0.01 then
		return
	end
	local camera = workspace.CurrentCamera
	local side = camera.CFrame.RightVector:Dot(downhill.Unit)
	local roll = pose.TiltAngle * side * 0.45
	camera.CFrame *= CFrame.Angles(0, 0, roll)
end

---------------------------------------------------------------------------
-- Rutschen und Leicht
---------------------------------------------------------------------------

local function setGravity(on: boolean, scale: number?)
	if on == gravityOn then
		return
	end
	gravityOn = on
	MovementController.setGravityScale(if on then scale or settings.Light.Gravity else 1)
end

local function slide(_dt: number)
	if not playing or replay or isGhost then
		return
	end
	local downhill = pose.Downhill
	if downhill.Magnitude < 0.01 or not MovementController.isGrounded() then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local geo = geometry
	if not root or not geo then
		return
	end
	-- nur auf der Insel (nicht auf der Siegerinsel)
	local kind = Core.locate(geo, pose, root.Position, broken, isletOn)
	if not kind then
		return
	end
	local share = downhill.Magnitude / math.sin(math.rad(settings.Tilt.Angle))
	MovementController.setWind(downhill.Unit * settings.Tilt.Slide * share)
end

---------------------------------------------------------------------------
-- Effekte: Kreise, Meteore, Sternschnuppen, Einschläge
---------------------------------------------------------------------------

local function effectsFolder(): Instance
	local map = level
	local folder = map and map:FindFirstChild("QuakeFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "QuakeFx"
		folder.Parent = map or workspace
	end
	return folder :: Instance
end

local function disc(color: Color3, transparency: number, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material or Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(0.15, 1, 1)
	part.Parent = effectsFolder()
	return part
end

local function template(name: string): Model?
	local folder = templates
	local found = folder and folder:FindFirstChild(name)
	if found and found:IsA("Model") then
		local copy = found:Clone()
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
		copy.Parent = effectsFolder()
		return copy
	end
	return nil
end

local function sparks(at: Vector3, color: Color3, count: number, speed: number?)
	local current = ctx
	if not current then
		return
	end
	local amount = current.budget(count)
	if amount <= 0 then
		return
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.Position = at
	holder.Parent = effectsFolder()
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	emitter.LightEmission = 1
	emitter.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new(0, 1)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new((speed or 22) * 0.5, speed or 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(amount)
	Debris:AddItem(holder, 1.2)
end

-- Druckwelle: flacher Ring, der sich ausdehnt und verblasst
local function shockwave(at: Vector3, up: Vector3, radius: number, color: Color3)
	local ring = disc(color, 0.25)
	local right = if math.abs(up.Y) > 0.9 then Vector3.new(1, 0, 0) else UP
	ring.CFrame = CFrame.fromMatrix(at + up * 0.25, up, up:Cross(right).Unit)
	ring.Size = Vector3.new(0.2, 1, 1)
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 3.2, radius * 3.2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.5)
end

local function islandUp(): Vector3
	return pose.Island.UpVector
end

local function ghostPosition(id: number, t: number): Vector3
	return Core.ghost(id, center, t, settings.Ghost.Depth)
end

-- Einschlag zeigen (live gleich beim Eintreffen, in der Wiederholung aus shotLog zur passenden
-- Spielzeit – dann auch mitten im Flug); sound = Abflug-Ton
local function spawnTelegraph(shot: Shot, sound: boolean)
	local kind = shot.Kind
	local localPoint = shot.Local
	local color = if kind == "Meteor" then PINK else VIOLET
	local item: Telegraph = {
		Kind = kind,
		Local = localPoint,
		At = shot.At,
		Start = shot.Start,
		Radius = shot.Radius,
		Ring = disc(color, 0.35),
		Fill = disc(color, 0.55),
		Flyer = nil,
		From = nil,
	}
	if kind == "Meteor" then
		item.Flyer = template("Meteor")
		if sound then
			context().soundAt("Whoosh", pose.Island:PointToWorldSpace(localPoint), "Whoosh", 0.8, 120)
		end
	else
		local by = shot.By
		item.Flyer = template("GhostStar")
		item.From = if by then ghostPosition(by, shot.Start) else nil
		if sound then
			context().soundAt("Ar2GhostShot", pose.Island:PointToWorldSpace(localPoint), "Blink", 1.2, 120)
		end
	end
	local flyer = item.Flyer
	if flyer then
		local main = flyer.PrimaryPart or flyer:FindFirstChildWhichIsA("BasePart", true)
		if main and context().quality() ~= "Low" then
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, 0.8, 0)
			a0.Parent = main
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, -0.8, 0)
			a1.Parent = main
			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
			trail.LightEmission = 1
			trail.Lifetime = 0.45
			trail.Transparency = NumberSequence.new(0.1, 1)
			trail.FaceCamera = true
			trail.Parent = main
		end
	end
	table.insert(telegraphs, item)
end

local function addTelegraph(kind: string, data: { [string]: any })
	local localPoint = data.Local
	local at = data.At
	if typeof(localPoint) ~= "Vector3" or type(at) ~= "number" then
		return
	end
	local shot: Shot = {
		Kind = kind,
		Local = localPoint,
		At = at,
		Start = now(),
		Radius = if type(data.Radius) == "number" then data.Radius else 6,
		By = if kind == "GhostShot" and type(data.Id) == "number" then data.Id else nil,
	}
	table.insert(shotLog, shot)
	spawnTelegraph(shot, true)
end

local function clearTelegraphs()
	for _, item in telegraphs do
		item.Ring:Destroy()
		item.Fill:Destroy()
		if item.Flyer then
			item.Flyer:Destroy()
		end
	end
	table.clear(telegraphs)
end

local function land(item: Telegraph)
	local world = pose.Island:PointToWorldSpace(item.Local)
	local up = islandUp()
	local color = if item.Kind == "Meteor" then PINK else VIOLET
	shockwave(world, up, item.Radius, color)
	sparks(world + up * 1.5, color, 26, 30)
	local current = context()
	current.soundAt(if item.Kind == "Meteor" then "Ar2Meteor" else "Ar2GhostShot", world, "Impact", nil, 140)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- (in der Wiederholung steht die echte Figur nicht dort: kein Wackeln nach ihrer Nähe)
	if root and (root.Position - world).Magnitude < 30 and not isGhost and not replay then
		current.shake(if (root.Position - world).Magnitude < item.Radius + 2 then 0.55 else 0.25, 0.35)
	end
	item.Ring:Destroy()
	item.Fill:Destroy()
	if item.Flyer then
		item.Flyer:Destroy()
	end
end

local function updateTelegraphs(t: number)
	local up = islandUp()
	local right = pose.Island.RightVector
	local index = 1
	while index <= #telegraphs do
		local item = telegraphs[index]
		if t >= item.At then
			table.remove(telegraphs, index)
			land(item)
			continue
		end
		index += 1
		local world = pose.Island:PointToWorldSpace(item.Local)
		local share = math.clamp((t - item.Start) / math.max(0.1, item.At - item.Start), 0, 1)
		local frame = CFrame.fromMatrix(world + up * 0.12, up, up:Cross(right).Unit)
		local pulse = 0.25 + 0.15 * math.sin(t * 20)
		item.Ring.CFrame = frame
		item.Ring.Size = Vector3.new(0.12, item.Radius * 2, item.Radius * 2)
		item.Ring.Transparency = 0.45 + pulse * 0.5
		item.Fill.CFrame = frame + up * 0.03
		item.Fill.Size = Vector3.new(0.14, item.Radius * 2 * share, item.Radius * 2 * share)
		item.Fill.Transparency = 0.3
		local flyer = item.Flyer
		if flyer then
			local position: Vector3
			if item.Kind == "Meteor" then
				-- fällt schräg aus dem Himmel genau in den Kreis; die Flammen (+Y) wehen hinterher
				local start = world + up * 150 + right * 55
				position = start:Lerp(world, share ^ 1.6)
				local fall = (world - start).Unit
				local side = fall:Cross(Vector3.zAxis)
				if side.Magnitude < 0.1 then
					side = fall:Cross(Vector3.xAxis)
				end
				flyer:PivotTo(CFrame.fromMatrix(position, side.Unit, -fall) * CFrame.Angles(0, t * 2, 0))
				continue
			else
				-- Sternschnuppe: vom Geist unter der Insel im Bogen hinauf und in den Kreis
				local from = item.From or (world - up * 40 + right * 40)
				local peak = world:Lerp(from, 0.35) + up * 70
				local a = from:Lerp(peak, share)
				local b = peak:Lerp(world, share)
				position = a:Lerp(b, share)
			end
			flyer:PivotTo(CFrame.new(position) * CFrame.Angles(t * 3, t * 2, 0))
		end
	end
end

---------------------------------------------------------------------------
-- Geister, Kraftsterne, Auren
---------------------------------------------------------------------------

local function bodyOf(id: number): Model?
	if id > 0 then
		local other = Players:GetPlayerByUserId(id)
		return other and other.Character
	end
	local bots = workspace:FindFirstChild("ArenaBots")
	if bots then
		for _, model in bots:GetChildren() do
			if model:GetAttribute("BotId") == id then
				return model :: Model
			end
		end
	end
	return nil
end

local function syncGhosts(state: Types.State)
	local t = now()
	for id, member in state.members do
		-- (Wiederholung: Geist-Stern erst ab der Zeit, zu der er damals abgestürzt war)
		local outAt = outLog[id]
		local wanted = if replay
			then outAt ~= nil and t >= outAt and not member.Left
			else member.Out and not member.Left
		local model = ghosts[id]
		if wanted and not model then
			local created = template("GhostStar")
			local seen = replay and replay.Ghosts
			if created and seen and not seen[id] and outAt and t - outAt < 0.5 then
				-- in der Wiederholung erscheint der Geist-Stern mit einem Puff
				local spot = ghostPosition(id, t)
				sparks(spot, VIOLET, 34, 26)
				shockwave(spot, UP, 3, context().colorOf(id))
				context().soundAt("Ar2Fall", spot, "Blink", 1.15, 160)
			end
			if seen then
				seen[id] = true
			end
			if created then
				local color = context().colorOf(id)
				for _, part in created:GetDescendants() do
					if part:IsA("BasePart") and part.Name == "Glow" then
						part.Color = color
					end
				end
				local main = created.PrimaryPart
				if main then
					local glow = Instance.new("PointLight")
					glow.Color = color
					glow.Range = 14
					glow.Brightness = 1.4
					glow.Parent = main
				end
				ghosts[id] = created
			end
		elseif not wanted and model then
			model:Destroy()
			ghosts[id] = nil
		end
	end
end

local function updateGhosts(t: number)
	for id, model in ghosts do
		local position = ghostPosition(id, t)
		model:PivotTo(CFrame.new(position) * CFrame.Angles(0, t * 1.4 + id, math.sin(t * 2 + id) * 0.3))
	end
end

-- silent: ohne Funken verschwinden (Wechsel in die Wiederholung und zurück)
local function syncStars(silent: boolean?)
	local wanted: { [number]: boolean } = {}
	if replay then
		-- Wiederholung: Kraftstern liegt, solange sein Inselchen da ist und keiner ihn hat
		local t = now()
		for _, run in isletLog do
			if t >= run.From and t <= run.Until and (not run.Taken or t < run.Taken) then
				wanted[run.Index] = true
			end
		end
	else
		for _, index in live.Stars or {} do
			if type(index) == "number" then
				wanted[index] = true
			end
		end
	end
	for index in wanted do
		if not stars[index] then
			local created = template("PowerStar")
			if created then
				stars[index] = created
			end
		end
	end
	for index, model in stars do
		if not wanted[index] then
			local spot = model:GetPivot().Position
			model:Destroy()
			stars[index] = nil
			if not silent then
				sparks(spot, PINK, 30, 26)
				context().soundAt("Sparkle", spot, "Sparkle", nil, 100)
			end
		end
	end
end

local function updateStars(t: number)
	local geo = geometry
	if not geo then
		return
	end
	for index, model in stars do
		local islet = geo.Islets[index]
		local state = isletAt(index, t)
		if not islet then
			continue
		end
		local rise = if state then math.clamp((t - state.From) / settings.Bridges.Rise, 0, 1) else 1
		local spot = Vector3.new(math.cos(islet.Angle), 0, math.sin(islet.Angle)) * islet.Distance
		local world = pose.Island:PointToWorldSpace(
			spot + Vector3.new(0, 3.4 + math.sin(t * 3) * 0.5 - (1 - rise) * 40, 0)
		)
		model:PivotTo(CFrame.new(world) * CFrame.Angles(0, t * 2.5, 0))
	end
end

local function syncAuras(t: number)
	local power = live.Power or {}
	for key, untilAt in power do
		local id = tonumber(key)
		if id and type(untilAt) == "number" and untilAt > t and not auras[id] then
			local body = bodyOf(id)
			local root = body and (body:FindFirstChild("HumanoidRootPart") or body.PrimaryPart)
			if root then
				local emitter = Instance.new("ParticleEmitter")
				emitter.Name = "SF_QuakePower"
				emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				emitter.Color = ColorSequence.new(PINK, Theme.Colors.Star)
				emitter.LightEmission = 1
				emitter.Size = NumberSequence.new(0.8, 0)
				emitter.Lifetime = NumberRange.new(0.4, 0.8)
				emitter.Rate = context().budget(24)
				emitter.Speed = NumberRange.new(2, 5)
				emitter.SpreadAngle = Vector2.new(180, 180)
				emitter.Parent = root
				local glow = Instance.new("PointLight")
				glow.Color = PINK
				glow.Range = 12
				glow.Brightness = 2
				glow.Parent = emitter
				auras[id] = emitter
			end
		end
	end
	for id, aura in auras do
		local untilAt = power[tostring(id)]
		if type(untilAt) ~= "number" or untilAt <= t or not aura.Parent then
			aura:Destroy()
			auras[id] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Geist-Stern: eigene Kamera, Zielen, Sternschnuppe
---------------------------------------------------------------------------

local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Include

-- screen: Bildschirmpunkt; viewport = true, wenn er die obere Leiste mitzählt (GetMouseLocation)
local function aimAt(screen: Vector2, viewport: boolean?): Vector3?
	local map = level
	local island = map and map:FindFirstChild("QuakeIsland")
	if not island then
		return nil
	end
	local camera = workspace.CurrentCamera
	local ray = if viewport
		then camera:ViewportPointToRay(screen.X, screen.Y)
		else camera:ScreenPointToRay(screen.X, screen.Y)
	aimParams.FilterDescendantsInstances = { island }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, aimParams)
	return hit and hit.Position
end

local function fireGhost(target: Vector3?)
	if not isGhost or not playing or not target then
		return
	end
	if now() < ghostReady then
		context().sound("Blink", "Blink", 0.8)
		return
	end
	-- (die echte Abklingzeit kommt vom Server; so lange nicht doppelt senden)
	ghostReady = now() + 0.6
	context().intent("Ghost", { Target = target })
end

local function enterGhost()
	if isGhost then
		return
	end
	isGhost = true
	ghostReady = now() + 2
	ghostYaw =
		math.atan2(-workspace.CurrentCamera.CFrame.LookVector.Z, -workspace.CurrentCamera.CFrame.LookVector.X)
	CameraController.setEnabled(false)
	local current = context()
	current.banner("arena.Skyquake.ghost.title", nil, {
		Size = "Big",
		Tone = "Accent",
		Sub = if UserInputService.TouchEnabled
			then "arena.Skyquake.ghost.sub.touch"
			else "arena.Skyquake.ghost.sub",
		Duration = 3,
		Sound = false, -- (den Absturz-Ton spielt der Rahmen schon)
	})
	current.tint(VIOLET, 1.2, 0.25)
	local aim = disc(VIOLET, 0.5)
	aim.Name = "GhostAim"
	ghostAim = aim
end

local function leaveGhost()
	if not isGhost then
		return
	end
	isGhost = false
	-- (die Kamera gibt der Rahmen frei: zum Ende führt er sie selbst – Standbild, Podest)
	if ghostAim then
		ghostAim:Destroy()
		ghostAim = nil
	end
end

local function ghostCamera(dt: number, t: number)
	if not isGhost or not playing then
		return
	end
	-- (der Absturz läuft über die Level-Laufzeit: der DeathController gibt die Spielkamera nach
	-- dem Wiedereinstieg in der Geister-Box wieder frei – solange man Geist ist, gehört sie uns)
	CameraController.setEnabled(false)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	-- Umkreisen: Stick/Tasten drehen, sonst treibt die Kamera langsam
	local move = InputController.getRawMove()
	ghostYaw += (0.06 + move.X * 0.9) * dt
	local distance = 92
	local height = 46 + math.sin(t * 0.25) * 6
	local eye = center + Vector3.new(math.cos(ghostYaw) * distance, height, math.sin(ghostYaw) * distance)
	local target = center + Vector3.new(0, -4, 0)
	local wanted = CFrame.lookAt(eye, target)
	camera.CFrame = camera.CFrame:Lerp(wanted, math.min(1, dt * 3))
	-- Zielmarke: Maus bzw. Bildschirmmitte (Gamepad)
	local aim = ghostAim
	if aim then
		local centred = lastPad or UserInputService.TouchEnabled
		local spot = if centred
			then aimAt(camera.ViewportSize / 2, true)
			else aimAt(UserInputService:GetMouseLocation(), true)
		if spot and not (UserInputService.TouchEnabled and not lastPad) then
			local up = islandUp()
			local ready = t >= ghostReady
			aim.CFrame = CFrame.fromMatrix(spot + up * 0.2, up, up:Cross(pose.Island.RightVector).Unit)
			aim.Size = Vector3.new(0.12, settings.Ghost.Radius * 2, settings.Ghost.Radius * 2)
			aim.Color = if ready then VIOLET else Theme.Colors.TextMuted
			aim.Transparency = if ready then 0.45 + 0.15 * math.sin(t * 8) else 0.8
		else
			aim.Transparency = 1
		end
	end
	-- Gamepad / Leertaste: auf die Bildschirmmitte
	local jump = InputController.isHeld("Jump")
	if jump and not jumpWas then
		fireGhost(aimAt(camera.ViewportSize / 2, true))
	end
	jumpWas = jump
end

---------------------------------------------------------------------------
-- Ereignisse vom Server
---------------------------------------------------------------------------

local function applyMotion(value: unknown)
	if type(value) ~= "table" then
		return
	end
	local incoming = value :: any
	if
		type(incoming.Yaw) == "table"
		and type(incoming.Tilt) == "table"
		and type(incoming.Rings) == "table"
	then
		local changed = incoming :: Core.Motion
		-- Verlauf für die Wiederholung (nur echte Änderungen: der Stand bringt sie immer wieder mit)
		local last = motionLog[#motionLog]
		local same = last ~= nil
			and last.Motion.Yaw.T0 == changed.Yaw.T0
			and last.Motion.Yaw.A == changed.Yaw.A
			and last.Motion.Tilt.T0 == changed.Tilt.T0
			and last.Motion.Hand.T0 == changed.Hand.T0
		if same and last then
			for index, tween in changed.Rings do
				local before = last.Motion.Rings[index]
				if not before or before.T0 ~= tween.T0 then
					same = false
				end
			end
		end
		if not same and not replay then
			table.insert(motionLog, { At = now(), Motion = changed })
		end
		latest = changed
		still = false
	end
end

local function startCrack(key: string, fallAt: number)
	if broken[key] or cracks[key] then
		return
	end
	if not fallLog[key] then
		fallLog[key] = fallAt
	end
	local highlight: Highlight? = nil
	for _, group in groups do
		if group.Key == key then
			local created = Instance.new("Highlight")
			created.FillColor = DANGER
			created.OutlineColor = PINK
			created.FillTransparency = 0.6
			created.OutlineTransparency = 0.2
			created.DepthMode = Enum.HighlightDepthMode.Occluded
			created.Adornee = group.Model
			created.Parent = group.Model
			highlight = created
		end
	end
	cracks[key] = { FallAt = fallAt, Highlight = highlight }
	still = false
	-- Absturz: Kollision weg, Ton, Staub
	task.delay(math.max(0, fallAt - now()), function()
		for _, group in groups do
			if group.Key == key then
				for _, part in group.Solids do
					part.CanCollide = false
					part.CanQuery = false
				end
				local spot = pose.Rings[group.Ring]:PointToWorldSpace(group.Pivot)
				sparks(spot, PINK, 30, 18)
				if ctx then
					context().soundAt("Crumble", spot, "Crumble", 0.8, 160)
				end
			end
		end
	end)
end

local function onWarn(data: { [string]: any })
	applyMotion(data.Motion)
	local current = context()
	local kind = data.Kind
	current.sound("Ar2QuakeWarn", "Notice")
	-- Grollen, das bis zur Drehung anschwillt
	if not current.reduceMotion() then
		for step = 0, 2 do
			task.delay(step, function()
				if ctx and playing then
					context().shake(0.12 + step * 0.08, 0.6)
				end
			end)
		end
	end
	if kind == "Light" and type(data.From) == "number" and type(data.Until) == "number" then
		light = {
			From = data.From,
			Until = data.Until,
			Scale = if type(data.Gravity) == "number" then data.Gravity else settings.Light.Gravity,
		}
	elseif kind == "Bridges" and type(data.Islets) == "table" and type(data.From) == "number" then
		for _, index in data.Islets do
			if type(index) == "number" then
				local run: IsletRun = {
					Index = index,
					From = data.From,
					Until = data.Until or data.From + settings.Bridges.Time,
					Blink = data.Blink or settings.Bridges.Blink,
				}
				islets[index] = run
				isletOn[index] = true
				table.insert(
					isletLog,
					{ Index = index, From = run.From, Until = run.Until, Blink = run.Blink }
				)
			end
		end
		still = false
	elseif kind == "Break" and type(data.Segments) == "table" and type(data.FallAt) == "number" then
		for _, pair in data.Segments do
			if type(pair) == "table" and type(pair[1]) == "number" and type(pair[2]) == "number" then
				startCrack(`{pair[1]}:{pair[2]}`, data.FallAt)
			end
		end
	end
end

local function onTurn(data: { [string]: any })
	local current = context()
	local kind = if type(data.Kind) == "string" then data.Kind else "Tilt"
	current.banner(`arena.Skyquake.ev.{kind}`, nil, {
		Size = "Huge",
		Tone = "Accent",
		Sub = `arena.Skyquake.ev.{kind}.sub`,
		Duration = 2.4,
		Sound = "Ar2QuakeTurn",
		Shake = 0.45,
	})
	current.flash(PINK, 0.3, 0.45)
	current.tint(VIOLET, 1.6, 0.35)
	current.fov(8, 0.9)
	StadiumController.cheer(3)
end

local function onState(state: { [string]: any })
	live = state
	applyMotion(state.Motion)
	if replay then
		-- (während der Wiederholung nur merken; onReplay("End") gleicht danach ab)
		return
	end
	-- abgestürzte und knackende Segmente (auch für Späteinsteiger)
	for _, key in state.Broken or {} do
		if type(key) == "string" and not broken[key] and not cracks[key] then
			broken[key] = true
			-- (vor dem Beitritt abgestürzt: in der Wiederholung schon weg)
			if not fallLog[key] then
				fallLog[key] = -math.huge
			end
			for _, group in groups do
				if group.Key == key then
					for _, part in group.Solids do
						part.CanCollide = false
						part.CanQuery = false
					end
				end
			end
			still = false
		end
	end
	for _, crack in state.Cracking or {} do
		if type(crack) == "table" and type(crack.Key) == "string" and type(crack.FallAt) == "number" then
			startCrack(crack.Key, crack.FallAt)
		end
	end
	local t = now()
	for key, untilAt in state.Islets or {} do
		local index = tonumber(key)
		if index and type(untilAt) == "number" and not islets[index] and not replay then
			islets[index] = {
				Index = index,
				From = t - settings.Bridges.Rise,
				Until = untilAt,
				Blink = settings.Bridges.Blink,
			}
			isletOn[index] = true
			local known = false
			for _, run in isletLog do
				if run.Index == index and run.Until == untilAt then
					known = true
				end
			end
			if not known then
				table.insert(isletLog, {
					Index = index,
					From = t - settings.Bridges.Rise,
					Until = untilAt,
					Blink = settings.Bridges.Blink,
				})
			end
			still = false
		end
	end
	-- wann wer zum Geist-Stern wurde (Out = Sekunden seit dem Start)
	local goAt = if ctx then context().state().goAt else 0
	for key, outAt in state.Out or {} do
		local id = tonumber(key)
		if id and type(outAt) == "number" and not outLog[id] then
			outLog[id] = goAt + outAt
		end
	end
	if type(state.LightUntil) == "number" and not light then
		light = { From = t, Until = state.LightUntil, Scale = settings.Light.Gravity }
	end
	syncStars()
	if ctx then
		syncGhosts(context().state())
	end
end

---------------------------------------------------------------------------
-- Wiederholung (Arena-Highlight)
---------------------------------------------------------------------------
-- Die Engine (src/arena/client/Replay) zeigt die Figuren als Klone und führt die Kamera;
-- ctx.now() liefert die Spielzeit der Wiederholung. Hier: die Welt zu jener Zeit (Verlauf oben)
-- und der Signatur-Effekt – Einschlag-Stern beim Stoß, Riss im Inselrand, Insel-Ruck,
-- Lichtsäule und ein trudelnder Sternschweif, der dem Gefallenen in die Tiefe folgt.
-- Alle Effekte laufen in Spielzeit (in der Zeitlupe also langsam mit).

local savedAnchor: BasePart? = nil -- eigene Figur festgehalten (die Insel springt unter ihr)

local function fxAdd(life: number, parts: { Instance }, update: (age: number, u: number) -> ())
	local state = replay
	if not state then
		for _, part in parts do
			part:Destroy()
		end
		return
	end
	local item: Fx = { Born = now(), Life = life, Parts = parts, Update = update }
	table.insert(state.Fx, item)
	pcall(update, 0, 0)
end

local function fxPart(shape: Enum.PartType, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material or Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.one * 0.2
	part.Parent = effectsFolder()
	return part
end

local function easeOut(u: number): number
	return 1 - (1 - math.clamp(u, 0, 1)) ^ 3
end

-- flacher Ring auf der Insel (Lage im Insel-Rahmen: fährt mit, auch beim Ruck)
local function fxRing(localPoint: Vector3, radius: number, color: Color3, life: number, delay: number?)
	local ring = fxPart(Enum.PartType.Cylinder, color)
	ring.Transparency = 1
	local lag = delay or 0
	fxAdd(life + lag, { ring }, function(age: number)
		local u = math.clamp((age - lag) / life, 0, 1)
		if age < lag then
			ring.Transparency = 1
			return
		end
		local island = pose.Island
		local up = island.UpVector
		local r = math.max(0.3, radius * easeOut(u))
		ring.CFrame =
			CFrame.fromMatrix(island:PointToWorldSpace(localPoint) + up * 0.3, up, island.RightVector)
		ring.Size = Vector3.new(0.18, r * 2, r * 2)
		ring.Transparency = 0.15 + 0.85 * u * u
	end)
end

-- Riss im Inselrand: leuchtende Zickzack-Strahlen vom Punkt aus, die sich über die Fläche fressen
local function fxCracks(localPoint: Vector3, color: Color3, count: number, seed: number)
	local random = Random.new(seed)
	local base = random:NextNumber(0, TAU)
	for index = 1, count do
		local angle = base + (index - 1) / count * TAU + random:NextNumber(-0.25, 0.25)
		local reach = random:NextNumber(5, 10)
		local bend = angle + random:NextNumber(-0.6, 0.6)
		local first = Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach * 0.55
		local second = first + Vector3.new(math.cos(bend), 0, math.sin(bend)) * reach * 0.45
		local pieces =
			{ { From = Vector3.zero, To = first, Late = 0 }, { From = first, To = second, Late = 0.07 } }
		for _, piece in pieces do
			local line = fxPart(Enum.PartType.Block, color)
			line.Transparency = 1
			local from = Vector3.new(localPoint.X, 0.07, localPoint.Z) + piece.From
			local span = piece.To - piece.From
			local length = span.Magnitude
			local yaw = math.atan2(-span.Z, span.X)
			fxAdd(1.8, { line }, function(age: number)
				local grow = easeOut((age - piece.Late) / 0.16)
				if grow <= 0 then
					line.Transparency = 1
					return
				end
				local drawn = length * grow
				local localFrame = CFrame.new(from) * CFrame.Angles(0, yaw, 0) * CFrame.new(drawn / 2, 0, 0)
				line.CFrame = pose.Island * localFrame
				local width = 0.42 * (1 - math.clamp((age - 0.9) / 0.9, 0, 1))
				line.Size = Vector3.new(math.max(0.05, drawn), 0.12, math.max(0.05, width))
				line.Transparency = if age < 0.9 then 0.05 else math.clamp((age - 0.9) / 0.9, 0, 1)
			end)
		end
	end
end

-- Lichtsäule: schießt aus dem Punkt in den Himmel und verglüht
local function fxPillar(world: Vector3, color: Color3, height: number)
	local beam = fxPart(Enum.PartType.Cylinder, color)
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 40
	glow.Brightness = 0
	glow.Parent = beam
	fxAdd(1.1, { beam }, function(_age: number, u: number)
		local up = pose.Island.UpVector
		local width = 5.5 * math.sin(math.min(1, u * 4) * math.pi / 2) * (1 - u) + 0.2
		local tall = height * easeOut(u * 3)
		beam.CFrame = CFrame.fromMatrix(world + up * (tall / 2), up, pose.Island.RightVector)
		beam.Size = Vector3.new(math.max(0.2, tall), width, width)
		beam.Transparency = 0.1 + 0.9 * u
		glow.Brightness = 7 * (1 - u)
	end)
end

-- Einschlag-Stern: Kugel aus Licht, die aufplatzt (Stoß des Sternenschusses / der Sternschnuppe)
local function fxBurst(world: Vector3, color: Color3, size: number)
	local ball = fxPart(Enum.PartType.Ball, color)
	local core = fxPart(Enum.PartType.Ball, Theme.Colors.StarWhite)
	fxAdd(0.55, { ball, core }, function(_age: number, u: number)
		local grow = easeOut(u)
		ball.CFrame = CFrame.new(world)
		ball.Size = Vector3.one * (1 + size * grow)
		ball.Transparency = 0.2 + 0.8 * u
		core.CFrame = CFrame.new(world)
		core.Size = Vector3.one * (0.6 + size * 0.45 * (1 - u))
		core.Transparency = 0.05 + 0.95 * math.clamp(u * 1.6, 0, 1)
	end)
	sparks(world, color, 40, 36)
	sparks(world, Theme.Colors.Star, 20, 24)
end

-- Sternschweif: ein Stern in der Farbe des Gefallenen trudelt in Spiralen hinterher in die Tiefe
-- Klon des Gefallenen in der Wiederholung (Engine: workspace.SF_ArenaReplay, SF_ReplayGhost = Id)
local function replayRoot(id: number?): BasePart?
	local folder = workspace:FindFirstChild("SF_ArenaReplay")
	if not folder or type(id) ~= "number" then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:GetAttribute("SF_ReplayGhost") == id and model:IsA("Model") then
			local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
			return if root and root:IsA("BasePart") then root else nil
		end
	end
	return nil
end

local function fxTumble(from: Vector3, color: Color3, victim: number?)
	local star = template("GhostStar")
	local main: BasePart
	local parts: { Instance } = {}
	if star then
		for _, part in star:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "Glow" then
				part.Color = color
			end
		end
		main = star.PrimaryPart or star:FindFirstChildWhichIsA("BasePart", true) :: BasePart
		table.insert(parts, star)
	else
		main = fxPart(Enum.PartType.Ball, color)
		main.Size = Vector3.one * 1.6
		table.insert(parts, main)
	end
	if not main then
		for _, part in parts do
			part:Destroy()
		end
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.1, 0)
	a0.Parent = main
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.1, 0)
	a1.Parent = main
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	trail.LightEmission = 1
	trail.Lifetime = 1.1
	trail.Transparency = NumberSequence.new(0, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.FaceCamera = true
	trail.Parent = main
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dust.Color = ColorSequence.new(color, Theme.Colors.Star)
	dust.LightEmission = 1
	dust.Size = NumberSequence.new(0.9, 0)
	dust.Lifetime = NumberRange.new(0.5, 0.9)
	dust.Rate = context().budget(45)
	dust.Speed = NumberRange.new(1, 4)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Parent = main
	local glow = Instance.new("PointLight")
	glow.Color = color
	glow.Range = 16
	glow.Brightness = 3
	glow.Parent = main
	local outward = Vector3.new(from.X - center.X, 0, from.Z - center.Z)
	outward = if outward.Magnitude > 0.1 then outward.Unit else Vector3.xAxis
	local side = outward:Cross(UP)
	local gravity = math.min(workspace.Gravity, 196.2)
	-- der Stern umkreist den Klon des Gefallenen, solange der sichtbar mitfällt (springt er –
	-- Wiedereinstieg in der Geister-Box –, fällt der Stern auf der geschätzten Kurve weiter)
	local root = replayRoot(victim)
	local follow: Vector3? = if root then root.Position else nil
	local lastAge = 0
	local drift = Vector3.zero
	fxAdd(2.6, parts, function(age: number, u: number)
		-- Fallkurve des Gefallenen (nach außen, immer schneller nach unten), darum eine Spirale
		local guess = from + outward * (16 * age) - UP * (24 * age + 0.5 * gravity * 0.55 * age * age)
		local path = guess + drift
		local seen = follow
		if root and seen and root.Parent then
			local there = root.Position
			if (there - seen).Magnitude < 60 + 120 * (age - lastAge) then
				follow = there
				drift = there - guess
				path = there
			else
				follow = nil
			end
		end
		lastAge = age
		local swirl = (side * math.cos(age * 9) + UP * math.sin(age * 9)) * (1.2 + 2.4 * math.min(1, age))
		local frame = CFrame.new(path + swirl) * CFrame.Angles(age * 7, age * 5, 0)
		if star then
			star:PivotTo(frame)
		else
			main.CFrame = frame
		end
		glow.Brightness = 3 * (1 - u)
		if u > 0.8 then
			dust.Enabled = false
		end
	end)
end

-- Schild hält: goldene Blase platzt
local function fxShield(world: Vector3)
	local bubble = fxPart(Enum.PartType.Ball, Theme.Colors.Star, Enum.Material.ForceField)
	fxAdd(0.9, { bubble }, function(_age: number, u: number)
		bubble.CFrame = CFrame.new(world)
		bubble.Size = Vector3.one * (5 + 9 * easeOut(u))
		bubble.Transparency = u
	end)
	sparks(world, Theme.Colors.Star, 50, 30)
end

local function vectorOf(value: any): Vector3?
	return if typeof(value) == "Vector3" then value else nil
end

local function argsOf(highlight: { [string]: any }): { [string]: any }
	local args = highlight.Args
	return if type(args) == "table" then args else {}
end

-- Stoß-Moment (Args.HitAt): Einschlag-Stern dort, wo der Gefallene getroffen wurde
local function replayHit(t: number)
	local state = replay
	if not state or state.Crumbled["#hit"] then
		return
	end
	local args = argsOf(state.Highlight)
	local hitAt = args.HitAt
	local hit = vectorOf(args.Hit)
	if type(hitAt) ~= "number" or not hit or t < hitAt then
		return
	end
	state.Crumbled["#hit"] = true
	if t - hitAt > 0.6 then
		return -- (vor dem Fenster)
	end
	local ghostly = args.Ghost == true or state.Highlight.Kind == "Tumble"
	local color = if args.Super == true then Theme.Colors.Star elseif ghostly then VIOLET else PINK
	local spot = hit + UP * 2.6
	fxBurst(spot, color, if args.Super == true then 9 else 6)
	context().soundAt("Ar2Bump", spot, "Impact", 0.85, 160)
	if args.Super == true then
		fxRing(pose.Island:PointToObjectSpace(hit), 9, PINK, 0.5)
	end
end

local function replayFrame(t: number)
	local state = replay
	if not state then
		return
	end
	-- Einschläge aus dem Verlauf (auch die, die beim Fensterbeginn schon unterwegs waren)
	for index, shot in shotLog do
		if not state.Spawned[index] and t >= shot.Start and t < shot.At then
			state.Spawned[index] = true
			spawnTelegraph(shot, t - shot.Start < 0.25)
		end
	end
	-- Risse leuchten auf, Segmente krachen ab
	for _, group in groups do
		local key = group.Key
		local fallAt = key and fallLog[key]
		if not key or not fallAt or fallAt == -math.huge then
			continue
		end
		local glowing = t >= fallAt - settings.Break.Telegraph and t < fallAt + FALL_TIME
		local glow = state.Glows[key]
		if glowing and not glow then
			local created = Instance.new("Highlight")
			created.FillColor = DANGER
			created.OutlineColor = PINK
			created.FillTransparency = 0.6
			created.OutlineTransparency = 0.2
			created.DepthMode = Enum.HighlightDepthMode.Occluded
			created.Adornee = group.Model
			created.Parent = effectsFolder()
			state.Glows[key] = created
		elseif glow then
			glow.Enabled = glowing
		end
		if not state.Crumbled[key] and t >= fallAt then
			state.Crumbled[key] = true
			if t - fallAt < 0.4 then
				local spot = (pose.Rings[group.Ring] or pose.Island):PointToWorldSpace(group.Pivot)
				sparks(spot, PINK, 30, 18)
				context().soundAt("Crumble", spot, "Crumble", 0.8, 160)
			end
		end
	end
	replayHit(t)
	syncGhosts(context().state())
	syncStars()
	-- Effekte in Spielzeit
	local index = 1
	while index <= #state.Fx do
		local item = state.Fx[index]
		local age = t - item.Born
		if age >= item.Life or age < -1 then
			for _, part in item.Parts do
				part:Destroy()
			end
			table.remove(state.Fx, index)
		else
			pcall(item.Update, math.max(0, age), math.clamp(age / item.Life, 0, 1))
			index += 1
		end
	end
end

-- der Signatur-Effekt im Moment
local function replayMoment(highlight: { [string]: any })
	local state = replay
	if not state then
		return
	end
	local current = context()
	local args = argsOf(highlight)
	local kind = if type(highlight.Kind) == "string" then highlight.Kind else "Takedown"
	local focus = vectorOf(highlight.Focus) or vectorOf(args.P)
	if not focus then
		return
	end
	local victim = if type(args.Victim) == "number" then args.Victim else highlight.Id
	local victimColor = if type(victim) == "number" then current.colorOf(victim) else PINK
	local t = now()
	local calm = current.reduceMotion()

	if kind == "Blocked" then
		local spot = focus + UP * 2.5
		fxShield(spot)
		fxRing(pose.Island:PointToObjectSpace(focus), 10, Theme.Colors.Star, 0.6)
		current.soundAt("Ar2Bump", spot, "Impact", 1.2, 160)
		current.tint(Theme.Colors.Star, 0.8, 0.2)
		StadiumController.cheer(3)
		return
	end

	local ghostly = args.Ghost == true
	local accent = if kind == "LastPush" then Theme.Colors.Star elseif ghostly then VIOLET else PINK
	local localPoint = pose.Island:PointToObjectSpace(focus)
	local fall = vectorOf(args.Fall) or (focus - UP * 9)
	-- Riss im Inselrand, wo er hinüberflog – mit Ruck der ganzen Insel
	if kind ~= "Tumble" then
		fxCracks(localPoint, accent, if kind == "LastPush" then 9 else 7, math.floor(t * 100))
		if not calm then
			state.Jolt = t
		end
	end
	fxRing(localPoint, 12, accent, 0.55)
	fxRing(localPoint, 18, Theme.Colors.StarWhite, 0.7, 0.08)
	fxRing(localPoint, 24, victimColor, 0.85, 0.16)
	fxPillar(focus, accent, if kind == "LastPush" then 140 else 90)
	sparks(focus + UP * 1.5, accent, 60, 40)
	-- der Gefallene zieht einen trudelnden Sternschweif in die Tiefe
	fxTumble(fall, victimColor, if type(victim) == "number" then victim else nil)
	-- Raunen der Zuschauer, Grollen, Sturz-Ton
	StadiumController.cheer(if kind == "LastPush" then 6 else 4)
	current.soundAt("Ar2QuakeTurn", focus, "Crumble", 1.25, 220)
	current.soundAt("Ar2Fall", fall, "Whoosh", 0.8, 220)
	current.tint(accent, 1.1, 0.3)
	if not calm then
		current.fov(6, 0.7)
	end
	if kind == "LastPush" then
		-- der entscheidende Stoß: goldener Sternenregen über der Insel
		current.sound("Ar2PowerUp", "Sparkle")
		for step = 1, 3 do
			local spot = focus
				+ UP * (14 + step * 6)
				+ Vector3.new(math.cos(step * 2.1), 0, math.sin(step * 2.1)) * 6
			fxBurst(spot, if step == 2 then PINK else Theme.Colors.Star, 7)
		end
	end
end

local function startReplay(highlight: { [string]: any })
	local at = if type(highlight.At) == "number" then highlight.At else now()
	replay = {
		Highlight = highlight,
		At = at,
		Spawned = {},
		Crumbled = {},
		Glows = {},
		Ghosts = {},
		Fx = {},
		Jolt = nil,
	}
	still = false
	-- Live-Zustand beiseite: Kreise, Riss-Leuchten, Auren, Geister (kommen nach der Zeit wieder)
	clearTelegraphs()
	for _, crack in cracks do
		if crack.Highlight then
			crack.Highlight.Enabled = false
		end
	end
	for _, aura in auras do
		aura:Destroy()
	end
	table.clear(auras)
	for _, model in ghosts do
		model:Destroy()
	end
	table.clear(ghosts)
	syncStars(true)
	-- die eigene (versteckte) Figur festhalten: die Insel springt in der Zeit unter ihr weg
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and not root.Anchored then
		root.Anchored = true
		savedAnchor = root
	end
end

-- restore = false: beim Aufräumen (stop) nichts neu aufbauen
local function finishReplay(restore: boolean)
	local state = replay
	if not state then
		return
	end
	replay = nil
	for _, item in state.Fx do
		for _, part in item.Parts do
			part:Destroy()
		end
	end
	for _, glow in state.Glows do
		glow:Destroy()
	end
	clearTelegraphs()
	for _, model in ghosts do
		model:Destroy()
	end
	table.clear(ghosts)
	for _, crack in cracks do
		if crack.Highlight then
			crack.Highlight.Enabled = true
		end
	end
	-- Kränze wieder sichtbar (Abgestürzte parkt updateIsland ohnehin weg)
	for _, group in groups do
		if group.Kind == "Ring" then
			fade(group, 0)
		end
	end
	still = false
	if savedAnchor then
		savedAnchor.Anchored = false
		savedAnchor = nil
	end
	-- Endzustand: Bewegung, Sterne, Geister, Risse aus dem letzten Stand
	motion = latest
	if restore and ctx then
		syncStars(true)
		onState(live)
	end
end

---------------------------------------------------------------------------
-- Widget: Uhr mit Countdown-Ring und Kranz der Überlebenden
---------------------------------------------------------------------------

local EVENT_ICONS: { [string]: string } = {
	Tilt = "Wind",
	Light = "Feather",
	Meteors = "Fire",
	Rings = "Restart",
	Bridges = "Constellation",
	Break = "Crack",
}

-- Porträt im Kranz: wird grau und macht "Puff", sobald der Spieler fällt
local function Portrait(props: {
	Member: Types.Member,
	Out: boolean,
	Angle: number,
	Radius: number,
	Size: number,
	Color: Color3,
	Takes: number,
	Mine: boolean,
	Power: boolean,
})
	local pop, setPop = React.useBinding(0)
	local first = React.useRef(true)
	React.useEffect(function()
		if first.current then
			first.current = false
			if props.Out then
				setPop(1)
			end
			return
		end
		if not props.Out then
			return
		end
		local start = os.clock()
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function()
			local t = os.clock() - start
			if t > 1 then
				setPop(1)
				if connection then
					connection:Disconnect()
				end
				return
			end
			setPop(t)
		end)
		return function()
			if connection then
				connection:Disconnect()
			end
		end
	end, { props.Out })

	local member = props.Member
	local size = props.Size
	local x = math.cos(props.Angle) * props.Radius
	local y = math.sin(props.Angle) * props.Radius
	local children: { [string]: any } = {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ring = e("UIStroke", {
			Color = if props.Out then Theme.Colors.TextMuted elseif props.Power then PINK else props.Color,
			Thickness = if props.Mine then 3.5 else 2.5,
		}),
		Scale = e("UIScale", {
			Scale = pop:map(function(t: number)
				if t <= 0 or t >= 1 then
					return if props.Out then 0.82 else 1
				end
				-- Puff: aufblähen, dann klein und grau
				return 0.82 + 0.5 * math.sin(math.min(t * 3, 1) * math.pi) * (1 - t)
			end),
		}),
	}
	if member.UserId and member.UserId > 0 then
		children.Image = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = `rbxthumb://type=AvatarHeadShot&id={member.UserId}&w=150&h=150`,
			ImageTransparency = if props.Out then 0.55 else 0,
			ImageColor3 = if props.Out then Color3.fromRGB(150, 150, 170) else Color3.new(1, 1, 1),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
		}, { Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	else
		children.Initial = e(Label, {
			Text = string.upper(string.sub(member.Name, 1, 1)),
			Font = Theme.Fonts.Display,
			TextSize = size * 0.5,
			TextColor3 = if props.Out then Theme.Colors.TextMuted else props.Color,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
		})
	end
	-- Puff: kleine Sterne fliegen auseinander
	for index = 1, 6 do
		local direction = index / 6 * TAU
		children["Spark" .. index] = e(Icon, {
			Name = "Sparkle",
			Color = props.Color,
			Tint = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size * 0.4, size * 0.4),
			ZIndex = 3,
			Position = pop:map(function(t: number)
				local d = size * (0.3 + t * 0.9)
				return UDim2.new(0.5, math.cos(direction) * d, 0.5, math.sin(direction) * d)
			end),
			Transparency = pop:map(function(t: number)
				return if t > 0 and t < 1 then t else 1
			end),
		})
	end
	if props.Out then
		children.Ghost = e(Icon, {
			Name = "Star",
			Color = VIOLET,
			Tint = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.55, 0.55),
			ZIndex = 3,
		})
	end
	if props.Takes > 0 then
		children.Takes = e("Frame", {
			BackgroundColor3 = PINK,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.86, 0.14),
			Size = UDim2.fromOffset(size * 0.42, size * 0.42),
			ZIndex = 3,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 1.5 }),
			Text = e(Label, {
				Text = tostring(props.Takes),
				Font = Theme.Fonts.Heavy,
				TextSize = size * 0.3,
				TextColor3 = Theme.Colors.TextDark,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 4,
			}),
		})
	end
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, x, 0.5, y),
		Size = UDim2.fromOffset(size, size),
		ZIndex = 2,
	}, children)
end

-- Mitte des Kranzes: Zifferblatt mit Zeiger; vor einer Drehung füllt sich der Ring rückwärts
local function Clock(props: { Ctx: Types.Ctx, Next: { [string]: any }?, Diameter: number, Compact: boolean })
	local clock = useMotion.useClock(true)
	local nextTurn = props.Next
	local at = if nextTurn and type(nextTurn.At) == "number" then nextTurn.At else nil
	local kind = if nextTurn and type(nextTurn.Kind) == "string" then nextTurn.Kind else nil
	local size = props.Diameter
	local current = props.Ctx
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Enamel,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 3 }),
		-- während der Ansage pocht die Uhr
		Pulse = e("UIScale", {
			Scale = clock:map(function(t: number)
				if at then
					local left = at - current.now()
					if left > 0 and left <= settings.Warn then
						return 1.06 + 0.06 * math.abs(math.sin(t * math.pi * 2))
					end
				end
				return 1
			end),
		}),
		Gradient = e("UIGradient", {
			Color = ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.EnamelDeep),
			Rotation = 90,
		}),
		-- Countdown-Ring: 12 Striche, die nacheinander aufleuchten
		Ticks = e(
			"Frame",
			{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) },
			(function()
				local list: { [string]: any } = {}
				for index = 1, 12 do
					local angle = (index / 12) * TAU - math.pi / 2
					list["T" .. index] = e("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new(
							0.5,
							math.cos(angle) * size * 0.4,
							0.5,
							math.sin(angle) * size * 0.4
						),
						Size = UDim2.fromOffset(size * 0.07, size * 0.07),
						Rotation = math.deg(angle) + 45,
						BackgroundColor3 = clock:map(function()
							if not at then
								return Theme.Colors.NightLift
							end
							local left = at - current.now()
							local share = 1 - math.clamp(left / settings.Warn, 0, 1)
							return if index / 12 <= share then PINK else Theme.Colors.NightLift
						end),
					}, { Corner = e("UICorner", { CornerRadius = UDim.new(0, 2) }) })
				end
				return list
			end)()
		),
		-- Zeiger dreht sich (schneller, je näher die Drehung)
		Hand = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(3, size * 0.32),
			BackgroundColor3 = Theme.Colors.Brass,
			Rotation = clock:map(function(t: number)
				local speed = if at and at - current.now() < settings.Warn then 720 else 30
				return (t * speed) % 360
			end),
		}),
		Count = e(Label, {
			Text = clock:map(function()
				if at then
					local left = math.ceil(at - current.now())
					if left >= 1 and left <= settings.Warn then
						return tostring(left)
					end
				end
				return ""
			end),
			Font = Theme.Fonts.Title,
			TextSize = size * 0.42,
			TextColor3 = Theme.Colors.StarWhite,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
		}),
		Event = kind and e(Icon, {
			Name = EVENT_ICONS[kind] or "Star",
			Color = PINK,
			Tint = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.78),
			Size = UDim2.fromOffset(size * 0.24, size * 0.24),
			ZIndex = 3,
		}),
	})
end

-- Hinweis unten: Geist (Abklingzeit) oder Kraftstern (Restzeit)
local function Hint(props: { Ctx: Types.Ctx, Ghost: boolean, PowerUntil: number?, Compact: boolean })
	local clock = useMotion.useClock(true)
	local current = props.Ctx
	if not props.Ghost and not props.PowerUntil then
		return nil
	end
	local color = if props.Ghost then VIOLET else PINK
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Outline,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, if props.Compact then -110 else -128),
		Size = UDim2.fromOffset(if props.Compact then 300 else 400, 46),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 23) }),
		Stroke = e("UIStroke", { Color = color, Thickness = 2.5 }),
		Icon = e(Icon, {
			Name = if props.Ghost then "Star" else "Sparkle",
			Color = color,
			Tint = true,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromOffset(10, 8),
		}),
		Text = e(Label, {
			Text = clock:map(function()
				local t = current.now()
				if props.Ghost then
					local left = math.ceil(ghostReady - t)
					if left > 0 then
						return current.text("arena.Skyquake.ghost.wait", { n = left })
					end
					return current.text(
						if UserInputService.TouchEnabled
							then "arena.Skyquake.ghost.ready.touch"
							else "arena.Skyquake.ghost.ready"
					)
				end
				return current.text(
					"arena.Skyquake.power",
					{ n = math.max(0, math.ceil((props.PowerUntil or t) - t)) }
				)
			end),
			Font = Theme.Fonts.BodyBold,
			TextSize = if props.Compact then Theme.TextSize.Tiny else Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Text,
			Stroke = Theme.Colors.Outline,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -52, 1, 0),
			Position = UDim2.fromOffset(46, 0),
		}),
		Bar = e("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 20, 1, -4),
			Size = clock:map(function()
				local t = current.now()
				local share = if props.Ghost
					then 1 - math.clamp((ghostReady - t) / settings.Ghost.Cooldown, 0, 1)
					else math.clamp(((props.PowerUntil or t) - t) / settings.Bridges.Power, 0, 1)
				return UDim2.new(share, -40 * share, 0, 4)
			end),
		}, { Corner = e("UICorner", { CornerRadius = UDim.new(0, 2) }) }),
	})
end

local function Widget(props: Types.WidgetProps)
	local current = props.Ctx
	local state = props.State
	local data = props.Live
	local compact = props.Compact
	local clock = useMotion.useClock(true)
	local outer = if compact then 150 else 200
	local radius = outer * 0.5 - (if compact then 16 else 20)
	local portrait = if compact then 28 else 38
	local takes = data.Takes or {}
	local power = data.Power or {}
	local ids = {}
	for id in state.members do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ma, mb = state.members[a], state.members[b]
		return ma.Slot < mb.Slot
	end)
	local ring: { [string]: any } = {}
	for index, id in ids do
		local member = state.members[id]
		ring["P" .. id] = e(Portrait, {
			Member = member,
			Out = member.Out or member.Left,
			Angle = (index - 1) / math.max(1, #ids) * TAU - math.pi / 2,
			Radius = radius,
			Size = portrait,
			Color = current.colorOf(id),
			Takes = takes[tostring(id)] or 0,
			Mine = id == state.you,
			Power = type(power[tostring(id)]) == "number",
		})
	end
	local alive = 0
	for _, id in ids do
		local member = state.members[id]
		if not member.Out and not member.Left then
			alive += 1
		end
	end
	ring.Clock = e(Clock, {
		Ctx = current,
		Next = data.Next,
		Diameter = outer - portrait * 2 - (if compact then 10 else 14),
		Compact = compact,
	})
	local mine = state.members[state.you]
	local myOut = mine ~= nil and mine.Out
	local outAt = (data.Out or {})[tostring(state.you)]
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Survivors = e("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(if compact then 14 else 24, if compact then 96 else 110),
			Size = UDim2.fromOffset(outer, outer),
		}, ring),
		-- was als Nächstes kommt (nach der Ansage) – sonst der Name der Uhr
		Upcoming = e(Label, {
			Text = if data.Next and type(data.Next.Kind) == "string"
				then current.text(`arena.Skyquake.ev.{data.Next.Kind}`)
				else current.text("arena.Skyquake.clock"),
			Font = Theme.Fonts.Display,
			TextSize = if compact then Theme.TextSize.Tiny else Theme.TextSize.Small,
			TextColor3 = if data.Next then PINK else Theme.Colors.TextMuted,
			Stroke = Theme.Colors.Outline,
			Position = UDim2.fromOffset(
				if compact then 14 else 24,
				(if compact then 96 else 110) + outer + 4
			),
			Size = UDim2.fromOffset(outer, 20),
		}),
		Alive = e(Label, {
			Text = current.text("arena.Skyquake.alive", { n = alive }),
			Font = Theme.Fonts.Display,
			TextSize = if compact then Theme.TextSize.Tiny else Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Text,
			Stroke = Theme.Colors.Outline,
			Position = UDim2.fromOffset(
				if compact then 14 else 24,
				(if compact then 96 else 110) + outer + 24
			),
			Size = UDim2.fromOffset(outer, 20),
		}),
		Points = mine and e(Label, {
			Text = clock:map(function()
				local survived = if type(outAt) == "number"
					then outAt
					else math.clamp(current.now() - state.goAt, 0, current.Mode.Time)
				local own = Core.points(survived, takes[tostring(state.you)] or 0, settings.Takedown)
				return current.text("arena.Skyquake.points", { n = own })
			end),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.StarPale,
			Stroke = Theme.Colors.Outline,
			Position = UDim2.fromOffset(
				if compact then 14 else 24,
				(if compact then 96 else 110) + outer + 44
			),
			Size = UDim2.fromOffset(outer, 18),
		}),
		Hint = e(Hint, {
			Ctx = current,
			Ghost = myOut == true and state.phase == "Playing",
			PowerUntil = if type(power[tostring(state.you)]) == "number"
				then power[tostring(state.you)]
				else nil,
			Compact = compact,
		}),
	})
end

---------------------------------------------------------------------------
-- Modul
---------------------------------------------------------------------------

function Mode.start(context: Types.Ctx)
	ctx = context
	playing = false
	isGhost = false
	lastYaw = 0
	skyTurn = 0
	skyBase = nil
	still = false
	table.clear(broken)
	table.clear(cracks)
	table.clear(islets)
	table.clear(isletOn)
	table.clear(motionLog)
	table.clear(fallLog)
	table.clear(isletLog)
	table.clear(shotLog)
	table.clear(outLog)
	replay = nil
	live = {}
	finalShown = false
	-- Insel suchen, sobald die Map da ist
	task.spawn(function()
		while ctx == context do
			local map = context.level()
			if map and scan(map) then
				level = map
				break
			end
			task.wait(0.25)
		end
	end)
	context.cleanup(RunService.PreSimulation:Connect(function()
		if not level then
			return
		end
		local t = now()
		updateIsland(t)
		turnWorld(t)
	end))
	context.cleanup(RunService.RenderStepped:Connect(function(dt)
		if not level then
			return
		end
		local t = now()
		if replay then
			replayFrame(t)
		end
		updateTelegraphs(t)
		updateGhosts(t)
		updateStars(t)
		if replay then
			return
		end
		-- (falls das "Out" vor dem Rundenstart oder ungehört kam: der Stand weiß es)
		if playing and not isGhost and context.state().out then
			local me = context.member(context.You)
			if me and me.Out and not me.Left then
				enterGhost()
			end
		end
		ghostCamera(dt, t)
		-- Leicht: Schwerkraft im Zeitfenster
		local window = light
		if window and playing and t >= window.From and t < window.Until then
			setGravity(true, window.Scale)
		else
			setGravity(false)
			if window and t >= window.Until then
				light = nil
			end
		end
		syncAuras(t)
	end))
	RunService:BindToRenderStep("SF_QuakeSlide", Enum.RenderPriority.Input.Value, slide)
	RunService:BindToRenderStep("SF_QuakeRoll", Enum.RenderPriority.Camera.Value + 2, rollCamera)
	context.cleanup(function()
		RunService:UnbindFromRenderStep("SF_QuakeSlide")
		RunService:UnbindFromRenderStep("SF_QuakeRoll")
	end)
	-- Geist: tippen / klicken auf die Insel
	context.cleanup(UserInputService.InputBegan:Connect(function(input, processed)
		local kind = input.UserInputType
		lastPad = string.sub(kind.Name, 1, 7) == "Gamepad"
		if processed or not isGhost then
			return
		end
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			local position = input.Position
			fireGhost(aimAt(Vector2.new(position.X, position.Y)))
		end
	end))
	context.cleanup(function()
		finishReplay(false)
		leaveGhost()
		setGravity(false)
		clearTelegraphs()
		for _, model in ghosts do
			model:Destroy()
		end
		table.clear(ghosts)
		for _, model in stars do
			model:Destroy()
		end
		table.clear(stars)
		for _, aura in auras do
			aura:Destroy()
		end
		table.clear(auras)
		for _, crack in cracks do
			if crack.Highlight then
				crack.Highlight:Destroy()
			end
		end
		local skybox = sky()
		if skybox and skyBase then
			skybox.SkyboxOrientation = skyBase
		end
		skyBase = nil
	end)
end

function Mode.stop()
	-- (ctx.cleanup räumt Verbindungen und Effekte ab)
	ctx = nil
	level = nil
	geometry = nil
	playing = false
	isGhost = false
end

function Mode.onEvent(kind: string, data: { [string]: any })
	if not ctx then
		return
	end
	local current = context()
	if replay and kind ~= "Phase" and kind ~= "Out" and kind ~= "GhostReady" then
		return -- (in der Wiederholung keine Live-Effekte)
	end
	if kind == "Phase" then
		local phase = data.Phase
		playing = phase == "Playing" or phase == "Overtime"
		if not playing then
			-- Ende: Kamera und Schwerkraft zurück (Standbild und Podest führt der Rahmen)
			leaveGhost()
			setGravity(false)
		elseif current.state().out then
			enterGhost()
		end
	elseif kind == "Warn" then
		onWarn(data)
	elseif kind == "Turn" then
		onTurn(data)
	elseif kind == "Meteor" or kind == "GhostShot" then
		addTelegraph(kind, data)
	elseif kind == "GhostReady" then
		if type(data.Until) == "number" then
			ghostReady = data.Until
		end
	elseif kind == "Out" then
		if type(data.Id) == "number" and not outLog[data.Id] then
			outLog[data.Id] = now()
		end
		syncGhosts(current.state())
		if data.Id == current.You and playing then
			enterGhost()
		end
	elseif kind == "Takedown" then
		if data.By == current.You then
			current.banner("arena.Skyquake.takedown", { name = current.nameOf(data.Id) }, {
				Size = "Small",
				Tone = "Accent",
				Duration = 1.6,
			})
			current.hitStop(0.08)
		end
	elseif kind == "Power" then
		-- (Verlauf: ab hier liegt der Kraftstern in der Wiederholung nicht mehr)
		local t = now()
		for _, run in isletLog do
			if run.Index == data.Islet and not run.Taken and t >= run.From - 0.5 and t <= run.Until + 1 then
				run.Taken = t
			end
		end
		syncStars()
		if data.Id == current.You then
			current.banner("arena.Skyquake.power.title", nil, {
				Size = "Big",
				Tone = "Accent",
				Sub = "arena.Skyquake.power.sub",
				Sound = "Ar2Banner",
			})
			current.flash(PINK, 0.35, 0.4)
		end
	elseif kind == "SuperPush" then
		local body = if type(data.Id) == "number" then bodyOf(data.Id) else nil
		local root = body and (body:FindFirstChild("HumanoidRootPart") or body.PrimaryPart)
		if root and root:IsA("BasePart") then
			sparks(root.Position, PINK, 30, 34)
			shockwave(root.Position - Vector3.new(0, 2.5, 0), UP, 4, PINK)
		end
		if data.By == current.You or data.Id == current.You then
			current.shake(0.5, 0.35)
		end
	end
end

function Mode.onState(state: { [string]: any })
	if ctx then
		onState(state)
		-- zwei übrig: Finale!
		local alive = state.Alive
		if type(alive) == "table" and #alive == 2 and not finalShown and playing then
			finalShown = true
			context().banner(
				"arena.Skyquake.final",
				nil,
				{ Size = "Big", Tone = "Danger", Sub = "arena.Skyquake.final.sub" }
			)
		end
	end
end

-- Wiederholung: Begin = Welt in die Vergangenheit (Verlauf), Moment = Signatur-Effekt,
-- End = Endzustand zurück (danach kommt das Podest)
function Mode.onReplay(stage: Types.ReplayStage, highlight: { [string]: any })
	if not ctx then
		return
	end
	if stage == "Begin" then
		startReplay(highlight)
	elseif stage == "Moment" then
		replayMoment(highlight)
	elseif stage == "End" then
		finishReplay(true)
	end
end

-- Kamera: erst der Schubser (als Geist: sein Geist-Stern unter der Insel), zum Stoß hin
-- wandert der Blick zum Opfer, danach bleibt er am Inselrand und schaut ihm beim Fallen nach
function Mode.replayFocus(highlight: { [string]: any }): Vector3?
	local state = replay
	if not ctx or not state then
		return nil
	end
	local kind = highlight.Kind
	local args = argsOf(highlight)
	local rim = vectorOf(highlight.Focus) or vectorOf(args.P)
	if not rim or kind == "Blocked" then
		return nil
	end
	local t = now()
	local function near(id: any): Vector3?
		if type(id) ~= "number" then
			return nil
		end
		local outAt = outLog[id]
		if outAt and t >= outAt then
			return ghostPosition(id, t) -- (Geist: der Klon steht in der Geister-Box)
		end
		local root = replayRoot(id)
		return if root and (root.Position - rim).Magnitude < 90 then root.Position else nil
	end
	local victim = near(args.Victim)
	local pusher = if kind == "Tumble" then nil else near(highlight.Id)
	local fallen = if victim then Vector3.new(victim.X, math.max(victim.Y, rim.Y - 10), victim.Z) else rim
	local toward = math.clamp((t - (state.At - 2.4)) / 2, 0, 1)
	toward = toward * toward * (3 - 2 * toward)
	local start = pusher or fallen
	local before = start:Lerp(fallen, toward * (if pusher then 0.6 else 1))
	-- nach dem Moment gleitet der Blick zwischen Rand und Fallenden (nicht hinab in die Tiefe)
	local after = math.clamp((t - state.At) / 0.8, 0, 1)
	return before:Lerp(rim:Lerp(fallen, 0.45), after * after * (3 - 2 * after))
end

-- aufgezeichnete Nachrichten im Fenster (nur Optik – Einschläge, Risse, Inselchen und Geister
-- baut der Verlauf selbst)
function Mode.onReplayEvent(kind: string, _data: { [string]: any })
	if not ctx or not replay then
		return
	end
	local current = context()
	if kind == "Turn" then
		current.sound("Ar2QuakeTurn", "Notice")
		current.flash(PINK, 0.25, 0.4)
		current.tint(VIOLET, 1.4, 0.3)
		StadiumController.cheer(2)
	elseif kind == "Warn" then
		current.sound("Ar2QuakeWarn", "Notice")
	end
end

Mode.widget = Widget

return Mode
