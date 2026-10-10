--!strict
-- Entwickler-Werkzeuge (Config.Developers). Läuft in beiden Places.
--   * markiert Entwickler mit dem Spieler-Attribut "SF_Dev" (für die UI)
--   * DevAction "ResetData": setzt den EIGENEN Spielstand auf den Anfang zurück
-- Jede Aktion wird hier geprüft – der Client darf nichts davon allein.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Developers = require(Shared.Config.Developers)
local Net = require(Shared.Net)

local DataService = require(script.Parent.Data.DataService)

local ACTION_COOLDOWN = 3

local DevService = {}

local lastAction: { [Player]: number } = {}

function DevService.isDeveloper(player: Player): boolean
	if Developers.Studio and RunService:IsStudio() then
		return true
	end
	return table.find(Developers.UserIds, player.UserId) ~= nil
end

local function onPlayer(player: Player)
	player:SetAttribute("SF_Dev", DevService.isDeveloper(player))
end

function DevService.start()
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
	end)

	Net.event(Net.Events.DevAction).OnServerEvent:Connect(function(player, action)
		if not DevService.isDeveloper(player) then
			return
		end
		local now = os.clock()
		if now - (lastAction[player] or -math.huge) < ACTION_COOLDOWN then
			return
		end
		lastAction[player] = now

		if action == "ResetData" then
			local ok = DataService.reset(player)
			if ok then
				print(`[Dev] {player.Name} hat den eigenen Spielstand zurückgesetzt`)
			end
			Net.event(Net.Events.DevResult):FireClient(player, "ResetData", ok)
		end
	end)
end

return DevService
