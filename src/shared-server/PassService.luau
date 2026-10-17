--!strict
-- Sternenpass auf dem Server (alle Places): Punkte sammeln, Stufen abholen, Saisonwechsel.
-- Die Regeln stehen in Shared.Gameplay.PassCore, die Belohnungen in Config.Pass; dieser
-- Service hält nur zusammen, was mit Roblox-Diensten zu tun hat.
--
-- Punkte kommen auf zwei Wegen:
--   * als Belohnung ({ Kind = "PassPoints" } über Rewards.grant, z. B. von Aufgaben) –
--     dieser Service hört auf Rewards.Granted und meldet Stand und Stufenaufstieg
--   * fürs Spielen: Progress.Reported -> Config.Pass.Sources, mit weicher Tagesgrenze und dem
--     Event-Faktor "PassPoints". Diese Punkte bucht der Service selbst (ohne AuditLog-Eintrag
--     je Level – das wären zu viele).
--
-- Der Client fragt mit PassAction { Type = "Sync" | "Claim" | "ClaimAll" } und bekommt
-- PassState { Type = "State" | "Claimed" | "LevelUp" | "SeasonEnd" | "Error" }.
-- Premium kauft man im Shop (Developer Product, ShopService); gebucht wird es dort über
-- PassCore – hier steht nur PassService.sync, damit der Client den neuen Stand sieht.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Pass)
local LiveCore = require(Shared.Gameplay.LiveCore)
local Net = require(Shared.Net)
local PassCore = require(Shared.Gameplay.PassCore)
local RewardCore = require(Shared.Gameplay.RewardCore)

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.Data.DataService)
local EventService = require(script.Parent.EventService)
local Progress = require(script.Parent.Progress)
local Rewards = require(script.Parent.Rewards)

local SOURCE = "Pass"

local PassService = {}

-- zuletzt gemeldete Stufe je Spieler (für "Stufe erreicht")
local lastTier: { [Player]: number } = {}
local started = false

local function send(player: Player, payload: { [string]: any })
	if player.Parent == Players then
		Net.event(Net.Events.PassState):FireClient(player, payload)
	end
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

