--!strict
-- Himmelsrisse rechnen – ohne Roblox-Dienste, damit Server und Client dasselbe Ergebnis
-- bekommen und sich viele Seeds am Stück prüfen lassen.
--   * Kennung eines Risses lesen und schreiben ("rift:<Stufe>:<Seed>", "rift:daily:<Tag>")
--   * aus der Kennung den Lauf zusammensetzen: Thema, Stücke, Modifikatoren (plan)
--   * Belohnungen und Mindestzeit (die Zufallszahlen reicht der Server herein)
-- Gleiche Kennung = gleicher Riss, auf jedem Server.

local Config = require(script.Parent.Parent.Config.Rifts)
local Chunks = require(script.Parent.Parent.Config.RiftChunks)

export type Parsed = {
	Daily: boolean,
	Tier: number,
	Seed: number,
	Day: number?,
}

export type Plan = {
	Id: string,
	Daily: boolean,
	Day: number?,
	Tier: number,
	Seed: number,
	Theme: string,
	Chunks: { string }, -- Start, Mittelstücke, Ende bzw. Arena – in Laufrichtung
	Modifiers: { string },
	Guardian: string?,
}

export type Reward = {
	Stardust: number, -- Belohnung (ohne den unterwegs gesammelten Sternenstaub)
	Capsules: { [string]: number },
	Splinters: number,
	Creature: string?, -- Sternwesen des Riss-Wächters
	Flawless: boolean,
	Fast: boolean,
	FirstClear: boolean,
}

local SECONDS_PER_DAY = 86400
local SEED_LIMIT = 2 ^ 31 - 1

local RiftCore = {}

---------------------------------------------------------------------------
-- Kennung
---------------------------------------------------------------------------

