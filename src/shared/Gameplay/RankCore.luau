--!strict
-- Regeln des Rangsystems (rein rechnerisch, ohne Roblox-Dienste – darum im Studio mit
-- simulierten Daten prüfbar). Zahlen in Config.Ranks, Saisons in Config.Seasons.
--
-- Pro Modus hat ein Spieler einen Stand (ModeState):
--   Rating   verdecktes Skill-Rating (Elo-artig); steuert Matchmaking und Punktgewinn
--   Points   sichtbare Rangpunkte -> Rang und Stufe
--   Placed   gespielte Platzierungsspiele; erst danach ist der Rang sichtbar
--   Peak     höchste Rangpunkte dieser Saison (danach richten sich die Saison-Belohnungen)

local Config = require(script.Parent.Parent.Config.Ranks)

export type ModeState = {
	Rating: number,
	Points: number,
	Placed: number,
	Need: number, -- so viele Platzierungsspiele braucht es (neu: Placement, neue Saison: weniger)
	Peak: number,
	Matches: number,
	Wins: number,
	-- frisch aufgestiegen: die erste Niederlage danach kostet die neue Stufe nicht
	Shield: boolean?,
}

export type Standing = {
	Ranked: boolean, -- false: noch in den Platzierungsspielen
	Rank: string,
	Division: number, -- 3 = unterste Stufe, 1 = oberste; 0 = Galaxie
	Index: number, -- fortlaufende Stufe (1 = Funke III)
	Progress: number, -- 0..1 bis zur nächsten Stufe (Galaxie: 0)
	Points: number,
	Floor: number, -- Punkte, bei denen diese Stufe beginnt
}

-- Ergebnis eines Matches aus Sicht eines Spielers
export type Outcome = {
	Score: number, -- 0..1 (Platzierung bzw. Sieg)
	Opponents: number, -- mittleres Rating der Gegner
	Weight: number, -- 0..1: Matches mit Bots zählen reduziert
	Finished: boolean, -- bis zum Ende dabei (Verlasser: false)
}

export type Change = {
	Before: Standing,
	After: Standing,
	Points: number, -- Änderung der Rangpunkte (0 während der Platzierung)
	Placed: boolean, -- mit diesem Match wurde der Spieler einsortiert
	Promoted: boolean,
	Demoted: boolean,
}

local RankCore = {}

function RankCore.fresh(): ModeState
	return {
		Rating = Config.StartRating,
		Points = 0,
		Placed = 0,
		Need = Config.Placement,
		Peak = 0,
		Matches = 0,
		Wins = 0,
	}
end

-- Anzahl der Stufen unterhalb der Galaxie
local function ladder(): number
	local steps = 0
	for _, rank in Config.List do
		steps += rank.Divisions
	end
	return steps
end

function RankCore.galaxyPoints(): number
	return ladder() * Config.DivisionPoints
end

