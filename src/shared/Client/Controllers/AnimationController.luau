--!strict
-- Eigene, prozedurale Körperanimationen statt der Roblox-Standards.
-- Jede Pose wird pro Frame aus dem Bewegungszustand berechnet (Tempo, Sprint,
-- Sprungart, Fallen …) und weich überblendet. Dadurch passt die Animation
-- immer exakt zum Tempo – ohne hochgeladene Animations-Assets.
--
-- Gelenke: R15-Gelenke über ihre Transform-Eigenschaft – klassische Motor6Ds
-- und die neueren AnimationConstraints. Squash & Stretch und den Stampf-Salto
-- liefert der MovementController im Zustand, sie landen im Wurzelgelenk.
-- Achsen (Gelenkraum): X+ = Glied nach vorne schwingen, Z+ = rechter Arm
-- nach außen (links umgekehrt), X- an Hüfte/Taille = nach vorne lehnen.
--
-- Signal Footstep(Fuß, Sprint) feuert beim Aufsetzen jedes Fußes (für Staub).
--
-- Animiert wird jede angemeldete Figur ("Rig"):
--   * die eigene Spielfigur – Zustand kommt vom MovementController
--   * die Figuren anderer Spieler – Zustand wird aus ihrer Bewegung abgelesen
--     (Tempo, Boden, Steigen/Fallen). Die Standardanimationen sind bei allen
--     abgeschaltet, sonst würden andere nur starr gleiten.
--   * Kopien der Spielfigur in Cutscenes (attach mit idleState)
-- Reitet eine Figur (Besenflug im Laternental), setzt setRide eine Reithaltung: rittlings,
-- Hände am Stiel, in die Kurve gelegt, Beine baumeln im Fahrtwind, ein Treffer wirft sie zurück.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Movement = require(Shared.Config.Movement)
local Signal = require(Shared.Util.Signal)

local MovementController = require(script.Parent.MovementController)

type Pose = { [string]: Vector3 } -- Grad (x, y, z) pro Gelenk

-- Reitzustand (setRide): der Aufrufer ändert die Felder jeden Frame
export type Ride = {
	bank: number, -- -1 … 1: lenkt links … rechts (legt sich hinein)
	climb: number, -- -1 … 1: sinkt … steigt
	bump: number, -- 1 … 0: gerade getroffen (wirft sich zurück)
}

local AnimationController = {}

AnimationController.Footstep = Signal.new() :: Signal.Signal<"Left" | "Right", boolean>

local JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftWrist",
	"RightWrist",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
}

-- Weg (Studs) für einen vollen Schrittzyklus (zwei Schritte). Beim Gehen wächst
-- er mit dem Tempo von SLOW_STRIDE auf WALK_STRIDE: langsame Schritte sind kurz,
-- im vollen Gehtempo greift die Figur weit aus statt zu trippeln.
local SLOW_STRIDE = 5.5
local WALK_STRIDE = 11.5
local SPRINT_STRIDE = 10 -- kürzer = schnellere Schritte (wirbelnde Beine)
local FLIP_TIME = 0.42 -- Dauer des Saltos beim Doppelsprung
local LAND_TIME = 0.2
local BLEND_SHARPNESS = 16

local player = Players.LocalPlayer

type State = MovementController.AnimationState

type Rig = {
	character: Model,
	getState: () -> State?,
	isLocal: boolean,
	-- Motor6D oder AnimationConstraint (beide haben .Transform)
	motors: { [string]: any },
	current: { [string]: Vector3 },
	rootOffset: Vector3,
	phase: number,
	lastStep: number,
	idleTime: number,
	landTimer: number,
	wasGrounded: boolean,
	connections: { RBXScriptConnection },
}

local rigs: { [Model]: Rig } = {}
local rides: { [Model]: Ride } = {}

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Pose b mit Gewicht w über Pose a legen
local function mix(a: Pose, b: Pose, w: number): Pose
	if w <= 0 then
		return a
	elseif w >= 1 then
		return b
	end
	local out: Pose = {}
	for _, name in JOINTS do
		local va = a[name] or Vector3.zero
		local vb = b[name] or Vector3.zero
		out[name] = va:Lerp(vb, w)
	end
	return out
