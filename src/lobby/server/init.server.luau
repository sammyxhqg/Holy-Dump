--!strict
-- Lobby-Server: Remotes anlegen, gemeinsame Dienste (Daten, Teleport) und
-- Lobby-Services starten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
Net.setupServer()

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Services = script.Services

local order = {
	require(SharedServer.Data.DataService),
	require(SharedServer.Travel),
	require(SharedServer.CutsceneService),
	require(SharedServer.DevService),
	{
		start = function()
			require(SharedServer.Party.PartyService).start("Lobby")
		end,
	},
	-- Sternwesen: Sammlung, Kapseln, Schmiede (hier in der Sternwarte) und Tauschen
	{
		start = function()
			require(SharedServer.CreatureService).start({ Shop = true })
		end,
	},
	require(Services.TradeService),
	-- vor PlayerService: legt beim Beitritt fest, wo der Spieler spawnt
	require(Services.MapService),
	require(Services.PlayerService),
	require(Services.LevelSelectService),
	-- Himmelsriss-Portal: Stufenwahl, Tages-Riss, Leaderboard
	require(Services.RiftPortalService),
	-- Himmelsinseln: besuchen, Sockel, Bauen, Einsammeln, Likes
	require(Services.IslandService),
	-- Arena: Matchmaking über alle Server, Rang und Saison, Zeitjagd-Start
	require(Services.QueueService),
	require(Services.ArenaGateService),
	-- Neustart nach einem Update (nur hier in der Lobby, nie in laufenden Leveln)
	require(Services.UpdateService),
}

for _, service in order do
	service.start()
end
