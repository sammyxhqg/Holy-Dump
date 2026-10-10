--!strict
-- Sternbilder auf dem Server: prüft gezeichnete Punktfolgen, erkennt die Form
-- und erzeugt den Effekt (Brücke, Schild, Sternenschuss). Alle Clients
-- bekommen ConstellationCast für Linien, Funken und Sound.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConstellationShapes = require(Shared.Gameplay.ConstellationShapes)
local Constellations = require(Shared.Config.Constellations)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local StarPoints = require(Shared.Gameplay.StarPoints)

local LevelService = require(script.Parent.LevelService)

type Shield = { part: BasePart, center: Vector3, radius: number, owner: Player }

local ConstellationService = {}

-- Sternenschuss hat etwas getroffen (Instanz mit Tag, Schütze). Gegner-Logik hört zu.
ConstellationService.Hit = Signal.new() :: Signal.Signal<Instance, Player>
-- Ziele für den Sternenschuss: Tag -> true (von anderen Services registriert)
local arrowTargets: { [string]: boolean } = {}

local MAX_POINTS = 6
local RANGE_SLACK = 10

local folder: Folder? = nil
local cooldowns: { [Player]: { [string]: number } } = {}
local bridges: { [string]: { part: BasePart, owner: Player, token: number } } = {}
local shields: { [Player]: Shield } = {}

local function effectsFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "Constellations"
	created.Parent = workspace
	folder = created
	return created
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function broadcast(payload: { [string]: any })
	Net.event(Net.Events.ConstellationCast):FireAllClients(payload)
end

-- Blinken vor dem Verschwinden, dann entfernen
local function fadeAndDestroy(part: BasePart, after: number, fadeTime: number, isCurrent: () -> boolean)
	task.delay(math.max(0, after - fadeTime), function()
		if not isCurrent() then
			return
		end
		local base = part.Transparency
		local blinks = 6
		for i = 1, blinks do
			if not isCurrent() then
				return
			end
			part.Transparency = if i % 2 == 1 then 0.85 else base
			task.wait(fadeTime / blinks)
		end
		if isCurrent() then
			part:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Effekte
---------------------------------------------------------------------------

local tokenCounter = 0

local function makeBridge(player: Player, ids: { string }, positions: { Vector3 }, duration: number)
	local config = Constellations.Bridge
	local a = positions[1] - Vector3.new(0, config.Drop, 0)
	local b = positions[2] - Vector3.new(0, config.Drop, 0)
	local key = if ids[1] < ids[2] then ids[1] .. "|" .. ids[2] else ids[2] .. "|" .. ids[1]

	local existing = bridges[key]
	if existing and existing.part.Parent then
		existing.part:Destroy()
	end

	local length = (b - a).Magnitude
	local part = Instance.new("Part")
	part.Name = "StarBridge"
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.Material = Enum.Material.Glass
	part.Color = Constellations.Colors.Bridge
	part.Transparency = 0.2
	part.CastShadow = false
	part.Size = Vector3.new(config.Width, config.Thickness, length + 2)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
	part:SetAttribute("Owner", player.UserId)

	-- leuchtende Mittellinie
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	-- dunkles Neon: leuchtet warm, ohne vom Bloom überstrahlt zu werden
	core.Material = Enum.Material.Neon
	core.Color = Color3.fromRGB(128, 112, 84)
	core.CastShadow = false
	core.Size = Vector3.new(0.6, 0.2, length + 1)
	core.CFrame = part.CFrame * CFrame.new(0, config.Thickness / 2 + 0.05, 0)
	core.Parent = part

	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Color = Constellations.Colors.Bridge
	light.Brightness = 1.5
	light.Range = 12
	light.Parent = part

	part.Parent = effectsFolder()

	tokenCounter += 1
	local token = tokenCounter
	bridges[key] = { part = part, owner = player, token = token }
	fadeAndDestroy(part, duration, config.FadeTime, function()
		local entry = bridges[key]
		return entry ~= nil and entry.token == token and part.Parent ~= nil
	end)
	task.delay(duration + 0.1, function()
		local entry = bridges[key]
		if entry and entry.token == token then
			bridges[key] = nil
		end
	end)
	return { From = a, To = b }
end

local function makeShield(player: Player, positions: { Vector3 }, duration: number)
	local config = Constellations.Shield
	local center = ConstellationShapes.centroid(positions)
	local radius = config.MinRadius
	for _, p in positions do
		radius = math.max(radius, (p - center).Magnitude + config.Padding)
	end

	local previous = shields[player]
	if previous and previous.part.Parent then
		previous.part:Destroy()
	end

	local part = Instance.new("Part")
	part.Name = "StarShield"
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.ForceField
	part.Color = Constellations.Colors.Shield
	part.CastShadow = false
	part.Size = Vector3.one * 0.5
	part.CFrame = CFrame.new(center)
	part:SetAttribute("Owner", player.UserId)
	part.Parent = effectsFolder()
	TweenService:Create(part, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.one * radius * 2,
	}):Play()

	local shield: Shield = { part = part, center = center, radius = radius, owner = player }
	shields[player] = shield
	fadeAndDestroy(part, duration, 1.2, function()
		return shields[player] == shield and part.Parent ~= nil
	end)
	task.delay(duration + 0.1, function()
		if shields[player] == shield then
			shields[player] = nil
		end
	end)
	return { Center = center, Radius = radius }