end

-- Gespiegelte Paare bequem setzen (rechts wie angegeben, links mit gespiegeltem Y/Z)
local function pair(pose: Pose, joint: string, right: Vector3, left: Vector3?)
	pose["Right" .. joint] = right
	pose["Left" .. joint] = left or Vector3.new(right.X, -right.Y, -right.Z)
end

---------------------------------------------------------------------------
-- Posen
---------------------------------------------------------------------------

local function idlePose(t: number, idleTime: number): (Pose, Vector3)
	local breathe = math.sin(t * 2.1)
	-- gelegentliches Umschauen nach einer Weile Stillstand
	local look = if idleTime > 4 then math.sin(t * 0.55) * 18 * smooth((idleTime - 4) / 2) else 0
	local pose: Pose = {
		Root = Vector3.new(0, 0, math.sin(t * 0.9) * 1.2),
		Waist = Vector3.new(-1 + breathe * 1.4, look * 0.3, 0),
		Neck = Vector3.new(-breathe * 1.2, look, 0),
	}
	pair(pose, "Shoulder", Vector3.new(3, 0, 9 + breathe * 2))
	pair(pose, "Elbow", Vector3.new(14 + breathe, 0, 0))
	pair(pose, "Hip", Vector3.new(0, 0, 3))
	pair(pose, "Knee", Vector3.new(-4, 0, 0))
	return pose, Vector3.new(0, breathe * 0.04, 0)
end

-- Gehen: federnder Cartoon-Lauf. Das Gehtempo ist flott (Config.Movement.WalkSpeed),
-- kleine Pendelschritte sähen dabei nach Trippeln und Rutschen aus. Deshalb ein
-- richtiger Laufschritt: weit ausgreifende Beine, das hintere Bein klappt beim
-- Vorschwingen hoch, die Arme sind angewinkelt und pumpen mit, der Körper federt
-- in der Flugphase nach oben. amount (0..1) skaliert alles herunter, wenn die
-- Figur langsam geht (Anlaufen, halb gedrückter Stick).
local function walkPose(p: number, amount: number): (Pose, Vector3)
	local s = math.sin(p)
	local c = math.cos(p)
	local a = amount
	-- Knie: hochklappen, während das Bein nach vorne schwingt; im Stand leicht federn
	local function knee(swing: number): number
		return -(12 + 82 * a * math.max(0, swing) ^ 0.8 + 10 * a * math.max(0, -swing))
	end
	local pose: Pose = {
		Root = Vector3.new(-(3 + 7 * a), -s * 9 * a, s * 2.5 * a),
		Waist = Vector3.new(-2, s * 15 * a, 0),
		Neck = Vector3.new(4 + 4 * a, -s * 7 * a, 0),
		RightHip = Vector3.new(-46 * a * s + 4, 0, 2),
		LeftHip = Vector3.new(46 * a * s + 4, 0, -2),
		RightKnee = Vector3.new(knee(-c), 0, 0),
		LeftKnee = Vector3.new(knee(c), 0, 0),
		-- Fuß: beim Abdrücken gestreckt, beim Aufsetzen angezogen
		RightAnkle = Vector3.new(20 * a * math.max(0, s) - 10 * a * math.max(0, -s), 0, 0),
		LeftAnkle = Vector3.new(20 * a * math.max(0, -s) - 10 * a * math.max(0, s), 0, 0),
		-- Arme angewinkelt, gegengleich zu den Beinen, leicht vor den Körper
		RightShoulder = Vector3.new(44 * a * s - 6, 0, 9),
		LeftShoulder = Vector3.new(-44 * a * s - 6, 0, -9),
		RightElbow = Vector3.new(30 + 44 * a + 18 * a * math.max(0, s), 0, 0),
		LeftElbow = Vector3.new(30 + 44 * a + 18 * a * math.max(0, -s), 0, 0),
		RightWrist = Vector3.new(-8 * a, 0, 0),
		LeftWrist = Vector3.new(-8 * a, 0, 0),
	}
	-- Flugphase: am höchsten, wenn die Beine am weitesten auseinander sind
	return pose, Vector3.new(0, (-math.cos(2 * p) * 0.2 - 0.08) * a, 0)
