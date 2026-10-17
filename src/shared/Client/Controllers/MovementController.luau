--!strict
-- Platformer-Steuerung mit "Mario-Gefühl" auf Basis des Humanoids.
-- Der Humanoid bleibt (Avatar, Animationen, Netzwerk), aber Tempo, Sprünge
-- und Schwerkraft werden hier pro Frame gesteuert. Werte: Config.Movement.
--
--   Laufen:    Gehen / Sprinten (Taste halten), Beschleunigen statt Sofort-Tempo,
--              weiches Drehen der Figur in Laufrichtung
--   Springen:  Höhe nach Haltedauer, Coyote Time, Jump Buffer, Doppelsprung
--   Spezial:   Weitsprung (Lauf + Aktion + Sprung), Stampfattacke (Aktion in der Luft)
--   Gefühl:    stärkere Fall-Schwerkraft, Schweben am Scheitel, Squash & Stretch
-- Die Körperanimationen macht der AnimationController (liest getAnimationState).
--
-- Läuft in beiden Places. Die Lobby schaltet über setAbilities Doppelsprung,
-- Weitsprung und Stampfen ab (dort gibt es nur Gehen, Sprinten, Springen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Movement = require(Shared.Config.Movement)
local Signal = require(Shared.Util.Signal)

local InputController = require(script.Parent.InputController)

export type Mode = "Normal" | "PoundHang" | "PoundFall"

export type Abilities = {
	DoubleJump: boolean,
	LongJump: boolean,
	GroundPound: boolean,
}

export type AnimationState = {
	grounded: boolean,
	speed: number, -- horizontale Geschwindigkeit
	verticalSpeed: number,
	sprinting: boolean,
	mode: Mode,
	longJumping: boolean,
	gliding: boolean,
	lastJumpKind: string?, -- "Jump" | "Double" | "Long" | "Bounce"
	lastJumpTime: number, -- os.clock() des letzten Absprungs
	squash: number, -- Studs, um die der Körper einsackt (negativ = Strecken)
	poundFlip: number, -- Grad Salto beim Stampfen
}

local MovementController = {}

MovementController.Jumped = Signal.new() :: Signal.Signal<string> -- "Jump" | "Double" | "Long"
MovementController.Landed = Signal.new() :: Signal.Signal<number, Vector3> -- Aufprall-Tempo, Position
MovementController.GroundPounded = Signal.new() :: Signal.Signal<Vector3>

local player = Players.LocalPlayer
local enabled = true
local abilities: Abilities = { DoubleJump = true, LongJump = true, GroundPound = true }
-- so weit bewegt sich niemand in einem Frame: jemand anderes hat die Figur versetzt
local TELEPORT_DISTANCE = 14
local lastPosition: Vector3? = nil
-- Absprung: Der Humanoid meldet noch ein, zwei Frames lang Boden unter den
-- Füßen, obwohl die Figur schon steigt. Nur in diesem kurzen Fenster zählt
-- Steigen als "in der Luft" – sonst gälte auch Treppensteigen als Sprung.
local TAKEOFF_SPEED = 6
local TAKEOFF_WINDOW = 0.25
local lastTakeoff = -math.huge

-- Zustand
local humanoid: Humanoid? = nil
local root: BasePart? = nil

local planar = Vector3.zero -- horizontale Geschwindigkeit
local mode: Mode = "Normal"
local modeTime = 0
local grounded = false
local lastGrounded = 0
local jumpBufferedAt = -math.huge
local jumpedSinceGround = false
local doubleJumpUsed = false
local playerJump = false -- aktueller Aufstieg kommt von einem Spieler-Sprung (nicht Pilz)
local longJumping = false
local gliding = false
local previousVy = 0
local airSpeedCap = 0 -- Tempo beim Absprung (Sprint-Schwung bleibt in der Luft erhalten)
local sprinting = false
local yaw = 0 -- Blickrichtung der Figur (Bogenmaß)
local lastJumpKind: string? = nil
local lastJumpTime = -math.huge
local updraftSpeed: number? = nil -- in einem Pollenstrom: Ziel-Steiggeschwindigkeit
local wind = Vector3.zero -- Windzone: zusätzliche Geschwindigkeit in diesem Frame

-- Squash & Stretch (Feder) und Salto beim Stampfen
local squash = 0
local squashVelocity = 0
local flip = 0

local gravityScale = 1
local speedScale = 1 -- Arena: Tempo-Schub (Sternschnuppe) oder Last (getragener Stern)

local function jumpVelocity(height: number): number
	return math.sqrt(2 * Movement.Gravity * height)
end

local function moveTowards(current: Vector3, target: Vector3, maxDelta: number): Vector3
	local delta = target - current
	local distance = delta.Magnitude
	if distance <= maxDelta or distance < 1e-4 then
		return target
	end
	return current + delta / distance * maxDelta
end

local function setVerticalVelocity(vy: number)
	if root then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, vy, v.Z)
		if vy > TAKEOFF_SPEED then
			lastTakeoff = os.clock()
		end
	end
