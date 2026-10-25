--!strict
-- Vertrag der Client-Modi (src/arena/client/Modes/<ModusId>.luau). Ein Modus-Modul gibt
-- eine Tabelle vom Typ Module zurück:
--
--   local Types = require(script.Parent.Types)
--   local Mode = {} :: Types.Module
--   function Mode.start(ctx: Types.Ctx) ... end   -- einmal pro Match, sobald Modus und Map
--                                                 -- bekannt sind (schon in Warten/Vorstellung)
--   function Mode.stop() ... end                  -- neues Match oder Place verlassen: alles
--                                                 -- aufräumen, was start angelegt hat (läuft
--                                                 -- NICHT mehr beim Ergebnis – dort kann man das
--                                                 -- Highlight noch einmal ansehen)
--   function Mode.onEvent(kind, data) ... end     -- Nachrichten des Servers (siehe unten)
--   Mode.widget = MyWidget                        -- React-Komponente im HUD (siehe WidgetProps)
--   return Mode
--
-- Was beim Client-Modus ankommt (onEvent):
--   * match.event(kind, data)        -> onEvent(kind, data)   (zusätzlich Feed-Zeile, wenn es
--                                       den Locale-Schlüssel "arena.<Modus>.event.<kind>" gibt)
--   * match.message(kind, data, m?)  -> onEvent(kind, data)   (kein Feed)
--   * match.stream(kind, data, m?)   -> onEvent(kind, data)   (unzuverlässig, schnell)
--   * Ablauf (vom ArenaController):     onEvent("Phase", { Phase = "Intro" | "Countdown" |
--                                       "Playing" | "Overtime" | "Ending" | "Replay" | "Podium" |
--                                       "Results" })
--                                       ("Ending" = Standbild am Ende: ab hier führt der Rahmen
--                                       die Kamera wieder; "Replay" = Wiederholung des besten
--                                       Moments, fällt weg, wenn es keinen gab)
--   * eigener Stand (rules.state())   -> onState(live), falls vorhanden; das Widget bekommt
--                                       ihn ohnehin als Props.Live
-- data ist immer der ganze Payload (Type, Kind und die Felder des Servers).
--
-- Kamera: in Vorstellung, Siegerehrung und Ergebnis führt der ArenaController die Kamera.
-- Während der Runde darf der Modus sie übernehmen (CameraController.setEnabled(false) im
-- Gameplay-Client) – er gibt sie bei Phase "Ending" und in stop() wieder frei.
--
-- Wiederholung (Highlight, src/arena/client/Replay): der Client nimmt das ganze Match mit
-- 20 Hz auf (Countdown bis Standbild) – Figuren aller Teilnehmer von selbst, die bewegte Welt
-- des Modus über ctx.record. Nach dem Standbild (Phase "Replay") und im Ergebnis ("Highlight
-- ansehen", Phase bleibt "Results") spielt die Engine das Fenster [At - 4.5, At + 2.2] ab:
--   * Figuren als Geister-Klone (Originale lokal unsichtbar), außer ctx.replayActors(false)
--   * jede Aufnahme: apply(Wert) in jedem Bild (CFrame/Vector3/Zahl interpoliert, sonst der
--     letzte Wert davor); ctx.now() liefert die Spielzeit der Wiederholung
--   * Hooks des Moduls: onReplay("Begin"/"Moment"/"End", highlight), onReplayEvent(kind, data)
--     für jede aufgezeichnete Nachricht im Fenster (Event, ModeMsg, Stream – zur passenden
--     Spielzeit, nur Optik!), replayFocus(highlight) jedes Bild für die Kamera
--   * alles in pcall; die Kamera führt der Director der Engine
-- highlight = Payload des Servers (Highlight.luau): { At, Kind, Mode, Id?, By?, Team, Focus?,
-- Score, Args = einfache Felder des Ereignisses }. Auf einen Modus-Hook muss sich niemand
-- verlassen: "End" kommt immer (auch bei Abbruch, z. B. Phasenwechsel oder stop()).
-- Abweichungen vom Bauplan (arena-core):
--   * stop() läuft nicht mehr beim Ergebnis (s. o.), sondern bei neuem Match/Verlassen
--   * Geister-Klone: nur der HumanoidRootPart ist verankert, der Rest hängt an den Gelenken
--     (sonst liefen die Animationen nicht)
--   * bei onReplay("End") ist replaying() schon false und ctx.now() wieder die Serverzeit
--     (Geister weg, Originale wieder sichtbar) – der Modus stellt einfach seinen Endstand her

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.Arena)

