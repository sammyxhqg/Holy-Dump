--!strict
-- Sternenpass auf dem Client: hält den Stand, den der Server zuletzt geschickt hat (Saison,
-- Punkte, Premium, abgeholte Stufen), schickt Wünsche und meldet, was dabei herauskam.
-- Entschieden wird alles auf dem Server (PassService); Stufe und Fortschritt rechnet
-- Gameplay.PassCore aus den Punkten – auf Server und Client gleich.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Pass)
local Net = require(Shared.Net)
local PassCore = require(Shared.Gameplay.PassCore)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)

local AudioController = require(script.Parent.AudioController)
local ShopController = require(script.Parent.ShopController)
local ToastController = require(script.Parent.ToastController)

export type State = {
	loaded: boolean,
	season: number, -- 0 = gerade keine Saison
	ends: number, -- Unix-Zeit (UTC), zu der die Saison endet
	points: number,
	premium: boolean,
	free: { [string]: boolean }, -- Stufe (als Text) -> abgeholt
	paid: { [string]: boolean },
	vouchers: number, -- gekaufte Premium-Spuren für eine kommende Saison
	playPoints: number, -- heute durchs Spielen verdient (für die Anzeige der Tagesgrenze)
}

local PassController = {}

PassController.Store = Store.new({
	loaded = false,
	season = 0,
	ends = 0,
	points = 0,
	premium = false,
	free = {},
	paid = {},
	vouchers = 0,
	playPoints = 0,
} :: State)

-- (neue Stufe) – z. B. für ein Aufleuchten am HUD-Knopf
PassController.LevelUp = Signal.new() :: Signal.Signal<number>

local function act(payload: { [string]: any })
	Net.event(Net.Events.PassAction):FireServer(payload)
end

function PassController.sync()
	act({ Type = "Sync" })
end

function PassController.claim(tier: number, track: PassCore.Track)
	act({ Type = "Claim", Tier = tier, Track = track })
end

function PassController.claimAll()
	act({ Type = "ClaimAll" })
end

-- Premium-Spur kaufen: der Server prüft und öffnet dann das Kauf-Fenster von Roblox
function PassController.buyPremium()
	ShopController.prompt(Config.PremiumProduct)
end

-- Der Stand in der Form, mit der PassCore rechnet
function PassController.pass(state: State): PassCore.Pass
	return {
		Season = state.season,
		Points = state.points,
		Premium = state.premium,
		Free = state.free,
		Paid = state.paid,
		Vouchers = state.vouchers,
		Carry = 0,
		PlayDay = 0,
		PlayPoints = state.playPoints,
	}
end

-- Gibt es gerade etwas abzuholen? (für einen Hinweis-Punkt am HUD-Knopf)
function PassController.claimableCount(): number
	return #PassCore.claimable(PassController.pass(PassController.Store:get()))
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		PassController.Store:set({
			loaded = true,
			season = if type(payload.Season) == "number" then payload.Season else 0,
			ends = if type(payload.Ends) == "number" then payload.Ends else 0,
			points = if type(payload.Points) == "number" then payload.Points else 0,
			premium = payload.Premium == true,
			free = if type(payload.Free) == "table" then payload.Free else {},
			paid = if type(payload.Paid) == "table" then payload.Paid else {},
			vouchers = if type(payload.Vouchers) == "number" then payload.Vouchers else 0,
			playPoints = if type(payload.PlayPoints) == "number" then payload.PlayPoints else 0,
		})
	elseif kind == "Claimed" then
		AudioController.play("Sparkle")
		ToastController.show("pass.claimed")
	elseif kind == "LevelUp" and type(payload.Tier) == "number" then
		AudioController.play("Fanfare")
		ToastController.show("pass.levelUp", tostring(payload.Tier))
		PassController.LevelUp:Fire(payload.Tier)
	elseif kind == "SeasonEnd" then
		-- offene Belohnungen der alten Saison wurden gutgeschrieben
		ToastController.show("pass.seasonEnd")
	elseif kind == "Error" and type(payload.Key) == "string" then
		ToastController.show(payload.Key)
	end
end

function PassController.start()
	Net.event(Net.Events.PassState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
	-- falls der Stand schon vor dem Start unterwegs war: noch einmal anfordern
	PassController.sync()
end

return PassController