end

local function kickSquash(amount: number)
	squash = amount
	squashVelocity = 0
end

local function doJump(kind: string, height: number)
	if not humanoid then
		return
	end
	local vy = jumpVelocity(height)
	-- Humanoid springt mit genau unserer Startgeschwindigkeit
	humanoid.JumpPower = vy
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	setVerticalVelocity(vy)
	jumpedSinceGround = true
	playerJump = true
	jumpBufferedAt = -math.huge
	airSpeedCap = math.max(airSpeedCap, planar.Magnitude)
	lastJumpKind = kind
	lastJumpTime = os.clock()
	kickSquash(-Movement.JumpStretch)
	MovementController.Jumped:Fire(kind)
end

-- so lange nach einem Abschuss (Sprungpilz, Pusteblume) zählt kein eigener Sprung:
-- sonst ersetzt der kleinere Sprung den Abschuss, wenn man beim Aufkommen Springen drückt
local LAUNCH_LOCK = 0.22

local function justLaunched(now: number): boolean
	return lastJumpKind == "Bounce" and now - lastJumpTime < LAUNCH_LOCK
end

local function tryJump(now: number)
	if now - jumpBufferedAt > Movement.JumpBuffer or mode ~= "Normal" then
		return
	end
	if justLaunched(now) then
		jumpBufferedAt = -math.huge
		return
	end
	local canGroundJump = grounded or (not jumpedSinceGround and now - lastGrounded <= Movement.CoyoteTime)
	if canGroundJump then
		local speed = planar.Magnitude
		if
			abilities.LongJump
			and InputController.isHeld("Action")
			and speed >= Movement.LongJumpMinSpeed
			and root
		then
			-- Weitsprung in Blickrichtung
			local look = root.CFrame.LookVector
			local forward = Vector3.new(look.X, 0, look.Z)
			if forward.Magnitude > 1e-3 then
				planar = forward.Unit * Movement.LongJumpSpeed
			end
			longJumping = true
			doJump("Long", Movement.LongJumpHeight)
		else
			doJump("Jump", Movement.JumpHeight)
		end
	elseif abilities.DoubleJump and not doubleJumpUsed then
		-- Noch im Aufstieg eines Abschusses, schneller als der Doppelsprung selbst:
		-- er würde den Flug nur kürzen. Aufheben, bis er etwas bringt.
		if
			not playerJump
			and root
			and root.AssemblyLinearVelocity.Y > jumpVelocity(Movement.DoubleJumpHeight)
		then
			return
		end
		doubleJumpUsed = true
		longJumping = false
		doJump("Double", Movement.DoubleJumpHeight)
	end
end

local poundParams = RaycastParams.new()
poundParams.FilterType = Enum.RaycastFilterType.Exclude
poundParams.RespectCanCollide = true

