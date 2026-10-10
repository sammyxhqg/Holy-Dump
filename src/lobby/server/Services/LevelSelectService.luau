--!strict
-- Startet Level aus der Lobby: prüft die Freischaltung und teleportiert in
-- den Gameplay-Place. Bei Fehlern bekommt der Client einen Grund zurück.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local DataService = require(SharedServer.Data.DataService)
local Travel = require(SharedServer.Travel)

local REQUEST_COOLDOWN = 3

local LevelSelectService = {}

local lastRequest: { [Player]: number } = {}

local function onRequest(player: Player, levelId: unknown)
	if type(levelId) ~= "string" or not Levels.ById[levelId] then
		return
	end
	local now = os.clock()
	if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN or player:GetAttribute("Teleporting") then
		return
	end
	lastRequest[player] = now

	local data = DataService.waitFor(player, 20)
	if not data then
		Net.event(Net.Events.TravelFailed):FireClient(player, "travel.error.data")
		return
	end
	if not DataService.isUnlocked(data, levelId) then
		Net.event(Net.Events.TravelFailed):FireClient(player, "travel.error.locked")
		return
	end
	if not Levels.ById[levelId].Built then
		Net.event(Net.Events.TravelFailed):FireClient(player, "travel.error.notBuilt")
		return
	end

	local ok, err = Travel.toLevel(player, levelId)
	if not ok then
		warn(`[LevelSelect] {player.Name} -> {levelId}: {err}`)
		Net.event(Net.Events.TravelFailed)
			:FireClient(player, if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
	end
end

function LevelSelectService.start()
	Net.event(Net.Events.RequestPlayLevel).OnServerEvent:Connect(onRequest)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return LevelSelectService
