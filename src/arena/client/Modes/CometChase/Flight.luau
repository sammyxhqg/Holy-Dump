--!strict
-- Kometenjagd (Client): der eigene Komet.
--   Steuerung (alles über den InputController – Tastatur, Controller, Touch gleich):
--     Lenken      links/rechts (A/D, Pfeile, linker Stick, Touch-Stick)
--     Gas/Bremse  vor/zurück – der Komet fliegt von selbst, gebremst lenkt er enger
--     Höhenstufe  Springen = eine Stufe hoch, Aktion = eine runter (drei Stufen)
--     Schub       Sprint (mit Abklingzeit)
--   Die Rechnung ist dieselbe wie bei den Bots auf dem Server (CometCore); der Client besitzt
--   die Physik seiner Figur und fliegt sie mit LinearVelocity/AlignOrientation (wie der
--   Besenflug). Was zählt, entscheidet der Server – hier wird nur sofort gezeigt und gespürt:
--   Aufsammeln (vorhergesagt), Swing-by (Sichtfeld, Speedlines, Rauschen), Sonne (meldet
--   intent "Sun"), Schwarzes Loch (Spirale hinein, meldet intent "Bank", dann Auswurf),
--   Druckwellen des Sonnensturms, Stöße vom Server (Zusammenstoß, Diebstahl).
--   Kamera: eigene Verfolgerkamera hinter dem Kometen (während Countdown und Runde).
--   Wiederholung: der Flug ruht (Figur verankert, keine Eingaben); Riders setzt die Figur
--   auf die aufgenommene Lage, danach steht sie wieder, wo sie am Ende war.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local CometCore = require(Shared.Gameplay.CometCore)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local InputController = require(Shared.Client.Controllers.InputController)
local MovementController = require(Shared.Client.Controllers.MovementController)
local Sounds = require(Shared.Config.Sounds)
local Theme = require(Shared.Theme)

local GameControllers = script.Parent.Parent.Parent.Parent:WaitForChild("Client"):WaitForChild("Controllers")
local CameraController = require(GameControllers.CameraController)

local Riders = require(script.Parent.Riders)
local Session = require(script.Parent.Session)
local World = require(script.Parent.World)

local Tuning = CometCore.Tuning
local LOOP = if Sounds.Ar2CometLoop then "Ar2CometLoop" else "HwBroomWhoosh"
local CAMERA_STEP = "SF_CometCamera"
local HINT_TIME = 10

type Mode = "Off" | "Hover" | "Fly"
type Prediction = { Value: number, At: number }

local Flight = {}

local session: Session.Session? = nil
local mode: Mode = "Off"
local flight: CometCore.Flight? = nil
local input = CometCore.newInput()
local outcome = CometCore.newOutcome()
local character: Model? = nil
local root: BasePart? = nil
local humanoid: Humanoid? = nil
local attachment: Attachment? = nil
local mover: LinearVelocity? = nil
local align: AlignOrientation? = nil
local hoverAt: Vector3? = nil
local lastRoot: Vector3? = nil
local spiral: { Hole: CometCore.Hole, Start: number, Radius: number, Angle: number }? = nil
local bankCooldown = 0
local predictions: { Prediction } = {}
local pendingClimb = 0
local pendingBoost = false
local combo, comboAt = 0, 0
local flyingSince = 0
-- Kamera
local cameraOn = false
local camHeading = 0
local camY = 0
local appliedFov = 0
local slingFlash = 0
-- Speedlines
local lineGui: ScreenGui? = nil
local lines: { Frame } = {}
local linePhase = 0
local lastStore = 0
-- Wiederholung: Endstand der eigenen Figur
local paused: { Root: BasePart?, Frame: CFrame, Anchored: boolean }? = nil

local function sound(key: string, fallback: string?, pitch: number?)
	local current = session
	if current then
		current.ctx.sound(key, fallback, pitch)
	end
end