local function startGroundPound()
	mode = "PoundHang"
	modeTime = 0
	planar = Vector3.zero
	longJumping = false
	gliding = false
	flip = 0
end

local function onLanded(impact: number)
	jumpedSinceGround = false
	doubleJumpUsed = false
	longJumping = false
	gliding = false
	playerJump = false
	if impact > 8 then
		kickSquash(math.clamp(impact / 90, 0.15, 1) * Movement.LandSquash)
	end
	if root then
		MovementController.Landed:Fire(impact, root.Position - Vector3.new(0, 3, 0))
	end
	if mode == "PoundFall" then
		mode = "Normal"
		kickSquash(Movement.LandSquash * 1.4)
		if root then
			MovementController.GroundPounded:Fire(root.Position - Vector3.new(0, 3, 0))
		end
		-- kleiner Hüpfer nach dem Aufprall
		task.defer(function()
			if humanoid and grounded and not justLaunched(os.clock()) then
				humanoid.JumpPower = jumpVelocity(Movement.GroundPoundBounce)
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
				setVerticalVelocity(humanoid.JumpPower)
				jumpedSinceGround = true
			end
		end)
	end
end

local function updateHorizontal(dt: number)
	local input = InputController.getMoveVector()
	local sprintHeld = InputController.isHeld("Sprint")
	local accel: number
	local target: Vector3
	if grounded then
		airSpeedCap = planar.Magnitude
		local maxSpeed = (if sprintHeld then Movement.SprintSpeed else Movement.WalkSpeed) * speedScale
		target = input * maxSpeed
		if input.Magnitude < 0.05 then
			accel = Movement.Deceleration
		elseif planar.Magnitude > 1 and target:Dot(planar) < 0 then
			accel = Movement.TurnAcceleration
		elseif planar.Magnitude >= Movement.WalkSpeed * 0.95 and target.Magnitude > planar.Magnitude then
			-- über Gehtempo hinaus wird spürbar angelaufen
			accel = Movement.SprintAcceleration
		else
			accel = Movement.Acceleration
		end
	else
		-- In der Luft bleibt der Schwung vom Absprung (Sprint-Sprünge gehen weiter)
		target = input * math.max(Movement.WalkSpeed, airSpeedCap)
		accel = if input.Magnitude < 0.05 then Movement.AirDeceleration else Movement.AirAcceleration
		-- Weitsprung behält seinen Schwung; Lenken nur zur Seite
		if longJumping and planar.Magnitude > 1 then
			local forward = planar.Unit
			local sideways = input - forward * input:Dot(forward)
			target = forward * Movement.LongJumpSpeed + sideways * Movement.LongJumpSteer
			accel = Movement.AirAcceleration * 0.5
		end
	end
	if mode ~= "Normal" then
		target = Vector3.zero
		accel = math.huge
	end
	planar = moveTowards(planar, target, accel * dt)
	sprinting = grounded and sprintHeld and planar.Magnitude > Movement.WalkSpeed * 1.05
end

-- Figur weich in Laufrichtung drehen (statt sofort umzuspringen)
local function updateFacing(dt: number)
	if not root or mode ~= "Normal" then
		return
	end
	if planar.Magnitude > 2 then
		local desired = math.atan2(-planar.X, -planar.Z)
		local delta = (desired - yaw + math.pi) % (2 * math.pi) - math.pi
		local turn = math.rad(if grounded then Movement.TurnSpeed else Movement.AirTurnSpeed) * dt
		yaw += math.clamp(delta, -turn, turn)
	end
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
end

