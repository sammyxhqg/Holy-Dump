--!strict
-- Weltkarte auf dem Server:
--   * merkt, ob ein Spieler in der Sternwarte oder auf der Karte ist
--     (Spieler-Attribut "SF_Location" = "Lobby" | "Map", für den Client)
--   * setzt ihn beim Betreten/Verlassen um und bestimmt seinen Spawnpunkt:
--     nach einem Level landet er direkt am zuletzt gespielten Level-Punkt
--   * setzt ihn beim Herunterfallen an den letzten Level-Punkt zurück
--   * merkt, welche Weg-Animationen schon gezeigt wurden

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Progress = require(Shared.Gameplay.Progress)
local WorldMap = require(Shared.Config.WorldMap)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local DataService = require(SharedServer.Data.DataService)
local Travel = require(SharedServer.Travel)

local PlayerService = require(script.Parent.PlayerService)

local LOCATION_ATTRIBUTE = "SF_Location"
local STAND_HEIGHT = 3.2
local ACTION_COOLDOWN = 0.4
local VOID_CHECK_INTERVAL = 0.3

local MapService = {}

local location: { [Player]: "Lobby" | "Map" } = {}
local lastNode: { [Player]: string } = {}
local lastAction: { [Player]: number } = {}

local function nodeCFrame(nodeId: string): CFrame
	local node = WorldMap.ById[nodeId] or WorldMap.ById.Hub
	local position = WorldMap.Origin + node.Position + Vector3.new(0, STAND_HEIGHT, 0)
	-- neben dem Level-Punkt stehen, Blick in Kartenrichtung (-Z); am Hub ein
	-- Stück vom Tor weg, damit man nicht sofort im "Zurück"-Panel steht
	local offset = if node.Id == "Hub" then Vector3.new(0, 0, -5) else Vector3.new(0, 0, 3)
	return CFrame.new(position + offset)
end

local function setLocation(player: Player, where: "Lobby" | "Map")
	location[player] = where
	player:SetAttribute(LOCATION_ATTRIBUTE, where)
end

-- Knoten, an dem der Spieler die Karte betritt: zuletzt gespieltes Level, sonst der Anfang
local function entryNode(player: Player): string
	local data = DataService.get(player)
	local last = data and data.LastLevel
	if type(last) == "string" and WorldMap.ById[last] then
		return last
	end
	return "Hub"
end

local function moveCharacter(player: Player, cframe: CFrame)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	pcall(player.RequestStreamAroundAsync, player, cframe.Position, 5)
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(cframe)
end

local function enterMap(player: Player)
	if location[player] == "Map" then
		return
	end
	local node = entryNode(player)
	lastNode[player] = node
	moveCharacter(player, nodeCFrame(node))
	setLocation(player, "Map")
end

local function leaveMap(player: Player)
	if location[player] ~= "Map" then
		return
	end
	local spawn = PlayerService.lobbySpawn()
	if spawn then
		moveCharacter(player, spawn)
	end
	setLocation(player, "Lobby")
end

local function onAction(player: Player, action: unknown, argument: unknown)
	if action == "Enter" or action == "Leave" then
		local now = os.clock()
		if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
			return
		end
		lastAction[player] = now
		if action == "Enter" then
			enterMap(player)
		else
			leaveMap(player)
		end
	elseif action == "AtNode" and type(argument) == "string" and WorldMap.ById[argument] then
		-- Rücksetzpunkt beim Herunterfallen (nur Knoten, die der Spieler erreichen darf)
		local data = DataService.get(player)
		if location[player] == "Map" and data then
			local reachable = argument == "Hub" or Progress.isPathOpen(DataService.snapshot(data), argument)
			if reachable then
				lastNode[player] = argument
			end
		end
	elseif action == "Revealed" and type(argument) == "string" and Levels.ById[argument] then
		-- Weg-Animation wurde gezeigt: nicht noch einmal abspielen
		local levelId = argument
		DataService.update(player, function(data)
			if Progress.isPathOpen(DataService.snapshot(data), levelId) then
				data.MapRevealed[levelId] = true
			end
		end)
	end
end

local function onPlayerAdded(player: Player)
	-- Ankunft aus einem Level (oder Studio-Test): direkt auf der Weltkarte starten
	local arrival = Travel.arrivalData(player)
	local returnFrom = arrival and arrival.ReturnFrom
	if not returnFrom and RunService:IsStudio() and Places.StudioStartOnMap then
		returnFrom = Places.StudioMapLevel
	end
	if returnFrom and WorldMap.ById[returnFrom] then
		lastNode[player] = returnFrom
		setLocation(player, "Map")
	else
		setLocation(player, "Lobby")
	end
end

-- Wer von der Karte fällt, landet wieder am letzten Level-Punkt
local function startVoidWatch()
	local lowest = math.huge
	for _, node in WorldMap.Nodes do
		lowest = math.min(lowest, node.Position.Y)
	end
	local voidHeight = WorldMap.Origin.Y + lowest - WorldMap.VoidDrop

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < VOID_CHECK_INTERVAL then
			return
		end
		elapsed = 0
		for player, where in location do
			if where == "Map" then
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and root.Position.Y < voidHeight then
					moveCharacter(player, nodeCFrame(lastNode[player] or "Hub"))
				end
			end
		end
	end)
end

function MapService.start()
	PlayerService.setSpawnResolver(function(player)
		if location[player] == "Map" then
			return nodeCFrame(lastNode[player] or "Hub")
		end
		return nil
	end)

	Net.event(Net.Events.MapAction).OnServerEvent:Connect(onAction)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		location[player] = nil
		lastNode[player] = nil
		lastAction[player] = nil
	end)
	startVoidWatch()
end

return MapService
