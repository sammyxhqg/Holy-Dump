--!strict
-- Schüchterling (Tag ShyGhost): ein kleines Gespenst. Solange die Kamera wegschaut, schwebt
-- es näher; schaut man hin, erstarrt es und hält sich die Hände vors Gesicht. Berührung =
-- getroffen. Im Licht der eigenen Laterne flieht es und verblasst ein paar Sekunden.
-- Jeder Client spielt seine eigenen Schüchterlinge (sie verfolgen nur die eigene Figur).
-- Bewegung wie ein Bettlaken im Wind: fährt weich an und bremst weich, neigt sich in die
-- Flugrichtung und pendelt nach; beim Verfolgen schaukelt er kichernd hin und her. Wird er
-- angeschaut, zuckt er zurück, schlägt die Hände vors Gesicht (federnd) und zittert – und
-- linst ab und zu zwischen den Fingern hindurch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local HollowMechanics = require(Shared.Config.HollowMechanics)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Shy
local LightRadius = HollowMechanics.Lantern.LightRadius
local LOOK_COS = math.cos(math.rad(Config.LookAngle))
-- Hände vor dem Gesicht: das Attribut Cover am Modell ist die Stelle im Modell (Platzhalter des
-- Baukastens); ohne Attribut rücken die Hände um diesen Versatz aus der Ruhelage vor die Augen
-- (build_hollow_characters.py SHY_COVER – ein Versatz, keine feste Stelle)
local COVER_DEFAULT = Vector3.new(0, 0.74, -0.12) -- Shyling (build_hollow_characters.py): vor die Augen

type GhostState = "Idle" | "Chase" | "Shy" | "Flee" | "Return"
type Ghost = {
	model: Model,
	home: CFrame,
	position: Vector3,
	yaw: number,
	state: GhostState,
	fleeUntil: number,
	range: number,
	speed: number,
	hands: BasePart?,
	handsRest: CFrame, -- relativ zum Pivot
	handsCover: CFrame,
	cover: number, -- 0 = Hände unten, 1 = vor dem Gesicht
	coverSpeed: number, -- (Feder der Hände)
	fade: number, -- 0 = sichtbar, 1 = verblasst
	velocity: Vector3, -- geglättet (weich anfahren und bremsen)
	tilt: Vector2, -- Neigung (x = vor, y = seitlich, Bogenmaß), federt nach
	tiltSpeed: Vector2,
	flinch: number, -- Zurückzucken beim Entdecktwerden (1 -> 0)
	shySince: number,
	parts: { BasePart },
	lastGiggle: number,
	phase: number,
}

local Ghosts = {}

local ghosts: { [Instance]: Ghost } = {}

local function damp(current: number, target: number, sharpness: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-sharpness * dt))
end

function Ghosts.add(instance: Instance)
	if not instance:IsA("Model") or ghosts[instance] then
		return
	end
	local home = instance:GetAttribute("HwHome")
	if typeof(home) ~= "CFrame" then
		home = instance:GetPivot()
		instance:SetAttribute("HwHome", home)
	end
	local pivot = home :: CFrame
	local hands = instance:FindFirstChild("ShylingHands", true) or instance:FindFirstChild("Hands", true)
	local handsPart = if hands and hands:IsA("BasePart") then hands else nil
	local rest = if handsPart then pivot:ToObjectSpace(handsPart.CFrame) else CFrame.identity
	local cover = instance:GetAttribute("Cover")
	local handsCover = if typeof(cover) == "Vector3"
		then CFrame.new(cover) * rest.Rotation
		else rest + COVER_DEFAULT
	local parts = {}
	for _, part in Common.parts(instance) do
		Common.base(part)
		part.CanCollide = false
		part.CanTouch = false
		table.insert(parts, part)
	end
	local _, yaw = pivot:ToOrientation()
	ghosts[instance] = {
		model = instance,
		home = pivot,
		position = pivot.Position,
		yaw = yaw,
		state = "Idle",
		fleeUntil = 0,
		range = Common.attr(instance, "Range", Config.Range),
		speed = Common.attr(instance, "Speed", Config.Speed),
		hands = handsPart,
		handsRest = rest,
		handsCover = handsCover,
		cover = 0,
		coverSpeed = 0,
		fade = 0,
		velocity = Vector3.zero,
		tilt = Vector2.zero,
		tiltSpeed = Vector2.zero,
		flinch = 0,
		shySince = 0,
		parts = parts,
		lastGiggle = 0,
		phase = (pivot.Position.X * 0.37 + pivot.Position.Z * 0.11) % (math.pi * 2),
	}
