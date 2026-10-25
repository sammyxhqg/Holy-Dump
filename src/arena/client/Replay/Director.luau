--!strict
-- Kamera der Wiederholung (Highlight) – wie die Regie einer Sportübertragung:
--   Chase  Verfolgerkamera hinter und über dem Fokus, weich gedämpft, langsamer Orbit
--   Slow   Zeitlupe: fährt nah und tief heran, enges Blickfeld (~48), dreht sich leicht um
--          den Fokus, kippt ein wenig; im Moment ein kurzer Zoom-Ruck (Hit-Stop, Wackeln und
--          Blitz macht der Player über Feel)
--   Wide   Rückzug in die Totale um den Ort des Moments, Orbit läuft weiter
-- Die Übergänge kommen als weiche Gewichte (Slow/Wide 0..1) vom Player; das Auge folgt dem
-- Ziel gedämpft, damit es nie springt. Bewegung reduzieren: kein Orbit, keine Neigung, kein
-- Ruck – stattdessen ruhige Schnitte (je Abschnitt eine feste Einstellung, die dem Fokus nur
-- mit dem Blick folgt). Steht Map zwischen Auge und Fokus, sucht die Regie seitlich einen
-- freien Blickwinkel (Orbit-Versatz, weich) – erst wenn keiner frei ist, rückt das Auge davor.

local Director = {}

export type Frame = {
	Stage: string, -- "Intro" | "Chase" | "Slow" | "Wide" | "Outro"
	Focus: Vector3, -- wohin die Kamera schaut (Akteur, Modus-Fokus oder Ort des Moments)
	Heading: Vector3, -- Bewegungsrichtung des Fokus (Studs/s; 0 = steht)
	Moment: Vector3, -- Ort des Moments (für die Totale)
	Slow: number, -- 0..1 Gewicht der Zeitlupe
	Wide: number, -- 0..1 Gewicht der Totale
	Scale: number?, -- Abstand-Faktor (großer Fokus wie der Mond: > 1)
}

-- Einstellungen je Abschnitt: Abstand, Höhe, Blickfeld, Vorhalt (Studs vor dem Fokus)
local CHASE = { Distance = 24, Height = 9.5, Fov = 64, Lead = 4, Look = 2.2, Sharp = 3.4, Orbit = 7 }
local SLOW = { Distance = 14, Height = 3.4, Fov = 50, Lead = 1, Look = 1.6, Sharp = 2.4, Orbit = 15 }
local WIDE = { Distance = 42, Height = 18, Fov = 62, Lead = 0, Look = 1, Sharp = 1.5, Orbit = 10 }
-- seitliche Ausweich-Winkel (Grad), wenn die Sicht verstellt ist – nächste zuerst
local DODGE = { 0, 35, -35, 70, -70, 110, -110, 150, -150 }
local DODGE_SHARP = 2.2
local TARGET_SHARP = 7
local FOV_SHARP = 3
local UP = Vector3.yAxis

local eye: Vector3? = nil
local look: Vector3? = nil
local heading = Vector3.new(0, 0, -1)
local orbit = 0
local fov = 70
local baseFov = 70
local calm = false
local lastStage = ""
local punch = 0
local dodge = 0 -- aktueller Ausweich-Versatz (Grad, gedämpft)
local dodgeGoal = 0
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function damp(sharpness: number, dt: number): number
	return 1 - math.exp(-sharpness * dt)
end

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- Kamera übernehmen: level = Map (Verdeckung), reduce = Bewegung reduzieren,
-- facing = Startrichtung (z. B. Blick des Akteurs)
function Director.begin(camera: Camera, level: Instance?, reduce: boolean, facing: Vector3?)
	baseFov = camera.FieldOfView
	fov = baseFov
	eye = nil
	look = nil
	orbit = 0
	punch = 0
	dodge = 0
	dodgeGoal = 0
	lastStage = ""
	calm = reduce
	local start = if facing then flat(facing) else Vector3.zero
	heading = if start.Magnitude > 0.05 then start.Unit else flat(camera.CFrame.LookVector).Unit
	if heading ~= heading then
		heading = Vector3.new(0, 0, -1)
	end
	rayParams.FilterDescendantsInstances = if level then { level } else {}
end

-- Zoom-Ruck im Moment
function Director.moment()
	if not calm then
		punch = 1
	end
end