end

-- Sprinten: eigener "Sternen-Dash" – Körper weit nach vorne gelegt, Arme nach
-- hinten gestreckt und leicht abgespreizt, Beine wirbeln mit hohen Knien
local function sprintPose(p: number): (Pose, Vector3)
	local s = math.sin(p)
	local c = math.cos(p)
	local flutter = math.sin(p * 2) * 5
	local pose: Pose = {
		Root = Vector3.new(-26, -s * 3, s * 2),
		Waist = Vector3.new(-10, s * 5, 0),
		Neck = Vector3.new(30, 0, 0),
		RightHip = Vector3.new(-62 * s + 10, 0, 3),
		LeftHip = Vector3.new(62 * s + 10, 0, -3),
		RightKnee = Vector3.new(-(18 + 105 * math.max(0, -c)), 0, 0),
		LeftKnee = Vector3.new(-(18 + 105 * math.max(0, c)), 0, 0),
		RightAnkle = Vector3.new(22 * math.max(0, s), 0, 0),
		LeftAnkle = Vector3.new(22 * math.max(0, -s), 0, 0),
		-- Arme nach hinten (X negativ) und etwas nach außen, flattern leicht
		RightShoulder = Vector3.new(-72 + flutter, 0, 26 + flutter * 0.6),
		LeftShoulder = Vector3.new(-72 - flutter, 0, -26 + flutter * 0.6),
		RightElbow = Vector3.new(8, 0, 0),
		LeftElbow = Vector3.new(8, 0, 0),
		RightWrist = Vector3.new(-20, 0, 0),
		LeftWrist = Vector3.new(-20, 0, 0),
	}
	return pose, Vector3.new(0, math.cos(2 * p) * 0.3 - 0.25, 0)
end

-- Gehen und Sprinten überblenden; sprint = 0..1, amount = Schrittgröße beim Gehen
local function runPose(p: number, sprint: number, amount: number): (Pose, Vector3)
	local walk, walkOffset = walkPose(p, amount)
	if sprint <= 0 then
		return walk, walkOffset
	end
	local dash, dashOffset = sprintPose(p)
	return mix(walk, dash, sprint), walkOffset:Lerp(dashOffset, sprint)
end

local function jumpPose(t: number): Pose
	-- klassischer Sprung: rechter Arm nach oben, linkes Knie hoch
	local pose: Pose = {
		Root = Vector3.new(4, 0, 0),
		Waist = Vector3.new(5, 0, -3),
		Neck = Vector3.new(6, 0, 0),
		RightShoulder = Vector3.new(160, 0, 12),
		LeftShoulder = Vector3.new(-30, 0, -24),
		RightElbow = Vector3.new(10, 0, 0),
		LeftElbow = Vector3.new(30, 0, 0),
		LeftHip = Vector3.new(62, 0, -4),
		LeftKnee = Vector3.new(-88, 0, 0),
		RightHip = Vector3.new(-18, 0, 4),
		RightKnee = Vector3.new(-42, 0, 0),
		LeftAnkle = Vector3.new(-10, 0, 0),
		RightAnkle = Vector3.new(20, 0, 0),
	}
	pose.RightShoulder += Vector3.new(math.sin(t * 9) * 4, 0, 0)
	return pose
end

local function tuckPose(): Pose
	local pose: Pose = {
		Waist = Vector3.new(-28, 0, 0),
		Neck = Vector3.new(-12, 0, 0),
	}
	pair(pose, "Shoulder", Vector3.new(55, 0, 28))
	pair(pose, "Elbow", Vector3.new(95, 0, 0))
	pair(pose, "Hip", Vector3.new(100, 0, 8))
	pair(pose, "Knee", Vector3.new(-125, 0, 0))
	pair(pose, "Ankle", Vector3.new(-20, 0, 0))
	return pose
end

