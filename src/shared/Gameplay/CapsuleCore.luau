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

-- Grenzen für Event-Faktoren (Glück, Supernova)
local LUCK_MAX = 5
local FEATURED_MAX = 0.5
local NOVA_MAX_FACTOR = 5
local NOVA_MAX_CHANCE = 0.25

local cache: { [string]: Odds } = {}

-- Ist die Kapsel gerade erhältlich? date = { month =, day = } (os.date("!*t") des Servers).
-- Event-Kapseln (Window) rechnen mit dem Zeitpunkt now (Unix-Sekunden UTC, sonst os.time()).
function CapsuleCore.available(
	capsule: Capsules.CapsuleDef,
	date: { month: number, day: number },
	now: number?
): boolean
	-- Belohnungs-Kapseln (Himmelsrisse) gibt es nie zu kaufen: nur öffnen, wenn man eine hat
	if capsule.RewardOnly then
		return false
	end
	local window = capsule.Window
	if window then
		-- (Serverzeit – auch auf dem Client: dessen Uhr kann falsch gehen)
		local time = now or workspace:GetServerTimeNow()
		return time >= window.From and time < window.To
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

-- Supernova-Chance während eines Events: base * factor, aber nie mehr als das Fünffache
-- und nie über 25 % (was ohnehin schon höher liegt, bleibt, wie es ist)
function CapsuleCore.novaChance(base: number, factor: number?): number
	local scale = factor or 1
	if scale <= 1 then
		return base * math.max(0, scale)
	end
	return math.max(base, math.min(base * scale, base * NOVA_MAX_FACTOR, NOVA_MAX_CHANCE))
end

-- luck / novaFactor: Event-Faktoren (EventService.modifier "CapsuleLuck" / "NovaChance").
-- Glück hebt die Gewichte aller Seltenheiten über der häufigsten an, danach wird neu
-- normiert – es wird nie neu gewürfelt. Ohne Faktoren (oder 1) gilt genau die Tabelle der Kapsel.
function CapsuleCore.odds(capsule: Capsules.CapsuleDef, luck: number?, novaFactor: number?): Odds
	local luckFactor = math.clamp(luck or 1, 0.1, LUCK_MAX)
	local novaScale = novaFactor or 1
	local cacheKey = if luckFactor == 1 and novaScale == 1
		then capsule.Id
		else `{capsule.Id}:{luckFactor}:{novaScale}`
	local known = cache[cacheKey]
	if known then
		return known
	end
	local function lucky(rarity: string): number
		return if rarity == Creatures.RarityOrder[1] then 1 else luckFactor
	end
	local chances: { [string]: number } = {}
	-- herausgehobene Wesen bekommen ihre feste Chance, der Rest teilt sich, was bleibt
	local featured = 0
	for kind, chance in capsule.Featured or {} do
		local def = Creatures.ById[kind]
		if def then
			chances[kind] = chance * lucky(def.Rarity)
			featured += chances[kind]
		end
	end
	-- (mit viel Glück dürfen die Herausgehobenen den Rest nicht verdrängen)
	if featured > FEATURED_MAX and luckFactor ~= 1 then
		for kind in capsule.Featured or {} do
			if chances[kind] then
				chances[kind] *= FEATURED_MAX / featured
			end
		end
		featured = FEATURED_MAX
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
		weight += capsule.Rarities[rarity] * lucky(rarity)
	end
	for rarity, kinds in byRarity do
		local share = (1 - featured) * capsule.Rarities[rarity] * lucky(rarity) / weight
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
	local odds: Odds = {
		Kinds = kindList,
		Rarities = rarityList,
		Nova = CapsuleCore.novaChance(Capsules.NovaChance, novaScale),
	}
	cache[cacheKey] = odds
	return odds
end

-- Auswahl: roll und novaRoll sind Zufallszahlen 0..1 (vom Server). Liefert Art und Supernova.
-- luck / novaFactor wie bei odds (der Server reicht die Event-Faktoren herein).
function CapsuleCore.roll(
	capsule: Capsules.CapsuleDef,
	roll: number,
	novaRoll: number,
	luck: number?,
	novaFactor: number?
): (string, boolean)
	local odds = CapsuleCore.odds(capsule, luck, novaFactor)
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