local function predictedSum(): number
	local sum = 0
	for _, entry in predictions do
		sum += entry.Value
	end
	return sum
end

local function refreshPredicted()
	local current = session
	if current then
		current.predicted = predictedSum()
	end
end

---------------------------------------------------------------------------
-- Aufsteigen / Absteigen
---------------------------------------------------------------------------

local function destroyMovers()
	if mover then
		mover:Destroy()
		mover = nil
	end
	if align then
		align:Destroy()
		align = nil
	end
	if attachment then
		attachment:Destroy()
		attachment = nil
	end
end

local function mount(): boolean
	local current = session
	local player = Players.LocalPlayer
	local own = player.Character
	local ownRoot = own and own:FindFirstChild("HumanoidRootPart") :: BasePart?
	local ownHumanoid = own and own:FindFirstChildOfClass("Humanoid")
	if not current or not own or not ownRoot or not ownHumanoid then
		return false
	end
	if root == ownRoot and mover and mover.Parent then
		return true
	end
	destroyMovers()
	character, root, humanoid = own, ownRoot, ownHumanoid
	ownRoot.Anchored = false
	local created = Instance.new("Attachment")
	created.Name = "SF_CometFlight"
	created.Parent = ownRoot
	attachment = created
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = created
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.MaxForce = 4e6
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = ownRoot
	mover = velocity
	local orient = Instance.new("AlignOrientation")
	orient.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orient.Attachment0 = created
	orient.RigidityEnabled = true
	orient.CFrame = ownRoot.CFrame.Rotation
	orient.Parent = ownRoot
	align = orient
	local look = Vector3.new(ownRoot.CFrame.LookVector.X, 0, ownRoot.CFrame.LookVector.Z)
	local heading = if look.Magnitude > 0.01 then CometCore.headingOf(look) else 0
	local position = ownRoot.Position
	flight = CometCore.newFlight(position, heading, CometCore.layerOf(current.space, position.Y))
	camHeading = heading
	camY = position.Y
	hoverAt = Vector3.new(position.X, CometCore.layerY(current.space, 0), position.Z)
	lastRoot = position
	spiral = nil
	MovementController.setEnabled(false)
	return true
end

-- restore: wieder laufen (auf festem Boden); sonst bleibt die Figur stehen, wo sie ist
local function dismount(restore: boolean)
	destroyMovers()
	local ownRoot, ownHumanoid = root, humanoid
	if ownRoot and ownHumanoid and ownRoot.Parent then
		local look = ownRoot.CFrame.LookVector
		ownRoot.AssemblyAngularVelocity = Vector3.zero
		ownRoot.AssemblyLinearVelocity = Vector3.zero
		ownRoot.CFrame = CFrame.new(ownRoot.Position) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
		if restore then
			if ownHumanoid:GetState() == Enum.HumanoidStateType.Physics then
				ownHumanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			end
			MovementController.setEnabled(true)
			MovementController.adopt(Vector3.new(0, -2, 0))
		else
			-- (im Weltall gibt es keinen Boden: nicht ins Leere fallen lassen)
			ownRoot.Anchored = true
		end
	end
	if restore then
		MovementController.setEnabled(true)
	end
	character, root, humanoid = nil, nil, nil
	flight = nil
	spiral = nil
end

---------------------------------------------------------------------------
-- Speedlines (Oberfläche)
---------------------------------------------------------------------------

local LINES = 18

local function buildLines()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "SF_CometSpeedLines"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Enabled = false
	local random = Random.new(7)
	for index = 1, LINES do
		local line = Instance.new("Frame")
		line.Name = "Line"
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = if index % 3 == 0 then Theme.Colors.StarPale else Color3.new(1, 1, 1)
		line.Size = UDim2.fromOffset(random:NextInteger(2, 4), random:NextInteger(70, 170))
		line:SetAttribute("Angle", index / LINES * math.pi * 2 + random:NextNumber(-0.12, 0.12))
		line:SetAttribute("Offset", random:NextNumber())
		line.Parent = gui
		table.insert(lines, line)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	lineGui = gui
	local current = session
	if current then
		current.ctx.cleanup(gui)
	end