function RankCore.standing(state: ModeState): Standing
	local points = math.max(0, math.floor(state.Points))
	local ranked = state.Placed >= state.Need
	local index = math.min(points // Config.DivisionPoints, ladder()) + 1
	local remaining = index
	for _, rank in Config.List do
		if rank.Divisions == 0 then
			return {
				Ranked = ranked,
				Rank = rank.Id,
				Division = 0,
				Index = index,
				Progress = 0,
				Points = points,
				Floor = RankCore.galaxyPoints(),
			}
		elseif remaining <= rank.Divisions then
			local floor = (index - 1) * Config.DivisionPoints
			return {
				Ranked = ranked,
				Rank = rank.Id,
				Division = rank.Divisions - remaining + 1,
				Index = index,
				Progress = (points - floor) / Config.DivisionPoints,
				Points = points,
				Floor = floor,
			}
		end
		remaining -= rank.Divisions
	end
	error("Config.Ranks braucht am Ende einen offenen Rang")
end

-- Rang zu einer Punktzahl, ohne Blick auf die Platzierungsspiele (Saison-Belohnungen)
function RankCore.rankOf(points: number): string
	local state = RankCore.fresh()
	state.Points = points
	return RankCore.standing(state).Rank
end

-- Rangpunkte, die zu diesem Rating passen (dorthin bewegen sich die Punkte auf Dauer)
function RankCore.fitting(rating: number): number
	return math.max(0, (rating - Config.PlacementBase) * Config.PlacementScale)
end

-- Erwartetes Ergebnis (0..1) gegen Gegner mit diesem mittleren Rating
function RankCore.expected(rating: number, opponents: number): number
	return 1 / (1 + 10 ^ ((opponents - rating) / 400))
end

-- Ergebnis 0..1 aus einer Platzierung: Erster von n = 1, Letzter = 0
function RankCore.placeScore(place: number, count: number): number
	if count <= 1 then
		return 1
	end
	return math.clamp((count - place) / (count - 1), 0, 1)
end

-- Ein gewertetes Match einrechnen (verändert state)
function RankCore.apply(state: ModeState, outcome: Outcome): Change
	local before = RankCore.standing(state)
	local weight = math.clamp(outcome.Weight, 0, 1)
	local score = math.clamp(outcome.Score, 0, 1)
	local expected = RankCore.expected(state.Rating, outcome.Opponents)
	local placing = state.Placed < state.Need

	local k = if placing then Config.PlacementK else Config.RatingK
	state.Rating = math.max(Config.RatingFloor, state.Rating + k * (score - expected) * weight)
	state.Matches += 1
	if score >= 1 and outcome.Finished then
		state.Wins += 1
	end

	local delta = 0
	local placedNow = false
	if placing then
		state.Placed += 1
		if state.Placed >= state.Need then
			placedNow = true
			-- einsortieren; wer schon Punkte aus der letzten Saison mitbringt, fällt nicht darunter
			local seeded = math.clamp(math.floor(RankCore.fitting(state.Rating)), 0, Config.PlacementCap)
			state.Points = math.max(state.Points, seeded)
		end
	else
		local raw = Config.MatchPoints * (score - expected)
		-- die Punkte folgen dem Rating: Rückstand wird aufgeholt, Vorsprung schmilzt ab
		local gap = RankCore.fitting(state.Rating) - state.Points
		raw += Config.Converge * math.clamp(gap / Config.ConvergeRange, -1, 1)
		if raw < 0 then
			raw *= Config.ById[before.Rank].LossFactor
		end
		delta = math.round(math.clamp(raw, -Config.MaxLoss, Config.MaxGain) * weight)
		local target = state.Points + delta
		-- frisch aufgestiegen: nicht mit der ersten Niederlage wieder absteigen (sie endet an der
		-- Untergrenze der Stufe). Das Polster gilt einmal – sonst bliebe man ewig an der Grenze.
		if delta < 0 then
			if
				state.Shield
				and before.Division ~= 0
				and target < before.Floor
				and state.Points >= before.Floor
				and state.Points - before.Floor <= Config.PromotionBuffer
			then
				target = before.Floor
			end
			state.Shield = nil
		end
		target = math.max(0, target)
		delta = target - state.Points
		state.Points = target
	end
	state.Peak = math.max(state.Peak, state.Points)

	local after = RankCore.standing(state)
	if after.Ranked and before.Ranked and after.Index > before.Index then
		state.Shield = true
	end
	return {
		Before = before,
		After = after,
		Points = delta,
		Placed = placedNow,
		Promoted = after.Ranked and before.Ranked and after.Index > before.Index,
		Demoted = after.Ranked and before.Ranked and after.Index < before.Index,
	}
end

-- Saisonende: sanfter Reset (verändert state). Liefert die höchsten Punkte der alten Saison.
function RankCore.softReset(state: ModeState): number
	local peak = state.Peak
	local wasRanked = state.Placed >= state.Need
	state.Points = math.min(math.floor(state.Points * Config.ResetKeep), Config.ResetCap)
	state.Rating += (Config.StartRating - state.Rating) * Config.ResetRatingPull
	state.Peak = 0
	state.Placed = 0
	-- wer schon einsortiert war, braucht nur wenige Spiele; alle anderen die volle Zahl
	state.Need = if wasRanked then Config.SeasonPlacement else Config.Placement
	return peak
end

return table.freeze(RankCore)
