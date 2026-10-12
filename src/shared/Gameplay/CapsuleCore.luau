--!strict
-- Sternkapseln: Wahrscheinlichkeiten und Auswahl – ohne Roblox-Dienste. Die UI zeigt
-- CapsuleCore.odds, der Server wählt mit CapsuleCore.roll aus genau derselben Tabelle.

local Capsules = require(script.Parent.Parent.Config.Capsules)
local Creatures = require(script.Parent.Parent.Config.Creatures)

export type Odds = {
	-- Chance je Sternwesen (Summe 1), absteigend sortiert
	Kinds: { { Kind: string, Chance: number } },
	-- Chance je Seltenheit (Summe 1), in der Reihenfolge von Creatures.RarityOrder
	Rarities: { { Rarity: string, Chance: number } },
	Nova: number, -- Chance, dass das Ergebnis zusätzlich Supernova ist
}

local CapsuleCore = {}

local cache: { [string]: Odds } = {}

-- Ist die Kapsel gerade erhältlich? date = { month =, day = } (os.date("!*t") des Servers)
function CapsuleCore.available(capsule: Capsules.CapsuleDef, date: { month: number, day: number }): boolean
	-- Belohnungs-Kapseln (Himmelsrisse) gibt es nie zu kaufen: nur öffnen, wenn man eine hat
	if capsule.RewardOnly then
		return false
	end
	local from, to = capsule.From, capsule.Until
	if not from or not to then
		return true
	end
	local today = date.month * 100 + date.day
	local first, last = from[1] * 100 + from[2], to[1] * 100 + to[2]
	if first <= last then
		return today >= first and today <= last
	end
	-- Zeitraum über den Jahreswechsel
	return today >= first or today <= last
end

function CapsuleCore.odds(capsule: Capsules.CapsuleDef): Odds
	local known = cache[capsule.Id]
	if known then
		return known
	end
	local chances: { [string]: number } = {}
	-- herausgehobene Wesen bekommen ihre feste Chance, der Rest teilt sich, was bleibt
	local featured = 0
	for kind, chance in capsule.Featured or {} do
		if Creatures.ById[kind] then
			chances[kind] = chance
			featured += chance
		end
	end
	local byRarity: { [string]: { string } } = {}
	for _, kind in capsule.Pool do
		local def = Creatures.ById[kind]
		if def and chances[kind] == nil and (capsule.Rarities[def.Rarity] or 0) > 0 then
			byRarity[def.Rarity] = byRarity[def.Rarity] or {}
			table.insert(byRarity[def.Rarity], kind)
		end
	end
	local weight = 0
	for rarity in byRarity do
		weight += capsule.Rarities[rarity]
	end
	for rarity, kinds in byRarity do
		local share = (1 - featured) * capsule.Rarities[rarity] / weight
		for _, kind in kinds do
			chances[kind] = share / #kinds
		end
	end

	local kindList = {}
	local rarityTotals: { [string]: number } = {}
	for kind, chance in chances do
		table.insert(kindList, { Kind = kind, Chance = chance })
		local rarity = Creatures.ById[kind].Rarity
		rarityTotals[rarity] = (rarityTotals[rarity] or 0) + chance
	end
	table.sort(kindList, function(a, b)
		if a.Chance ~= b.Chance then
			return a.Chance > b.Chance
		end
		return a.Kind < b.Kind
	end)
	local rarityList = {}
	for _, rarity in Creatures.RarityOrder do
		if rarityTotals[rarity] then
			table.insert(rarityList, { Rarity = rarity :: string, Chance = rarityTotals[rarity] })
		end
	end
	local odds: Odds = { Kinds = kindList, Rarities = rarityList, Nova = Capsules.NovaChance }
	cache[capsule.Id] = odds
	return odds
end

-- Auswahl: roll und novaRoll sind Zufallszahlen 0..1 (vom Server). Liefert Art und Supernova.
function CapsuleCore.roll(capsule: Capsules.CapsuleDef, roll: number, novaRoll: number): (string, boolean)
	local odds = CapsuleCore.odds(capsule)
	local remaining = math.clamp(roll, 0, 0.999999)
	local chosen = odds.Kinds[#odds.Kinds].Kind
	for _, entry in odds.Kinds do
		if remaining < entry.Chance then
			chosen = entry.Kind
			break
		end
		remaining -= entry.Chance
	end
	return chosen, novaRoll < odds.Nova
end

return table.freeze(CapsuleCore)