end

local function updateLines(dt: number, intensity: number)
	local gui = lineGui
	if not gui then
		return
	end
	local on = intensity > 0.02
	if gui.Enabled ~= on then
		gui.Enabled = on
	end
	if not on then
		return
	end
	linePhase += dt * (1.6 + intensity * 2.4)
	for _, line in lines do
		local angle = line:GetAttribute("Angle") :: number
		local offset = line:GetAttribute("Offset") :: number
		local t = (linePhase + offset) % 1
		local radius = 0.32 + t * 0.42
		line.Position = UDim2.fromScale(0.5 + math.cos(angle) * radius * 0.62, 0.5 + math.sin(angle) * radius)
		line.Rotation = math.deg(angle) + 90
		line.BackgroundTransparency = 1 - intensity * 0.55 * math.sin(t * math.pi)
	end
end

---------------------------------------------------------------------------
-- Kamera
---------------------------------------------------------------------------

local function setFov(value: number)
	local camera = workspace.CurrentCamera
	if camera and value ~= appliedFov then
		-- (Anteil ersetzen, nicht aufaddieren: Feel.fov legt seinen eigenen Stoß darüber)
		camera.FieldOfView = math.clamp(camera.FieldOfView - appliedFov + value, 20, 110)
		appliedFov = value
	end
end

local function cameraStep(dt: number)
	local current, own, state = session, root, flight
	local camera = workspace.CurrentCamera
	if not current or not own or not state or not camera or not cameraOn then
		return
	end
	CameraController.setEnabled(false)
	camera.CameraType = Enum.CameraType.Scriptable
	local speed = state.Speed + state.Extra
	local fast = math.clamp((speed - Tuning.Cruise) / (Tuning.Fast + Tuning.BoostSpeed - Tuning.Cruise), 0, 1)
	local alpha = 1 - math.exp(-(if spiral then 3 else 6) * dt)
	camHeading += CometCore.angleTo(camHeading, state.Heading) * alpha
	camY += (own.Position.Y - camY) * (1 - math.exp(-7 * dt))
	local forward = CometCore.forward(camHeading)
	local carry = Session.ownCarry(current)
	local distance = 19 + 7 * fast + math.min(carry, 60) * 0.08
	local height = 6.5 + 1.5 * fast
	local focus = Vector3.new(own.Position.X, camY + 2, own.Position.Z)
	local eye = focus - forward * distance + Vector3.new(0, height, 0)
	camera.CFrame = CFrame.lookAt(eye, focus + forward * 14 + Vector3.new(0, 1, 0))
	camera.Focus = CFrame.new(focus)
	-- Sichtfeld weitet sich mit dem Tempo (nicht bei "Bewegung reduzieren")
	slingFlash = math.max(0, slingFlash - dt * 1.6)
	local calm = current.ctx.reduceMotion()
	setFov(if calm then 0 else 14 * fast)
	updateLines(dt, if calm then 0 else math.clamp(fast * 1.3 - 0.35 + slingFlash, 0, 1))
end

local function setCamera(on: boolean)
	if on == cameraOn then
		return
	end
	cameraOn = on
	if on then
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 2, cameraStep)
	else
		pcall(function()
			RunService:UnbindFromRenderStep(CAMERA_STEP)
		end)
		setFov(0)
		updateLines(0, 0)
	end
end

---------------------------------------------------------------------------
-- Flug
---------------------------------------------------------------------------

