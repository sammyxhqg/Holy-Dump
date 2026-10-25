--!strict
-- Bester Moment eines Matches für die Wiederholung nach dem Spielende ("Highlight").
--
-- Jedes match.event(kind, data) der Runde kommt hier vorbei (ArenaService -> consider) und
-- bekommt eine Bewertung: zuerst rules.highlightScore(kind, data) des Modus, fehlt die,
-- die Startwerte unten (BASE, ein Block je Modus). nil/0 = kein Highlight. Die Modi können
-- auch selbst Momente ohne Feed-Event melden: match.highlight(kind, data, score).
--
-- Regeln: Mindest-Score 30; der Moment liegt mindestens LEAD Sekunden nach dem Start (genug
-- Vorlauf in der Aufnahme der Clients); Verlängerung und letzte 30 Sekunden zählen 25 % mehr;
-- bester Score gewinnt, bei Gleichstand der spätere.
--
-- Was an die Clients geht (Payload "Replay" und result.Highlight):
--   { At = Serverzeit, Kind, Mode, Id = Akteur (data.Id), By = data.By, Team,
--     Focus = Ort (data.P / data.At / data.From / data.Origin, falls Vector3), Score,
--     Args = alle einfachen Felder von data (Zahl, Text, Wahrheitswert, Vector3) }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.Arena)

local Types = require(script.Parent.Types)

export type Candidate = {
	At: number,
	Kind: string,
	Mode: string,
	Id: number?,
	By: number?,
	Team: number,
	Focus: Vector3?,
	Score: number,
	Args: { [string]: any },
}

-- Wert oder Bewertung aus den Daten des Ereignisses
type Rating = number | (data: { [string]: any }) -> number?

local MIN_SCORE = 30
local LEAD = 4.5 -- so viele Sekunden Vorlauf braucht die Wiederholung
local LATE = 30 -- letzte Sekunden der Runde: Bonus
local BONUS = 1.25

local function amount(data: { [string]: any }, ...: string): number
	for _, field in { ... } do
		local value = data[field]
		if type(value) == "number" then
			return value
		end
	end
	return 0
end

local BASE: { [string]: { [string]: Rating } } = {}

-- Sternbild-Krieg (arena-war)
BASE.ConstellationWar = {
	WarBeast = 95,
	WarClaim = function(data)
		local gain = amount(data, "Gain")
		if gain < 10 then
			return nil
		end
		return math.min(90, 20 + 2 * gain)
	end,
	WarCut = 15,
}

-- Kometenjagd (arena-comet)
BASE.CometChase = {
	Bank = function(data)
		return math.min(90, 20 + 0.6 * amount(data, "Value", "Dust"))
	end,
	Steal = function(data)
		return 30 + amount(data, "Value")
	end,
	Sun = function(data)
		return 25 + amount(data, "Lost")
	end,
}

-- Himmelsbeben (arena-quake)
BASE.Skyquake = {
	Takedown = 60,
	Blocked = 35,
	Fell = 30,
}

-- Mondball (arena-moon)
BASE.MoonBall = {
	Goal = function(data)
		return 100 + (if data.Golden == true then 50 else 0)
	end,
	OwnGoal = 70,
	LuckyGoal = 60,
	Save = 45,
	MoonShot = 25,
}

local Highlight = {}

-- bester Kandidat je Match (schwach: ein verworfenes Match räumt sich selbst weg)
local best: { [Types.Match]: Candidate } = setmetatable({} :: any, { __mode = "k" })

-- Startwert für ein Ereignis eines Modus (auch für Modi, die ihn in ihrer eigenen
-- highlightScore-Regel weiterverwenden wollen)
function Highlight.base(mode: string, kind: string, data: { [string]: any }): number?
	local ratings = BASE[mode]
	local rating = ratings and ratings[kind]
	if type(rating) == "number" then
		return rating
	elseif type(rating) == "function" then
		local ok, value = pcall(rating, data)
		return if ok and type(value) == "number" then value else nil
	end
	return nil
end

-- Einfache Felder für Texte und die Optik des Client-Modus (keine Instanzen, keine Tabellen)
local function argsOf(data: { [string]: any }): { [string]: any }
	local args: { [string]: any } = {}
	for key, value in data do
		local kind = typeof(value)
		if
			type(key) == "string"
			and (kind == "number" or kind == "string" or kind == "boolean" or kind == "Vector3")
		then
			args[key] = value
		end
	end
	return args
end

local function focusOf(data: { [string]: any }): Vector3?
	for _, field in { "P", "At", "From", "Origin", "Pos" } do
		local value = data[field]
		if typeof(value) == "Vector3" then
			return value
		end
	end
	return nil
end

local function rate(current: Types.Match, rules: Types.Rules?, kind: string, data: { [string]: any }): number?
	local custom = rules and rules.highlightScore
	if custom then
		local ok, value = pcall(custom, kind, data)
		if not ok then
			warn(`[Highlight] {current.Mode.Id}.highlightScore({kind}): {value}`)
			return nil
		end
		return if type(value) == "number" then value else nil
	end
	return Highlight.base(current.Mode.Id, kind, data)
end

-- Einen Moment in Betracht ziehen. score = schon bewertet (match.highlight), sonst über die
-- Regel bzw. die Startwerte.
function Highlight.consider(
	current: Types.Match,
	rules: Types.Rules?,
	kind: string,
	data: { [string]: any }?,
	score: number?
)
	if current.State ~= "Playing" then
		return
	end
	local at = current.now()
	if at < current.GoAt + LEAD then
		return
	end
	local fields = data or {}
	local value = score or rate(current, rules, kind, fields)
	if type(value) ~= "number" or value ~= value or value <= 0 then
		return
	end
	if current.Overtime or current.EndAt - at <= LATE then
		value *= BONUS
	end
	if value < MIN_SCORE then
		return
	end
	local previous = best[current]
	-- (Gleichstand: der spätere Moment gewinnt)
	if previous and value < previous.Score then
		return
	end
	local id = if type(fields.Id) == "number" then fields.Id else nil
	local by = if type(fields.By) == "number" then fields.By else nil
	local member = id and current.ById[id]
	local team = if type(fields.Team) == "number" then fields.Team elseif member then member.Team else 0
	best[current] = {
		At = at,
		Kind = kind,
		Mode = current.Mode.Id,
		Id = id,
		By = by,
		Team = team,
		Focus = focusOf(fields),
		Score = math.floor(value * 10 + 0.5) / 10,
		Args = argsOf(fields),
	}
end

-- Der beste Moment (nil = keiner war würdig)
function Highlight.best(current: Types.Match): Candidate?
	return best[current]
end

function Highlight.reset(current: Types.Match)
	best[current] = nil
end

-- (Länge der Wiederholung, damit ArenaService und Client dieselbe Zahl kennen)
Highlight.Length = Config.Match.Replay

return Highlight