end

local function findTargetRoot(instance: Instance): Instance?
	local current: Instance? = instance
	while current and current ~= workspace do
		for tag in arrowTargets do
			if current:HasTag(tag) then
				return current
			end
		end
		current = current.Parent
	end
	return nil
end

local function shootArrow(player: Player, positions: { Vector3 })
	local config = Constellations.Arrow
	local tip, direction = ConstellationShapes.arrowRay(positions)
	local level = LevelService.getLevel()

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { effectsFolder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	params.FilterDescendantsInstances = exclude

	local to = tip + direction * config.Range
	local hitTarget: Instance? = nil
	local origin = tip
	local remaining = config.Range
	-- Durch nicht-Ziele (Deko, Gras) hindurch bis zum ersten Ziel oder festen Boden
	for _ = 1, 8 do
		local result = workspace:Spherecast(origin, config.Radius, direction * remaining, params)
		if not result then
			break
		end
		local target = if level and result.Instance:IsDescendantOf(level)
			then findTargetRoot(result.Instance)
			else nil
		if target then
			hitTarget = target
			to = result.Position
			break
		end
		if result.Instance.CanCollide and result.Instance.Transparency < 0.5 then
			to = result.Position
			break
		end
		table.insert(exclude, result.Instance)
		params.FilterDescendantsInstances = exclude
		local travelled = (result.Position - origin).Magnitude + 0.1
		origin = result.Position + direction * 0.1
		remaining -= travelled
		if remaining <= 0 then
			break
		end
	end

	if hitTarget then
		ConstellationService.Hit:Fire(hitTarget, player)
	end
	return { From = tip, To = to, Hit = hitTarget ~= nil }
end

---------------------------------------------------------------------------
-- Zeichnung prüfen
---------------------------------------------------------------------------

local function onDraw(player: Player, raw: unknown)
	if type(raw) ~= "table" then
		return
	end
	local ids: { string } = {}
	for index, value in raw :: { any } do
		if type(index) ~= "number" or type(value) ~= "string" or #value > 64 then
			return
		end
		ids[index] = value
	end
	if #ids < 2 or #ids > MAX_POINTS + 1 then
		return
	end

	local session = LevelService.getSession(player)
	local root = rootOf(player)
	if not session or session.finished or session.pausedAt or not root then
		return
	end

	local list, closed = ConstellationShapes.normalize(ids)
	if not list then
		return
	end

	-- Punkte auflösen und Reichweiten prüfen
	local positions: { Vector3 } = {}
	for i, id in list do
		local point = StarPoints.resolve(id)
		if not point then
			return
		end
		if (point.Position - root.Position).Magnitude > Constellations.ActivationRange + RANGE_SLACK then
			return
		end
		positions[i] = point.Position
	end
	for i = 1, #positions do
		local nextIndex = if i < #positions then i + 1 elseif closed then 1 else nil
		if nextIndex and (positions[nextIndex] - positions[i]).Magnitude > Constellations.MaxLinkLength then
			return
		end
	end

	local match = ConstellationShapes.recognize(positions, closed)
	local payload: { [string]: any } = {
		Caster = player.UserId,
		Points = ids,
	}
	if not match then
		payload.Shape = "Fizzle"
		broadcast(payload)
		return
	end

	local shape = match.Shape
	local playerCooldowns = cooldowns[player]
	if not playerCooldowns then
		playerCooldowns = {}
		cooldowns[player] = playerCooldowns
	end
	local now = os.clock()
	if now < (playerCooldowns[shape.Id] or 0) then
		return
	end
	playerCooldowns[shape.Id] = now + shape.Cooldown

	payload.Shape = shape.Id
	payload.Duration = shape.Duration
	if shape.Id == "Bridge" then
		payload.Data = makeBridge(player, list, positions, shape.Duration)
	elseif shape.Id == "Shield" then
		payload.Data = makeShield(player, positions, shape.Duration)
	elseif shape.Id == "Arrow" then
		payload.Data = shootArrow(player, positions)
	end
	broadcast(payload)
end

local function clearFor(player: Player)
	for key, bridge in bridges do
		if bridge.owner == player then
			bridge.part:Destroy()
			bridges[key] = nil
		end
	end
	local shield = shields[player]
	if shield then
		shield.part:Destroy()
		shields[player] = nil
	end
end

---------------------------------------------------------------------------
-- API für andere Services
---------------------------------------------------------------------------

-- Liegt die Position in einem Schild?
function ConstellationService.isShielded(position: Vector3): boolean
	for _, shield in shields do
		if shield.part.Parent and (position - shield.center).Magnitude <= shield.radius then
			return true
		end
	end
	return false
end

-- Instanzen mit diesem Tag können vom Sternenschuss getroffen werden
function ConstellationService.addArrowTarget(tag: string)
	arrowTargets[tag] = true
end

function ConstellationService.start()
	Net.event(Net.Events.Constellation).OnServerEvent:Connect(onDraw)
	LevelService.RunStarted:Connect(clearFor)
	Players.PlayerRemoving:Connect(function(player)
		clearFor(player)
		cooldowns[player] = nil
	end)
end

return ConstellationService