local function longJumpPose(t: number): Pose
	-- Hechtsprung: Körper flach nach vorne, Arme voraus, Beine gestreckt
	local pose: Pose = {
		Root = Vector3.new(-62, 0, 0),
		Waist = Vector3.new(-6, 0, 0),
		Neck = Vector3.new(48, 0, 0),
	}
	pair(pose, "Shoulder", Vector3.new(172 + math.sin(t * 10) * 3, 0, 14))
	pair(pose, "Elbow", Vector3.new(6, 0, 0))
	pose.RightHip = Vector3.new(-14, 0, 4)
	pose.LeftHip = Vector3.new(-6, 0, -4)
	pair(pose, "Knee", Vector3.new(-18, 0, 0))
	pair(pose, "Ankle", Vector3.new(30, 0, 0))
	return pose
end

local function fallPose(t: number): Pose
	-- Arme schräg nach oben, leichtes Rudern, Blick nach unten
	local wobble = math.sin(t * 7)
	local pose: Pose = {
		Waist = Vector3.new(5, 0, wobble * 2),
		Neck = Vector3.new(-10, 0, 0),
		RightShoulder = Vector3.new(30 + wobble * 10, 0, 72),
		LeftShoulder = Vector3.new(30 - wobble * 10, 0, -72),
		RightHip = Vector3.new(-12, 0, 6),
		LeftHip = Vector3.new(20, 0, -6),
		RightKnee = Vector3.new(-38, 0, 0),
		LeftKnee = Vector3.new(-26, 0, 0),
	}
	pair(pose, "Elbow", Vector3.new(28, 0, 0))
	return pose
end

local function glidePose(t: number): Pose
	-- Pusteblume: Arme weit ausgebreitet, Beine baumeln
	local sway = math.sin(t * 2.4)
	local pose: Pose = {
		Root = Vector3.new(0, 0, sway * 6),
		Waist = Vector3.new(4, 0, 0),
		Neck = Vector3.new(4, sway * 8, 0),
		RightHip = Vector3.new(8 + sway * 8, 0, 6),
		LeftHip = Vector3.new(8 - sway * 8, 0, -6),
	}
	pair(pose, "Shoulder", Vector3.new(4, 0, 88))
	pair(pose, "Elbow", Vector3.new(8, 0, 0))
	pair(pose, "Knee", Vector3.new(-24, 0, 0))
	return pose
end

local function bouncePose(t: number): Pose
	-- Sternform beim Hochschießen vom Pilz
	local pose: Pose = {
		Waist = Vector3.new(6, 0, 0),
		Neck = Vector3.new(10, 0, 0),
	}
	pair(pose, "Shoulder", Vector3.new(160 + math.sin(t * 12) * 5, 0, 28))
	pair(pose, "Elbow", Vector3.new(8, 0, 0))
	pair(pose, "Hip", Vector3.new(4, 0, 18))
	pair(pose, "Knee", Vector3.new(-12, 0, 0))
	return pose
end

local function poundFallPose(): Pose
	-- Sturz: Beine gestreckt nach unten, Arme hoch
	local pose: Pose = {
		Waist = Vector3.new(0, 0, 0),
		Neck = Vector3.new(-18, 0, 0),
	}
	pair(pose, "Shoulder", Vector3.new(168, 0, 22))
	pair(pose, "Elbow", Vector3.new(10, 0, 0))
	pair(pose, "Hip", Vector3.new(0, 0, 3))
	pair(pose, "Knee", Vector3.new(0, 0, 0))
	pair(pose, "Ankle", Vector3.new(25, 0, 0))
	return pose
end

