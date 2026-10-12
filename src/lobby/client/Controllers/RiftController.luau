--!strict
-- Himmelsriss-Portal auf dem Client (Lobby): hält den Stand vom Server bereit (freie
-- Stufen, Bestzeiten, die aktuellen Angebote, Tages-Riss, Leaderboard) und schickt die
-- Wünsche des Spielers. Was ein Riss enthält (Thema, Modifikatoren), rechnet die UI mit
-- Gameplay.RiftCore aus der Kennung – genau wie der Server.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AudioController = require(Shared.Client.Controllers.AudioController)
local PartyController = require(Shared.Client.Controllers.PartyController)
local ToastController = require(Shared.Client.Controllers.ToastController)
local TravelController = require(Shared.Client.Controllers.TravelController)

export type BoardEntry = { Rank: number, UserIds: { number }, Names: { string }, Time: number }

export type State = {
	loaded: boolean,
	open: boolean, -- Risse sind für diesen Spieler freigeschaltet
	unlocked: number,
	cleared: { [string]: number },
	best: { [string]: number },
	runs: number,
	splinters: number,
	offers: { [string]: string }, -- Stufe (als Text) -> Riss-Kennung
	daily: {
		Id: string,
		Day: number,
		Played: boolean,
		Time: number?,
		Party: boolean?,
		NextAt: number,
	}?,
	board: { Mode: string, Day: number, Entries: { BoardEntry }, OwnRank: number? }?,
	boardLoading: boolean,
}

local RiftController = {}

RiftController.Store = Store.new({
	loaded = false,
	open = false,
	unlocked = 1,
	cleared = {},
	best = {},
	runs = 0,
	splinters = 0,
	offers = {},
	boardLoading = false,
} :: any)

local function send(action: string, argument: any?)
	Net.event(Net.Events.RiftAction):FireServer(action, argument)
end

-- Stand neu holen (beim Öffnen des Portals)
function RiftController.refresh()
	send("Open")
end

local function begin(id: string, action: string, argument: any?)
	if PartyController.isCoop() then
		-- Koop: der Leiter schlägt den Riss vor, alle bestätigen (PartyCards); der
		-- Ladebildschirm kommt erst, wenn der Server die Reise beginnt
		if PartyController.isLeader() then
			send(action, argument)
		else
			ToastController.show("party.ready.leaderOnly")
		end
		return
	end
	AudioController.play("RiftEnter")
	TravelController.begin({ Destination = "Level", LevelId = id }, function()
		send(action, argument)
	end)
end

function RiftController.play(tier: number)
	local id = RiftController.Store:get().offers[tostring(tier)]
	if id then
		begin(id, "Start", tier)
	end
end

function RiftController.playDaily()
	local daily = RiftController.Store:get().daily
	if daily then
		begin(daily.Id, "StartDaily")
	end
end

function RiftController.requestBoard(mode: string)
	RiftController.Store:set({ boardLoading = true })
	send("Board", mode)
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		RiftController.Store:set({
			loaded = true,
			open = payload.Open == true,
			unlocked = payload.Unlocked or 1,
			cleared = payload.Cleared or {},
			best = payload.Best or {},
			runs = payload.Runs or 0,
			splinters = payload.Splinters or 0,
			offers = payload.Offers or {},
			daily = payload.Daily or Store.None,
		})
	elseif kind == "Board" then
		RiftController.Store:set({
			boardLoading = false,
			board = {
				Mode = payload.Mode,
				Day = payload.Day,
				Entries = payload.Entries or {},
				OwnRank = payload.OwnRank,
			},
		})
	elseif kind == "RankReward" then
		-- Platzierung im Tages-Riss des letzten gespielten Tages
		ToastController.show("rift.rank.reward", tostring(payload.Rank))
	elseif kind == "Error" and type(payload.Key) == "string" then
		-- lief schon der Ladebildschirm, nimmt TravelController ihn zurück und zeigt den Grund
		TravelController.fail(payload.Key)
	end
end

function RiftController.start()
	-- das Portal summt (der Bau hängt den Tag an die unsichtbare Platte im Tor)
	local function hum(part: Instance)
		AudioController.loopAt("RiftHum", part, 80)
	end
	for _, part in CollectionService:GetTagged("SF_RiftPortal") do
		hum(part)
	end
	CollectionService:GetInstanceAddedSignal("SF_RiftPortal"):Connect(hum)
	Net.event(Net.Events.RiftState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
end

return RiftController
