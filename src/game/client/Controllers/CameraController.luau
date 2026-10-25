--!strict
-- Platformer-Kamera: folgt weich, schaut in Laufrichtung voraus, bleibt bei
-- Sprüngen ruhig (Höhen-Totzone) und wird nicht von Wänden verdeckt.
-- Drehen: rechte Maustaste ziehen, rechter Stick, Finger (rechte Bildschirmhälfte).
-- Kamera-Zonen (Tag CameraZone) übersteuern Winkel/Abstand pro Level-Bereich.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CameraConfig = require(Shared.Config.Camera)
local LevelTags = require(Shared.Config.LevelTags)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)

local MovementController = require(Shared.Client.Controllers.MovementController)

local CameraController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local yaw = 0
local pitch = CameraConfig.Pitch
local distance = CameraConfig.Distance
-- Mausrad-Zoom: das Rad setzt nur das Ziel, die Entfernung gleitet weich hinterher
local distanceGoal = CameraConfig.Distance
local ZOOM_STEP = 3 -- Studs je Rad-Raste
local ZOOM_SHARPNESS = 10
local distanceScale = 1
local distanceScaleGoal = 1
local focus: Vector3? = nil
local lastCFrame: CFrame? = nil -- zuletzt berechnete Kamera
local anchorY = 0
local lookAhead = Vector3.zero
local lastManual = 0
local enabled = true
local stickLocked = false -- rechter Stick gehört gerade dem Sternbild-Cursor
-- Verfolger-Modus (Flug als Sternbild-Drache): die Kamera dreht sich von selbst hinter
-- die Flugrichtung und folgt auch in der Höhe ohne Totzone
local chase: { yaw: number, pitch: number, sharpness: number, velocity: Vector3 }? = nil
local pitchBeforeChase = CameraConfig.Pitch

-- aktive Zonen-Werte (weich überblendet)
local zoneBlend = 0
local zoneYaw, zonePitch, zoneDistance = 0, CameraConfig.Pitch, CameraConfig.Distance

-- Touches, die die Kamera drehen (andere Systeme können Touches beanspruchen)
local cameraTouches: { [InputObject]: boolean } = {}
local claimedTouches: { [InputObject]: boolean } = {}

local function sensitivity(): number
	local value = SettingsStore.get("CameraSensitivity")
	return if type(value) == "number" then value else 1
end

local function rotate(deltaYaw: number, deltaPitch: number)
	yaw = (yaw + deltaYaw) % 360
	pitch = math.clamp(pitch + deltaPitch, CameraConfig.MinPitch, CameraConfig.MaxPitch)
	lastManual = os.clock()
end

-- Andere Systeme (Sternbilder) melden, dass ein Touch ihnen gehört
function CameraController.claimTouch(input: InputObject)
	claimedTouches[input] = true
	cameraTouches[input] = nil
end

function CameraController.setStickLocked(value: boolean)
	stickLocked = value
end

function CameraController.setEnabled(value: boolean)
	enabled = value
end

-- Abstand zeitweise vergrößern (z. B. Sternbild-Drache: mehr Überblick). 1 = normal.
function CameraController.setDistanceScale(value: number)
	distanceScaleGoal = value
end

-- Verfolger-Modus an (jeden Frame mit der aktuellen Flugrichtung aufrufen) oder mit nil
-- wieder aus. yawDegrees: Blickrichtung des Drachen, velocity: seine Geschwindigkeit.
function CameraController.setChase(
	yawDegrees: number?,
	pitchDegrees: number?,
	sharpness: number?,
	velocity: Vector3?
)
	if not yawDegrees then
		if chase then
			pitch = pitchBeforeChase
		end
		chase = nil
		return
	end
	if not chase then
		pitchBeforeChase = pitch
	end
	chase = {
		yaw = yawDegrees,
		pitch = pitchDegrees or CameraConfig.Pitch,
		sharpness = sharpness or 4,
		velocity = velocity or Vector3.zero,
	}
end

-- Sofort hinter den Spieler setzen (z. B. nach Respawn)
function CameraController.snap()
	focus = nil
end

-- Blickrichtung der Spielfigur übernehmen (Kamera steht dann genau hinter ihr)
function CameraController.alignBehind()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local look = root.CFrame.LookVector
		yaw = math.deg(math.atan2(-look.X, -look.Z))
	end
	focus = nil
end

