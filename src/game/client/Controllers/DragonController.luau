--!strict
-- Flug als Sternbild-Drache (Speziallevel, Config.DragonFlight) auf dem Client:
--   * Anzeige: jede Figur mit dem Attribut SF_Dragon trägt einen Sternbild-Drachen
--     (FriendDragon), die Figur selbst ist so lange unsichtbar. Allein fliegt der Drache
--     in allen vier Sternfarben, gemeinsam hat jeder seine eigene.
--   * Steuerung der eigenen Figur – sie reagiert sofort, weil der Client ihre Physik
--     besitzt: links/rechts lenken, vor/zurück schneller/langsamer, Springen halten =
--     Flügelschlag (steigen), loslassen = sinken. Aktion = Sternenfeuer, Sprint = Schild.
--   * Grenzen: nicht in den Boden, nicht ins Wolkenmeer, nicht über die Decke und nicht
--     zu weit von der Strecke (Tor -> Landeplatz) weg; an Festem prallt der Drache ab.
--   * Der Drache sammelt großzügig ein und zündet Himmelstore (Checkpoints im Flug).
--   * Landung: der Server nennt den Landepunkt, der Drache gleitet hin und löst sich auf.
-- Der Server führt Buch, wer fliegt, und prüft Feuer und Schild (DragonService).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local Config = require(Shared.Config.DragonFlight)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local InputController = require(Shared.Client.Controllers.InputController)
local LevelTags = require(Shared.Config.LevelTags)
local MovementController = require(Shared.Client.Controllers.MovementController)
local Net = require(Shared.Net)
local Party = require(Shared.Config.Party)
local Store = require(Shared.Util.Store)

local CameraController = require(script.Parent.CameraController)
local FriendDragon = require(script.Parent.Parent.FriendDragon)
local LevelController = require(script.Parent.LevelController)

export type DragonState = {
	flying: boolean, -- die eigene Figur fliegt gerade
	fireReady: number, -- os.clock(), ab wann das Feuer wieder geht
	shieldReady: number,
	shieldUntil: number, -- so lange steht der eigene Schild
	offCourse: boolean, -- zu weit von der Strecke abgekommen
}

type Visual = {
	character: Model,
	root: BasePart,
	dragon: FriendDragon.Dragon,
	lastFire: number,
	own: boolean,
}

type Flight = {
	character: Model,
	root: BasePart,
	attachment: Attachment,
	mover: LinearVelocity,
	align: AlignOrientation,
	startedAt: number,
	yaw: number, -- Radiant
	turn: number, -- Grad/s
	speed: number,
	climb: number,
	knock: Vector3, -- Rückstoß nach einem Anstoß (klingt ab)
	bumpAt: number,
	from: Vector3, -- Strecke: Tor ...
	to: Vector3, -- ... bis Landeplatz
	radius: number,
	ceiling: number,
	landing: Vector3?,
	landFrom: Vector3,
	landAt: number,
}

local Attr = Config.Attributes
local SCAN_INTERVAL = 0.08

local DragonController = {}

DragonController.Store = Store.new({
	flying = false,
	fireReady = 0,
	shieldReady = 0,
	shieldUntil = 0,
	offCourse = false,
} :: DragonState)

local localPlayer = Players.LocalPlayer
local visuals: { [Model]: Visual } = {}
local effects: Folder? = nil
local flight: Flight? = nil
local dead = false -- die eigene Figur stürzt gerade (DeathController hat sie)
local fireReady = 0
local shieldReady = 0
local shieldUntil = 0
local scanElapsed = 0

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.RespectCanCollide = true
local rayLevel: Instance? = nil -- Level, das gerade im Filter steht (nicht jedes Bild neu setzen)

local function container(): Folder
	local existing = effects
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_Dragons"
	created.Parent = workspace
	effects = created
	return created
end

local function damp(current: number, target: number, sharpness: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-sharpness * dt))
end

local function setHidden(character: Model, hide: boolean)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") or part:IsA("Decal") then
			part.LocalTransparencyModifier = if hide then 1 else 0
		end
	end
end