end

function Ghosts.remove(instance: Instance)
	ghosts[instance] = nil
end

function Ghosts.clear()
	table.clear(ghosts)
end

local function setFade(ghost: Ghost, fade: number)
	if math.abs(fade - ghost.fade) < 0.01 then
		return
	end
	ghost.fade = fade
	for _, part in ghost.parts do
		part.Transparency = math.min(1, Common.base(part) + (1 - Common.base(part)) * fade)
	end
end

-- Alle zurück an ihren Platz (Wiedereinstieg)
function Ghosts.reset()
	for _, ghost in ghosts do
		ghost.state = "Idle"
		ghost.position = ghost.home.Position
		ghost.cover = 0
		setFade(ghost, 0)
	end
end

function Ghosts.update(frame: Common.Frame)
	local dt, clock = frame.dt, frame.clock
	local camera = frame.camera
	local look = camera.LookVector
	for _, ghost in ghosts do
		if not ghost.model.Parent then
			continue
		end
		local home = ghost.home.Position
		local toPlayer = frame.position - ghost.position
		local distance = toPlayer.Magnitude
		local active = frame.alive and frame.root ~= nil and (frame.position - home).Magnitude < ghost.range
		-- weit weg und in Ruhe: nicht jeden Frame bewegen
		if not active and ghost.state == "Idle" and (ghost.position - camera.Position).Magnitude > 220 then
			continue
		end

		-- Licht der eigenen Laterne: fliehen
		if
			active
			and frame.lit
			and ghost.state ~= "Flee"
			and ((frame.light - ghost.position).Magnitude < LightRadius * 0.8 or distance < LightRadius * 0.8)
		then
			ghost.state = "Flee"
			ghost.fleeUntil = clock + Config.FleeTime
			AudioController.playAt("HwGhostFlee", ghost.position, 1, 70)
		end

		local state = ghost.state
		local velocity = Vector3.zero
		local wantCover = 0
		if state == "Flee" then
			if clock >= ghost.fleeUntil then
				ghost.state = "Return"
			elseif distance > 0.1 then
				velocity = -toPlayer.Unit * Config.FleeSpeed
			end
		elseif active then
			-- schaut die Kamera auf ihn? (und steht er vor ihr)
			local fromCamera = ghost.position - camera.Position
			local seen = fromCamera.Magnitude > 0.1 and look:Dot(fromCamera.Unit) > LOOK_COS
			if seen then
				if state ~= "Shy" then
					ghost.state = "Shy"
					ghost.shySince = clock
					ghost.flinch = 1
				end
				-- linst ab und zu zwischen den Fingern hindurch
				local peek = math.sin((clock - ghost.shySince) * 1.9 + ghost.phase)
				wantCover = if clock - ghost.shySince > 1.4 and peek > 0.82 then 0.55 else 1
			else
				if state ~= "Chase" then
					ghost.state = "Chase"
					if clock - ghost.lastGiggle > Config.GiggleGap then
						ghost.lastGiggle = clock
						AudioController.playAt("HwGhostGiggle", ghost.position, 1, 60)
					end
				end
				if distance > 0.5 then
					velocity = toPlayer.Unit * ghost.speed
				end
			end
		else
			if state ~= "Idle" and state ~= "Return" then
				ghost.state = "Return"
			end
		end
		if ghost.state == "Return" then
			local back = home - ghost.position
			if back.Magnitude < 0.5 then
				ghost.state = "Idle"
			else
				velocity = back.Unit * math.min(Config.ReturnSpeed, back.Magnitude / math.max(dt, 1e-3))
			end
		end

		-- weich anfahren und bremsen (beim Zurückzucken sofort stehen)
		local sharpness = if ghost.state == "Shy" then 14 elseif ghost.state == "Flee" then 7 else 3.5
		ghost.velocity = ghost.velocity:Lerp(velocity, 1 - math.exp(-sharpness * dt))
		velocity = ghost.velocity
		-- bewegen, aber nie weiter als Leash von seinem Platz
		local position = ghost.position + velocity * dt
		local fromHome = position - home
		if fromHome.Magnitude > Config.Leash then
			position = home + fromHome.Unit * Config.Leash
		end
		-- auf Höhe der Figur schweben (beim Verfolgen), sonst über dem Platz
		local targetY = if ghost.state == "Chase" or ghost.state == "Shy"
			then math.max(frame.position.Y, home.Y - 2)
			else home.Y
		position = Vector3.new(position.X, damp(position.Y, targetY, 3, dt), position.Z)
		ghost.position = position

		-- Blick zur Figur (beim Fliehen weg von ihr)
		if distance > 0.5 and ghost.state ~= "Idle" then
			local face = if ghost.state == "Flee" then -toPlayer else toPlayer
			local wanted = math.atan2(-face.X, -face.Z)
			local delta = (wanted - ghost.yaw + math.pi) % (2 * math.pi) - math.pi
			ghost.yaw += delta * (1 - math.exp(-6 * dt))
		end
		-- Hände: Feder mit leichtem Überschwingen (klatschen vors Gesicht)
		ghost.coverSpeed += (-2 * 0.5 * 16 * ghost.coverSpeed - 16 * 16 * (ghost.cover - wantCover)) * dt
		ghost.cover = math.clamp(ghost.cover + ghost.coverSpeed * dt, -0.1, 1.15)
		ghost.flinch = math.max(0, ghost.flinch - dt * 3)

		-- Neigung: in die Flugrichtung, pendelt nach (Feder); dazu Schaukeln und Schweben
		local turn = CFrame.Angles(0, ghost.yaw, 0)
		local moveLocal = turn:VectorToObjectSpace(velocity)
		local wantTilt = Vector2.new(
			math.clamp(moveLocal.Z * 0.045, -0.45, 0.45),
			math.clamp(-moveLocal.X * 0.045, -0.4, 0.4)
		)
		ghost.tiltSpeed += (-2 * 0.35 * 7 * ghost.tiltSpeed - 49 * (ghost.tilt - wantTilt)) * dt
		ghost.tilt += ghost.tiltSpeed * dt
		local t = clock + ghost.phase
		local bob = math.sin(t * 2.2) * 0.35 + math.sin(t * 0.83) * 0.12
		local rock = if ghost.state == "Chase" then math.sin(t * 6.5) * 0.14 else math.sin(t * 1.3) * 0.05
		local shiver = if ghost.state == "Shy" then math.sin(clock * 34) * 0.035 else 0
		-- Zurückzucken: hebt sich, kippt nach hinten
		local flinch = ghost.flinch * ghost.flinch
		local pivot = CFrame.new(position + Vector3.new(0, bob + flinch * 0.5, 0))
			* turn
			* CFrame.Angles(
				ghost.tilt.X + flinch * 0.35,
				math.sin(t * 0.6) * 0.08,
				ghost.tilt.Y + rock + shiver
			)
		ghost.model:PivotTo(pivot)
		local hands = ghost.hands
		if hands then
			-- die Hände hängen nach und wedeln leicht mit
			local sway = CFrame.new(0, math.sin(t * 2.2 - 0.7) * 0.06, 0)
			hands.CFrame = pivot * sway * ghost.handsRest:Lerp(ghost.handsCover, ghost.cover)
		end
		setFade(ghost, if ghost.state == "Flee" then 0.8 else 0)

		-- Berührung
		if
			active
			and ghost.state ~= "Flee"
			and (frame.position - position).Magnitude < Config.HitRadius + 1.2
			and Common.hurt("Ghost")
		then
			AudioController.playAt("HwGhostBoo", position, 1, 80)
			CompanionController.react("Scared", 1.4)
			ghost.state = "Return"
		end
	end
end

return Ghosts