local function stormPush(state: CometCore.Flight, current: Session.Session, before: number, t: number)
	local space = current.space
	for _, start in current.waves do
		if t >= start and before < start + space.Bound / Tuning.StormSpeed then
			local radiusBefore = (before - start) * Tuning.StormSpeed + space.SunRadius
			local radiusNow = (t - start) * Tuning.StormSpeed + space.SunRadius
			local outward = Vector3.new(state.Position.X - space.Sun.X, 0, state.Position.Z - space.Sun.Z)
			local distance = outward.Magnitude
			if distance > radiusBefore and distance <= radiusNow and distance > 0.01 then
				CometCore.push(state, outward.Unit * Tuning.StormPush)
				current.ctx.shake(0.35, 0.4)
				sound("Ar2Bump", "Impact", 0.8)
				HapticsController.pulse(0.5, 0.2)
			end
		end
	end
end

-- eigene Vorhersage: Schwärme und lose Brocken auf dem Weg
local function collect(current: Session.Session, from: Vector3, to: Vector3, t: number)
	if Session.ownCarry(current) >= Tuning.Cap then
		return
	end
	local flatFrom = Vector3.new(from.X, 0, from.Z)
	local flatTo = Vector3.new(to.X, 0, to.Z)
	local clock = os.clock()
	local function take(position: Vector3, value: number, key: string, reach: number)
		if math.abs(to.Y - position.Y) > Tuning.SwarmHeight then
			return
		end
		if CometCore.segmentDistance(Vector3.new(position.X, 0, position.Z), flatFrom, flatTo) > reach then
			return
		end
		current.hidden[key] = clock + 1.5
		table.insert(predictions, { Value = value, At = clock })
		refreshPredicted()
		combo = if clock - comboAt < 2.5 then combo + 1 else 0
		comboAt = clock
		sound("Ar2DustPick", "Sparkle", 1 + math.min(combo, 8) * 0.06)
		World.burst(position, Color3.fromRGB(255, 230, 140), 18, 16)
		HapticsController.pulse(0.25, 0.08, true)
	end
	for _, spot in current.space.Swarms do
		if Session.swarmAlive(current, spot.Index) then
			take(
				spot.Position,
				if spot.Big then Tuning.BigValue else Tuning.SwarmValue,
				"s" .. spot.Index,
				Tuning.SwarmRadius
			)
		end
	end
	for _, dust in current.loose do
		if Session.looseVisible(current, dust, t) then
			take(dust.Position, dust.Value, "l" .. dust.Id, Tuning.SwarmRadius * 0.85)
		end
	end
end

local function beginSpiral(current: Session.Session, state: CometCore.Flight, hole: CometCore.Hole, t: number)
	local offset = Vector3.new(state.Position.X - hole.Position.X, 0, state.Position.Z - hole.Position.Z)
	spiral = {
		Hole = hole,
		Start = t,
		Radius = math.max(4, offset.Magnitude),
		Angle = math.atan2(offset.Z, offset.X),
	}
	bankCooldown = os.clock() + Tuning.Spiral + 1
	current.ctx.intent("Bank", { Hole = hole.Index })
	-- (sofort leer: der Server bestätigt mit dem Ereignis "Bank")
	current.carry[current.ctx.You] = 0
	table.clear(predictions)
	refreshPredicted()
	sound("Ar2Bank", "Sparkle", 0.9)
	current.ctx.fov(-8, Tuning.Spiral)
	HapticsController.pulse(0.6, 0.4)
end