local function updateVertical(dt: number)
	if not root or not humanoid then
		return
	end
	local vy = root.AssemblyLinearVelocity.Y

	if mode == "PoundHang" then
		modeTime += dt
		flip = math.clamp(modeTime / Movement.GroundPoundHang, 0, 1)
		-- erst ein kleiner Auftrieb, der bis zum Ende des Saltos ausläuft
		vy = Movement.GroundPoundRise * (1 - flip) ^ 2
		if modeTime >= Movement.GroundPoundHang then
			mode = "PoundFall"
			vy = -Movement.GroundPoundSpeed * 0.5
		end
		-- Schwerkraft dieses Frames vorab ausgleichen
		setVerticalVelocity(vy + workspace.Gravity * dt)
		return
	elseif mode == "PoundFall" then
		modeTime += dt
		-- schnell auf volles Tempo; kurz über dem Boden abbremsen, damit die
		-- Figur sauber aufsetzt statt in den Boden zu schlagen und hochzuschnellen
		local speed = Movement.GroundPoundSpeed
			* math.clamp(0.5 + (modeTime - Movement.GroundPoundHang) * 6, 0.5, 1)
		poundParams.FilterDescendantsInstances = { root.Parent :: Instance }
		local feet = humanoid.HipHeight + root.Size.Y / 2
		local hit = workspace:Raycast(
			root.Position,
			Vector3.new(0, -(feet + Movement.GroundPoundBrake), 0),
			poundParams
		)
		if hit then
			local above = math.max(0, hit.Distance - feet)
			speed = math.min(speed, 34 + above / Movement.GroundPoundBrake * (Movement.GroundPoundSpeed - 34))
		end
		setVerticalVelocity(-speed)
		return
	end

	if updraftSpeed and mode == "Normal" then
		-- Pollenstrom: sanft nach oben tragen, danach gleiten
		local target = updraftSpeed :: number
		vy += (target - vy) * math.min(1, 6 * dt)
		vy += workspace.Gravity * dt
		setVerticalVelocity(vy)
		gliding = true
		playerJump = false
		doubleJumpUsed = false
		previousVy = vy
		updraftSpeed = nil
		return
	end

	if not grounded then
		-- Variable Sprunghöhe: früh loslassen kappt den Aufstieg. Jeden Frame
		-- prüfen, weil der Humanoid im ersten Sprung-Frame seinen Impuls setzt.
		if playerJump and vy > 0 and not InputController.isHeld("Jump") then
			vy = math.min(vy, jumpVelocity(Movement.MinJumpHeight))
		end

		local gravity = Movement.Gravity * gravityScale
		if vy < 0 then
			gravity *= if gliding then Movement.DandelionGlideGravity else Movement.FallGravityMultiplier
		elseif math.abs(vy) < Movement.ApexHangThreshold and InputController.isHeld("Jump") then
			gravity *= Movement.ApexHangGravity
		end
		-- Roblox wendet workspace.Gravity selbst an; Differenz hier ausgleichen
		vy += (workspace.Gravity - gravity) * dt
		vy = math.max(vy, -(if gliding then Movement.MaxFallSpeed * 0.25 else Movement.MaxFallSpeed))
		setVerticalVelocity(vy)
	end
	previousVy = vy
end

-- Feder für Squash & Stretch (angewendet vom AnimationController)
local function updateVisuals(dt: number)
	local k = Movement.SquashRecover
	squashVelocity += (-k * k * squash - 2 * k * squashVelocity) * dt
	squash += squashVelocity * dt
end

