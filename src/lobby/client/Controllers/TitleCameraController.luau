--!strict
-- Langsamer Kameraflug über die Lobby, solange der Title Screen aktiv ist.
-- Der Pfad liegt in der Welt: workspace.Lobby.CameraPath mit Parts "1".."N",
-- deren LookVector die Blickrichtung angibt. Ohne Pfad: sanfter Orbit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)

local SECONDS_PER_SEGMENT = 9
local LOOK_DISTANCE = 60
local FALLBACK_RADIUS = 140
local FALLBACK_HEIGHT = 55

local TitleCameraController = {}

type Key = { position: Vector3, target: Vector3 }

local keys: { Key } = {}
local connection: RBXScriptConnection? = nil

local function catmullRom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5
		* (
			(2 * p1)
			+ (-p0 + p2) * t
			+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
			+ (-p0 + 3 * p1 - 3 * p2 + p3) * t3
		)
end

local function loadPath()
	table.clear(keys)
	local lobby = workspace:FindFirstChild("Lobby")
	local path = lobby and lobby:FindFirstChild("CameraPath")
	if not path then
		return
	end
	local parts = {}
	for _, child in path:GetChildren() do
		if child:IsA("BasePart") and tonumber(child.Name) then
			table.insert(parts, child)
		end
	end
	table.sort(parts, function(a, b)
		return (tonumber(a.Name) :: number) < (tonumber(b.Name) :: number)
	end)
	for _, part in parts do
		table.insert(keys, {
			position = part.Position,
			target = part.Position + part.CFrame.LookVector * LOOK_DISTANCE,
		})
	end
end

local function sample(t: number): CFrame
	local count = #keys
	if count < 2 then
		local angle = t * 0.035
		local position =
			Vector3.new(math.cos(angle) * FALLBACK_RADIUS, FALLBACK_HEIGHT, math.sin(angle) * FALLBACK_RADIUS)
		return CFrame.lookAt(position, Vector3.new(0, 15, 0))
	end
	local total = t / SECONDS_PER_SEGMENT
	local index = math.floor(total) % count
	local alpha = total % 1
	-- Weiche Kurve durch alle Punkte, geschlossen als Schleife
	local function key(offset: number): Key
		return keys[((index + offset) % count) + 1]
	end
	local position = catmullRom(key(-1).position, key(0).position, key(1).position, key(2).position, alpha)
	local target = catmullRom(key(-1).target, key(0).target, key(1).target, key(2).target, alpha)
	return CFrame.lookAt(position, target)
end

local function begin()
	if connection then
		return
	end
	loadPath()
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local startTime = os.clock()
	connection = RunService.RenderStepped:Connect(function()
		camera.CFrame = sample(os.clock() - startTime)
	end)
end

local function stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

local function finish()
	stop()
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid and root then
		camera.CameraSubject = humanoid
		camera.CFrame =
			CFrame.lookAt(root.Position - root.CFrame.LookVector * 14 + Vector3.new(0, 5, 0), root.Position)
	end
end

function TitleCameraController.start()
	local function apply(phase: string)
		if phase == "Title" or phase == "Transition" then
			begin()
		elseif phase == "Lobby" then
			finish()
		else
			-- Weltkarte: Kameraflug beenden, die Karten-Kamera übernimmt
			stop()
		end
	end
	apply(AppStore:get().phase)
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase then
			apply(state.phase)
		end
	end)
end

return TitleCameraController
