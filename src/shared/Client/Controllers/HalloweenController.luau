--!strict
-- Kürbisnacht (Halloween) auf dem Client: ob das Event läuft und bis wann, der Kauf im
-- Event-Shop und die Hinweise, wenn es Kürbislichter gibt. Einen eigenen Stand hält der
-- Controller nicht: ob das Event läuft, steht im Store des EventControllers; die Kürbislichter
-- sind ein Spieler-Attribut (HalloweenCore.Attribute); was schon gekauft ist, weiß der
-- ShopController (Kosmetik und Deko). Entschieden wird alles auf dem Server (HalloweenService).
--
--   HalloweenController.activeIn(state)   läuft die Kürbisnacht? (state = EventController.State;
--                                         für useStore(EventController.Store, ...))
--   HalloweenController.active()          dasselbe mit dem aktuellen Stand
--   HalloweenController.endsIn(state)     Ende (Unix-Sekunden UTC, ausschließlich)
--   HalloweenController.lights()          Kürbislichter des Spielers
--   HalloweenController.buy(key)          Angebot aus Config.Halloween.Shop kaufen

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Halloween)
local HalloweenCore = require(Shared.Gameplay.HalloweenCore)
local Net = require(Shared.Net)

local AudioController = require(script.Parent.AudioController)
local EventController = require(script.Parent.EventController)
local ShopController = require(script.Parent.ShopController)
local ToastController = require(script.Parent.ToastController)

local HalloweenController = {}

local started = false

local function running(state: EventController.State): EventController.ActiveEvent?
	for _, event in state.active do
		if event.Type == Config.EventType then
			return event
		end
	end
	return nil
end

function HalloweenController.activeIn(state: EventController.State): boolean
	-- solange der Server noch nichts gemeldet hat, entscheidet der Zeitraum
	local known: boolean? = if state.loaded then running(state) ~= nil else nil
	return HalloweenCore.active(EventController.now(), known)
end

function HalloweenController.active(): boolean
	return HalloweenController.activeIn(EventController.Store:get())
end

-- Wann die Kürbisnacht endet: das Ende des laufenden Events (bei einem Test durch einen
-- Admin also dessen Ende), sonst das Ende des Zeitraums
function HalloweenController.endsIn(state: EventController.State): number
	local event = running(state)
	return if event then event.EndsAt else Config.To
end

function HalloweenController.lights(): number
	local value = Players.LocalPlayer:GetAttribute(HalloweenCore.Attribute)
	return if type(value) == "number" then value else 0
end

function HalloweenController.buy(key: string)
	Net.event(Net.Events.EventAction):FireServer("HalloweenBuy", key)
end

local function onMessage(message: { [string]: any })
	local kind = message.Type
	if kind == "HalloweenGain" or kind == "HalloweenLight" then
		if type(message.Amount) == "number" then
			AudioController.play("Sparkle")
			ToastController.show("halloween.gain", tostring(math.floor(message.Amount)))
		end
	elseif kind == "HalloweenCapped" then
		ToastController.show("halloween.capped")
	elseif kind == "HalloweenBought" then
		AudioController.play("Sparkle")
		ToastController.show("shop.bought")
		ShopController.celebrate("Halloween", message.Key, message.Reward)
	elseif kind == "HalloweenError" and type(message.Key) == "string" then
		ToastController.show(message.Key)
	end
end

function HalloweenController.start()
	if started then
		return
	end
	started = true
	EventController.Message:Connect(onMessage)
end

return HalloweenController
