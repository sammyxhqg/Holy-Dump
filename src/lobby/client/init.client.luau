--!strict
-- Lobby-Client: gemeinsamer Start + Lobby-Controller und Lobby-App.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bootstrap = require(Shared.Client.Bootstrap)
local Music = require(Shared.Config.Music)

local Controllers = script.Controllers

Bootstrap.start({
	Music = Music.Lobby,
	Companion = "AfterIntro",
	Controllers = {
		-- Steuerung und Animationen wie im Level (ohne Doppelsprung/Stampfen)
		require(Shared.Client.Controllers.InputController),
		require(Shared.Client.Controllers.MovementController),
		require(Shared.Client.Controllers.AnimationController),
		require(Shared.Client.Controllers.EffectsController),
		require(Controllers.LobbyMovementController),
		require(Controllers.MapController),
		require(Controllers.GameFlowController),
		require(Controllers.TitleCameraController),
		require(Controllers.AreaController),
		require(Controllers.PartyTagController),
		require(Controllers.UpdateController),
		require(Controllers.TradeController),
		require(Controllers.RiftController),
		require(Controllers.IslandController),
		require(Controllers.ArenaController),
		require(Controllers.BadgeController),
	},
	App = require(script.UI.App),
})

-- Entwickler haben ihren Spielstand zurückgesetzt: zurück in die Sternwarte,
-- dort beginnt alles von vorn (Intro beim nächsten Betreten der Karte)
local AppStore = require(Shared.Client.Stores.AppStore)
local DevController = require(Shared.Client.Controllers.DevController)
local MapController = require(Controllers.MapController)
local Store = require(Shared.Util.Store)
DevController.DataReset:Connect(function()
	AppStore:set({ modal = Store.None })
	MapController.leave()
end)

-- Reise aus der Weltkarte fehlgeschlagen (gesperrt, Studio, Teleport-Fehler)
local Net = require(Shared.Net)
local TravelController = require(Shared.Client.Controllers.TravelController)
Net.event(Net.Events.TravelFailed).OnClientEvent:Connect(function(reason)
	TravelController.fail(if type(reason) == "string" then reason else "travel.error.failed")
end)

-- Party: alle sind bereit, der Server schickt die Gruppe gemeinsam ins Level
local PartyController = require(Shared.Client.Controllers.PartyController)
PartyController.onMessage = function(payload)
	if type(payload) == "table" and payload.Type == "Travel" and type(payload.LevelId) == "string" then
		AppStore:set({ modal = Store.None })
		TravelController.begin({ Destination = "Level", LevelId = payload.LevelId }, function() end)
	end
end