-- Rittlings auf dem Besen: Oberkörper im Wind nach vorn, beide Hände am Stiel, die Beine
-- umklammern ihn und baumeln im Fahrtwind; in Kurven legt sich der Körper hinein, der Kopf
-- bleibt beim Horizont
local function ridePose(t: number, ride: Ride): (Pose, Vector3)
	local b, c, k = ride.bank, ride.climb, ride.bump
	local flutter = math.sin(t * 3.4)
	local flutter2 = math.sin(t * 3.4 + 1.9)
	local breathe = math.sin(t * 2.1)
	local pose: Pose = {
		Root = Vector3.new(-20 + c * 7 + k * 26, b * 6, -b * 9),
		Waist = Vector3.new(-6 + breathe * 1.5 + k * 10, -b * 10, -b * 5),
		Neck = Vector3.new(22 - c * 8 - k * 18, -b * 10, b * 12),
		-- Hände vorn am Stiel; ein Treffer reißt die Arme hoch
		RightShoulder = Vector3.new(30 + k * 90 + b * 6, 0, -6 + k * 56),
		LeftShoulder = Vector3.new(30 + k * 90 - b * 6, 0, 6 - k * 56),
		RightElbow = Vector3.new(14 - k * 8, 0, 0),
		LeftElbow = Vector3.new(14 - k * 8, 0, 0),
		RightWrist = Vector3.new(-18, 0, 0),
		LeftWrist = Vector3.new(-18, 0, 0),
		-- rittlings: Oberschenkel nach vorn und gespreizt, das kurveninnere Bein zieht an
		RightHip = Vector3.new(48 + flutter * 3 + math.max(0, b) * 12, 0, 20 + k * 10),
		LeftHip = Vector3.new(48 + flutter2 * 3 + math.max(0, -b) * 12, 0, -20 - k * 10),
		RightKnee = Vector3.new(-72 + flutter * 9 - k * 20, 0, 0),
		LeftKnee = Vector3.new(-72 + flutter2 * 9 - k * 20, 0, 0),
		RightAnkle = Vector3.new(26 + flutter * 6, 0, 0),
		LeftAnkle = Vector3.new(26 + flutter2 * 6, 0, 0),
	}
	return pose, Vector3.new(0, -0.15 + breathe * 0.03, 0)
end

local function landPose(): Pose
	local pose: Pose = {
		Root = Vector3.new(-8, 0, 0),
		Waist = Vector3.new(-14, 0, 0),
		Neck = Vector3.new(10, 0, 0),
	}
	pair(pose, "Shoulder", Vector3.new(-12, 0, 30))
	pair(pose, "Elbow", Vector3.new(30, 0, 0))
	pair(pose, "Hip", Vector3.new(42, 0, 6))
	pair(pose, "Knee", Vector3.new(-62, 0, 0))
	pair(pose, "Ankle", Vector3.new(20, 0, 0))
	return pose
end

---------------------------------------------------------------------------
-- Ablauf pro Frame
---------------------------------------------------------------------------

local function targetPose(rig: Rig, state: State, now: number, dt: number): (Pose, Vector3, number)
	local ride = rides[rig.character]
	if ride then
		local pose, offset = ridePose(now, ride)
		return pose, offset, 0
	end
	local sinceJump = now - state.lastJumpTime
	local flipAngle = 0

	if state.mode == "PoundHang" then
		return tuckPose(), Vector3.zero, 0
	elseif state.mode == "PoundFall" then
		return poundFallPose(), Vector3.zero, 0
	end

	if state.grounded then
		local speed = state.speed
		local moving = smooth(speed / 6)
		-- Dash-Pose erst oberhalb des Gehtempos, voll kurz vor dem Sprint-Tempo
		local sprintFrom = Movement.WalkSpeed * 1.03
		local sprint = smooth((speed - sprintFrom) / (Movement.SprintSpeed * 0.94 - sprintFrom))

		-- Schrittgröße beim Gehen: klein beim Anlaufen, voll im Gehtempo
		local amount = math.clamp(speed / Movement.WalkSpeed, 0.3, 1)
		-- Schrittzyklus läuft mit dem zurückgelegten Weg
		local stride =
			lerp(lerp(SLOW_STRIDE, WALK_STRIDE, smooth((amount - 0.3) / 0.7)), SPRINT_STRIDE, sprint)
		rig.phase += speed / stride * 2 * math.pi * dt
		local phase = rig.phase
		-- Aufsetzen eines Fußes: Bein ganz vorne (sin = ±1)
		local step = math.floor((phase - math.pi / 2) / math.pi)
		if step ~= rig.lastStep then
			rig.lastStep = step
			if moving > 0.5 and rig.isLocal then
				AnimationController.Footstep:Fire(if step % 2 == 0 then "Left" else "Right", state.sprinting)
			end
		end

		if speed < 0.5 then
			rig.idleTime += dt
		else
			rig.idleTime = 0
		end
		local landTimer = rig.landTimer

		local idle, idleOffset = idlePose(now, rig.idleTime)
		local run, runOffset = runPose(phase, sprint, amount)
		local pose = mix(idle, run, moving)
		local offset = idleOffset:Lerp(runOffset, moving)
		if landTimer > 0 then
			pose = mix(pose, landPose(), smooth(landTimer / LAND_TIME) * 0.85)
			offset -= Vector3.new(0, 0.35 * landTimer / LAND_TIME, 0)
		end
		return pose, offset, 0
	end

	rig.idleTime = 0
	local kind = state.lastJumpKind
	if state.longJumping then
		return longJumpPose(now), Vector3.zero, 0
	elseif state.gliding then
		return glidePose(now), Vector3.zero, 0
	elseif kind == "Double" and sinceJump < FLIP_TIME then
		-- Salto vorwärts in der Hocke
		flipAngle = -360 * smooth(sinceJump / FLIP_TIME)
		return tuckPose(), Vector3.zero, flipAngle
	elseif kind == "Bounce" and state.verticalSpeed > 0 then
		return bouncePose(now), Vector3.zero, 0
	elseif state.verticalSpeed > 4 then
		return jumpPose(now), Vector3.zero, 0
	end
	-- vom Sprung ins Fallen weich übergehen
	local fallAmount = smooth(-state.verticalSpeed / 25)
	return mix(jumpPose(now), fallPose(now), fallAmount), Vector3.zero, 0