export type Member = {
	Id: number, -- UserId, Bots negativ
	Name: string,
	Bot: boolean,
	Team: number, -- 0 = jeder für sich, sonst 1 / 2
	Slot: number,
	Left: boolean,
	Out: boolean,
	UserId: number?, -- für das Avatar-Bild (Bots: nil)
	Rank: string?, -- "Star:2" (Rang:Stufe) – nur Anzeige, nil = unplatziert
	Creature: string?, -- Art des ersten Sternwesens (Versus-Screen)
}

export type FeedLine = {
	Id: number,
	Text: string, -- schon übersetzt und eingesetzt
	Color: Color3?,
	Icon: string?,
	Mine: boolean, -- betrifft den eigenen Spieler (hervorgehoben)
	At: number, -- os.clock
}

export type State = {
	active: boolean,
	mode: string,
	map: string,
	ranked: boolean,
	private: boolean,
	members: { [number]: Member },
	you: number,
	phase: string, -- "Waiting" | "Intro" | "Countdown" | "Playing" | "Ending" | "Replay" | "Podium" | "Results"
	goAt: number,
	endAt: number,
	introUntil: number,
	introFlight: number, -- Sekunden Kamerafahrt am Anfang der Vorstellung
	overtime: boolean,
	-- Standbild am Ende: wer gewonnen hat (Team-Modi: Team, sonst Winner), Zeit um?
	ending: { Draw: boolean, Team: number, Winner: number?, TimeUp: boolean, Won: boolean, Until: number }?,
	live: { [string]: any }, -- rules.state() des Modus
	podium: { [string]: any }?,
	result: { [string]: any }?,
	afk: number?, -- Sekunden bis zum Rauswurf
	out: boolean,
	host: number?,
	code: string?,
}

-- Darstellung einer Ansage (ArenaUI.banner)
export type BannerStyle = {
	Size: ("Huge" | "Big" | "Small")?, -- Standard "Big"
	Tone: ("Gold" | "Team1" | "Team2" | "Accent" | "Danger" | "Mint")?, -- Standard "Gold"
	Color: Color3?, -- statt Tone
	Icon: string?, -- Config.Icons
	Sub: string?, -- Locale-Schlüssel der Unterzeile
	SubArgs: { [string]: any }?,
	Duration: number?, -- Standard 2.2 s
	Sound: (string | false)?, -- Standard "Ar2Banner"; false = still
	Shake: number?, -- 0..1
}

export type FeedOptions = {
	Color: Color3?,
	Icon: string?,
	Mine: boolean?,
}

