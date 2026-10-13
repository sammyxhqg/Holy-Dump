--!strict
-- Gemeinsame Typen des Arena-Servers (ArenaService, Modi, Bots).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.Arena)

local BotService = require(script.Parent.BotService)
local Nav = require(script.Parent.Nav)

-- Teilnehmer eines Matches: ein Spieler oder ein Bot
export type Member = {
	Id: number, -- UserId; Bots haben negative Nummern
	Name: string,
	Bot: BotService.Bot?,
	Player: Player?,
	Team: number, -- 0 = jeder für sich, sonst 1 oder 2
	Slot: number, -- Startplatz
	Rating: number,
	Present: boolean, -- (Mensch) ist im Match-Server angekommen
	Left: boolean, -- hat das Match verlassen
	Out: boolean, -- ausgeschieden (schaut zu)
	Invalid: boolean, -- Bewegungsprüfung: Ergebnis zählt nicht
	Strikes: number,
	LastInput: number, -- os.clock der letzten gemeldeten Eingabe
	Protected: number, -- os.clock: bis dahin trifft ihn kein Stoß
	Data: { [string]: any }, -- Notizen des Modus (Checkpoint, Zeit, getragener Stern ...)
}

export type Match = {
	Mode: Config.ModeDef,
	Map: Config.MapDef,
	Ranked: boolean,
	Private: boolean,
	Rating: number, -- mittleres Rating der Menschen
	BotLevel: Config.BotLevel,
	Members: { Member },
	ById: { [number]: Member },
	Level: Model,
	Graph: Nav.Graph,
	State: string, -- "Waiting" | "Intro" | "Countdown" | "Playing" | "Podium" | "Results"
	GoAt: number, -- Serverzeit des Starts
	EndAt: number, -- Serverzeit, zu der die Runde spätestens endet
	Random: Random,
	-- vom ArenaService: Nachricht an alle, Ereignis für den Ticker, Stoß, Ort einer Figur
	send: (payload: { [string]: any }) -> (),
	sendTo: (member: Member, payload: { [string]: any }) -> (),
	event: (kind: string, data: { [string]: any }?) -> (),
	positionOf: (member: Member) -> Vector3?,
	place: (member: Member, cframe: CFrame, node: number?) -> (),
	stand: (position: Vector3, facing: Vector3?) -> CFrame,
}

-- Platzierung am Ende: Score 0..1 fürs Rating (Platz bzw. Sieg), Place für die Anzeige
export type Standing = {
	Member: Member,
	Place: number,
	Score: number,
	Detail: { [string]: any }, -- Zeit, Abschüsse, Sterne ...
}

-- Regeln eines Modus (src/arena/server/Modes/<Modus>.luau liefert new(match) -> Rules)
export type Rules = {
	-- Startplatz
	spawn: (member: Member) -> CFrame,
	-- Runde läuft
	begin: () -> (),
	step: (dt: number) -> (),
	-- gescheitert: Ort für den Wiedereinstieg (nil = ausgeschieden) und für Bots der Knoten
	died: (member: Member, reason: string) -> (CFrame?, number?),
	checkpoint: (member: Member, order: number, part: BasePart) -> boolean,
	goal: (member: Member) -> (),
	-- der Sternenschuss von attacker hat victim getroffen (nach Schild- und Team-Prüfung)
	hit: (attacker: Member?, victim: Member) -> (),
	left: (member: Member) -> (),
	done: () -> boolean,
	standings: () -> { Standing },
	-- Stand fürs HUD (wird mehrmals pro Sekunde an alle geschickt)
	state: () -> { [string]: any },
	brain: BotService.Brain,
}

return {}
