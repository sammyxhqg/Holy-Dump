--!strict
-- Tauschen auf dem Client: hält Anfragen und den laufenden Tausch (Store) und schickt
-- Wünsche an den Server. Geprüft und getauscht wird nur dort (TradeService) – der Client
-- zeigt, was der Server zuletzt gemeldet hat.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Net = require(Shared.Net)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)
local Store = require(Shared.Util.Store)
local ToastController = require(Shared.Client.Controllers.ToastController)
local Trading = require(Shared.Config.Trading)

export type Person = { UserId: number, Name: string, Expires: number? }
export type Offered = { Uuid: string, Kind: string, Level: number, Nova: boolean }

export type Session = {
	Id: string,
	Partner: Person,
	Mine: { Offer: { string }, Ready: boolean, Confirmed: boolean },
	Theirs: { Offer: { Offered }, Ready: boolean, Confirmed: boolean },
	ChangedBy: number?,
	ChangedAt: number,
	CountdownEnd: number?,
	Executing: boolean?,
	Warnings: { string },
}

export type TradeState = {
	incoming: { Person }, -- Anfragen an mich
	outgoing: Person?, -- meine offene Anfrage
	session: Session?,
	-- Ausgang des letzten Tauschs (bis zum nächsten oder bis er weggeklickt wird)
	result: { Success: boolean, Reason: string }?,
}

local CLOSE_REASONS = {
	Done = true,
	Cancelled = true,
	Left = true,
	Storage = true,
	Changed = true,
	Full = true,
	Invalid = true,
}

local TradeController = {}

TradeController.Store = Store.new({
	incoming = {},
	outgoing = nil,
	session = nil,
	result = nil,
} :: TradeState)

local function act(...: any)
	Net.event(Net.Events.TradeAction):FireServer(...)
end

function TradeController.request(userId: number)
	act("Request", userId)
end

function TradeController.accept(userId: number)
	act("Accept", userId)
end

function TradeController.decline(userId: number)
	act("Decline", userId)
end

function TradeController.setOffer(uuids: { string })
	act("Offer", uuids)
end

function TradeController.setReady(ready: boolean)
	act("Ready", ready)
end

function TradeController.confirm()
	act("Confirm")
end

function TradeController.cancel()
	act("Cancel")
end

function TradeController.clearResult()
	TradeController.Store:set({ result = Store.None })
end

local function without(list: { Person }, userId: number): { Person }
	local result = {}
	for _, person in list do
		if person.UserId ~= userId then
			table.insert(result, person)
		end
	end
	return result
end

local function onState(payload: { [string]: any })
	local store = TradeController.Store
	local kind = payload.Type
	if kind == "Request" and type(payload.From) == "table" then
		local list = without(store:get().incoming, payload.From.UserId)
		table.insert(
			list,
			{ UserId = payload.From.UserId, Name = payload.From.Name, Expires = payload.Expires }
		)
		store:set({ incoming = list })
		AudioController.play("TradeRequest")
	elseif kind == "RequestSent" and type(payload.To) == "table" then
		store:set({
			outgoing = { UserId = payload.To.UserId, Name = payload.To.Name, Expires = payload.Expires },
		})
	elseif kind == "RequestGone" then
		if type(payload.From) == "number" then
			store:set({ incoming = without(store:get().incoming, payload.From) })
		end
		if type(payload.To) == "number" then
			local outgoing = store:get().outgoing
			if outgoing and outgoing.UserId == payload.To then
				store:set({ outgoing = Store.None })
				if payload.Declined then
					ToastController.show("trade.declined", outgoing.Name)
				elseif payload.Expired then
					ToastController.show("trade.expired", outgoing.Name)
				end
			end
		end
	elseif kind == "Session" then
		local first = store:get().session == nil
		store:set({
			session = payload :: any,
			incoming = {},
			outgoing = Store.None,
			result = Store.None,
		})
		-- der Tausch beginnt: das Fenster geht von selbst auf (auch auf der Weltkarte – dort
		-- gibt es keinen Weg zum Trading-Platz, ohne Fenster bliebe der Tausch unsichtbar hängen)
		local phase = AppStore:get().phase
		if first and (phase == "Lobby" or phase == "Map") then
			AudioController.play("Open") -- (wie jedes Menü, das sich öffnet)
			AppStore:set({ modal = "Trade" })
		end
	elseif kind == "Closed" then
		local reason = if type(payload.Reason) == "string" then payload.Reason else "Invalid"
		if reason == "FullA" or reason == "FullB" then
			reason = "Full"
		elseif not CLOSE_REASONS[reason] then
			reason = "Invalid"
		end
		store:set({ session = Store.None, result = { Success = payload.Success == true, Reason = reason } })
		if payload.Success then
			AudioController.play("TradeDone")
		end
	elseif kind == "Error" and type(payload.Key) == "string" then
		ToastController.show(payload.Key)
	end
end

function TradeController.start()
	Net.event(Net.Events.TradeState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)

	-- Einstellung "Tauschanfragen": der Server lässt dann niemanden anfragen
	local allowed = SettingsStore.get(Trading.SettingId) ~= false
	act("Allow", allowed)
	SettingsStore.Changed:Connect(function()
		local now = SettingsStore.get(Trading.SettingId) ~= false
		if now ~= allowed then
			allowed = now
			act("Allow", now)
		end
	end)

	-- Das Fenster verschwindet, weil der Spieler die Sternwarte verlässt (Weltkarte, Insel,
	-- Reise, Abblende): der Tausch bricht ab, statt unsichtbar weiterzulaufen
	AppStore.Changed:Connect(function(state, previous)
		local session = TradeController.Store:get().session
		if
			session
			and not session.Executing
			and previous.modal == "Trade"
			and state.modal ~= "Trade"
			and (state.phase ~= previous.phase or state.travel ~= nil or state.fade == true)
		then
			TradeController.cancel()
		end
	end)

	-- abgelaufene Anfragen verschwinden auch, wenn die Nachricht des Servers ausbleibt
	task.spawn(function()
		while true do
			task.wait(1)
			local state = TradeController.Store:get()
			local clock = workspace:GetServerTimeNow()
			local changed = false
			local kept = {}
			for _, person in state.incoming do
				if person.Expires and person.Expires + 1 < clock then
					changed = true
				else
					table.insert(kept, person)
				end
			end
			if changed then
				TradeController.Store:set({ incoming = kept })
			end
			if state.outgoing and state.outgoing.Expires and state.outgoing.Expires + 1 < clock then
				TradeController.Store:set({ outgoing = Store.None })
			end
		end
	end)
end

return TradeController
