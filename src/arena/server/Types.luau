--!strict
-- Gemeinsame Typen des Arena-Servers (ArenaService, Modi, Bots).
--
-- Ein Modus ist ein Modul src/arena/server/Modes/<ModusId>.luau:
--   return function(match: Types.Match): Types.Rules ... end
-- Pflicht sind spawn, begin, step, died, hit, left, done, standings, state und brain; alles mit
-- "?" ist freiwillig (ArenaService nimmt sonst das Übliche).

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
	Out: boolean, -- ausgeschieden (schaut zu – oder spielt als Geist weiter, siehe Rules.out)
	Invalid: boolean, -- Bewegungsprüfung: Ergebnis zählt nicht
	Strikes: number,
	LastInput: number, -- os.clock der letzten gemeldeten Eingabe
	Protected: number, -- os.clock: bis dahin trifft ihn kein Stoß
	Data: { [string]: any }, -- Notizen des Modus (Punkte, getragenes Seil ...)
}

-- Darstellung einer Ansage (Banner) – siehe ArenaUI.banner auf dem Client
export type BannerStyle = {
	Size: ("Huge" | "Big" | "Small")?, -- Standard "Big"
	Tone: ("Gold" | "Team1" | "Team2" | "Accent" | "Danger" | "Mint")?, -- Standard "Gold"
	Color: Color3?, -- statt Tone eine eigene Farbe
	Icon: string?, -- Schlüssel in Config.Icons
	Sub: string?, -- Locale-Schlüssel der Unterzeile
	SubArgs: { [string]: any }?,
	Duration: number?, -- Sekunden (Standard 2.2)
	Sound: (string | false)?, -- Schlüssel in Config.Sounds (Standard Ar2Banner), false = still
	Shake: number?, -- Bildschirm-Wackeln 0..1 dazu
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
	State: string, -- "Waiting" | "Intro" | "Countdown" | "Playing" | "Ending" | "Replay" | "Podium" | "Results"
	GoAt: number, -- Serverzeit des Starts
	EndAt: number, -- Serverzeit, zu der die Runde spätestens endet (Verlängerung schiebt sie)
	Overtime: boolean, -- die Verlängerung läuft (Rules.overtime)
	Random: Random,
	-- vom ArenaService:
	-- Nachricht an alle / an einen (beliebiger Payload mit Type)
	send: (payload: { [string]: any }) -> (),
	sendTo: (member: Member, payload: { [string]: any }) -> (),
	-- Ereignis an alle: Ticker/Feed (Locale "arena.<Modus>.event.<Kind>"), Jubel, Client-Modus onEvent
	event: (kind: string, data: { [string]: any }?) -> (),
	-- Nachricht nur für den Client-Modus (onEvent), ohne Feed; member = nur an ihn
	message: (kind: string, data: { [string]: any }?, member: Member?) -> (),
	-- schneller Stand über das unzuverlässige Remote (ArenaFast), z. B. 10–20 Mal pro Sekunde
	stream: (kind: string, data: { [string]: any }, member: Member?) -> (),
	-- Moment ohne Feed-Event für die Wiederholung nach dem Spielende melden (z. B. "Goal"):
	-- data wie bei event (Id = Akteur, P = Ort für die Kamera, einfache Felder für den Text),
	-- score wie rules.highlightScore (Mindestwert 30). Siehe Highlight.luau.
	highlight: (kind: string, data: { [string]: any }?, score: number) -> (),
	-- große Ansage (ArenaUI.banner) bei allen bzw. bei member
	banner: (key: string, args: { [string]: any }?, style: BannerStyle?, member: Member?) -> (),
	-- Stoß für Spieler und Bots gleich: direction waagrecht, speed Studs/s (Standard
	-- Config.Push.Speed), lift nach oben, stun Sekunden gedämpfte Steuerung
	push: (member: Member, direction: Vector3, speed: number?, lift: number?, stun: number?) -> (),
	-- ausscheiden lassen, ohne dass er gefallen ist (z. B. Zeit um): wie died() -> nil
	eliminate: (member: Member, reason: string?) -> (),
	positionOf: (member: Member) -> Vector3?, -- Füße
	place: (member: Member, cframe: CFrame, node: number?) -> (), -- cframe = Körpermitte
	stand: (position: Vector3, facing: Vector3?) -> CFrame, -- Bodenpunkt -> Körpermitte darüber
	memberOf: (instance: Instance) -> Member?, -- Figur (Spieler oder Bot) -> Mitglied
	now: () -> number, -- Serverzeit
}