end

local function animate(rig: Rig, now: number, dt: number)
	local state = rig.getState()
	if not state then
		return
	end

	if state.grounded and not rig.wasGrounded and state.mode == "Normal" then
		rig.landTimer = LAND_TIME
	end
	rig.wasGrounded = state.grounded
	rig.landTimer = math.max(0, rig.landTimer - dt)

	local pose, offset, flipAngle = targetPose(rig, state, now, dt)
	local alpha = 1 - math.exp(-BLEND_SHARPNESS * dt)
	rig.rootOffset = rig.rootOffset:Lerp(offset, alpha)

	local current = rig.current
	for _, name in JOINTS do
		local motor = rig.motors[name]
		if motor then
			local target = pose[name] or Vector3.zero
			local value = (current[name] or Vector3.zero):Lerp(target, alpha)
			current[name] = value
			local rotation = CFrame.Angles(math.rad(value.X), math.rad(value.Y), math.rad(value.Z))
			if name == "Root" then
				-- Salto und Squash direkt (nicht geglättet), Wippen als Verschiebung
				local spin = if rides[rig.character] then 0 else flipAngle + state.poundFlip
				motor.Transform = CFrame.new(rig.rootOffset - Vector3.new(0, state.squash, 0))
					* CFrame.Angles(math.rad(spin), 0, 0)
					* rotation
			else
				motor.Transform = rotation
			end
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for character, rig in rigs do
		if character.Parent then
			animate(rig, now, dt)
		elseif Players:GetPlayerFromCharacter(character) == nil then
			-- (die aktuelle Figur eines Spielers bleibt angemeldet: Streaming hängt sie nur
			-- vorübergehend ab und später ohne CharacterAdded wieder ein)
			AnimationController.detach(character)
		end
	end
end

---------------------------------------------------------------------------
-- Figuren an- und abmelden
---------------------------------------------------------------------------

local function isJoint(instance: Instance): boolean
	return (instance:IsA("Motor6D") or instance:IsA("AnimationConstraint"))
		and table.find(JOINTS, instance.Name) ~= nil
end

-- Reithaltung an (Zustand, den der Aufrufer jeden Frame ändert) oder aus (nil)
function AnimationController.setRide(character: Model, ride: Ride?)
	rides[character] = ride
end

function AnimationController.detach(character: Model)
	rides[character] = nil
	local rig = rigs[character]
	if rig then
		rigs[character] = nil
		for _, connection in rig.connections do
			connection:Disconnect()
		end
	end
end