-- Wo die Spielkamera gerade steht (für die Rückfahrt nach Cutscenes)
function CameraController.getCFrame(): CFrame?
	return lastCFrame
end

-- Blickrichtung von außen weiterdrehen (Grad), ohne dass es als eigene Drehung zählt –
-- z. B. dreht sich die Kamera im Himmelsbeben mit der Insel mit
function CameraController.turn(deltaYaw: number)
	yaw = (yaw + deltaYaw) % 360
end

local function insideZone(part: BasePart, point: Vector3): boolean
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

-- Liste der Kamera-Zonen: nur neu geholt, wenn eine dazukommt oder wegfällt (nicht jedes Bild)
local zones: { Instance }? = nil
local zonesWatched = false

local function zoneList(): { Instance }
	if not zonesWatched then
		zonesWatched = true
		local function dirty()
			zones = nil
		end
		CollectionService:GetInstanceAddedSignal(LevelTags.CameraZone):Connect(dirty)
		CollectionService:GetInstanceRemovedSignal(LevelTags.CameraZone):Connect(dirty)
	end
	local list = zones
	if not list then
		list = CollectionService:GetTagged(LevelTags.CameraZone)
		zones = list
	end
	return list :: { Instance }
end

local function activeZone(point: Vector3): BasePart?
	for _, part in zoneList() do
		if part:IsA("BasePart") and insideZone(part, point) then
			return part
		end
	end
	return nil
end

local function attr(part: BasePart, name: string, default: number): number
	local value = part:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function shortestAngle(from: number, to: number): number
	return ((to - from + 180) % 360) - 180
end

local function damp(current: number, target: number, sharpness: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-sharpness * dt))
end

local function dampVector(current: Vector3, target: Vector3, sharpness: number, dt: number): Vector3
	return current:Lerp(target, 1 - math.exp(-sharpness * dt))
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
local wallFilterFor: Model? = nil -- Figur, die gerade im Filter steht
local NO_PAD: { InputObject } = {}