local function step(dt: number)
	if not enabled or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	-- Der Humanoid würde seinen Sprungimpuls sonst mehrere Frames lang erneuern
	-- und damit das Kürzen kurzer Sprünge aushebeln
	if humanoid.JumpPower > 0 and humanoid:GetState() ~= Enum.HumanoidStateType.Running then
		humanoid.JumpPower = 0
	end
	-- Vom Server versetzt (Spawn, Weltkarte)? Dann dessen Blickrichtung
	-- übernehmen, statt die alte weiterzudrehen, und den Schwung vergessen.
	-- (bei wenigen Bildern pro Sekunde legt ein schneller Fall auch ohne Versetzen viel
	-- Weg in einem Frame zurück: die eigene Geschwindigkeit zählt mit)
	local reach = TELEPORT_DISTANCE + root.AssemblyLinearVelocity.Magnitude * dt * 1.5
	if lastPosition and (root.Position - lastPosition).Magnitude > reach then
		local _, externalYaw = root.CFrame:ToOrientation()
		yaw = externalYaw
		planar = Vector3.zero
		airSpeedCap = 0
	end
	lastPosition = root.Position

	local wasGrounded = grounded
	grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		and (now - lastTakeoff > TAKEOFF_WINDOW or root.AssemblyLinearVelocity.Y < 2)
	if grounded then
		lastGrounded = now
		if not wasGrounded then
			onLanded(-math.min(previousVy, 0))
		end
	end

	updateHorizontal(dt)
	updateFacing(dt)
	tryJump(now)
	updateVertical(dt)

	-- Horizontale Bewegung über den Humanoid (stabil auf Treppen/Plattformen)
	-- Wind schiebt zusätzlich (am Boden und in der Luft); die Figur schaut weiter
	-- in ihre eigene Laufrichtung
	local total = planar + wind
	wind = Vector3.zero
	humanoid.WalkSpeed = total.Magnitude
	humanoid:Move(if total.Magnitude > 0.01 then total.Unit else Vector3.zero, false)

	updateVisuals(dt)
end

local function onCharacter(newCharacter: Model)
	humanoid = newCharacter:WaitForChild("Humanoid") :: Humanoid
	root = newCharacter:WaitForChild("HumanoidRootPart") :: BasePart
	local h = humanoid :: Humanoid
	h.UseJumpPower = true
	h.JumpPower = 0
	h.WalkSpeed = 0
	-- Drehen übernimmt updateFacing (weich statt sofort)
	h.AutoRotate = false
	local _, startYaw = (root :: BasePart).CFrame:ToOrientation()
	yaw = startYaw

	planar = Vector3.zero
	lastPosition = nil
	mode = "Normal"
	grounded = false
	jumpedSinceGround = false
	doubleJumpUsed = false
	squash, squashVelocity = 0, 0
end

-- Externer Abschuss (Sprungpilz, Pusteblume). glide = sanftes Schweben danach.
function MovementController.launch(height: number, glide: boolean?)
	if not humanoid then
		return
	end
	mode = "Normal"
	humanoid.JumpPower = jumpVelocity(height)
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	setVerticalVelocity(humanoid.JumpPower)
	jumpedSinceGround = true
	jumpBufferedAt = -math.huge
	doubleJumpUsed = false
	playerJump = false
	gliding = glide == true
	airSpeedCap = math.max(airSpeedCap, planar.Magnitude)
	lastJumpKind = "Bounce"
	lastJumpTime = os.clock()
	kickSquash(-Movement.JumpStretch * 1.5)
end

-- Schwung von außen übernehmen (z. B. nach dem Loslassen des Leuchtseils): die Figur
-- fliegt mit dieser Geschwindigkeit weiter und darf danach noch einmal springen.
function MovementController.adopt(velocity: Vector3)
	planar = Vector3.new(velocity.X, 0, velocity.Z)
	airSpeedCap = math.max(airSpeedCap, planar.Magnitude)
	mode = "Normal"
	jumpedSinceGround = true
	doubleJumpUsed = false
	playerJump = false
	gliding = false
	longJumping = false
	jumpBufferedAt = -math.huge
	previousVy = velocity.Y
	setVerticalVelocity(velocity.Y)
end