export type Ctx = {
	Mode: Config.ModeDef,
	Map: Config.MapDef,
	You: number, -- eigene Id (UserId)
	Team: number, -- eigenes Team (0 = jeder für sich)
	TeamColors: { Color3 }, -- [1] Koralle, [2] Cyan
	Accent: Color3, -- Akzentfarbe des Modus
	Accent2: Color3,

	-- Stand und Teilnehmer
	state: () -> State,
	member: (id: number) -> Member?,
	nameOf: (id: number?) -> string,
	colorOf: (id: number) -> Color3, -- Teamfarbe, eigener Spieler Gold, sonst Creme
	level: () -> Model?, -- die Map im Workspace (nil, solange sie lädt)
	now: () -> number, -- Serverzeit (während einer Wiederholung: deren Spielzeit)

	-- an den Server: rules.intent(member, kind, data)
	intent: (kind: string, data: { [string]: any }?) -> (),

	-- Oberfläche (ArenaUI)
	banner: (key: string, args: { [string]: any }?, style: BannerStyle?) -> (),
	feed: (key: string, args: { [string]: any }?, options: FeedOptions?) -> (),
	text: (key: string, args: { [string]: any }?) -> string, -- übersetzen + "{name}" einsetzen

	-- Gefühl (Feel) – alles achtet selbst auf "Bewegung reduzieren" und die Grafikstufe
	shake: (strength: number, duration: number?) -> (), -- 0..1, Standard 0.35 s
	hitStop: (duration: number?) -> (), -- kurzes Einfrieren (Standard 0.08 s)
	flash: (color: Color3, strength: number?, duration: number?) -> (), -- Bildschirm-Blitz
	tint: (color: Color3, duration: number?, strength: number?) -> (), -- Himmel/Bild einfärben
	fov: (kick: number, duration: number?) -> (), -- Blickfeld kurz weiten (Grad)
	sound: (key: string, fallback: string?, pitch: number?) -> (),
	soundAt: (key: string, position: Vector3, fallback: string?, pitch: number?, range: number?) -> (),
	quality: () -> string, -- "Low" | "Medium" | "High"
	reduceMotion: () -> boolean,
	budget: (count: number) -> number, -- Partikel-/Effektzahl für die Grafikstufe (High = count)

	-- Aufräumen: fn läuft bei stop() automatisch (Verbindungen, Instanzen, Tweens)
	cleanup: (item: any) -> (), -- RBXScriptConnection | Instance | () -> ()

	-- Wiederholung (siehe oben)
	-- Aufnahme: sample() läuft mit 20 Hz während der Runde, apply(value) beim Abspielen in
	-- jedem Bild mit dem (interpolierten) Wert. key eindeutig je Modus; derselbe key noch
	-- einmal ersetzt die Funktionen (die Aufnahme bleibt). Am besten gleich in start().
	record: (key: string, sample: () -> any, apply: (value: any) -> ()) -> (),
	-- true, solange eine Wiederholung läuft (dann keine eigenen Per-Frame-Updates der Welt,
	-- die die Kanäle überschreiben würden; Eingaben ignorieren)
	replaying: () -> boolean,
	-- Akteure: Standard true. false = der Modus stellt Spieler/Bots selbst dar (z. B. als
	-- Kometenreiter) – dann keine Geister-Klone der Charaktere durch die Engine (und die
	-- Originale bleiben sichtbar). Die Figuren werden trotzdem aufgenommen (Kamera).
	replayActors: (enabled: boolean) -> (),
}

-- Props des Widgets: steckt in einer vollflächigen HUD-Ebene (CoreUI-Safe, skaliert).
-- Belegt vom Rahmen: oben Mitte bis y = 92 (Uhr), rechts oben ab y = 100 (Feed, 330 breit),
-- Mitte (Ansagen). Frei für den Modus: oben Mitte ab y = 96 (z. B. Teamleiste), links
-- (Rangliste), unten Mitte (Hinweise). Compact = schmaler Bildschirm (Handy).
export type WidgetProps = {
	Live: { [string]: any },
	State: State,
	Ctx: Ctx,
	Compact: boolean,
	Urgent: boolean, -- letzte 30 Sekunden
}

export type ReplayStage = "Begin" | "Moment" | "End"

export type Module = {
	start: (ctx: Ctx) -> (),
	stop: () -> (),
	onEvent: (kind: string, data: { [string]: any }) -> (),
	onState: ((live: { [string]: any }) -> ())?,
	widget: ((props: WidgetProps) -> any)?,
	-- Wiederholung (alle freiwillig, in pcall):
	-- Begin: Welt in den Replay-Zustand; Moment: Signatur-Effekt (Feuerwerk, Bestie …);
	-- End: alles zurück auf den Endzustand
	onReplay: ((stage: ReplayStage, highlight: { [string]: any }) -> ())?,
	-- aufgezeichnete Server-Nachrichten im Fenster, zur passenden Spielzeit (nur Optik!)
	onReplayEvent: ((kind: string, data: { [string]: any }) -> ())?,
	-- wohin die Kamera schaut (z. B. der Mond statt des Schützen); jedes Bild abgefragt,
	-- nil = Figur des Akteurs bzw. highlight.Focus
	replayFocus: ((highlight: { [string]: any }) -> Vector3?)?,
}

return {}
