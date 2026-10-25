--!strict
-- Arena in der Lobby (Client): Stand fürs Arena-Menü und die Warteschlange.
--   * Ränge je Modus, Saison und Belohnungen, Kosmetik, Zeitjagd-Bestzeiten (vom Server)
--   * anstellen / verlassen, "Match gefunden" mit Frist, Abreise (Ladebildschirm)
--   * private Runde erstellen oder per Code beitreten
--   * Ranglisten und Zeitjagd-Start
-- Entschieden wird alles auf dem Server (QueueService, ArenaGateService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local ToastController = require(Shared.Client.Controllers.ToastController)
local TravelController = require(Shared.Client.Controllers.TravelController)

export type Queue = { Mode: string, Ranked: boolean, Since: number, FillAfter: number }
export type Found = { Mode: string, Ranked: boolean, Until: number }
export type Board = {
	Kind: string,
	Key: string,
	Entries: { { UserId: number, Name: string, Value: number } },
	OwnRank: number?,
}

export type State = {
	loaded: boolean,
	open: boolean, -- Arena-Place ist eingetragen
	ranked: boolean,
	rankedReason: string?,
	leaverUntil: number, -- Serverzeit, bis zu der gewertete Spiele gesperrt sind
	season: { [string]: any }?,
	seasonAt: number, -- Serverzeit, zu der season.Left galt
	modes: { [string]: { [string]: any } },
	unlocked: { [string]: boolean },
	selected: { [string]: string },
	titles: { [string]: boolean },
	trials: { [string]: number },
	stats: { [string]: number },
	queue: Queue?,
	found: Found?,
	board: Board?,
	boardLoading: boolean,
	privateCode: string?,
	seasonEnd: { Season: number, Rank: string?, Granted: { string } }?,
}

local ArenaController = {}

ArenaController.Store = Store.new({
	loaded = false,
	open = false,
	ranked = false,
	leaverUntil = 0,
	seasonAt = 0,
	modes = {},
	unlocked = {},
	selected = {},
	titles = {},
	trials = {},
	stats = {},
	boardLoading = false,
} :: any)

local function send(action: string, ...: any)
	Net.event(Net.Events.QueueAction):FireServer(action, ...)
end

function ArenaController.refresh()
	send("Open")
end

function ArenaController.join(mode: string, ranked: boolean)
	send("Join", mode, ranked)
end

function ArenaController.leave()
	send("Leave")
end

function ArenaController.select(slot: string, id: string)
	send("Select", slot, id)
end

function ArenaController.requestBoard(kind: string, key: string)
	ArenaController.Store:set({ boardLoading = true })
	send("Board", kind, key)
end

function ArenaController.startTrial(levelId: string, ghost: number?)
	send("Trial", levelId, ghost)
end

function ArenaController.createPrivate(mode: string, map: string, bots: number)
	send("Private", mode, map, bots)
end

function ArenaController.joinPrivate(code: string)
	send("Code", code)
end

function ArenaController.dismissSeasonEnd()
	ArenaController.Store:set({ seasonEnd = Store.None })
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		local at = if type(payload.At) == "number" then payload.At else workspace:GetServerTimeNow()
		ArenaController.Store:set({
			loaded = true,
			open = payload.Open == true,
			ranked = payload.Ranked == true,
			rankedReason = payload.RankedReason or Store.None,
			leaverUntil = at + (payload.LeaverLeft or 0),
			season = payload.Season or Store.None,
			seasonAt = at,
			modes = payload.Modes or {},
			unlocked = payload.Unlocked or {},
			selected = payload.Selected or {},
			titles = payload.Titles or {},
			trials = payload.Trials or {},
			stats = payload.Stats or {},
		})
	elseif kind == "Queue" then
		if type(payload.Mode) == "string" then
			ArenaController.Store:set({
				queue = {
					Mode = payload.Mode,
					Ranked = payload.Ranked == true,
					Since = payload.Since or workspace:GetServerTimeNow(),
					FillAfter = payload.FillAfter or 0,
				},
				found = Store.None,
			})
			AudioController.play("Click")
		else
			ArenaController.Store:set({ queue = Store.None, found = Store.None })
		end
	elseif kind == "Found" then
		ArenaController.Store:set({
			queue = Store.None,
			found = { Mode = payload.Mode, Ranked = payload.Ranked == true, Until = payload.Until },
		})
		AudioController.play("ArenaFound")
	elseif kind == "Depart" then
		-- der Server schickt uns gleich los: Ladebildschirm als Teleport-Bild anmelden
		ArenaController.Store:set({ found = Store.None, queue = Store.None })
		AppStore:set({ modal = Store.None })
		TravelController.begin({ Destination = "Level", LevelId = payload.LevelId }, function() end)
	elseif kind == "Board" then
		ArenaController.Store:set({
			boardLoading = false,
			board = {
				Kind = payload.Kind,
				Key = payload.Key,
				Entries = payload.Entries or {},
				OwnRank = payload.OwnRank,
			},
		})
	elseif kind == "Private" then
		ArenaController.Store:set({ privateCode = payload.Code })
	elseif kind == "SeasonEnd" then
		ArenaController.Store:set({
			seasonEnd = { Season = payload.Season, Rank = payload.Rank, Granted = payload.Granted or {} },
		})
	elseif kind == "OpenMenu" then
		-- zurück aus der Arena mit "Modus wechseln": gleich das Arena-Menü
		if AppStore:get().modal == nil then
			AppStore:set({ modal = "Arena" })
			send("Open")
		end
	elseif kind == "Leaver" then
		ToastController.show("arena.leaver.penalty", tostring(payload.Points or 0))
	elseif kind == "Error" and type(payload.Key) == "string" then
		-- lief schon der Ladebildschirm, nimmt TravelController ihn zurück und zeigt den Grund
		if AppStore:get().travel then
			TravelController.fail(payload.Key)
		else
			ToastController.show(payload.Key)
		end
	end
end

function ArenaController.start()
	Net.event(Net.Events.QueueState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
end

return ArenaController
