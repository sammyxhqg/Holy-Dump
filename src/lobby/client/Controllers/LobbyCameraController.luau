--!strict
-- Kamera in der Sternwarte: hier läuft die Roblox-Kamera (CameraType Custom). Sie weicht nur
-- festen, sichtbaren Teilen aus – die Lobby besteht aber aus Optik-Meshes ohne Kollision mit
-- unsichtbaren Kollisionskörpern darin. Ohne Hilfe schaut die Kamera darum durch Sternwarte,
-- Bäume und Stände. Dieser Controller ergänzt zwei Dinge, nach der Roblox-Kamera in jedem Bild:
--   * Verdeckung: zwischen Figur und Kamera wird mit einer Kugel gegen die Kollisionskörper
--     der Welt geprüft; steht etwas dazwischen, rückt die Kamera sofort davor – und gleitet
--     weich zurück, sobald der Blick wieder frei ist (kein hartes Springen).
--   * Mausrad: die Roblox-Kamera zoomt in groben Rasten; hier gleitet die Entfernung weich
--     zum Ziel (das Rad setzt nur das Ziel, die Roblox-Zoomstufe bleibt unangetastet).
-- Kleine Dinge (Zäune, Laternen, Bänke, Geländer) und der Inselrand zählen nicht: die Kamera
-- soll nicht bei jedem Laternenpfahl zucken.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)

local STEP = "SF_LobbyCamera"
local RADIUS = 0.8 -- Dicke der Prüfkugel (Studs)
local PADDING = 0.5 -- so weit bleibt die Kamera vor einer Wand
local MIN_DISTANCE = 1.5
local RELEASE_SHARPNESS = 6 -- so schnell gleitet sie zurück, wenn der Blick frei wird
local ZOOM_SHARPNESS = 12 -- Mausrad: so schnell folgt die Entfernung dem Ziel
-- Kollisionskörper, die NICHT verdecken (klein oder Inselrand)
local IGNORED_PARENTS = {
	EdgeGuard = true,
	HubFence = true,
	HubLamp = true,
	HubBench = true,
	HubSignpost = true,
	HubCrates = true,
}
local IGNORED_NAMES = { Balustrade = true, Guard = true }

local LobbyCameraController = {}

local player = Players.LocalPlayer
local occluders: { BasePart } = {}
-- Teil -> Platz in occluders (zum schnellen Austragen, wenn das Streaming viele Teile entlädt)
local known: { [BasePart]: number } = {}
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local dirty = true

-- gezeigte Entfernung (nach Verdeckung) und weich geführte Zoom-Entfernung
local shown: number? = nil
local smoothZoom: number? = nil

local function isOccluder(part: BasePart): boolean
	if not part.CanCollide or IGNORED_NAMES[part.Name] then
		return false
	end
	local parent = part.Parent
	if parent and IGNORED_PARENTS[parent.Name] then
		return false
	end
	-- Figuren (Spieler, Sternwesen, Actors) nie
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then
		return false
	end
	return true
end

local function consider(instance: Instance)
	-- (verzögert geprüft: inzwischen wieder weggestreamte Teile nicht mehr eintragen – sie
	-- kämen sonst nie wieder aus der Liste)
	if not instance:IsA("BasePart") or known[instance] or not instance:IsDescendantOf(workspace) then
		return
	end
	if isOccluder(instance) then
		-- Abfragen sehen nur Teile mit CanQuery (nur hier auf dem Client geändert)
		instance.CanQuery = true
		table.insert(occluders, instance)
		known[instance] = #occluders
		dirty = true
	end
end

local function forget(instance: Instance)
	local index = if instance:IsA("BasePart") then known[instance] else nil
	if index then
		known[instance :: BasePart] = nil
		-- (der letzte rückt auf den frei gewordenen Platz: die Reihenfolge spielt keine Rolle)
		local last = #occluders
		local moved = occluders[last]
		occluders[index] = moved
		occluders[last] = nil
		if moved and index ~= last then
			known[moved] = index
		end
		dirty = true
	end
end

-- Teile neu prüfen, deren Kollision erst später angeht (das Kürbistor steigt ohne Kollision
-- aus dem Boden und wurde beim Erscheinen deshalb nicht als Hindernis erkannt)
function LobbyCameraController.recheck(root: Instance)
	consider(root)
	for _, descendant in root:GetDescendants() do
		consider(descendant)
	end
end

local function damp(current: number, target: number, sharpness: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-sharpness * dt))
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if
		not camera
		or camera.CameraType ~= Enum.CameraType.Custom
		or AppStore:get().phase ~= "Lobby"
		or not player.Character
	then
		shown, smoothZoom = nil, nil
		return
	end
	local focus = camera.Focus.Position
	local cframe = camera.CFrame
	local offset = cframe.Position - focus
	local wanted = offset.Magnitude
	if wanted < MIN_DISTANCE then
		-- Ich-Perspektive: nichts zu tun
		shown, smoothZoom = nil, nil
		return
	end
	local direction = offset.Unit

	-- weicher Zoom: der Roblox-Zoom springt je Raste; hier gleitet die Entfernung hinterher
	local zoom = smoothZoom
	zoom = if zoom then damp(zoom, wanted, ZOOM_SHARPNESS, dt) else wanted
	smoothZoom = zoom

	-- Verdeckung
	if dirty then
		params.FilterDescendantsInstances = occluders
		dirty = false
	end
	local allowed = zoom
	local hit = workspace:Spherecast(focus, RADIUS, direction * zoom, params)
	if hit then
		allowed = math.max(MIN_DISTANCE, hit.Distance - PADDING)
	end
	local current = shown
	if not current or allowed < current then
		current = allowed -- sofort davor: nie durch die Wand schauen
	else
		current = damp(current, allowed, RELEASE_SHARPNESS, dt)
	end
	shown = current
	if math.abs(current - wanted) > 0.01 then
		camera.CFrame = CFrame.new(focus + direction * current) * cframe.Rotation
	end
end

function LobbyCameraController.start()
	for _, instance in workspace:GetDescendants() do
		consider(instance)
	end
	-- Streaming und Dinge, die später kommen (Kürbistor, Halloween-Deko ...)
	workspace.DescendantAdded:Connect(function(instance)
		if instance:IsA("BasePart") then
			-- erst im nächsten Schritt: dann stehen Name, Parent und CanCollide fest
			task.defer(consider, instance)
		end
	end)
	workspace.DescendantRemoving:Connect(forget)
	-- direkt nach der Roblox-Kamera (sie läuft auf RenderPriority.Camera)
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 5, step)
end

return LobbyCameraController