local function fly(current: Session.Session, state: CometCore.Flight, dt: number, t: number)
	local ownRoot = root :: BasePart
	-- zu weit von der Rechnung weg (vom Server versetzt, Wiedereinstieg): neu ansetzen
	if (ownRoot.Position - state.Position).Magnitude > 25 then
		state.Position = ownRoot.Position
		spiral = nil
	end
	local before = state.Position
	state.Carry = Session.ownCarry(current)

	local turning = spiral
	if turning then
		-- ins Loch hineindrehen, dann auf der anderen Seite hinaus
		local alpha = math.clamp((t - turning.Start) / Tuning.Spiral, 0, 1)
		local angle = turning.Angle + alpha * math.pi * 3
		local radius = turning.Radius * (1 - alpha * 0.85)
		local hole = turning.Hole.Position
		local previous = state.Position
		state.Position = Vector3.new(
			hole.X + math.cos(angle) * radius,
			state.Position.Y,
			hole.Z + math.sin(angle) * radius
		)
		local move = state.Position - previous
		if move.Magnitude > 0.01 then
			state.Heading = CometCore.headingOf(move)
		end
		if alpha >= 1 then
			spiral = nil
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			state.Heading = CometCore.headingOf(out)
			state.Extra = Tuning.SpiralEject
			state.Speed = math.max(state.Speed, Tuning.Cruise)
			current.ctx.fov(12, 0.6)
			sound("Ar2Slingshot", "Whoosh", 1.1)
		end
	else
		local raw = InputController.getRawMove()
		input.Steer = raw.X
		input.Throttle = raw.Y
		input.Climb = pendingClimb
		input.Boost = pendingBoost
		pendingClimb, pendingBoost = 0, false
		stormPush(state, current, t - dt, t)
		local storming = #current.waves > 0 and t >= current.waves[1] and t < current.stormUntil
		CometCore.step(current.space, state, input, dt, t, outcome, if storming then Tuning.StormGrow else 0)

		if outcome.Boosted then
			current.ctx.fov(12, 0.6)
			slingFlash = math.max(slingFlash, 0.6)
			sound("Ar2CometBoost", "Whoosh")
			HapticsController.pulse(0.45, 0.15)
		end
		if outcome.Sling > 0 then
			current.ctx.fov(10 * outcome.Sling, 0.8)
			slingFlash = math.max(slingFlash, outcome.Sling)
			sound("Ar2Slingshot", "Whoosh", 0.95 + outcome.Sling * 0.15)
			HapticsController.pulse(0.4 + outcome.Sling * 0.3, 0.25)
		end
		if outcome.Sun then
			current.ctx.intent("Sun")
			current.ctx.shake(0.55, 0.5)
			current.ctx.flash(Color3.fromRGB(255, 150, 60), 0.5, 0.35)
			sound("Ar2Bump", "Impact", 0.7)
			HapticsController.pulse(0.8, 0.3)
			Riders.bump(current.ctx.You)
			-- (sofort leer: was verloren ging, zeigt der Server als Staubwolken)
			current.carry[current.ctx.You] = 0
			table.clear(predictions)
			refreshPredicted()
		elseif outcome.Bump then
			current.ctx.shake(0.25, 0.25)
			sound("Ar2Bump", "Impact")
			HapticsController.pulse(0.4, 0.12)
			Riders.bump(current.ctx.You)
		end
		if outcome.Layer then
			sound("Ar2Slingshot", "Whoosh", if input.Climb > 0 then 1.35 else 0.75)
		end

		-- Schwarzes Loch: mit Last hinein = abliefern
		if os.clock() >= bankCooldown and Session.ownCarry(current) > 0 then
			for _, hole in current.space.Holes do
				local dx, dz = state.Position.X - hole.Position.X, state.Position.Z - hole.Position.Z
				if dx * dx + dz * dz <= hole.Horizon * hole.Horizon then
					beginSpiral(current, state, hole, t)
					break
				end
			end
		end
	end
	collect(current, before, state.Position, t)

	-- Figur der Rechnung nachführen
	local velocity = (state.Position - ownRoot.Position) / math.max(dt, 1 / 240)
	local limit = CometCore.maxSpeed() * 1.5
	if velocity.Magnitude > limit then
		velocity = velocity.Unit * limit
	end
	if mover then
		mover.VectorVelocity = velocity
	end
	if align then
		local pitch = math.clamp(state.VY / Tuning.LayerSpeed, -1, 1) * 0.3
		local roll = -state.Steer * 0.5 + (if turning then 0.6 else 0)
		align.CFrame = CFrame.Angles(0, state.Heading, 0) * CFrame.Angles(pitch, 0, roll)
	end
