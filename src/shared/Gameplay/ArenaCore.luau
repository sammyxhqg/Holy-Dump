--!strict
-- Arena-Stand eines Spielers (rein rechnerisch, ohne Roblox-Dienste): Saisonwechsel,
-- Belohnungen, Kosmetik-Auswahl, Verlasser-Sperre, Farm-Schutz. Rangrechnung selbst:
-- RankCore. Zahlen: Config.Arena, Config.Ranks, Config.Seasons.

local BadgeCore = require(script.Parent.BadgeCore)
local Config = require(script.Parent.Parent.Config.Arena)
local RankCore = require(script.Parent.RankCore)
local Ranks = require(script.Parent.Parent.Config.Ranks)
local Seasons = require(script.Parent.Parent.Config.Seasons)

export type Data = {
	Season: number, -- Saison, zu der die Stände gehören (0 = noch nie in der Arena)
	Modes: { [string]: RankCore.ModeState },
	History: { { Season: number, Rank: string?, Peak: number } }, -- abgeschlossene Saisons
	Unlocked: { [string]: boolean }, -- Kosmetik-Id -> freigeschaltet
	Selected: { [string]: string }, -- Art (Title, Aura ...) -> Kosmetik-Id, "" = nichts
	Trials: { [string]: number }, -- Level-Id -> Bestzeit der Zeitjagd in Sekunden
	Leaver: { Count: number, Last: number, Until: number },
	Stats: { Matches: number, Wins: number, Takedowns: number, Stars: number },
	Daily: { Day: number, Reduced: number }, -- Matches mit verringerter Belohnung heute
	-- Umstieg auf die Sternenarena 2.0 mit Galaxie-Rang: beim nächsten Laden in die
	-- Galaxie-Ranglisten der neuen Modi eintragen (ArenaGateService), danach nil
	Seed: boolean?,
}

export type Closed = {
	Season: number,
	Rank: string?, -- höchster Rang der Saison (nil: nie einsortiert)
	Granted: { string }, -- neu freigeschaltete Kosmetik
}

local ArenaCore = {}

function ArenaCore.fresh(): Data
	local modes = {}
	for _, id in Ranks.Modes do
		modes[id] = RankCore.fresh()
	end
	local selected = {}
	for _, slot in Seasons.Slots do
		selected[slot] = ""
	end
	-- Abzeichen über dem Kopf: von Anfang an der Arena-Rang (BadgeCore)
	selected.Badge = BadgeCore.Rank
	return {
		Season = 0,
		Modes = modes,
		History = {},
		Unlocked = {},
		Selected = selected,
		Trials = {},
		Leaver = { Count = 0, Last = 0, Until = 0 },
		Stats = { Matches = 0, Wins = 0, Takedowns = 0, Stars = 0 },
		Daily = { Day = 0, Reduced = 0 },
	}
end

-- Fehlende Felder ergänzen (neue Modi, neue Kosmetik-Arten, alte Spielstände)
function ArenaCore.repair(arena: any)
	local fresh = ArenaCore.fresh() :: any
	for key, value in fresh do
		if type(arena[key]) ~= type(value) then
			arena[key] = value
		end
	end
	for id, state in fresh.Modes do
		local own = arena.Modes[id]
		if type(own) ~= "table" then
			arena.Modes[id] = state
		else
			for key, value in state do
				if type(own[key]) ~= "number" then
					own[key] = value
				end
			end
		end
	end
	for slot, value in fresh.Selected do
		if type(arena.Selected[slot]) ~= "string" then
			arena.Selected[slot] = value
		end
	end
	for _, block in { "Leaver", "Stats", "Daily" } do
		for key, value in fresh[block] do
			if type(arena[block][key]) ~= "number" then
				arena[block][key] = value
			end
		end
	end
end

-- Bester sichtbarer Rang über alle Modi (für das Abzeichen über dem Kopf); nil: noch keiner
function ArenaCore.bestStanding(arena: Data): RankCore.Standing?
	local best: RankCore.Standing? = nil
	for _, state in arena.Modes do
		local standing = RankCore.standing(state)
		if standing.Ranked and (not best or standing.Points > best.Points) then
			best = standing
		end
	end
	return best
end

-- Kosmetik-Ids, die es in dieser Saison für diesen Rang gibt (samt aller Ränge darunter)
function ArenaCore.rewardsFor(season: Seasons.Season, rankId: string): { string }
	local list = {}
	for _, rank in Ranks.List do
		for _, id in season.Rewards[rank.Id] or {} do
			table.insert(list, id)
		end
		if rank.Id == rankId then
			break
		end
	end
	return list
end

