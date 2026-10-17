--!strict
-- Besenflug: am Startplatz (Tag BroomStart) steigt die Figur auf einen Besen und fliegt von
-- selbst eine Schiene entlang (Tag BroomRail, P1 … Pn – weich geglättet). Lenken mit der
-- Bewegungseingabe innerhalb einer Röhre um die Schiene: links/rechts, vor = hoch,
-- zurück = runter (Springen hält zusätzlich hoch) – Tastatur, linker Stick und Touch-Stick
-- (InputController.getRawMove). Sternenstaub sammelt der Besen großzügig ein.
-- Fledermäuse und Festes voraus: ein Treffer wirft ein Stück zurück, sonst nichts.
-- Am Ende der Schiene gleitet der Besen auf den Landeplatz, die Figur steigt ab.
-- Die Figur sitzt rittlings darauf (AnimationController.setRide): legt sich in die Kurven der
-- Schiene und beim Lenken hinein, hebt beim Steigen die Nase, ein Treffer wirft sie zurück;
-- der Besen schwingt leicht unter ihr nach.
--
-- Die eigene Figur fliegt wie der Sternbild-Drache über LinearVelocity/AlignOrientation (der
-- Client besitzt ihre Physik). Der Server spiegelt nur die Id der Schiene an der Figur
-- (HollowMechanics.Broom.Attribute), damit alle den Besen unter ihr sehen.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationController = require(Shared.Client.Controllers.AnimationController)
local AudioController = require(Shared.Client.Controllers.AudioController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local HollowCore = require(Shared.Gameplay.HollowCore)
local HollowMechanics = require(Shared.Config.HollowMechanics)
local InputController = require(Shared.Client.Controllers.InputController)
local LevelTags = require(Shared.Config.LevelTags)
local MovementController = require(Shared.Client.Controllers.MovementController)

local CameraController = require(script.Parent.Parent.Controllers.CameraController)
local LevelController = require(script.Parent.Parent.Controllers.LevelController)
local Bats = require(script.Parent.Bats)
local Common = require(script.Parent.Common)

local Config = HollowMechanics.Broom
local SCAN_INTERVAL = 0.08

type Rail = {
	model: Model,
	id: string,
	path: HollowCore.Path,
	speed: number,
	tube: number,
	finish: Vector3, -- Landepunkt (Oberkante des Landeplatzes)
}
type Start = { part: BasePart, rail: string }
type Phase = "TakeOff" | "Ride" | "Land"
type Ride = {
	rail: Rail,
	character: Model,
	root: BasePart,
	attachment: Attachment,
	mover: LinearVelocity,
	align: AlignOrientation,
	phase: Phase,
	since: number,
	from: Vector3, -- Abflugpunkt (Start) bzw. Punkt, an dem die Landung beginnt
	distance: number,
	hint: number,
	lateral: Vector2, -- x = rechts, y = oben (innerhalb der Röhre)
	steer: Vector2, -- aktuelle Lenkgeschwindigkeit
	bumpUntil: number,
	safeUntil: number,
	pickups: { BasePart },
	scan: number,
	forward: Vector3, -- geglättete Flugrichtung (die Schiene ist in kurzen Stücken abgetastet)
	turn: number, -- geglättete Drehrate der Schiene (Bogenmaß/s) -> Schräglage
}
-- pose: Reitzustand für den AnimationController; sway: Besen schwingt nach (Feder)
type Visual = {
	model: Model,
	character: Model,
	pose: AnimationController.Ride,
	sway: Vector2,
	swaySpeed: Vector2,
}

local Broom = {}

local rails: { [string]: Rail } = {}
local railByModel: { [Instance]: string } = {}
local starts: { [Instance]: Start } = {}
local ride: Ride? = nil
local visuals: { [Model]: Visual } = {}
local cooldown = 0 -- os.clock(): so lange steigt man nicht erneut auf
local template: Model? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.RespectCanCollide = true
local filtered: Instance? = nil -- Level, auf das rayParams gerade filtert

---------------------------------------------------------------------------
-- Besen (Optik) unter einer Figur
---------------------------------------------------------------------------

local function newBroom(): Model
	local source = template
	local model: Model
	if source and source.Parent then
		model = source:Clone()
		Common.showTemplate(model)
	else
		-- Platzhalter: Stiel und Reisig
		model = Instance.new("Model")
		local stick = Instance.new("Part")
		stick.Name = "Stick"
		stick.Size = Vector3.new(0.35, 0.35, 6.2)
		stick.Color = Color3.fromRGB(120, 78, 44)
		stick.Material = Enum.Material.Wood
		stick.Anchored = true
		stick.CanCollide = false
		stick.CanQuery = false
		stick.CanTouch = false
		stick.Parent = model
		local straw = Instance.new("Part")
		straw.Name = "Straw"
		straw.Size = Vector3.new(1.1, 1.1, 1.8)
		straw.CFrame = CFrame.new(0, 0, 3.6)
		straw.Color = Color3.fromRGB(220, 170, 80)
		straw.Material = Enum.Material.Fabric
		straw.Anchored = true
		straw.CanCollide = false
		straw.CanQuery = false
		straw.CanTouch = false
		straw.Parent = model
		model.PrimaryPart = stick
	end
	model.Name = "SF_Broom"
	model.Parent = Common.folder()
	return model
end

local function showBroom(character: Model)
	if visuals[character] then
		return
	end
	local pose: AnimationController.Ride = { bank = 0, climb = 0, bump = 0 }
	visuals[character] = {
		model = newBroom(),
		character = character,
		pose = pose,
		sway = Vector2.zero,
		swaySpeed = Vector2.zero,
	}
	AnimationController.setRide(character, pose)
end

local function hideBroom(character: Model)
	local visual = visuals[character]
	if visual then
		visual.model:Destroy()
		visuals[character] = nil
		AnimationController.setRide(character, nil)
	end
end

---------------------------------------------------------------------------
-- Anmelden
---------------------------------------------------------------------------

function Broom.add(instance: Instance)
	if instance:HasTag(LevelTags.BroomStart) and instance:IsA("BasePart") then
		local rail = instance:GetAttribute("Rail")
		if type(rail) == "string" then
			starts[instance] = { part = instance, rail = rail }
		end
		local rack = instance:FindFirstChild("Broom", true)
		if rack and rack:IsA("Model") and not template then
			template = rack
		end
	elseif instance:HasTag(LevelTags.BroomRail) and instance:IsA("Model") then
		local id = instance:GetAttribute("RailId")
		if type(id) ~= "string" then
			return
		end
		local points = HollowCore.readPoints(instance)
		if #points < 2 then
			return
		end
		local finish = instance:GetAttribute("Finish")
		rails[id] = {
			model = instance,
			id = id,
			path = HollowCore.smooth(points, 3),
			speed = Common.attr(instance, "Speed", Config.Speed),
			tube = Common.attr(instance, "Tube", Config.Tube),
			finish = if typeof(finish) == "Vector3" then finish else points[#points],
		}
		railByModel[instance] = id
		local broom = instance:FindFirstChild("Broom")
		if broom and broom:IsA("Model") then
			template = broom
		end
	end
end

function Broom.remove(instance: Instance)
	starts[instance] = nil
	local id = railByModel[instance]
	if id then
		railByModel[instance] = nil
		rails[id] = nil
	end
end

---------------------------------------------------------------------------
-- Eigener Flug
---------------------------------------------------------------------------

local flashHidden: boolean? = nil -- zuletzt gesetzter Blink-Zustand (nil = unbekannt)

local function setFlash(character: Model, hidden: boolean)
	flashHidden = hidden
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.LocalTransparencyModifier = if hidden then 0.6 else 0
		end
	end
end

-- restore = false: die Figur stürzt (DeathController hat sie) oder das Level endet
local function finish(restore: boolean)
	local current = ride
	if not current then
		return
	end
	ride = nil
	current.mover:Destroy()
	current.align:Destroy()
	current.attachment:Destroy()
	current.character:SetAttribute(Config.Attribute, nil)
	hideBroom(current.character)
	setFlash(current.character, false)
	AudioController.setLoop("HwBroomWhoosh", false, 0.4)
	CameraController.setChase(nil)
	CameraController.setDistanceScale(1)
	Common.send("BroomEnd")
	cooldown = os.clock() + 1.5
	if not restore then
		return
	end
	local humanoid = current.character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Physics then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	local look = current.root.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	current.root.AssemblyAngularVelocity = Vector3.zero
	current.root.CFrame = CFrame.new(current.root.Position) * CFrame.Angles(0, yaw, 0)
	MovementController.setEnabled(true)
	MovementController.adopt(Vector3.new(0, -2, 0))
	CameraController.alignBehind()
end

local function begin(start: Start, frame: Common.Frame)
	local rail = rails[start.rail]
	local root = frame.root
	local character = Common.player.Character
	if not rail or not root or not character or ride then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "SF_BroomFlight"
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
	align.CFrame = root.CFrame.Rotation
	align.Parent = root

	-- Sternenstaub und Irrlichter dieses Levels einmal einsammeln (nicht je Frame suchen)
	local pickups = {}
	local level = Common.level()
	for _, tagName in { LevelTags.Stardust, LevelTags.Shard } do
		for _, part in CollectionService:GetTagged(tagName) do
			if part:IsA("BasePart") and level and part:IsDescendantOf(level) then
				table.insert(pickups, part)
			end
		end
	end

	ride = {
		rail = rail,
		character = character,
		root = root,
		attachment = attachment,
		mover = mover,
		align = align,
		phase = "TakeOff",
		since = frame.clock,
		from = root.Position,
		distance = 0,
		hint = 2,
		lateral = Vector2.zero,
		steer = Vector2.zero,
		bumpUntil = 0,
		safeUntil = 0,
		pickups = pickups,
		scan = 0,
		forward = root.CFrame.LookVector,
		turn = 0,
	}
	-- (lokal sofort, der Server spiegelt es für die anderen)
	character:SetAttribute(Config.Attribute, rail.id)
	showBroom(character)
	Common.send("Broom", start.part)
	AudioController.play("HwBroomPickup")
	AudioController.setLoop("HwBroomWhoosh", true, 0.6)
	HapticsController.pulse(0.35, 0.15, true)
	MovementController.setEnabled(false)
	CameraController.setDistanceScale(1.25)
end

-- Rahmen der Schiene an einer Stelle: Mitte, vorwärts, rechts, oben
local function railFrame(current: Ride, distance: number): (Vector3, Vector3, Vector3, Vector3)
	local position, forward, hint = HollowCore.at(current.rail.path, distance, current.hint)
	current.hint = hint
	local right = forward:Cross(Vector3.yAxis)
	right = if right.Magnitude > 0.05 then right.Unit else Vector3.xAxis
	local up = right:Cross(forward).Unit
	return position, forward, right, up
end

local function bump(current: Ride, clock: number)
	if clock < current.safeUntil then
		return
	end
	current.bumpUntil = clock + Config.BumpTime
	current.safeUntil = clock + Config.Invulnerable
	AudioController.play("HwBatHit")
	HapticsController.pulse(0.6, 0.2)
end

local function steerRide(current: Ride, frame: Common.Frame)
	local dt, clock = frame.dt, frame.clock
	local rail = current.rail
	local root = current.root

	-- vorwärts von selbst; nach einem Treffer kurz zurück
	if clock < current.bumpUntil then
		current.distance = math.max(0, current.distance - Config.BumpBack / Config.BumpTime * dt)
	else
		current.distance += rail.speed * dt
	end

	-- lenken: Stick/Tasten (vor = hoch), Springen hält zusätzlich hoch
	local move = InputController.getRawMove()
	local vertical = move.Y + (if InputController.isHeld("Jump") then 1 else 0)
	local wanted = Vector2.new(move.X, math.clamp(vertical, -1, 1)) * Config.Steer
	local alpha = 1 - math.exp(-Config.SteerSharpness * dt)
	current.steer = current.steer:Lerp(wanted, alpha)
	local lateral = current.lateral + current.steer * dt
	if lateral.Magnitude > rail.tube then
		lateral = lateral.Unit * rail.tube
	end
	current.lateral = lateral

	local center, forward, right, up = railFrame(current, current.distance)
	local target = center + right * lateral.X + up * lateral.Y

	-- Festes voraus (Dächer, Schornsteine) und Fledermäuse: zurückgeschubst
	local level = Common.level()
	if level and clock >= current.safeUntil then
		if filtered ~= level then
			filtered = level
			rayParams.FilterDescendantsInstances = { level }
		end
		local ahead = workspace:Spherecast(root.Position, 2.2, forward * (rail.speed * dt + 3), rayParams)
		if ahead or Bats.touching(root.Position, 2.4) then
			bump(current, clock)
		end
	end

	local velocity = (target - root.Position) / math.max(dt, 1 / 240)
	if velocity.Magnitude > 160 then
		velocity = velocity.Unit * 160
	end
	current.mover.VectorVelocity = velocity
	-- Flugrichtung weich nachführen (die abgetastete Schiene knickt alle paar Studs leicht)
	local before = current.forward
	local smoothed = before:Lerp(forward, 1 - math.exp(-9 * dt))
	smoothed = if smoothed.Magnitude > 1e-3 then smoothed.Unit else forward
	current.forward = smoothed
	-- Drehrate der Schiene (links positiv): wie ein Flieger in die Kurve legen
	local turnRate = math.atan2(before:Cross(smoothed).Y, before:Dot(smoothed)) / math.max(dt, 1e-3)
	current.turn += (turnRate - current.turn) * (1 - math.exp(-5 * dt))
	-- Neigung in die Kurve (Schiene und Lenken) und beim Steigen
	local bank = math.clamp(-current.steer.X / Config.Steer * 0.45 + current.turn * 0.35, -0.65, 0.65)
	local pitch = current.steer.Y / Config.Steer * 0.2
	current.align.CFrame = CFrame.lookAt(Vector3.zero, smoothed) * CFrame.Angles(pitch, 0, bank)
	local yaw = math.deg(math.atan2(-smoothed.X, -smoothed.Z))
	CameraController.setChase(yaw, Config.CameraPitch, Config.CameraSharpness, velocity)

	-- Blinken, solange man nach einem Treffer unverwundbar ist
	if clock < current.safeUntil then
		-- (nur beim Umschalten alle Teile anfassen, nicht jedes Bild)
		local hidden = math.floor(clock * 12) % 2 == 0
		if hidden ~= flashHidden then
			setFlash(current.character, hidden)
		end
	elseif current.safeUntil > 0 then
		current.safeUntil = 0
		setFlash(current.character, false)
	end

	if current.distance >= rail.path.length then
		current.phase = "Land"
		current.since = clock
		current.from = root.Position
	end
end

local function glide(current: Ride, frame: Common.Frame, from: Vector3, to: Vector3, time: number): boolean
	local t = math.clamp((frame.clock - current.since) / time, 0, 1)
	local eased = t * t * (3 - 2 * t)
	local goal = from:Lerp(to, eased) + Vector3.new(0, math.sin(t * math.pi) * 3, 0)
	local velocity = (goal - current.root.Position) / math.max(frame.dt, 1 / 240)
	if velocity.Magnitude > 120 then
		velocity = velocity.Unit * 120
	end
	current.mover.VectorVelocity = velocity
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if flat.Magnitude > 0.5 then
		current.align.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
	end
	return t >= 1
end

local function collect(current: Ride, frame: Common.Frame)
	current.scan += frame.dt
	if current.scan < SCAN_INTERVAL then
		return
	end
	current.scan = 0
	local position = current.root.Position
	for _, part in current.pickups do
		if
			part.Parent
			and not part:GetAttribute("Collected")
			and (part.Position - position).Magnitude <= Config.PickupRadius
		then
			LevelController.touch(part)
		end
	end
end

function Broom.isRiding(): boolean
	return ride ~= nil
end

-- Absteigen ohne Landung (Tod, Wiedereinstieg, Levelende)
function Broom.abort(restore: boolean?)
	finish(restore == true)
end

function Broom.clear()
	finish(false)
	table.clear(rails)
	table.clear(railByModel)
	table.clear(starts)
	for character in visuals do
		hideBroom(character)
	end
	template = nil
end

function Broom.update(frame: Common.Frame)
	local clock = frame.clock
	local current = ride

	if current then
		local root = current.root
		local humanoid = current.character:FindFirstChildOfClass("Humanoid")
		if not root.Parent or not humanoid then
			finish(false)
		else
			-- der Humanoid würde gegensteuern: frei lassen
			if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
				humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			end
			MovementController.setEnabled(false)
			if current.phase == "TakeOff" then
				local start = railFrame(current, 0)
				if glide(current, frame, current.from, start, Config.TakeOff) then
					current.phase = "Ride"
				end
				local look = current.rail.path.points[2] - current.rail.path.points[1]
				CameraController.setChase(
					math.deg(math.atan2(-look.X, -look.Z)),
					Config.CameraPitch,
					3,
					Vector3.zero
				)
			elseif current.phase == "Ride" then
				steerRide(current, frame)
			elseif
				glide(
					current,
					frame,
					current.from,
					current.rail.finish + Vector3.new(0, 3.2, 0),
					Config.Landing
				)
			then
				finish(true)
			end
			if ride then
				collect(current, frame)
			end
		end
	elseif frame.alive and frame.root and clock >= cooldown then
		for _, start in starts do
			if Common.boxDistance(start.part, frame.position) <= Config.StartRadius then
				begin(start, frame)
				break
			end
		end
	end

	-- Besen unter allen Figuren, die fliegen (eigene sofort, andere laut Server)
	for _, other in frame.players do
		local character = other.Character
		if character then
			local flying = character:GetAttribute(Config.Attribute) ~= nil
			if flying and not visuals[character] then
				showBroom(character)
			elseif not flying and visuals[character] and not (ride and ride.character == character) then
				hideBroom(character)
			end
		end
	end
	local dt = frame.dt
	for character, visual in visuals do
		local root = character.Parent and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			hideBroom(character)
			continue
		end
		-- Reithaltung: Schräglage und Steigen aus der Lage der Figur (eigene und fremde gleich)
		local frameRoot = root.CFrame
		local pose = visual.pose
		local bankTarget = math.clamp(-frameRoot.RightVector.Y / 0.43, -1, 1)
		local climbTarget = math.clamp(frameRoot.LookVector.Y / 0.3, -1, 1)
		local alpha = 1 - math.exp(-8 * dt)
		pose.bank += (bankTarget - pose.bank) * alpha
		pose.climb += (climbTarget - pose.climb) * alpha
		local own = ride
		pose.bump = if own and own.character == character
			then math.clamp((own.bumpUntil - clock) / Config.BumpTime, 0, 1)
			else math.max(0, pose.bump - dt * 2)
		-- der Besen schwingt unter ihr nach (Feder) und zittert leicht im Fahrtwind
		local wanted = Vector2.new(-pose.climb * 0.08, pose.bank * 0.1)
		visual.swaySpeed += (-2 * 0.4 * 9 * visual.swaySpeed - 81 * (visual.sway - wanted)) * dt
		visual.sway += visual.swaySpeed * dt
		local buzz = math.sin(clock * 23) * 0.012
		visual.model:PivotTo(
			frameRoot
				* CFrame.new(Config.Seat)
				* CFrame.Angles(visual.sway.X + buzz, 0, visual.sway.Y + math.sin(clock * 1.7) * 0.03)
		)
	end
end

return Broom