end

local function hover()
	local ownRoot = root
	local state = flight
	if not ownRoot or not state then
		return
	end
	local target = hoverAt or ownRoot.Position
	local velocity = (target - ownRoot.Position) * 4
	if mover then
		mover.VectorVelocity = velocity
	end
	if align then
		align.CFrame = CFrame.Angles(0, state.Heading, 0)
			* CFrame.Angles(0, 0, math.sin(os.clock() * 1.3) * 0.04)
	end
	state.Position = ownRoot.Position
	state.Speed = 0
	state.Extra = 0
end

function Flight.update(dt: number)
	local current = session
	if not current or mode == "Off" or paused then
		return
	end
	local ownRoot = root
	local ownHumanoid = humanoid
	-- Figur weg oder neu (Wiedereinstieg): neu aufsteigen
	if not ownRoot or not ownRoot.Parent or Players.LocalPlayer.Character ~= character then
		if not mount() then
			return
		end
		ownRoot, ownHumanoid = root, humanoid
	end
	if not ownRoot or not ownHumanoid then
		return
	end
	-- vom Server versetzt (Podest): absteigen und laufen
	local last = lastRoot
	lastRoot = ownRoot.Position
	if
		mode == "Hover"
		and last
		and (ownRoot.Position - last).Magnitude > 30
		and current.phase ~= "Countdown"
	then
		dismount(true)
		mode = "Off"
		return
	end
	if ownHumanoid:GetState() ~= Enum.HumanoidStateType.Physics then
		ownHumanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
	MovementController.setEnabled(false)
	local state = flight
	if not state then
		return
	end
	local t = current.ctx.now()
	if mode == "Fly" then
		fly(current, state, dt, t)
	else
		hover()
	end

	-- Vorhersagen verfallen (der Server hat sie nicht bestätigt)
	local clock = os.clock()
	if #predictions > 0 and clock - predictions[1].At > 1.5 then
		table.remove(predictions, 1)
		refreshPredicted()
	end
	-- Anzeige (nicht jedes Bild: das Widget soll nicht ständig neu zeichnen)
	if clock - lastStore > 0.1 then
		lastStore = clock
		current.Store:set({
			carry = Session.ownCarry(current),
			boostReady = state.BoostReady,
			layer = state.Layer,
			speed = math.floor((state.Speed + state.Extra) / 5) * 5,
			hint = mode == "Fly" and clock - flyingSince < HINT_TIME,
		})
	end
end

---------------------------------------------------------------------------
-- Nachrichten vom Modus
---------------------------------------------------------------------------

-- Stoß vom Server (Zusammenstoß, Diebstahl)
function Flight.bump(impulse: Vector3)
	local current, state = session, flight
	if not current or not state or mode ~= "Fly" then
		return
	end
	CometCore.push(state, impulse)
	state.Stun = current.ctx.now() + Tuning.BumpStun
	Riders.bump(current.ctx.You)
end

-- der Server hat ein eigenes Aufsammeln bestätigt: die älteste Vorhersage ist erledigt
function Flight.confirmPick(value: number)
	local current = session
	if not current then
		return
	end
	if #predictions > 0 then
		table.remove(predictions, 1)
		refreshPredicted()
	end
	-- (bis der nächste Stand kommt, zählt die Bestätigung schon mit)
	current.carry[current.ctx.You] = math.min(Tuning.Cap, (current.carry[current.ctx.You] or 0) + value)
end