-- Figur versetzen (Levelstart, Respawn): Position und Blickrichtung setzen,
-- allen Schwung und alle Sprung-Zustände löschen. Der Client besitzt die Physik
-- seiner Figur, darum muss das hier passieren und nicht nur auf dem Server.
function MovementController.teleport(cframe: CFrame)
	local _, newYaw = cframe:ToOrientation()
	yaw = newYaw
	planar = Vector3.zero
	mode = "Normal"
	modeTime = 0
	flip = 0
	jumpBufferedAt = -math.huge
	jumpedSinceGround = false
	doubleJumpUsed = false
	playerJump = false
	longJumping = false
	gliding = false
	airSpeedCap = 0
	previousVy = 0
	updraftSpeed = nil
	squash, squashVelocity = 0, 0
	lastJumpKind = nil
	-- als "am Boden" starten, damit die Landung nicht als Aufprall zählt
	grounded = true
	lastGrounded = os.clock()
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = CFrame.new(cframe.Position) * CFrame.Angles(0, yaw, 0)
	end
	if humanoid then
		humanoid.JumpPower = 0
		humanoid.WalkSpeed = 0
		humanoid:Move(Vector3.zero, false)
		humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
end

-- Pollenstrom: jeden Frame aufrufen, solange der Spieler in der Strömung ist
function MovementController.setUpdraft(speed: number)
	updraftSpeed = speed
end

-- Fähigkeiten ein-/ausschalten (Teil-Update), z. B. in der Lobby
function MovementController.setAbilities(partial: { [string]: boolean })
	for key, value in partial do
		(abilities :: any)[key] = value
	end
end

-- Schwerkraft der Spielfigur skalieren (Himmelsriss "Halbe Schwerkraft"): 1 = normal.
-- Der Absprung bleibt gleich stark, Sprünge tragen also höher und weiter.
function MovementController.setGravityScale(scale: number)
	gravityScale = math.clamp(scale, 0.2, 2)
end

-- Windzone: jeden Frame aufrufen, solange der Spieler im Wind steht
-- Lauftempo zeitweise ändern (1 = normal): Tempo-Schub oder Last in der Arena
function MovementController.setSpeedScale(scale: number)
	speedScale = math.clamp(scale, 0.4, 1.8)
end

function MovementController.setWind(velocity: Vector3)
	wind = Vector3.new(velocity.X, 0, velocity.Z)
end

function MovementController.setEnabled(value: boolean)
	enabled = value
	if not value and humanoid then
		planar = Vector3.zero
		humanoid.WalkSpeed = 0
		humanoid:Move(Vector3.zero, false)
	end
end

function MovementController.getPlanarVelocity(): Vector3
	return planar
end

-- Stampfen (Hängen oder Fallen) – besiegt Gegner auch von schräg oben
function MovementController.isPounding(): boolean
	return mode ~= "Normal"
end

function MovementController.isGrounded(): boolean
	return grounded
end

function MovementController.isSprinting(): boolean
	return sprinting
end

-- Momentaufnahme für Animationen und Effekte
function MovementController.getAnimationState(): AnimationState
	return {
		grounded = grounded,
		speed = planar.Magnitude,
		verticalSpeed = if root then root.AssemblyLinearVelocity.Y else 0,
		sprinting = sprinting,
		mode = mode,
		longJumping = longJumping,
		gliding = gliding,
		lastJumpKind = lastJumpKind,
		lastJumpTime = lastJumpTime,
		squash = squash,
		-- Salto weich an- und auslaufen lassen (statt gleichmäßig durchzudrehen)
		poundFlip = if mode == "PoundHang" then -360 * (flip * flip * (3 - 2 * flip)) else 0,
	}
end

function MovementController.start()
	InputController.Pressed:Connect(function(action)
		if not enabled then
			return
		end
		if action == "Jump" then
			jumpBufferedAt = os.clock()
		elseif
			action == "Action"
			and abilities.GroundPound
			and not grounded
			and mode == "Normal"
			and root
		then
			startGroundPound()
		end
	end)

	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)

	-- Nach dem ControlModule (Input-Priorität) laufen, damit unser Move gilt
	RunService:BindToRenderStep("SF_Movement", Enum.RenderPriority.Input.Value + 1, step)
end

return MovementController