local function update(dt: number)
	if not enabled then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not character then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable

	-- Gamepad: rechter Stick dreht (ohne Gamepad keine Abfrage – sie baut jedes Mal eine Liste)
	local pad = if UserInputService:GetGamepadConnected(Enum.UserInputType.Gamepad1)
		then UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
		else NO_PAD
	for _, state in pad do
		if
			not stickLocked
			and state.KeyCode == Enum.KeyCode.Thumbstick2
			and state.Position.Magnitude > 0.15
		then
			local speed = CameraConfig.GamepadSpeed * sensitivity() * dt
			rotate(-state.Position.X * speed, -state.Position.Y * speed * 0.6)
		end
	end

	local target = root.Position + Vector3.new(0, CameraConfig.FocusHeight, 0)
	local grounded = MovementController.isGrounded()
	local following = chase
	local velocity = if following
		then Vector3.new(following.velocity.X, 0, following.velocity.Z)
		else MovementController.getPlanarVelocity()

	if not focus then
		focus = target
		anchorY = target.Y
		local look = root.CFrame.LookVector
		yaw = math.deg(math.atan2(-look.X, -look.Z))
	end

	-- Höhe: am Boden folgen, in der Luft nur außerhalb der Totzone (ruhige Sprünge)
	if following then
		anchorY = damp(anchorY, target.Y, 9, dt)
	elseif grounded or target.Y < anchorY - 1 or target.Y > anchorY + CameraConfig.VerticalDeadZone then
		anchorY = damp(anchorY, target.Y, CameraConfig.VerticalSharpness * (if grounded then 1.5 else 1), dt)
	end

	-- Vorausschauen in Laufrichtung
	local speedAlpha = math.clamp(velocity.Magnitude / 26, 0, 1)
	local aheadTarget = if velocity.Magnitude > 1
		then velocity.Unit * CameraConfig.LookAhead * speedAlpha
		else Vector3.zero
	lookAhead = dampVector(lookAhead, aheadTarget, CameraConfig.LookAheadSharpness, dt)

	local current = focus :: Vector3
	local flatTarget = Vector3.new(target.X, 0, target.Z) + lookAhead
	local flat =
		dampVector(Vector3.new(current.X, 0, current.Z), flatTarget, CameraConfig.FollowSharpness, dt)
	focus = Vector3.new(flat.X, anchorY, flat.Z)

	-- Sanftes Nachdrehen hinter den Spieler beim Laufen
	if following then
		-- kurz umsehen geht, dann dreht sie wieder hinter den Drachen
		if os.clock() - lastManual > 0.8 then
			yaw += shortestAngle(yaw, following.yaw) * (1 - math.exp(-following.sharpness * dt))
			pitch = damp(pitch, following.pitch, 3, dt)
		end
	elseif
		CameraConfig.AutoAlignSpeed > 0
		and os.clock() - lastManual > CameraConfig.AutoAlignDelay
		and velocity.Magnitude > 8
	then
		local desired = math.deg(math.atan2(-velocity.X, -velocity.Z))
		local delta = shortestAngle(yaw, desired)
		-- Nur beim schrägen Vorwärtslaufen nachdrehen. Seitlich (Strafen) und auf
		-- die Kamera zu bleibt sie stehen, sonst läuft man im Kreis.
		local weight = math.clamp((CameraConfig.AutoAlignMaxAngle - math.abs(delta)) / 45, 0, 1)
		if weight > 0 then
			yaw += math.clamp(delta, -1, 1) * math.min(
				math.abs(delta),
				CameraConfig.AutoAlignSpeed * dt * speedAlpha * weight
			)
		end
	end

	-- Kamera-Zonen
	local zone = activeZone(focus :: Vector3)
	zoneBlend = damp(zoneBlend, if zone then 1 else 0, CameraConfig.ZoneBlendSharpness, dt)
	if zone then
		zoneYaw = attr(zone, "Yaw", yaw)
		zonePitch = attr(zone, "Pitch", pitch)
		zoneDistance = attr(zone, "Distance", distance)
	end
	local finalYaw = yaw + shortestAngle(yaw, zoneYaw) * zoneBlend
	local finalPitch = pitch + (zonePitch - pitch) * zoneBlend
	distance = damp(distance, distanceGoal, ZOOM_SHARPNESS, dt)
	distanceScale = damp(distanceScale, distanceScaleGoal, 3, dt)
	local finalDistance = (distance + (zoneDistance - distance) * zoneBlend) * distanceScale

	local rotation = CFrame.Angles(0, math.rad(finalYaw), 0) * CFrame.Angles(-math.rad(finalPitch), 0, 0)
	local backward = rotation.LookVector * -1
	local desiredDistance = finalDistance

	-- Nicht von Wänden verdecken
	if wallFilterFor ~= character then
		wallFilterFor = character
		wallParams.FilterDescendantsInstances = { character }
	end
	local hit = workspace:Raycast(focus :: Vector3, backward * desiredDistance, wallParams)
	if hit then
		desiredDistance = math.max(CameraConfig.MinDistance, hit.Distance - CameraConfig.CollisionPadding)
	end

	local position = (focus :: Vector3) + backward * desiredDistance
	lastCFrame = CFrame.lookAt(position, focus :: Vector3)
	camera.CFrame = lastCFrame :: CFrame
	camera.Focus = CFrame.new(focus :: Vector3)
end

function CameraController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif input.UserInputType == Enum.UserInputType.Touch and not processed then
			local viewport = camera.ViewportSize
			-- linke untere Hälfte gehört dem Bewegungs-Stick
			if input.Position.X > viewport.X * 0.4 or input.Position.Y < viewport.Y * 0.4 then
				task.defer(function()
					if not claimedTouches[input] then
						cameraTouches[input] = true
					end
				end)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		cameraTouches[input] = nil
		claimedTouches[input] = nil
	end)
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
				local delta = input.Delta
				-- Maus hoch = Blick hoch (Kamera senkt sich), wie in Roblox gewohnt
				rotate(
					-delta.X * CameraConfig.MouseSensitivity * sensitivity(),
					delta.Y * CameraConfig.MouseSensitivity * sensitivity()
				)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			distanceGoal = math.clamp(distanceGoal - input.Position.Z * ZOOM_STEP, 16, 46)
		elseif input.UserInputType == Enum.UserInputType.Touch and cameraTouches[input] then
			local delta = input.Delta * CameraConfig.TouchSensitivity * sensitivity()
			rotate(-delta.X, delta.Y * 0.6)
		end
	end)

	player.CharacterAdded:Connect(function()
		CameraController.snap()
	end)
	RunService:BindToRenderStep("SF_Camera", Enum.RenderPriority.Camera.Value + 1, update)
end

return CameraController