function RiftCore.isRift(id: unknown): boolean
	return type(id) == "string" and string.sub(id, 1, #Config.Prefix) == Config.Prefix
end

function RiftCore.format(tier: number, seed: number): string
	return `{Config.Prefix}{tier}:{seed}`
end

function RiftCore.formatDaily(day: number): string
	return `{Config.Prefix}daily:{day}`
end

-- Tag der Weltzeit (UTC) zu einem Zeitpunkt in Unix-Sekunden
function RiftCore.day(time: number): number
	return math.floor(time / SECONDS_PER_DAY)
end

-- Sekunden bis zum nächsten Tages-Riss
function RiftCore.untilNextDay(time: number): number
	return (RiftCore.day(time) + 1) * SECONDS_PER_DAY - time
end

-- Fester Seed eines Tages (für alle Spieler weltweit gleich)
function RiftCore.dailySeed(day: number): number
	return (day * 2654435761 + 40503) % SEED_LIMIT + 1
end

function RiftCore.parse(id: unknown): Parsed?
	if type(id) ~= "string" or not RiftCore.isRift(id) then
		return nil
	end
	local rest = string.sub(id, #Config.Prefix + 1)
	local day = tonumber(string.match(rest, "^daily:(%d+)$"))
	if day then
		return { Daily = true, Tier = Config.Daily.Tier, Seed = RiftCore.dailySeed(day), Day = day }
	end
	local tierText, seedText = string.match(rest, "^(%d+):(%d+)$")
	local tier, seed = tonumber(tierText), tonumber(seedText)
	if not tier or not seed or tier < 1 or tier > Config.MaxTier or seed < 1 or seed > SEED_LIMIT then
		return nil
	end
	return { Daily = false, Tier = tier, Seed = seed }
end

---------------------------------------------------------------------------
-- Zusammensetzen
---------------------------------------------------------------------------

-- Gewichtete Auswahl; liefert den Index
local function pick(random: Random, weights: { number }): number
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local roll = random:NextNumber() * total
	for index, weight in weights do
		roll -= weight
		if roll <= 0 then
			return index
		end
	end
	return #weights
end

local function chunksOf(theme: string, slot: string): { Chunks.ChunkDef }
	local list = {}
	for _, def in Chunks.List do
		if def.Slot == slot and (def.Theme == theme or def.Theme == "Any") then
			table.insert(list, def)
		end
	end
	return list
end

-- Themen, für die es Start, Ende und genug Mittelstücke gibt. Saison-Themen (Window) zählen
-- nur, wenn der Zeitpunkt at in ihrem Zeitraum liegt.
local function playableThemes(tier: number, at: number): { Config.ThemeDef }
	local list = {}
	for _, theme in Config.Themes do
		local window = theme.Window
		if
			theme.FromTier <= tier
			and (window == nil or (at >= window.From and at < window.To))
			and #chunksOf(theme.Id, "Start") > 0
			and #chunksOf(theme.Id, "End") > 0
			and #chunksOf(theme.Id, "Mid") > 0
		then
			table.insert(list, theme)
		end
	end
	return list
end

local function pickModifiers(random: Random, tier: number, count: number, daily: boolean): { string }
	local pool = {}
	for _, def in Config.Modifiers do
		-- der Tages-Riss darf alle Modifikatoren ziehen
		if daily or def.FromTier <= tier then
			table.insert(pool, def)
		end
	end
	local chosen = {}
	for _ = 1, math.min(count, #pool) do
		local weights = {}
		for index, def in pool do
			weights[index] = def.Weight
		end
		local index = pick(random, weights)
		table.insert(chosen, pool[index].Id)
		table.remove(pool, index)
	end
	return chosen
end

-- Mittelstücke: keine Wiederholung, Schwierigkeit steigt über den Lauf, nicht zu oft
-- hintereinander dieselbe Art (erstes Tag eines Stücks = seine Art).
-- Erst die Auswahl (Stücke nahe am Bereich der Stufe sind viel wahrscheinlicher), dann die
-- Reihenfolge: aufsteigend nach Schwierigkeit – so bleiben die schweren Stücke für das Ende,
-- auch wenn ein langer Lauf fast alle Stücke eines Themas braucht.
local function pickMids(random: Random, theme: string, tier: Config.TierDef): { string }
	local pool = chunksOf(theme, "Mid")
	local from, to = tier.Difficulty[1], tier.Difficulty[2]
	local chosen: { Chunks.ChunkDef } = {}
	for _ = 1, math.min(tier.Chunks, #pool) do
		local weights = {}
		for index, def in pool do
			local distance = math.max(0, from - def.Difficulty, def.Difficulty - to)
			weights[index] = 1 / (0.2 + distance * distance * 2)
		end
		local index = pick(random, weights)
		table.insert(chosen, pool[index])
		table.remove(pool, index)
	end

	-- aufsteigend, gleich schwere in zufälliger Reihenfolge
	local order: { [Chunks.ChunkDef]: number } = {}
	for _, def in chosen do
		order[def] = def.Difficulty + random:NextNumber() * 0.9
	end
	table.sort(chosen, function(a, b)
		return order[a] < order[b]
	end)

	-- drei gleiche Arten hintereinander auflösen: mit dem nächsten andersartigen Stück tauschen
	for index = 3, #chosen do
		local kind = chosen[index].Tags[1]
		if kind ~= nil and kind == chosen[index - 1].Tags[1] and kind == chosen[index - 2].Tags[1] then
			local swapped = false
			for other = index + 1, #chosen do
				if chosen[other].Tags[1] ~= kind then
					chosen[index], chosen[other] = chosen[other], chosen[index]
					swapped = true
					break
				end
			end
			-- ganz am Ende ist kein anderes mehr da: das mittlere mit einem früheren tauschen
			if not swapped and index >= 4 then
				chosen[index - 1], chosen[index - 3] = chosen[index - 3], chosen[index - 1]
			end
		end
	end

	local ids = {}
	for _, def in chosen do
		table.insert(ids, def.Id)
	end
	return ids
end

-- Den ganzen Lauf aus seiner Kennung bestimmen. nil: unbekannte Kennung oder es fehlen
-- Stücke (z. B. noch kein Thema gebaut).
-- Saison-Themen (Kürbisnacht) hängen am Datum: der Tages-Riss rechnet mit seinem eigenen Tag
-- (überall und jederzeit dasselbe Ergebnis), alle anderen Risse mit now (Unix-Sekunden UTC;
-- ohne Angabe die Uhr, auf dem Client besser die Serverzeit hereinreichen). Außerhalb eines
-- Saison-Zeitraums ändert sich an keinem Riss etwas.
function RiftCore.plan(id: unknown, now: number?): Plan?
	local parsed = RiftCore.parse(id)
	if not parsed then
		return nil
	end
	local tier = Config.Tiers[parsed.Tier]
	local at = if parsed.Day then parsed.Day * SECONDS_PER_DAY else (now or os.time())
	local themes = playableThemes(parsed.Tier, at)
	if not tier or #themes == 0 then
		return nil
	end
	local random = Random.new(parsed.Seed)

	local themeWeights = {}
	for index, theme in themes do
		themeWeights[index] = theme.Weight
	end
	local theme = themes[pick(random, themeWeights)]

	local modifierCount = if parsed.Daily then Config.Daily.Modifiers else tier.Modifiers
	local modifiers = pickModifiers(random, parsed.Tier, modifierCount, parsed.Daily)

	local starts = chunksOf(theme.Id, "Start")
	local list = { starts[random:NextInteger(1, #starts)].Id }
	for _, chunkId in pickMids(random, theme.Id, tier) do
		table.insert(list, chunkId)
	end

	-- Ende: die Truhe – oder die Arena des Riss-Wächters (nicht im Tages-Riss, dort zählt
	-- nur die Strecke)
	local guardian = if parsed.Daily then nil else tier.Guardian
	local final: Chunks.ChunkDef? = nil
	if guardian then
		for _, def in Chunks.List do
			if def.Slot == "Arena" and def.Guardian == guardian then
				final = def
				break
			end
		end
	end
	if not final then
		guardian = nil
		local ends = chunksOf(theme.Id, "End")
		final = ends[random:NextInteger(1, #ends)]
	end
	table.insert(list, (final :: Chunks.ChunkDef).Id)

	return {
		Id = id :: string,
		Daily = parsed.Daily,
		Day = parsed.Day,
		Tier = parsed.Tier,
		Seed = parsed.Seed,
		Theme = theme.Id,
		Chunks = list,
		Modifiers = modifiers,
		Guardian = guardian,
	}
end

-- Wirkungen aller Modifikatoren eines Laufs zusammengeführt (Schlüssel -> Wert)
function RiftCore.effects(modifiers: { string }): { [string]: any }
	local effects: { [string]: any } = {}
	for _, modifierId in modifiers do
		local def = Config.ModifierById[modifierId]
		if def then
			for key, value in def.Effects do
				effects[key] = value
			end
		end
	end
	return effects
end

-- Faktor für das Tempo bewegter Bausteine auf dieser Stufe (1 = wie gebaut)
function RiftCore.speedFactor(tier: number): number
	return 1 + (tier - 1) * Config.SpeedPerTier
end

---------------------------------------------------------------------------
-- Werten
---------------------------------------------------------------------------

-- Schneller geht es nicht: Mindestzeit für eine Strecke dieser Länge (Studs)
function RiftCore.minTime(length: number): number
	return length / Config.MaxSpeed
end

-- Belohnung eines geschafften Laufs. rolls: drei Zufallszahlen 0..1 vom Server
-- (Kapsel, Splitter, Sternwesen des Wächters).
function RiftCore.reward(
	plan: Plan,
	run: { Time: number, ParTime: number, Flawless: boolean, FirstClear: boolean },
	rolls: { number },
	guardianCreature: string?
): Reward
	local tier = Config.Tiers[plan.Tier]
	local theme = Config.ThemeById[plan.Theme]
	local share = 1
	for _, modifierId in plan.Modifiers do
		local def = Config.ModifierById[modifierId]
		share += if def then def.Bonus else 0
	end
	local fast = run.ParTime > 0 and run.Time <= run.ParTime * Config.FastShare
	if run.Flawless then
		share += Config.FlawlessBonus
	end
	if fast then
		share += Config.FastBonus
	end

	local reward: Reward = {
		Stardust = math.floor(tier.Stardust * share + 0.5),
		Capsules = {},
		Splinters = 0,
		Creature = nil,
		Flawless = run.Flawless,
		Fast = fast,
		FirstClear = run.FirstClear,
	}
	if plan.Daily then
		-- der Tages-Riss belohnt die erste Teilnahme (RiftService) und die Platzierung
		reward.Stardust = math.floor(reward.Stardust * 0.5 + 0.5)
		return reward
	end
	if (run.FirstClear and Config.FirstClearCapsule) or rolls[1] < tier.CapsuleChance then
		reward.Capsules[theme.Capsule] = 1
	end
	if rolls[2] < tier.SplinterChance then
		reward.Splinters = 1
	end
	if plan.Guardian then
		reward.Capsules[theme.Capsule] = (reward.Capsules[theme.Capsule] or 0) + 1
		reward.Splinters += Config.GuardianSplinters
		if guardianCreature and (run.FirstClear or rolls[3] < Config.GuardianCreatureChance) then
			reward.Creature = guardianCreature
		end
	end
	return reward
end

-- Zeit als "m:ss.cc" (für Tafeln in der Welt; die UI nimmt Util.Format)
function RiftCore.clock(seconds: number): string
	local whole = math.floor(seconds)
	return string.format("%d:%02d.%02d", whole // 60, whole % 60, math.floor((seconds - whole) * 100))
end

-- Platzierungs-Belohnung des Tages-Risses (nil = keine)
function RiftCore.rankReward(
	rank: number
): { Top: number, Stardust: number, Capsules: number, Splinters: number }?
	for _, entry in Config.Daily.Ranks do
		if rank <= entry.Top then
			return entry
		end
	end
	return nil
end

return RiftCore
