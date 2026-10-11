--!strict
-- Entwickler-Werkzeuge auf dem Client (nur wirksam, wenn der Server den
-- Spieler als Entwickler markiert hat, Attribut "SF_Dev").
-- resetData() bittet den Server, den eigenen Spielstand zurückzusetzen;
-- DataReset feuert, wenn das geklappt hat (Places bringen den Spieler dann an
-- einen sauberen Startpunkt).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local ToastController = require(script.Parent.ToastController)

local DevController = {}

DevController.DataReset = Signal.new() :: Signal.Signal<>

export type Message = { UserId: number, Name: string, Display: string, Text: string }

-- Ein Entwickler hat allen geschrieben (UI: Screens/DevMessageBanner)
DevController.Message = Signal.new() :: Signal.Signal<Message>

function DevController.isDeveloper(): boolean
	return Players.LocalPlayer:GetAttribute("SF_Dev") == true
end

function DevController.resetData()
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer("ResetData")
	end
end

-- Testmaterial für die Sammlung: "GrantStardust", "GrantCapsules" oder "GrantCreatures"
function DevController.grant(action: string)
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer(action)
	end
end

export type Gift = {
	Scope: "All" | "Server" | "User" | "Name", -- alle online, dieser Server, ein Spieler
	UserId: number?, -- Scope "User"
	Name: string?, -- Scope "Name": Roblox-Name (der Spieler darf auf einem anderen Server sein)
	Kind: "Stardust" | "Capsule" | "Creature",
	Item: string?, -- Kapsel- oder Sternwesen-Id
	Amount: number, -- nur Mengen aus Config.DevGifts
	Nova: boolean?,
}

-- Anderen Spielern etwas schenken; der Server prüft alles und meldet, bei wie vielen es ankam
function DevController.gift(gift: Gift)
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer("Gift", gift)
	end
end

-- Nachricht an alle Spieler auf allen Servern; der Server filtert den Text und verteilt ihn
function DevController.sendMessage(text: string)
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer("Message", text)
	end
end

-- Alle Lobby-Server sofort neu starten (nach dem Veröffentlichen eines Updates)
function DevController.restartLobbies()
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer("RestartLobbies")
	end
end

function DevController.start()
	Net.event(Net.Events.DevMessage).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		local userId, name, display, text = payload.UserId, payload.Name, payload.Display, payload.Text
		if
			type(userId) == "number"
			and type(name) == "string"
			and type(display) == "string"
			and type(text) == "string"
		then
			DevController.Message:Fire({ UserId = userId, Name = name, Display = display, Text = text })
		end
	end)
	Net.event(Net.Events.DevResult).OnClientEvent:Connect(function(action, ok, failed)
		if action == "Gift" then
			-- ok = bei so vielen Spielern angekommen, failed = bei so vielen nicht
			local given = if type(ok) == "number" then ok else 0
			local missed = if type(failed) == "number" then failed else 0
			if given > 0 then
				ToastController.show("dev.gift.done", tostring(given))
			end
			if missed > 0 then
				ToastController.show("dev.gift.failed", tostring(missed))
			elseif given == 0 then
				ToastController.show("dev.gift.none")
			end
		elseif action == "Message" then
			-- failed = hier: hat die Nachricht auch die anderen Server erreicht?
			ToastController.show(
				if not ok
					then "dev.message.failed"
					elseif failed then "dev.message.sent"
					else "dev.message.local"
			)
		elseif action == "MessageWait" then
			ToastController.show("dev.message.wait")
		elseif action == "GiftUnknown" then
			ToastController.show("dev.gift.unknown")
		elseif action == "Received" then
			-- Geschenk eines Entwicklers (Kapseln und Sternwesen melden sich selbst)
			ToastController.show("dev.gift.received", tostring(ok))
		elseif action == "RestartLobbies" then
			ToastController.show(if ok then "dev.restart.done" else "dev.restart.failed")
		elseif action == "Grant" then
			ToastController.show(if ok then "dev.grant.done" else "dev.grant.failed")
		elseif action == "ResetData" then
			ToastController.show(if ok then "dev.reset.done" else "dev.reset.failed")
			if ok then
				DevController.DataReset:Fire()
			end
		end
	end)
end

return DevController