-- Ziel-Auge und Blickpunkt für die Gewichte des Bildes (extra = Orbit-Versatz in Grad)
local function goal(frame: Frame, extra: number): (Vector3, Vector3, number, number)
	local slow, wide = frame.Slow, frame.Wide
	local function mix(field: string): number
		local a = (CHASE :: any)[field] :: number
		local b = (SLOW :: any)[field] :: number
		local c = (WIDE :: any)[field] :: number
		return lerp(lerp(a, b, slow), c, wide)
	end
	local scale = frame.Scale or 1
	local distance = mix("Distance") * scale
	local height = mix("Height") * (1 + (scale - 1) * 0.6)
	local lead = mix("Lead")
	local lift = mix("Look")
	-- in der Totale wandert der Drehpunkt zum Ort des Moments
	local pivot = frame.Focus:Lerp(frame.Moment, wide * 0.6)
	local back = CFrame.Angles(0, math.rad(orbit + extra), 0):VectorToWorldSpace(-heading * distance)
	local eyeGoal = pivot + back + UP * height
	local lookGoal = pivot + UP * lift + heading * lead
	return eyeGoal, lookGoal, mix("Fov"), mix("Sharp")
end

local function blocked(target: Vector3, position: Vector3): boolean
	local offset = position - target
	return offset.Magnitude > 0.5 and workspace:Raycast(target, offset, rayParams) ~= nil
end

-- freien Ausweich-Winkel suchen: der jetzige bleibt, solange er frei ist (kein Hin und Her)
local function chooseDodge(frame: Frame)
	local eyeNow, lookNow = goal(frame, dodgeGoal)
	if not blocked(lookNow, eyeNow) then
		return
	end
	for _, angle in DODGE do
		local eyeTry, lookTry = goal(frame, angle)
		if not blocked(lookTry, eyeTry) then
			dodgeGoal = angle
			return
		end
	end
end

-- Sichtlinie frei halten: steht Map zwischen Blickpunkt und Auge, rückt das Auge davor
local function unblock(target: Vector3, position: Vector3): Vector3
	local offset = position - target
	if offset.Magnitude < 0.5 then
		return position
	end
	local hit = workspace:Raycast(target, offset, rayParams)
	if hit then
		return hit.Position - offset.Unit * 0.8
	end
	return position
end

function Director.update(camera: Camera, dt: number, frame: Frame)
	local step = math.clamp(dt, 0, 0.1)
	-- Richtung: nur aus echter Bewegung, sehr weich (sonst schwänge die Kamera bei jedem Haken)
	local moving = flat(frame.Heading)
	if moving.Magnitude > 2 then
		local blended = heading:Lerp(moving.Unit, damp(1.6, step))
		if blended.Magnitude > 0.05 then
			heading = blended.Unit
		end
	end
	if not calm then
		local speed = lerp(lerp(CHASE.Orbit, SLOW.Orbit, frame.Slow), WIDE.Orbit, frame.Wide)
		orbit += speed * step * (if frame.Stage == "Intro" then 0.4 else 1)
	end
	chooseDodge(frame)
	dodge += (dodgeGoal - dodge) * damp(if calm then 6 else DODGE_SHARP, step)
	local eyeGoal, lookGoal, fovGoal, sharp = goal(frame, dodge)

	-- Schnitt: am Anfang immer, bei "Bewegung reduzieren" bei jedem neuen Abschnitt
	local stage = frame.Stage
	local cut = eye == nil
		or (calm and stage ~= lastStage and (stage == "Slow" or stage == "Wide" or stage == "Chase"))
	lastStage = stage
	local current: Vector3, target: Vector3
	if cut then
		current, target = eyeGoal, lookGoal
		fov = fovGoal
	else
		-- ruhige Einstellung: das Auge bleibt fast stehen, nur der Blick folgt
		local eyeSharp = if calm then 0.6 else sharp
		current = (eye :: Vector3):Lerp(eyeGoal, damp(eyeSharp, step))
		target = (look :: Vector3):Lerp(lookGoal, damp(TARGET_SHARP, step))
		fov += (fovGoal - fov) * damp(FOV_SHARP, step)
	end
	eye, look = current, target

	punch = math.max(0, punch - step * 3.2)
	local kick = if calm then 0 else 7 * punch * punch
	local roll = if calm then 0 else math.rad(3.5) * frame.Slow * (1 - frame.Wide)
	local position = unblock(target, current)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position, target) * CFrame.Angles(0, 0, roll)
	camera.FieldOfView = math.clamp(fov - kick, 30, 100)
end

-- Kamera zurückgeben (Blickfeld wie vorher)
function Director.finish(camera: Camera?)
	if camera then
		camera.FieldOfView = baseFov
	end
	eye = nil
	look = nil
end

return Director