function Flight.phase(phase: string)
	local current = session
	if not current then
		return
	end
	local member = current.ctx.member(current.ctx.You)
	local riding = member ~= nil and not member.Left and not member.Out
	if phase == "Countdown" then
		if riding then
			mode = "Hover"
			mount()
			setCamera(true)
		end
	elseif phase == "Playing" then
		if riding then
			if mode == "Off" then
				mount()
			end
			mode = "Fly"
			flyingSince = os.clock()
			setCamera(true)
			AudioController.setLoop(LOOP, true, 0.6)
			local state = flight
			if state then
				state.Speed = Tuning.Cruise * 0.6
				state.Extra = Tuning.BoostSpeed * 0.5
				current.ctx.fov(10, 0.7)
			end
		end
	elseif phase == "Ending" or phase == "Podium" or phase == "Results" then
		if mode == "Fly" then
			mode = "Hover"
			hoverAt = if root then root.Position else nil
		end
		setCamera(false)
		AudioController.setLoop(LOOP, false, 0.5)
		pendingBoost, pendingClimb = false, 0
	end
end

function Flight.start(current: Session.Session)
	session = current
	mode = "Off"
	table.clear(predictions)
	table.clear(lines)
	buildLines()
	local pressed = InputController.Pressed:Connect(function(action)
		if mode ~= "Fly" then
			return
		end
		if action == "Jump" then
			pendingClimb = 1
		elseif action == "Action" then
			pendingClimb = -1
		elseif action == "Sprint" then
			pendingBoost = true
		end
	end)
	-- (eigenes Signal, keine RBXScriptConnection: selbst trennen)
	current.ctx.cleanup(function()
		pressed:Disconnect()
	end)
end

function Flight.stop()
	setCamera(false)
	AudioController.setLoop(LOOP, false, 0.3)
	if mode ~= "Off" or mover then
		-- (fester Boden unter den Füßen? sonst bleibt die Figur, wo sie ist)
		local ownRoot = root
		local grounded = false
		if ownRoot and ownRoot.Parent then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { ownRoot.Parent :: Instance }
			grounded = workspace:Raycast(ownRoot.Position, Vector3.new(0, -14, 0), params) ~= nil
		end
		dismount(grounded)
	end
	MovementController.setEnabled(true)
	CameraController.setEnabled(true)
	mode = "Off"
	session = nil
	paused = nil
	lineGui = nil
	table.clear(lines)
	table.clear(predictions)
end

-- Wiederholung: Flug anhalten (Figur verankert, damit Riders sie frei setzen kann) bzw. weiter
-- wie vorher – die Figur steht wieder genau dort, wo sie am Ende war
function Flight.replay(on: boolean)
	if on then
		if paused then
			return
		end
		local own = Players.LocalPlayer.Character
		local ownRoot = own and own:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not ownRoot then
			-- (keine Figur: nichts festzuhalten, aber trotzdem nicht fliegen)
			paused = { Root = nil, Frame = CFrame.identity, Anchored = false }
			return
		end
		paused = { Root = ownRoot, Frame = ownRoot.CFrame, Anchored = ownRoot.Anchored }
		if mover then
			mover.VectorVelocity = Vector3.zero
		end
		ownRoot.AssemblyLinearVelocity = Vector3.zero
		ownRoot.AssemblyAngularVelocity = Vector3.zero
		ownRoot.Anchored = true
		setCamera(false)
		updateLines(0, 0)
		pendingBoost, pendingClimb = false, 0
		return
	end
	local saved = paused
	paused = nil
	local ownRoot = saved and saved.Root
	if not saved or not ownRoot or not ownRoot.Parent then
		return
	end
	ownRoot.CFrame = saved.Frame
	ownRoot.AssemblyLinearVelocity = Vector3.zero
	ownRoot.Anchored = saved.Anchored
	-- (sonst hielte der Schwebeflug den Rücksprung für einen Versatz vom Server)
	lastRoot = ownRoot.Position
	local state = flight
	if state then
		state.Position = ownRoot.Position
	end
	local current = session
	if current and mode == "Fly" and (current.phase == "Playing" or current.phase == "Countdown") then
		setCamera(true)
	end
end

function Flight.isFlying(): boolean
	return mode == "Fly"
end

return Flight
