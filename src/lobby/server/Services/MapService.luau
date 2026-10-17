--!strict
-- Weltkarten auf dem Server:
--   * merkt, ob ein Spieler in der Sternwarte oder auf einer Karte ist
--     (Spieler-Attribut "SF_Location" = "Lobby" | "Map", für den Client; dazu "SF_Map" =
--     welche Karte, Config.WorldMap.Maps)
--   * setzt ihn beim Betreten/Verlassen um und bestimmt seinen Spawnpunkt:
--     nach einem Level landet er direkt am zuletzt gespielten Level-Punkt
--   * setzt ihn beim Herunterfallen an den letzten Level-Punkt zurück
--   * merkt, welche Weg-Animationen schon gezeigt wurden
-- Die Glühwiesen sind immer erreichbar. Das Laternental (Karte "Hollow") nur, solange die
-- Welt offen ist (HollowWorld): betreten wird es durchs Kürbistor, verlassen zurück vor das Tor.
-- Schließt die Welt, während jemand auf der Karte steht, darf er sie noch zu Ende ansehen;
-- Level starten geht dann nicht mehr (LevelSelectService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Halloween = require(Shared.Config.Halloween)
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Progress = require(Shared.Gameplay.Progress)
local TourCore = require(Shared.Gameplay.TourCore)
local WorldMap = require(Shared.Config.WorldMap)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local DataService = require(SharedServer.Data.DataService)
local HollowWorld = require(SharedServer.HollowWorld)
local Travel = require(SharedServer.Travel)

local MomentService = require(script.Parent.MomentService)
local PlayerService = require(script.Parent.PlayerService)

local LOCATION_ATTRIBUTE = "SF_Location"
local STAND_HEIGHT = 3.2
local ACTION_COOLDOWN = 0.4
local VOID_CHECK_INTERVAL = 0.3
local GATE_STAND = 9 -- so weit vor dem Kürbistor landet, wer aus dem Laternental zurückkommt

type MapDef = WorldMap.MapDef

local MapService = {}

local location: { [Player]: "Lobby" | "Map" } = {}
local currentMap: { [Player]: MapDef } = {}
local lastNode: { [Player]: string } = {}
local lastAction: { [Player]: number } = {}
-- gerade aus einem Level zurück: der Landeplatz hängt noch am Spielstand (siehe decideLanding)
local landing: { [Player]: boolean } = {}

local function defaultMap(): MapDef
	return WorldMap.Maps[WorldMap.Default]
end

local function mapOf(player: Player): MapDef
	return currentMap[player] or defaultMap()
end

-- Darf man diese Karte gerade betreten? (Event-Welten nur, solange sie offen sind)
local function mapOpen(map: MapDef): boolean
	if map.World == Halloween.World.Number then
		return HollowWorld.isOpen()
	end
	return true
end

local function nodeCFrame(map: MapDef, nodeId: string): CFrame
	local node = map.ById[nodeId] or map.ById.Hub
	local position = map.Origin + node.Position + Vector3.new(0, STAND_HEIGHT, 0)
	-- neben dem Level-Punkt stehen, Blick in Kartenrichtung (-Z); am Hub ein
	-- Stück vom Tor weg, damit man nicht sofort im "Zurück"-Panel steht
	local offset = if node.Id == "Hub" then Vector3.new(0, 0, -5) else Vector3.new(0, 0, 3)
	return CFrame.new(position + offset)
end

local function setLocation(player: Player, where: "Lobby" | "Map", map: MapDef?)
	location[player] = where
	if map then
		currentMap[player] = map
	end
	player:SetAttribute(WorldMap.Attribute, if where == "Map" then mapOf(player).Id else nil)
	player:SetAttribute(LOCATION_ATTRIBUTE, where)
end

-- Knoten, an dem der Spieler die Karte betritt: zuletzt gespieltes Level dieser Karte, sonst
-- das weiteste geschaffte Level der Karte, sonst der Anfang
local function entryNode(player: Player, map: MapDef): string
	local data = DataService.get(player)
	local last = data and data.LastLevel
	if type(last) == "string" and last ~= "" and map.ById[last] then
		return last
	end
	local best, bestOrder = "Hub", -1
	if data then
		for _, node in map.Nodes do
			local def = Levels.ById[node.Id]
			local progress = def and data.Levels[node.Id]
			if
				def
				and progress
				and progress.Completed
				and (def.Kind == "Level" or def.Kind == "Boss")
				and def.Order > bestOrder
			then
				best, bestOrder = node.Id, def.Order
			end
		end
	end
	return best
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

-- Platz vor dem Kürbistor (Seite der Sternwarte); ohne Tor-Vorlage der normale Spawn
local function gateFront(): CFrame?
	local store = ReplicatedStorage:FindFirstChild("LobbyLandmarks")
	local gate = store and store:FindFirstChild(Halloween.World.Gate.Template)
	if not gate or not gate:IsA("PVInstance") then
		return nil
	end
	local pivot = gate:GetPivot().Position
	local center = Vector3.new(0, pivot.Y, 0)
	local anchor = ReplicatedStorage:FindFirstChild("SF_World")
	local origin = anchor and anchor:GetAttribute("Origin")
	if typeof(origin) == "Vector3" then
		center = Vector3.new(origin.X, pivot.Y, origin.Z)
	end
	local toward = center - pivot
	local direction = if toward.Magnitude > 1 then toward.Unit else Vector3.new(0, 0, 1)
	local stand = pivot + direction * GATE_STAND + Vector3.new(0, STAND_HEIGHT, 0)
	return CFrame.lookAt(stand, stand + direction)
end

local function enterMap(player: Player, map: MapDef)
	if location[player] == "Map" or not mapOpen(map) then
		return
	end
	local node = entryNode(player, map)
	lastNode[player] = node
	currentMap[player] = map
	moveCharacter(player, nodeCFrame(map, node))
	setLocation(player, "Map", map)
end

local function leaveMap(player: Player)
	if location[player] ~= "Map" then
		return
	end
	local map = mapOf(player)
	local spawn = if map.World == Halloween.World.Number
		then gateFront() or PlayerService.lobbySpawn()
		else PlayerService.lobbySpawn()
	if spawn then
		moveCharacter(player, spawn)
	end
	setLocation(player, "Lobby")
	PlayerService.reachedLobby(player)
end

local function onAction(player: Player, action: unknown, argument: unknown)
	if action == "Enter" or action == "Leave" then
		local now = os.clock()
		if now - (lastAction[player] or 0) < ACTION_COOLDOWN then
			return
		end
		lastAction[player] = now
		if action == "Enter" then
			-- argument: Karte (ohne Angabe die Glühwiesen)
			local map = if argument == nil then defaultMap() else WorldMap.get(argument)
			if map then
				enterMap(player, map)
			end
		else
			leaveMap(player)
		end
	elseif action == "AtNode" and type(argument) == "string" then
		-- Rücksetzpunkt beim Herunterfallen (nur Knoten, die der Spieler erreichen darf)
		local map = mapOf(player)
		local data = DataService.get(player)
		if location[player] == "Map" and data and map.ById[argument] then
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

-- Einstieg: wer zum allerersten Mal aus dem ersten Level zurückkommt, landet nicht auf der
-- Karte, sondern in der Sternwarte – dort warten die geschenkte Kapsel und die Runde mit
-- Pip (OnboardingService). Entschieden wird, sobald der Spielstand da ist und solange die
-- Figur noch nicht steht (PlayerService wartet beim Spawn kurz darauf).
local function decideLanding(player: Player, data: any)
	if not landing[player] then
		return
	end
	landing[player] = nil
	if
		location[player] == "Map"
		and player.Character == nil
		and TourCore.wants(data.Live.Onboarding, data.Levels)
	then
		setLocation(player, "Lobby")
	end
end

local function onPlayerAdded(player: Player)
	-- Ankunft aus einem Level (oder Studio-Test): direkt auf der Weltkarte starten
	local arrival = Travel.arrivalData(player)
	local returnFrom = arrival and arrival.ReturnFrom
	if not returnFrom and RunService:IsStudio() and Places.StudioStartOnMap then
		returnFrom = Places.StudioMapLevel
	end
	local map = WorldMap.forLevel(returnFrom)
	-- Laternental inzwischen geschlossen (Event vorbei): zurück in die Sternwarte. (Die
	-- Welt-Flagge kommt kurz nach dem Serverstart aus dem DataStore: so lange warten.)
	if map and map.World == Halloween.World.Number then
		MomentService.waitForFlags(5)
		-- (inzwischen gegangen: nichts mehr für ihn anlegen – PlayerRemoving ist schon gelaufen)
		if not player.Parent then
			return
		end
	end
	if map and not mapOpen(map) then
		map = nil
	end
	if returnFrom and map then
		lastNode[player] = returnFrom
		setLocation(player, "Map", map)
		-- (eine Party bleibt zusammen auf der Karte)
		if arrival and arrival.ReturnFrom and not arrival.PartyId then
			landing[player] = true
			local data = DataService.get(player)
			if data then
				decideLanding(player, data)
			end
		end
	else
		setLocation(player, "Lobby")
	end
end

-- Wer von der Karte fällt, landet wieder am letzten Level-Punkt (je Karte eine eigene Höhe)
local function startVoidWatch()
	local voidHeight: { [MapDef]: number } = {}
	for _, map in WorldMap.List do
		local lowest = math.huge
		for _, node in map.Nodes do
			lowest = math.min(lowest, node.Position.Y)
		end
		voidHeight[map] = map.Origin.Y + lowest - map.VoidDrop
	end

	local elapsed = 0
	-- wer gerade zurückgesetzt wird (moveCharacter wartet aufs Streaming: nicht im Heartbeat
	-- warten und nicht zweimal anstoßen)
	local rescuing: { [Player]: boolean } = {}
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < VOID_CHECK_INTERVAL then
			return
		end
		elapsed = 0
		for player, where in location do
			if where == "Map" and not rescuing[player] then
				local map = mapOf(player)
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root and root.Position.Y < voidHeight[map] then
					rescuing[player] = true
					task.spawn(function()
						pcall(moveCharacter, player, nodeCFrame(map, lastNode[player] or "Hub"))
						rescuing[player] = nil
					end)
				end
			end
		end
	end)
end

function MapService.start()
	PlayerService.setSpawnResolver(function(player)
		if location[player] == "Map" then
			return nodeCFrame(mapOf(player), lastNode[player] or "Hub")
		end
		return nil
	end)

	Net.on(Net.Events.MapAction, onAction)
	DataService.ProfileLoaded:Connect(decideLanding)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		location[player] = nil
		currentMap[player] = nil
		lastNode[player] = nil
		lastAction[player] = nil
		landing[player] = nil
	end)
	startVoidWatch()
end

return MapService