-- Platzierung am Ende: Score 0..1 fürs Rating (Platz bzw. Sieg), Place für die Anzeige
export type Standing = {
	Member: Member,
	Place: number,
	Score: number,
	-- Werte für die Ergebnis-Tabelle. Üblich: Points (Hauptwert der Zeile), Hits (Stöße/
	-- Abschüsse, zählt in die Arena-Statistik), Stars (zählt in die Statistik). Weitere frei.
	Detail: { [string]: any },
}

-- Bester Spieler des Matches für die MVP-Karte
export type Mvp = {
	Member: Member,
	Stat: string, -- Locale-Schlüssel der Zeile, z. B. "arena.CometChase.mvp" ("{value} Sternenstaub")
	Value: number,
}

-- Regeln eines Modus (src/arena/server/Modes/<Modus>.luau liefert new(match) -> Rules)
export type Rules = {
	-- Startplatz (Körpermitte)
	spawn: (member: Member) -> CFrame,
	-- Runde läuft
	begin: () -> (),
	step: (dt: number) -> (),
	-- gescheitert (Abgrund, Gefahr): Ort für den Wiedereinstieg und für Bots der Knoten –
	-- nil = ausgeschieden (dann gilt out)
	died: (member: Member, reason: string) -> (CFrame?, number?),
	-- der Sternenschuss von attacker hat victim getroffen (nach Schild- und Team-Prüfung,
	-- der Stoß ist schon unterwegs)
	hit: (attacker: Member?, victim: Member) -> (),
	left: (member: Member) -> (),
	done: () -> boolean,
	standings: () -> { Standing },
	-- Stand fürs HUD (geht ~3x pro Sekunde an alle, wenn er sich geändert hat)
	state: () -> { [string]: any },
	brain: BotService.Brain,

	-- freiwillig ------------------------------------------------------------------------
	-- Absicht eines Spielers vom Client-Modus (ctx.intent): kind/data sind ungeprüft!
	-- Kommt nur von Mitgliedern, die nicht gegangen sind; die Phase prüft der Modus selbst
	-- (match.State), auch Ausgeschiedene (Out) dürfen senden (Geister).
	intent: ((member: Member, kind: string, data: any) -> ())?,
	-- jeder Sternenschuss im Match (Spieler und Bots), bevor er trifft: für Ziele, die keine
	-- Figuren sind (Mond, Seile ...). Treffer auf Figuren kommen weiter über hit.
	shot: ((attacker: Member, tip: Vector3, direction: Vector3, range: number) -> ())?,
	-- ausgeschieden: wohin mit ihm (Körpermitte)? nil = auf die Tribüne (ArenaStand)
	out: ((member: Member) -> CFrame?)?,
	-- Zeit ist um (match.EndAt erreicht, noch keine Verlängerung): Sekunden Verlängerung oder
	-- nil. Danach ist match.Overtime = true und match.EndAt verschoben; done() entscheidet weiter.
	overtime: (() -> number?)?,
	-- bester Spieler (sonst: der Erste der Wertung mit dem höchsten Detail.Points)
	mvp: (() -> Mvp?)?,
	-- Bewegungsprüfung: höchstes erlaubtes Tempo dieses Spielers (Studs/s, waagrecht), z. B.
	-- auf dem Kometen; nil = Laufen wie im Level
	speedLimit: ((member: Member) -> number?)?,
	-- Inaktivität: true = dieser Spieler gilt gerade als aktiv, auch ohne Eingabe (z. B. sein
	-- Komet fliegt von selbst); nil/false = nur Eingaben und Absichten zählen
	active: ((member: Member) -> boolean)?,
	-- Lauf-Ereignisse aus dem Level (Kontrollring/Ziel) – in den neuen Modi meist unnötig
	checkpoint: ((member: Member, order: number, part: BasePart) -> boolean)?,
	goal: ((member: Member) -> ())?,
	-- Wiederholung nach dem Spielende: wie würdig ist dieses match.event? nil/0 = gar nicht,
	-- ab 30 kommt es in Frage, der beste Moment gewinnt (Verlängerung/letzte 30 s: +25 %).
	-- Fehlt die Regel, gelten die Startwerte in Highlight.luau (Highlight.base).
	highlightScore: ((kind: string, data: { [string]: any }) -> number?)?,
}

return {}