-- Allein trägt der Drache alle vier Sternfarben; gemeinsam fliegt jeder in seiner
local function colorsFor(player: Player?): { Party.StarColor }
	local own = if player then Party.colorOfPlayer(player) else Party.colorOf(1)
	if #Players:GetPlayers() > 1 then
		return { own, own }
	end
	local colors = { own }
	for slot = 1, Party.MaxSize do
		local color = Party.colorOf(slot)
		if color ~= own then
			table.insert(colors, color)
		end
	end
	return colors
end

local function findGate(id: unknown): BasePart?
	for _, part in CollectionService:GetTagged(LevelTags.DragonGate) do
		if part:IsA("BasePart") and part:GetAttribute("GateId") == id then
			return part
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Eigene Figur: Flug beginnen und beenden
---------------------------------------------------------------------------

local function enter(character: Model, root: BasePart)
	if flight then
		return
	end
	local startYaw = character:GetAttribute(Attr.Yaw)
	local _, rootYaw = root.CFrame:ToOrientation()
	local yaw = if type(startYaw) == "number" then math.rad(startYaw) else rootYaw
	local forward = CFrame.Angles(0, yaw, 0).LookVector

	-- Strecke dieses Flugs (für die seitliche Grenze und die Decke)
	local from, to = root.Position, root.Position + forward * 4000
	local radius, ceiling = Config.Corridor, Config.Ceiling
	local gate = findGate(character:GetAttribute(Attr.Flying))
	if gate then
		from = gate.Position
		local target = gate:GetAttribute("To")
		to = if typeof(target) == "Vector3" then target else from + gate.CFrame.LookVector * 4000
		local ownRadius, ownCeiling = gate:GetAttribute("Radius"), gate:GetAttribute("Ceiling")
		radius = if type(ownRadius) == "number" then ownRadius else radius
		ceiling = if type(ownCeiling) == "number" then ownCeiling else ceiling
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "SF_DragonFlight"
	attachment.Parent = root
	local mover = Instance.new("LinearVelocity")
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	mover.MaxForce = 4e6
	mover.VectorVelocity = Vector3.zero
	mover.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = true
	align.CFrame = CFrame.Angles(0, yaw, 0)
	align.Parent = root

	flight = {
		character = character,
		root = root,
		attachment = attachment,
		mover = mover,
		align = align,
		startedAt = os.clock(),
		yaw = yaw,
		turn = 0,
		speed = Config.Speed * 0.35,
		climb = Config.Lift * 0.5,
		knock = Vector3.zero,
		bumpAt = 0,
		from = from,
		to = to,
		radius = radius,
		ceiling = math.max(from.Y, to.Y) + ceiling,
		landing = nil,
		landFrom = Vector3.zero,
		landAt = 0,
	}
	fireReady, shieldReady, shieldUntil = 0, 0, 0
	MovementController.setEnabled(false)
	CameraController.setDistanceScale(Config.CameraScale)
	DragonController.Store:set({
		flying = true,
		fireReady = 0,
		shieldReady = 0,
		shieldUntil = 0,
		offCourse = false,
	})
end

-- restore = false: die Figur stürzt gerade (DeathController hat sie übernommen)
local function leave(restore: boolean)
	local current = flight
	if not current then
		return
	end
	flight = nil
	current.mover:Destroy()
	current.align:Destroy()
	current.attachment:Destroy()
	CameraController.setChase(nil)
	CameraController.setDistanceScale(1)
	DragonController.Store:set({ flying = false, offCourse = false })
	if not restore then
		return
	end
	local root = current.root
	local humanoid = current.character:FindFirstChildOfClass("Humanoid")
	if root.Parent then
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, current.yaw, 0)
	end
	if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Physics then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	MovementController.setEnabled(true)
	-- sanft die letzten Studs hinunter
	MovementController.adopt(Vector3.new(0, -3, 0))
	CameraController.alignBehind()
end

---------------------------------------------------------------------------
-- Anzeige: Drachen aller Spieler
---------------------------------------------------------------------------

local function drop(character: Model)
	local visual = visuals[character]
	if not visual then
		return
	end
	visuals[character] = nil
	AudioController.playAt("DragonEnd", visual.dragon:position(), 1, 400)
	visual.dragon:destroy()
	if character.Parent then
		setHidden(character, false)
	end
	if visual.own then
		leave(not dead)
	end
end

