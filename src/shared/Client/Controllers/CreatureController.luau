--!strict
-- Sternwesen auf dem Client: hält die eigene Sammlung (Store), schickt Wünsche an den
-- Server und meldet, was dabei herauskam. Entschieden wird alles auf dem Server
-- (CreatureService) – hier steht nur, was er zuletzt geschickt hat.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)
local ToastController = require(script.Parent.ToastController)
local TradeCore = require(Shared.Gameplay.TradeCore)

export type CreatureState = {
	loaded: boolean,
	creatures: { [string]: CreatureCore.Creature },
	equipped: { string },
	slots: number, -- Plätze im Inventar (samt Game Pass)
	maxEquipped: number, -- Plätze für Begleiter: drei, mit Game Pass vier
	catalog: { Seen: { [string]: boolean }, Nova: { [string]: boolean }, Claimed: { [string]: boolean } },
	capsules: { [string]: number },
	titles: { [string]: boolean },
	trades: { TradeCore.HistoryEntry },
	tradeUnlocked: boolean,
	tradeAfter: number, -- Sekunden Spielzeit, die bis zum Tauschen noch fehlen
	splinters: number, -- Riss-Splitter (Zutat für die Sternschmiede)
	displayed: { [string]: string }, -- Sockel-Nummer -> Sternwesen auf der Himmelsinsel
}

export type OpenResult = { Uuid: string, Kind: string, Nova: boolean, New: boolean }

export type Announcement = { Type: string, UserId: number, Name: string, Kind: string, Nova: boolean }

local CreatureController = {}

CreatureController.Store = Store.new({
	loaded = false,
	creatures = {},
	equipped = { "", "", "" },
	slots = 0,
	maxEquipped = 3,
	catalog = { Seen = {}, Nova = {}, Claimed = {} },
	capsules = {},
	titles = {},
	trades = {},
	tradeUnlocked = false,
	tradeAfter = 0,
} :: CreatureState)

-- (Kapsel-Id, Ergebnisse) – die Kapsel-Maschine spielt daraus die Öffnung
CreatureController.Opened = Signal.new() :: Signal.Signal<string, { OpenResult }>
-- (Id, Art, Stufe, Supernova) – Ergebnis der Sternschmiede
CreatureController.Forged = Signal.new() :: Signal.Signal<string, string, number, boolean>
-- (Id, Art, Supernova, Herkunft) – ein Sternwesen ist dazugekommen (Käfig, Belohnung)
CreatureController.Gained = Signal.new() :: Signal.Signal<string, string, boolean, string>
-- (Kapsel-Id, Anzahl) – Kapseln geschenkt bekommen
CreatureController.CapsuleGift = Signal.new() :: Signal.Signal<string, number>
-- (Meilenstein-Id, Belohnung)
CreatureController.Claimed = Signal.new() :: Signal.Signal<string, { [string]: any }>
-- Banner für alle: jemand hat etwas Seltenes gefunden
CreatureController.Announced = Signal.new() :: Signal.Signal<Announcement>
-- Der Server hat einen Wunsch abgelehnt (Locale-Schlüssel)
CreatureController.Failed = Signal.new() :: Signal.Signal<string>

local function act(...: any)
	Net.event(Net.Events.CreatureAction):FireServer(...)
end

function CreatureController.equip(uuid: string, slot: number?)
	act("Equip", uuid, slot)
end

function CreatureController.unequip(uuid: string)
	act("Unequip", uuid)
end

function CreatureController.setLocked(uuid: string, locked: boolean)
	act("Lock", uuid, locked)
end

-- pay: "Stardust" (kaufen) oder "Owned" (eine Kapsel aus dem Vorrat)
function CreatureController.open(capsuleId: string, amount: number, pay: "Stardust" | "Owned")
	act("Open", capsuleId, amount, pay)
end

-- splinter: einen Riss-Splitter einsetzen (höhere Supernova-Chance)
function CreatureController.forge(uuids: { string }, splinter: boolean?)
	act("Forge", uuids, splinter == true)
end

function CreatureController.claim(milestoneId: string)
	act("Claim", milestoneId)
end

-- Ist dieses Sternwesen gerade ausgerüstet?
function CreatureController.isEquipped(uuid: string): boolean
	return table.find(CreatureController.Store:get().equipped, uuid) ~= nil
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		CreatureController.Store:set({
			loaded = true,
			creatures = if type(payload.Creatures) == "table" then payload.Creatures else {},
			equipped = if type(payload.Equipped) == "table" then payload.Equipped else { "", "", "" },
			slots = if type(payload.Slots) == "number" then payload.Slots else 0,
			maxEquipped = if type(payload.MaxEquipped) == "number" then payload.MaxEquipped else 3,
			catalog = if type(payload.Catalog) == "table"
				then payload.Catalog
				else { Seen = {}, Nova = {}, Claimed = {} },
			capsules = if type(payload.Capsules) == "table" then payload.Capsules else {},
			titles = if type(payload.Titles) == "table" then payload.Titles else {},
			trades = if type(payload.Trades) == "table" then payload.Trades else {},
			tradeUnlocked = payload.TradeUnlocked == true,
			tradeAfter = if type(payload.TradeAfter) == "number" then payload.TradeAfter else 0,
			splinters = if type(payload.Splinters) == "number" then payload.Splinters else 0,
			displayed = if type(payload.Displayed) == "table" then payload.Displayed else {},
		})
	elseif kind == "Opened" and type(payload.Results) == "table" then
		CreatureController.Opened:Fire(payload.Capsule, payload.Results)
	elseif kind == "Forged" then
		CreatureController.Forged:Fire(payload.Uuid, payload.Kind, payload.Level, payload.Nova == true)
	elseif kind == "Gained" then
		CreatureController.Gained:Fire(payload.Uuid, payload.Kind, payload.Nova == true, payload.Origin)
	elseif kind == "CapsuleGift" then
		CreatureController.CapsuleGift:Fire(payload.Capsule, payload.Count or 1)
		ToastController.show("capsule.gift")
	elseif kind == "Claimed" then
		CreatureController.Claimed:Fire(payload.Id, payload.Reward or {})
	elseif kind == "Error" and type(payload.Key) == "string" then
		CreatureController.Failed:Fire(payload.Key)
		ToastController.show(payload.Key)
	end
end

function CreatureController.start()
	Net.event(Net.Events.CreatureState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
	Net.event(Net.Events.Announce).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Type == "Creature" then
			CreatureController.Announced:Fire(payload)
		end
	end)
	-- falls der Stand schon vor dem Start unterwegs war: noch einmal anfordern
	act("Sync")
end

return CreatureController
