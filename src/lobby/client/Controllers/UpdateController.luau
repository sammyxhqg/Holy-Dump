--!strict
-- Lobby-Neustart nach einem Update aus Sicht des Clients: der Server meldet die
-- Schritte (Net.Events.ServerUpdate), die UI zeigt den Hinweis (UI/Screens/UpdateScreen)
-- und beim Abflug den Ladebildschirm.
--   Restart  Hinweis mit Countdown bis zur Weiterleitung (At = Serverzeit)
--   Go       jetzt wird weitergeleitet: Ladebildschirm
--   Return   im Wartezimmer: gleich geht es zurück in die Lobby
--   Failed   Weiterleitung hat nicht geklappt, der Server versucht es erneut

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Config = require(Shared.Config.Updates)
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)
local TravelController = require(Shared.Client.Controllers.TravelController)

export type UpdateState = {
	stage: string?, -- "Restart" | "Go" | "Return" | "Failed"
	at: number, -- Serverzeit der Weiterleitung (bei "Restart")
}

local UpdateController = {}

UpdateController.Store = Store.new({ stage = nil, at = 0 } :: UpdateState)

local function apply(stage: string, at: number?)
	UpdateController.Store:set({ stage = stage, at = at or 0 })
	if stage == "Restart" or stage == "Return" then
		AudioController.play("Notice")
		-- offene Menüs schließen, damit der Hinweis nicht dahinter verschwindet
		AppStore:set({ modal = Store.None })
	elseif stage == "Go" then
		-- Ladebildschirm reist als Standbild mit (wie bei jeder Reise)
		TravelController.begin({ Destination = "Lobby" }, function() end)
	elseif stage == "Failed" then
		TravelController.fail(nil)
	end
end

function UpdateController.start()
	Net.event(Net.Events.ServerUpdate).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" or type(payload.Stage) ~= "string" then
			return
		end
		apply(payload.Stage, if type(payload.At) == "number" then payload.At else nil)
	end)
	-- im Wartezimmer steht das Attribut schon, bevor der Client zuhört
	local player = Players.LocalPlayer
	local function check()
		if
			player:GetAttribute(Config.Attribute) == "Return"
			and UpdateController.Store:get().stage == nil
		then
			apply("Return")
		end
	end
	player:GetAttributeChangedSignal(Config.Attribute):Connect(check)
	check()
end

return UpdateController