local function refresh(character: Model)
	local flying = character:GetAttribute(Attr.Flying) ~= nil
	if not flying then
		drop(character)
		return
	end
	if visuals[character] then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	local own = player == localPlayer
	local dragon = FriendDragon.new(root, colorsFor(player), container())
	if own then
		-- der eigene Root bewegt sich jeden Frame: dicht folgen statt glätten
		dragon:setFollow(40)
	end
	visuals[character] = { character = character, root = root, dragon = dragon, lastFire = 0, own = own }
	setHidden(character, true)
	AudioController.playAt("DragonForm", root.Position, 1, 400)
	if own then
		enter(character, root)
	end
end

local function watchCharacter(character: Model)
	character:GetAttributeChangedSignal(Attr.Flying):Connect(function()
		refresh(character)
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			drop(character)
		end
	end)
	refresh(character)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

---------------------------------------------------------------------------
-- Flug der eigenen Figur
---------------------------------------------------------------------------

-- Nächster Punkt der Strecke (flach) und der Abstand dorthin
local function offCourse(current: Flight, position: Vector3): (Vector3, number)
	local a = Vector3.new(current.from.X, 0, current.from.Z)
	local b = Vector3.new(current.to.X, 0, current.to.Z)
	local p = Vector3.new(position.X, 0, position.Z)
	local ab = b - a
	local lengthSquared = ab:Dot(ab)
	local t = if lengthSquared > 0 then math.clamp((p - a):Dot(ab) / lengthSquared, 0, 1) else 0
	local nearest = a + ab * t
	return nearest - p, (nearest - p).Magnitude
end

local function bump(current: Flight, normal: Vector3, forward: Vector3)
	local now = os.clock()
	if now - current.bumpAt < Config.BumpPause then
		return
	end
	current.bumpAt = now
	if normal.Y > 0.6 then
		-- Boden oder Dach einer Insel: darüber hinwegziehen
		current.climb = math.max(current.climb, Config.Lift * 0.9)
		return
	elseif normal.Y < -0.6 then
		current.climb = math.min(current.climb, -Config.Sink)
		return
	end
	local flatNormal = Vector3.new(normal.X, 0, normal.Z)
	if flatNormal.Magnitude < 0.05 then
		return
	end
	flatNormal = flatNormal.Unit
	local slide = forward - flatNormal * forward:Dot(flatNormal)
	if slide.Magnitude > 0.45 then
		-- gestreift: der Drache dreht an der Wand entlang ab
		current.yaw = math.atan2(-slide.X, -slide.Z)
		current.speed *= 0.75
	else
		-- frontal: er prallt zurück und nimmt neu Anlauf
		current.speed = Config.Speed * Config.BumpSpeed * 0.3
		current.knock = flatNormal * 34
	end
	current.turn = 0
	AudioController.play("Impact", 1.2)
	HapticsController.pulse(0.7, 0.18)
end