-- Meldet eine Figur an. getState liefert pro Frame ihren Bewegungszustand
-- (nil = diesen Frame nicht animieren). R6-Figuren behalten die Standard-Haltung.
function AnimationController.attach(character: Model, getState: () -> State?, isLocal: boolean?)
	AnimationController.detach(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local rig: Rig = {
		character = character,
		getState = getState,
		isLocal = isLocal == true,
		motors = {},
		current = {},
		rootOffset = Vector3.zero,
		phase = 0,
		lastStep = 0,
		idleTime = 0,
		landTimer = 0,
		wasGrounded = true,
		connections = {},
	}
	for _, descendant in character:GetDescendants() do
		if isJoint(descendant) then
			rig.motors[descendant.Name] = descendant
		end
	end
	-- Gelenke können nachkommen (Aussehen lädt, Streaming)
	table.insert(
		rig.connections,
		character.DescendantAdded:Connect(function(descendant)
			if isJoint(descendant) then
				rig.motors[descendant.Name] = descendant
			end
		end)
	)
	-- zerstört (Spieler gegangen, Szene vorbei): abmelden
	table.insert(
		rig.connections,
		character.Destroying:Connect(function()
			AnimationController.detach(character)
		end)
	)
	rigs[character] = rig
end

-- Zustand "steht ruhig da" – für Figuren-Kopien in Cutscenes
local IDLE: State = table.freeze({
	grounded = true,
	speed = 0,
	verticalSpeed = 0,
	sprinting = false,
	mode = "Normal" :: MovementController.Mode,
	longJumping = false,
	gliding = false,
	lastJumpKind = nil,
	lastJumpTime = -math.huge,
	squash = 0,
	poundFlip = 0,
})

function AnimationController.idleState(): State
	return IDLE
end

-- Roblox-Standardanimationen der eigenen Figur abschalten (das wirkt auch für
-- alle anderen Spieler, weil abgespielte Animationen sonst repliziert würden)
local function silenceDefaults(character: Model, humanoid: Humanoid)
	local animate = character:WaitForChild("Animate", 5)
	if animate then
		animate:Destroy()
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0)
		end
		animator.AnimationPlayed:Connect(function(track)
			track:Stop(0)
		end)
	end
end

local function onLocalCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
	if not humanoid then
		return
	end
	silenceDefaults(character, humanoid)
	AnimationController.attach(character, MovementController.getAnimationState, true)
end

-- Bewegungszustand einer fremden Figur aus dem ablesen, was man von ihr sieht
local function observer(character: Model, humanoid: Humanoid, root: BasePart): () -> State?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local lastJumpTime = -math.huge
	local wasGrounded = true
	return function(): State?
		if not root.Parent or humanoid.Health <= 0 then
			return nil
		end
		local velocity = root.AssemblyLinearVelocity
		local reach = humanoid.HipHeight + root.Size.Y / 2 + 1.2
		-- Treppen und Rampen lassen die Figur auch steigen: erst ein echter
		-- Absprung ist schneller als das
		local grounded = velocity.Y < 26
			and workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params) ~= nil
		if wasGrounded and not grounded and velocity.Y > 26 then
			lastJumpTime = os.clock()
		end
		wasGrounded = grounded
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		return {
			grounded = grounded,
			speed = speed,
			verticalSpeed = velocity.Y,
			sprinting = grounded and speed > Movement.WalkSpeed * 1.05,
			mode = "Normal" :: MovementController.Mode,
			longJumping = false,
			gliding = false,
			lastJumpKind = "Jump",
			lastJumpTime = lastJumpTime,
			squash = 0,
			poundFlip = 0,
		}
	end
end

local function onOtherCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if humanoid and root and character.Parent then
		AnimationController.attach(character, observer(character, humanoid, root), false)
	end
end

local function onOtherPlayer(other: Player)
	if other == player then
		return
	end
	if other.Character then
		task.spawn(onOtherCharacter, other.Character)
	end
	other.CharacterAdded:Connect(onOtherCharacter)
end

function AnimationController.start()
	if player.Character then
		task.spawn(onLocalCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onLocalCharacter)
	for _, other in Players:GetPlayers() do
		onOtherPlayer(other)
	end
	Players.PlayerAdded:Connect(onOtherPlayer)
	-- Nach dem Animator-Schritt setzen, damit nichts unsere Werte überschreibt
	RunService.PreSimulation:Connect(step)
end

return AnimationController
