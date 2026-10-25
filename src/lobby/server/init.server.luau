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
	-- zuerst: beim Herunterfahren wird gespeichert, bevor irgendetwas anderes aufräumt;
	-- das Fehler-Log sieht auch Fehler beim Start der übrigen Services
	require(SharedServer.Shutdown),
	require(SharedServer.ErrorLog),
	require(SharedServer.Data.DataService),
	require(SharedServer.Travel),
	-- Einstellungen im Spielstand (bleiben über Teleports erhalten)
	require(SharedServer.SettingsSync),
	require(SharedServer.CutsceneService),
	require(SharedServer.DevService),
	-- Live-Events: Kalender und Befehle an alle Server
	require(SharedServer.EventService),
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
	-- Tägliche Belohnung, Aufgaben, Erfolge, Codes, Freunde (Einladungen nur in der Lobby)
	{
		start = function()
			require(SharedServer.LiveService).start({ Lobby = true })
		end,
	},
	require(SharedServer.AdminService),
	-- Shop und Sternenpass: Kaufabwicklung (ProcessReceipt), Game Passes, Richtlinien
	require(SharedServer.ShopService),
	-- VIP-Namensstil (Einstellungen): Wunsch prüfen, speichern, als Attribut zeigen
	require(SharedServer.NameStyleService),
	-- Halloween: Kürbislichter, Event-Shop
	require(SharedServer.HalloweenService),
	require(Services.TradeService),
	-- vor PlayerService: legt beim Beitritt fest, wo der Spieler spawnt
	require(Services.MapService),
	-- große Lobby-Szenen: Streaming-Fokus auf die Sternwarte, solange sie laufen
	require(Services.CutsceneFocusService),
	require(Services.PlayerService),
	require(Services.LevelSelectService),
	-- Einstieg: geschenkte Kapsel nach dem ersten Level, Runde mit Pip, Freischaltungen
	require(Services.OnboardingService),
	-- Sternschnuppe: landet alle 20 Minuten irgendwo auf der Insel
	require(Services.ShootingStarService),
	-- Nox-Raid (Wochenende) und geplante Server-Momente
	require(Services.RaidService),
	require(Services.MomentService),
	-- Laternental (Kürbisnacht): ob das Kürbistor steht
	require(Services.HollowGateService),
	-- Saison-Look der Lobby (Halloween-Deko) und Kürbislichter zum Aufsammeln
	require(Services.SeasonLookService),
	require(Services.PumpkinLightService),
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