local function steer(current: Flight, dt: number)
	local root = current.root
	local position = root.Position
	local now = os.clock()
	local move = InputController.getRawMove()
	local flap = InputController.isHeld("Jump") or now - current.startedAt < Config.Takeoff

	-- zu weit von der Strecke abgekommen: der Drache dreht von selbst zu ihr zurück
	-- (sonst hinge er an der Grenze fest, bis man selbst umlenkt)
	local back, distance = offCourse(current, position)
	local away = distance > current.radius
	local steering = -move.X
	if away and distance > 0.1 then
		-- schräg zurück: zur Strecke hin und zugleich in Flugrichtung weiter
		local along = Vector3.new(current.to.X - current.from.X, 0, current.to.Z - current.from.Z)
		local heading = back.Unit + (if along.Magnitude > 1 then along.Unit else Vector3.zero)
		local wanted = math.atan2(-heading.X, -heading.Z)
		local delta = (wanted - current.yaw + math.pi) % (2 * math.pi) - math.pi
		steering = math.clamp(delta * 2.5, -1, 1)
	end
	if DragonController.Store:get().offCourse ~= away then
		DragonController.Store:set({ offCourse = away })
	end

	-- lenken, Tempo, steigen/sinken (alles weich nachgeführt)
	current.turn = damp(current.turn, steering * Config.TurnSpeed, Config.TurnSharpness, dt)
	current.yaw += math.rad(current.turn) * dt
	local pace = if move.Y >= 0 then 1 + move.Y * (Config.Boost - 1) else 1 + move.Y * (1 - Config.Brake)
	current.speed = damp(current.speed, Config.Speed * pace, Config.SpeedSharpness, dt)
	current.climb = damp(current.climb, if flap then Config.Lift else -Config.Sink, Config.ClimbSharpness, dt)

	local forward = CFrame.Angles(0, current.yaw, 0).LookVector
	local level = workspace:FindFirstChild("Level")

	-- nicht in den Boden, nicht ins Wolkenmeer, nicht über die Decke
	local floor = -math.huge
	if level then
		local sea = level:GetAttribute("SeaHeight")
		local void = level:GetAttribute("VoidHeight")
		if type(sea) == "number" then
			floor = sea + Config.SeaClearance
		elseif type(void) == "number" then
			floor = void + Config.SeaClearance + 6
		end
		if rayLevel ~= level then
			rayLevel = level
			rayParams.FilterDescendantsInstances = { level }
		end
		local ground = workspace:Raycast(position, Vector3.new(0, -60, 0), rayParams)
		if ground then
			floor = math.max(floor, ground.Position.Y + Config.Clearance)
		end
		-- Festes voraus: abprallen statt hineinzudrücken
		local reach = current.speed * dt + 5
		local ahead = workspace:Spherecast(position, 3, forward * reach, rayParams)
		if ahead then
			bump(current, ahead.Normal, forward)
			forward = CFrame.Angles(0, current.yaw, 0).LookVector
		end
	end
	local vertical = current.climb
	vertical = math.max(vertical, (floor - position.Y) * 2.5)
	vertical = math.min(vertical, (current.ceiling - position.Y) * 2.5)
	current.climb = vertical

	local velocity = forward * current.speed + Vector3.new(0, vertical, 0)

	-- ... und wird, falls er trotzdem weiter hinausgerät, sanft zurückgeschoben
	if away and distance > current.radius + 30 then
		velocity += back.Unit * math.min(Config.Speed, (distance - current.radius - 30) * 1.2)
	end

	-- Rückstoß klingt ab
	if current.knock.Magnitude > 0.5 then
		velocity += current.knock
		current.knock *= math.exp(-5 * dt)
	end

	current.mover.VectorVelocity = velocity
	-- die Nase folgt dem Steigen und Sinken (die Figur selbst ist unsichtbar)
	local pitch = math.atan2(vertical, math.max(current.speed, 1)) * 0.7
	current.align.CFrame = CFrame.Angles(0, current.yaw, 0) * CFrame.Angles(pitch, 0, 0)
	CameraController.setChase(math.deg(current.yaw), Config.CameraPitch, Config.CameraSharpness, velocity)
end

-- Landung: weich zum Landepunkt gleiten, dort löst der Server den Drachen auf
local function glide(current: Flight, spot: Vector3, dt: number)
	local root = current.root
	local t = math.clamp((os.clock() - current.landAt) / Config.LandTime, 0, 1)
	local eased = t * t * (3 - 2 * t)
	local goal = current.landFrom:Lerp(spot + Vector3.new(0, 4.5, 0), eased)
	local velocity = (goal - root.Position) / math.max(dt, 1 / 120)
	if velocity.Magnitude > 90 then
		velocity = velocity.Unit * 90
	end
	current.mover.VectorVelocity = velocity
	current.align.CFrame = CFrame.Angles(0, current.yaw, 0)
	CameraController.setChase(math.deg(current.yaw), Config.CameraPitch, Config.CameraSharpness, Vector3.zero)
end

-- Getaggte Teile, nur neu geholt, wenn eines dazukommt oder wegfällt (scan läuft im Flug
-- zwölfmal pro Sekunde; GetTagged baut jedes Mal eine neue Liste)
local taggedCache: { [string]: { Instance } } = {}
local taggedWatched: { [string]: boolean } = {}

local function tagged(tagName: string): { Instance }
	if not taggedWatched[tagName] then
		taggedWatched[tagName] = true
		local function dirty()
			taggedCache[tagName] = nil
		end
		CollectionService:GetInstanceAddedSignal(tagName):Connect(dirty)
		CollectionService:GetInstanceRemovedSignal(tagName):Connect(dirty)
	end
	local list = taggedCache[tagName]
	if not list then
		list = CollectionService:GetTagged(tagName)
		taggedCache[tagName] = list
	end
	return list :: { Instance }
end

