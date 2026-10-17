--!strict
-- Belohnungen vergeben und Währungen ausgeben – die eine Stelle dafür ab Phase 8.
-- Kalender, Aufgaben, Erfolge, Codes, Sternenpass, Events, Shop und Admin-Panel rufen hier an;
-- so steht jede Vergabe im AuditLog und jede Währungsbewegung in den Analytics.
--
--   Rewards.grant(player, reward, source)            eine Belohnung (Shared.Gameplay.RewardCore)
--   Rewards.grantAll(player, rewards, source)        mehrere; bricht nichts ab, zählt Erfolge
--   Rewards.canTake(player, rewards)                 passt alles ins Inventar? (Sternwesen)
--   Rewards.spend(player, currency, amount, source)  "Stardust" oder Event-Währung ausgeben
--   Rewards.balance(player, currency)
--   Rewards.Granted                                  Signal (player, reward, source)
--
-- source ist ein kurzer fester Text ("Daily", "Quest", "Pass", "Code:WELCOME", "Shop:Offer3"):
-- er landet im AuditLog und als Herkunft in den Wirtschafts-Events.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Capsules = require(Shared.Config.Capsules)
local Creatures = require(Shared.Config.Creatures)
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Seasons = require(Shared.Config.Seasons)
local Signal = require(Shared.Util.Signal)

local Analytics = require(script.Parent.Analytics)
local AuditLog = require(script.Parent.AuditLog)
local Cosmetics = require(script.Parent.Cosmetics)
local CreatureService = require(script.Parent.CreatureService)
local DataService = require(script.Parent.Data.DataService)

local Rewards = {}

Rewards.Granted = Signal.new() :: Signal.Signal<Player, RewardCore.Reward, string>

-- Passt alles ins Inventar? (nur Sternwesen brauchen Platz)
function Rewards.canTake(player: Player, rewards: { RewardCore.Reward }): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	local creatures = 0
	for _, reward in rewards do
		if reward.Kind == "Creature" then
			creatures += RewardCore.amount(reward)
		end
	end
	return creatures == 0 or CreatureCore.hasSpace(data, creatures)
end

function Rewards.balance(player: Player, currency: string): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	if currency == "Stardust" then
		return data.Stardust
	end
	return data.Live.Events.Currency[currency] or 0
end

-- Eine Belohnung vergeben. false: nicht vergeben (unbekannte Id, Inventar voll, kein Spielstand).
function Rewards.grant(player: Player, reward: RewardCore.Reward, source: string): boolean
	local data = DataService.get(player)
	if not data or not RewardCore.valid(reward) then
		return false
	end
	local kind = reward.Kind
	local amount = RewardCore.amount(reward)
	-- unendlich (z. B. eine verrutschte Eingabe im Admin-Panel) würde den Spielstand
	-- unspeicherbar machen
	if amount ~= amount or amount >= math.huge then
		return false
	end
	local id = reward.Id or ""
	local ok = false

	if kind == "Stardust" then
		ok = DataService.update(player, function(current)
			current.Stardust += amount
		end)
		if ok then
			Analytics.economy(player, "Source", "Stardust", amount, data.Stardust, source)
		end
	elseif kind == "Currency" then
		ok = DataService.update(player, function(current)
			local wallet = current.Live.Events.Currency
			wallet[id] = (wallet[id] or 0) + amount
		end)
		if ok then
			Analytics.economy(player, "Source", id, amount, data.Live.Events.Currency[id] or 0, source)
		end
	elseif kind == "Splinters" then
		ok = DataService.update(player, function(current)
			current.Rifts.Splinters += amount
		end)
	elseif kind == "PassPoints" then
		ok = DataService.update(player, function(current)
			current.Live.Pass.Points += amount
		end)
	elseif kind == "Capsule" then
		ok = Capsules.ById[id] ~= nil and CreatureService.grantCapsule(player, id, amount, source)
	elseif kind == "Creature" then
		if Creatures.ById[id] and CreatureCore.hasSpace(data, amount) then
			ok = true
			for _ = 1, amount do
				if not CreatureService.grant(player, id, "Reward", source, reward.Nova) then
					ok = false
				end
			end
		end
	elseif kind == "Cosmetic" then
		if Seasons.CosmeticById[id] then
			ok = DataService.update(player, function(current)
				current.Arena.Unlocked[id] = true
			end)
			if ok then
				Cosmetics.publish(player, data)
			end
		end
	elseif kind == "Deco" then
		ok = DataService.update(player, function(current)
			current.Live.Deco[id] = true
		end)
	elseif kind == "Title" then
		ok = DataService.update(player, function(current)
			current.Titles[id] = true
		end)
	end

	if ok then
		-- (Sternwesen und Kapseln schreibt der CreatureService selbst ins Protokoll)
		if kind ~= "Creature" and kind ~= "Capsule" then
			AuditLog.write(
				player.UserId,
				"Reward",
				{ Kind = kind, Id = reward.Id, Amount = amount, Source = source }
			)
		end
		Rewards.Granted:Fire(player, reward, source)
	end
	return ok
end

-- Mehrere Belohnungen; liefert, was wirklich vergeben wurde
function Rewards.grantAll(
	player: Player,
	rewards: { RewardCore.Reward },
	source: string
): { RewardCore.Reward }
	local granted = {}
	for _, reward in rewards do
		if Rewards.grant(player, reward, source) then
			table.insert(granted, reward)
		end
	end
	return granted
end

-- Währung ausgeben ("Stardust" oder Event-Währung). false: reicht nicht.
-- sku = was gekauft wurde (für die Analytics, z. B. "Offer:AuraComet").
function Rewards.spend(
	player: Player,
	currency: string,
	amount: number,
	source: string,
	sku: string?
): boolean
	local data = DataService.get(player)
	local cost = math.floor(amount)
	-- (NaN und unendlich nie verbuchen: der Spielstand ließe sich danach nicht mehr speichern)
	if
		not data
		or cost ~= cost
		or cost < 0
		or cost >= math.huge
		or Rewards.balance(player, currency) < cost
	then
		return false
	end
	local ok = DataService.update(player, function(current)
		if currency == "Stardust" then
			current.Stardust -= cost
		else
			current.Live.Events.Currency[currency] = (current.Live.Events.Currency[currency] or 0) - cost
		end
	end)
	if ok then
		AuditLog.write(
			player.UserId,
			"Spend",
			{ Currency = currency, Amount = cost, Source = source, Sku = sku }
		)
		Analytics.economy(player, "Sink", currency, cost, Rewards.balance(player, currency), source, sku)
	end
	return ok
end

return Rewards