-- Saisonwechsel: schließt jede Saison ab, die für diesen Spieler zu Ende ist (Belohnungen
-- nach dem höchsten Rang, dann sanfter Reset). Liefert die abgeschlossenen Saisons.
function ArenaCore.rollover(arena: Data, now: number): { Closed }
	local closed: { Closed } = {}
	if arena.Season == 0 then
		-- (zwischen zwei Saisons: gleich in die nächste – nicht in die schon beendete, die
		-- beim nächsten Wechsel sonst als gespielte Saison abgeschlossen würde)
		local current = Seasons.current(now)
		local latest = Seasons.latest(now)
		arena.Season = if current then current.Number elseif latest then latest.Number + 1 else 1
		return closed
	end
	while true do
		local season = Seasons.ByNumber[arena.Season]
		if not season or now < season.End then
			break
		end
		local peak, ranked = 0, false
		for _, state in arena.Modes do
			if state.Placed >= state.Need then
				ranked = true
				peak = math.max(peak, state.Peak, state.Points)
			end
		end
		local rank: string? = if ranked then RankCore.rankOf(peak) else nil
		local granted = {}
		if rank then
			for _, id in ArenaCore.rewardsFor(season, rank) do
				if not arena.Unlocked[id] then
					arena.Unlocked[id] = true
					table.insert(granted, id)
				end
			end
		end
		table.insert(arena.History, { Season = season.Number, Rank = rank, Peak = peak })
		for _, state in arena.Modes do
			RankCore.softReset(state)
		end
		arena.Season += 1
		table.insert(closed, { Season = season.Number, Rank = rank, Granted = granted })
	end
	return closed
end

-- Darf gerade gewertet gespielt werden? (false, Grund) sonst
function ArenaCore.canRanked(arena: Data, now: number): (boolean, string?)
	local season = Seasons.current(now)
	if not season or season.Number ~= arena.Season then
		return false, "Season"
	end
	if now < arena.Leaver.Until then
		return false, "Leaver"
	end
	return true, nil
end

-- Ein gewertetes Match verlassen: Punktabzug im Modus und – bei Wiederholung – eine Sperre.
-- Liefert die Dauer der Sperre in Sekunden (0 = keine).
function ArenaCore.leave(arena: Data, mode: string, now: number): number
	local leaver = arena.Leaver
	if now - leaver.Last > Config.Leaver.Window then
		leaver.Count = 0
	end
	leaver.Count += 1
	leaver.Last = now
	local bans = Config.Leaver.Bans
	local ban = bans[math.min(leaver.Count, #bans)]
	leaver.Until = math.max(leaver.Until, now + ban)
	local state = arena.Modes[mode]
	if state and state.Placed >= state.Need then
		state.Points = math.max(0, state.Points - Config.Leaver.Points)
	end
	return ban
end

-- Gewicht eines gewerteten Matches: je weniger echte Spieler, desto weniger zählt es
function ArenaCore.rankedWeight(humans: number, total: number): number
	if total <= 1 or humans >= total then
		return 1
	end
	local share = math.clamp((humans - 1) / (total - 1), 0, 1)
	return Config.Bots.MinWeight + (1 - Config.Bots.MinWeight) * share
end

-- Farm-Schutz: Faktor für die Belohnung dieses Matches. reduced = Match mit vielen Bots oder
-- private Runde; die ersten paar am Tag zählen voll, danach nur noch ein Bruchteil.
function ArenaCore.rewardFactor(arena: Data, day: number, reduced: boolean): number
	if not reduced then
		return 1
	end
	if day > arena.Daily.Day then -- (nur vorwärts: Uhren der Server gehen leicht verschieden)
		arena.Daily.Day = day
		arena.Daily.Reduced = 0
	end
	arena.Daily.Reduced += 1
	return if arena.Daily.Reduced <= Config.Rewards.ReducedPerDay then 1 else Config.Rewards.ReducedFactor
end

-- Kosmetik anlegen oder ablegen (id = "" legt ab). titles = freigeschaltete Titel aus der
-- Sammlung (PlayerData.Titles): auch sie lassen sich als Titel tragen. done = erreichte
-- Erfolge (Live.Achievements.Done): sie lassen sich als Abzeichen tragen (Werte: BadgeCore).
function ArenaCore.select(
	arena: Data,
	titles: { [string]: boolean },
	slot: string,
	id: string,
	done: { [string]: number }?
): boolean
	if arena.Selected[slot] == nil then
		return false
	end
	if slot == "Badge" then
		if not BadgeCore.valid(id, arena.Unlocked, done) then
			return false
		end
	elseif id ~= "" then
		local cosmetic = Seasons.CosmeticById[id]
		if cosmetic then
			if cosmetic.Kind ~= slot or not arena.Unlocked[id] then
				return false
			end
		elseif not (slot == "Title" and titles[id]) then
			return false
		end
	end
	arena.Selected[slot] = id
	return true
end

return table.freeze(ArenaCore)