local PICKUP_TAGS = { LevelTags.Stardust, LevelTags.Shard }

-- Einsammeln im Umkreis und Himmelstore (Checkpoints im Flug)
local function scan(position: Vector3)
	for _, tagName in PICKUP_TAGS do
		for _, part in tagged(tagName) do
			if
				part:IsA("BasePart")
				and (part.Position - position).Magnitude <= Config.PickupRadius
				and not part:GetAttribute("Collected")
			then
				LevelController.touch(part)
			end
		end
	end
	for _, part in tagged(LevelTags.Checkpoint) do
		if part:IsA("BasePart") and part:GetAttribute("Flight") ~= nil then
			local point = part.CFrame:PointToObjectSpace(position)
			local half = part.Size / 2
			if
				math.abs(point.X) <= half.X
				and math.abs(point.Y) <= half.Y
				and math.abs(point.Z) <= half.Z
			then
				LevelController.touch(part)
			end
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	-- Anzeige aller Drachen
	for character, visual in visuals do
		local dragon = visual.dragon
		if visual.own then
			dragon:setShield(now < shieldUntil or character:GetAttribute(Attr.Shield) == true)
			local current = flight
			dragon:setWings(current ~= nil and current.climb > 4)
		else
			local fire = character:GetAttribute(Attr.Fire)
			if type(fire) == "number" and fire > visual.lastFire then
				visual.lastFire = fire
				dragon:fire(Config.FireRange)
				AudioController.playAt("DragonFire", dragon:position(), 1, 400)
			end
			local shielded = character:GetAttribute(Attr.Shield) == true
			if shielded and not dragon.shieldOn then
				AudioController.playAt("DragonShield", dragon:position(), 1, 300)
			end
			dragon:setShield(shielded)
			dragon:setWings(visual.root.AssemblyLinearVelocity.Y > 4)
		end
		dragon:update(dt)
	end

	local current = flight
	if not current then
		return
	end
	local root = current.root
	local humanoid = current.character:FindFirstChildOfClass("Humanoid")
	if not root.Parent or not humanoid then
		leave(false)
		return
	end
	-- der Humanoid würde gegensteuern: frei lassen (auch nach einem Wiedereinstieg)
	if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
	MovementController.setEnabled(false)

	local spot = current.character:GetAttribute(Attr.Land)
	if typeof(spot) == "Vector3" then
		if not current.landing then
			current.landing = spot
			current.landFrom = root.Position
			current.landAt = now
		end
		glide(current, spot, dt)
	else
		steer(current, dt)
	end

	scanElapsed += dt
	if scanElapsed >= SCAN_INTERVAL then
		scanElapsed = 0
		scan(root.Position)
	end
end

---------------------------------------------------------------------------
-- Sternenfeuer und Schild
---------------------------------------------------------------------------

local function onPressed(action: string)
	local current = flight
	if not current or current.landing then
		return
	end
	local visual = visuals[current.character]
	if not visual then
		return
	end
	local now = os.clock()
	if action == "Action" and now >= fireReady then
		fireReady = now + Config.FireCooldown
		visual.dragon:fire(Config.FireRange)
		AudioController.play("DragonFire")
		HapticsController.pulse(0.4, 0.12, true)
		Net.event(Net.Events.DragonAction):FireServer("Fire", visual.dragon:position(), visual.dragon.look)
		DragonController.Store:set({ fireReady = fireReady })
	elseif action == "Sprint" and now >= shieldReady then
		shieldReady = now + Config.ShieldCooldown
		shieldUntil = now + Config.ShieldTime
		AudioController.play("DragonShield")
		Net.event(Net.Events.DragonAction):FireServer("Shield")
		DragonController.Store:set({ shieldReady = shieldReady, shieldUntil = shieldUntil })
	end
end

function DragonController.start()
	InputController.Pressed:Connect(onPressed)

	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)

	LevelController.Event:Connect(function(kind)
		if kind == "Died" or kind == "Bubble" then
			-- die Figur stürzt: der DeathController hat sie, der Drache löst sich auf
			dead = true
			leave(false)
		elseif kind == "Respawn" or kind == "Start" then
			dead = false
		end
	end)

	-- vor der Kamera, nach der Bewegung
	RunService:BindToRenderStep("SF_Dragon", Enum.RenderPriority.Camera.Value - 4, step)
end

return DragonController