-- Saisonwechsel nachholen: alte Saison abschließen, offene Belohnungen gutschreiben.
-- Läuft beim Laden und vor jeder Aktion – ein Spieler kann über das Saisonende hinweg
-- online sein.
function PassService.ensureSeason(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local oldSeason = data.Live.Pass.Season
	local changed, leftovers = false, {} :: { RewardCore.Reward }
	DataService.update(player, function(current)
		changed, leftovers = PassCore.rollover(current.Live.Pass, os.time())
	end)
	if not changed then
		return
	end
	lastTier[player] = PassCore.tier(data.Live.Pass.Points)
	-- direkt im Anschluss, ohne Warten: Pass-Belohnungen brauchen keinen Inventarplatz
	local granted = Rewards.grantAll(player, leftovers, SOURCE .. ":SeasonEnd")
	if oldSeason ~= 0 and #leftovers > 0 then
		send(player, { Type = "SeasonEnd", Season = oldSeason, Rewards = granted })
	end
end

-- Stand an den Client
function PassService.sync(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	PassService.ensureSeason(player)
	local pass = data.Live.Pass
	local season = PassCore.current(os.time())
	lastTier[player] = PassCore.tier(pass.Points)
	send(player, {
		Type = "State",
		Season = pass.Season,
		Ends = if season then season.End else 0,
		Points = pass.Points,
		Premium = pass.Premium,
		Free = pass.Free,
		Paid = pass.Paid,
		Vouchers = pass.Vouchers,
		PlayPoints = if pass.PlayDay == LiveCore.dayKey(os.time()) then pass.PlayPoints else 0,
	})
end

-- Punkte sind dazugekommen (egal woher): Stufenaufstieg melden, Stand schicken
local function afterPoints(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local before = lastTier[player]
	local tier = PassCore.tier(data.Live.Pass.Points)
	PassService.sync(player)
	if before ~= nil and tier > before and data.Live.Pass.Season ~= 0 then
		send(player, { Type = "LevelUp", Tier = tier })
		Analytics.custom(player, "PassTier", tier, { "Season" .. data.Live.Pass.Season })
	end
end

-- Eine Belohnung abholen. Erst vermerken, dann vergeben (so gibt es nie etwas doppelt);
-- scheitert die Vergabe doch, wird der Vermerk zurückgenommen.
local function claimOne(player: Player, tier: number, track: PassCore.Track): RewardCore.Reward?
	local data = DataService.get(player)
	if not data then
		return nil
	end
	local pass = data.Live.Pass
	local ok, reason = PassCore.canClaim(pass, tier, track)
	if not ok then
		if reason ~= "Claimed" then
			fail(player, "pass.error." .. string.lower(reason or "tier"))
		end
		return nil
	end
	local reward = PassCore.reward(pass.Season, tier, track)
	if not reward then
		return nil
	end
	if not Rewards.canTake(player, { reward }) then
		fail(player, "reward.full")
		return nil
	end
	DataService.update(player, function(current)
		PassCore.mark(current.Live.Pass, tier, track, true)
	end)
	if not Rewards.grant(player, reward, `{SOURCE}:{track}{tier}`) then
		DataService.update(player, function(current)
			PassCore.mark(current.Live.Pass, tier, track, false)
		end)
		fail(player, "pass.error.grant")
		return nil
	end
	return reward
end

local function onClaim(player: Player, tier: unknown, track: unknown)
	if type(tier) ~= "number" or (track ~= "Free" and track ~= "Paid") then
		return
	end
	local reward = claimOne(player, tier, track :: PassCore.Track)
	if reward then
		send(player, { Type = "Claimed", Rewards = { reward } })
		PassService.sync(player)
	end
end

local function onClaimAll(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local granted: { RewardCore.Reward } = {}
	for _, entry in PassCore.claimable(data.Live.Pass) do
		local reward = claimOne(player, entry.Tier, entry.Track)
		if reward then
			table.insert(granted, reward)
		end
	end
	if #granted > 0 then
		send(player, { Type = "Claimed", Rewards = granted })
	end
	PassService.sync(player)
end

local function onAction(player: Player, payload: unknown)
	if type(payload) ~= "table" or not DataService.get(player) then
		return
	end
	local action = (payload :: any).Type
	PassService.ensureSeason(player)
	if action == "Sync" then
		PassService.sync(player)
	elseif action == "Claim" then
		onClaim(player, (payload :: any).Tier, (payload :: any).Track)
	elseif action == "ClaimAll" then
		onClaimAll(player)
	end
end

-- Punkte fürs Spielen (Progress): Tabelle aus Config.Pass.Sources, Event-Faktor, Tagesgrenze
local function onProgress(player: Player, stat: string, amount: number, _detail: string?)
	local each = Config.Sources[stat]
	if not each or each <= 0 then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	PassService.ensureSeason(player)
	if data.Live.Pass.Season == 0 then
		-- Zwischensaison: fürs Spielen gibt es dann keine Pass-Punkte
		return
	end
	local factor = EventService.modifier("PassPoints")
	local wanted = each * math.clamp(amount, 1, 10) * (if factor > 0 then factor else 1)
	local given = 0
	DataService.update(player, function(current)
		given = PassCore.addPlayPoints(current.Live.Pass, wanted, LiveCore.dayKey(os.time()))
	end)
	if given > 0 then
		afterPoints(player)
	end
end

function PassService.start()
	if started then
		return
	end
	started = true
	Net.on(Net.Events.PassAction, onAction)

	Rewards.Granted:Connect(function(player: Player, reward: RewardCore.Reward, _source: string)
		if reward.Kind == "PassPoints" then
			afterPoints(player)
		end
	end)
	Progress.Reported:Connect(onProgress)

	DataService.ProfileLoaded:Connect(function(player: Player)
		PassService.sync(player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			task.spawn(PassService.sync, player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		lastTier[player] = nil
	end)
end

return PassService
