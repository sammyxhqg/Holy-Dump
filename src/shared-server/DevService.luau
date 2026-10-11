--!strict
-- Entwickler-Werkzeuge (Config.Developers). Läuft in beiden Places.
--   * markiert Entwickler mit dem Spieler-Attribut "SF_Dev" (für die UI)
--   * DevAction "ResetData": setzt den EIGENEN Spielstand auf den Anfang zurück
--   * DevAction "GrantStardust" / "GrantCapsules" / "GrantCreatures": Testmaterial für die
--     Sammlung (nur für den eigenen Spielstand, steht im AuditLog)
--   * DevAction "RestartLobbies": startet sofort alle Lobby-Server neu (nach einem
--     Update; die Spieler werden weitergeleitet, siehe lobby UpdateService)
-- Jede Aktion wird hier geprüft – der Client darf nichts davon allein.

local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Developers = require(Shared.Config.Developers)
local Net = require(Shared.Net)
local Updates = require(Shared.Config.Updates)

local DataService = require(script.Parent.Data.DataService)

local ACTION_COOLDOWN = 3

local AuditLog = require(script.Parent.AuditLog)
local CreatureService = require(script.Parent.CreatureService)
local Creatures = require(Shared.Config.Creatures)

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

	Net.on(Net.Events.DevAction, function(player, action)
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
		elseif action == "GrantStardust" then
			local ok = DataService.update(player, function(data)
				data.Stardust += 2000
			end)
			AuditLog.write(player.UserId, "DevGrant", { Stardust = 2000 })
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "GrantCapsules" then
			local ok = CreatureService.grantCapsule(player, "Normal", 5, "Dev")
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "GrantCreatures" then
			-- drei gleiche (für die Schmiede) und zwei zufällige
			local kinds = { "Twinkle", "Twinkle", "Twinkle" }
			while #kinds < 5 do
				local def = Creatures.List[math.random(#Creatures.List)]
				if def.Rarity ~= "BlackStar" then
					table.insert(kinds, def.Id)
				end
			end
			local ok = true
			for _, kind in kinds do
				ok = CreatureService.grant(player, kind, "Dev") ~= nil and ok
			end
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "RestartLobbies" then
			-- erreicht jeden laufenden Lobby-Server (auch diesen, wenn es einer ist)
			local ok = pcall(function()
				MessagingService:PublishAsync(Updates.RestartTopic, player.Name)
			end)
			print(`[Dev] {player.Name} startet alle Lobby-Server neu: {ok}`)
			Net.event(Net.Events.DevResult)
				:FireClient(player, "RestartLobbies", ok and not RunService:IsStudio())
		end
	end)
end

return DevService
