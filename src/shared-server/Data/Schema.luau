--!strict
-- Spielerdaten: Vorlage, aktuelle Version und Migrationen.
-- Neue Felder kommen in die Vorlage (ProfileStore ergänzt fehlende Felder
-- automatisch per Reconcile). Strukturänderungen bekommen eine Migration.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaCore = require(Shared.Gameplay.ArenaCore)
local RankCore = require(Shared.Gameplay.RankCore)
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local Creatures = require(Shared.Config.Creatures)
local IslandCore = require(Shared.Gameplay.IslandCore)
local LiveCore = require(Shared.Gameplay.LiveCore)
local NameStyleCore = require(Shared.Gameplay.NameStyleCore)
local Ranks = require(Shared.Config.Ranks)
local TradeCore = require(Shared.Gameplay.TradeCore)

export type LevelProgress = {
	Completed: boolean,
	Shards: { [string]: boolean }, -- Scherben-Id -> eingesammelt
	Message: boolean,
	BestTime: number?, -- Sekunden
	FriendStars: { [string]: boolean }, -- ungenutzt (Freunde-Wege gibt es nicht mehr), bleibt für alte Spielstände
	-- Level wurde schon einmal gespielt (z. B. mit Freunden, deren Leiter es frei hatte):
	-- es bleibt frei, auch wenn die Level davor noch nicht geschafft sind
	Unlocked: boolean?,
}

-- Koop-Statistiken (für spätere Erfolge und Titel)
export type CoopStats = {
	Levels: number, -- gemeinsam abgeschlossene Level
	Rescues: number, -- Mitspieler aus der Sternblase befreit
	Dragons: number, -- Verwandlungen in den Sternbild-Drachen
}

export type PlayerData = {
	Version: number,
	Stardust: number,
	Levels: { [string]: LevelProgress },
	Secrets: { [string]: boolean }, -- Level-Id -> geheimer Ausgang gefunden
	Cutscenes: { [string]: boolean }, -- Cutscene-Id -> gesehen
	MapRevealed: { [string]: boolean }, -- Level-Id -> Weg-Animation auf der Weltkarte gezeigt
	World: { [string]: { Percent: number } }, -- Welt-Nummer -> Fortschritt in Prozent
	LastLevel: string, -- zuletzt gespieltes Level ("" = keins), Startpunkt auf der Weltkarte
	Settings: { [string]: any }, -- für Phase-3-Speicherung der Einstellungen
	Stats: {
		Jumps: number,
		Deaths: number,
	},
	Coop: CoopStats,

	-- Phase 5: Sternwesen (Regeln in Shared.Gameplay.CreatureCore / TradeCore)
	Creatures: { [string]: CreatureCore.Creature }, -- eindeutige Id (UUID) -> Sternwesen
	Equipped: { string }, -- drei Plätze mit Sternwesen-Ids, "" = leer
	InventorySlots: number,
	Catalog: {
		Seen: { [string]: boolean }, -- Art -> schon einmal besessen
		Nova: { [string]: boolean }, -- Art -> als Supernova besessen
		Claimed: { [string]: boolean }, -- Meilenstein -> Belohnung abgeholt
	},
	Capsules: { [string]: number }, -- Kapsel-Id -> ungeöffnete Kapseln im Besitz
	Cages: { [string]: boolean }, -- Level-Id -> gefangener Stern befreit
	Rewards: { [string]: boolean }, -- einmalige Belohnungen (Schlüssel -> vergeben)
	Titles: { [string]: boolean }, -- freigeschaltete Titel
	AppliedTrades: { [string]: number }, -- Tausch-Id -> Zeitpunkt (schon gebucht)
	Trades: { TradeCore.HistoryEntry }, -- letzte Tausche, jüngster zuerst
	PlayTime: number, -- Sekunden im Spiel (Tauschen erst ab einer Mindestspielzeit)
	Collection: {
		Capsules: number, -- geöffnete Kapseln
		Trades: number,
		Forges: number, -- Verschmelzungen
	},

	-- Phase 6: Himmelsrisse (Regeln in Shared.Gameplay.RiftCore)
	Rifts: RiftData,
	-- Phase 6: Himmelsinsel (Regeln in Shared.Gameplay.IslandCore)
	Island: IslandCore.Island,
	-- Phase 7: Arena – Ränge, Saisons, Kosmetik, Zeitjagd (Regeln in Shared.Gameplay.ArenaCore)
	Arena: ArenaCore.Data,
	-- Phase 8: Events, tägliche Belohnung, Aufgaben, Erfolge, Codes, Sternenpass, Shop,
	-- Einstieg (Form in Shared.Gameplay.LiveCore)
	Live: LiveCore.Live,
	-- VIP-Namensstil: eigene Farbe(n) des Namens im Namensschild (Gameplay.NameStyleCore),
	-- 0xRRGGBB je Farbe; leer = Namensfarbe aus Shop und Saison
	NameStyle: { Colors: { number } },
}

export type RiftData = {
	Unlocked: number, -- höchste spielbare Stufe
	Cleared: { [string]: number }, -- Stufe (als Text) -> wie oft geschafft
	Best: { [string]: number }, -- Stufe (als Text) -> beste gültige Zeit in Sekunden
	Runs: number, -- geschaffte Risse insgesamt
	Flawless: number, -- davon ohne Scheitern
	Guardians: number, -- besiegte Riss-Wächter
	Splinters: number, -- Riss-Splitter im Besitz (Zutat für die Sternschmiede)
	-- zuletzt in der Lobby gestarteter Stufen-Riss (vom Server gewürfelt): nur mit genau dieser
	-- Kennung lässt der Gameplay-Server allein hinein (RiftRules), nach dem Ziel verfällt sie
	Ticket: string?,
	Daily: {
		Day: number, -- Tag der letzten Teilnahme am Tages-Riss (0 = nie)
		Time: number?, -- beste eigene Zeit an diesem Tag
		Party: boolean?, -- ... in der Party-Wertung
		Rewarded: boolean, -- Teilnahme-Belohnung dieses Tages abgeholt
		RankDay: number, -- für diesen Tag ist die Platzierung schon belohnt
	},
}

local VERSION = 11

local Template: PlayerData = {
	Version = VERSION,
	Stardust = 0,
	Levels = {},
	Secrets = {},
	Cutscenes = {},
	MapRevealed = {},
	World = {},
	LastLevel = "",
	Settings = {},
	Stats = {
		Jumps = 0,
		Deaths = 0,
	},
	Coop = {
		Levels = 0,
		Rescues = 0,
		Dragons = 0,
	},
	Creatures = {},
	Equipped = { "", "", "" },
	InventorySlots = Creatures.InventorySlots,
	Catalog = { Seen = {}, Nova = {}, Claimed = {} },
	Capsules = {},
	Cages = {},
	Rewards = {},
	Titles = {},
	AppliedTrades = {},
	Trades = {},
	PlayTime = 0,
	Collection = { Capsules = 0, Trades = 0, Forges = 0 },
	Rifts = {
		Unlocked = 1,
		Cleared = {},
		Best = {},
		Runs = 0,
		Flawless = 0,
		Guardians = 0,
		Splinters = 0,
		Daily = { Day = 0, Time = nil, Party = nil, Rewarded = false, RankDay = 0 },
	},
	-- Since = 0: der Ertrag läuft erst, wenn das erste Sternwesen auf einem Sockel steht
	Island = IslandCore.fresh(0),
	Arena = ArenaCore.fresh(),
	Live = LiveCore.fresh(),
	NameStyle = { Colors = {} },
}

-- Migrationen[n] hebt Daten von Version n auf n + 1.
local Migrations: { [number]: (data: any) -> () } = {
	-- 1 -> 2: Level 1-1 und 1-2 wurden deutlich länger; alte Bestzeiten der
	-- kurzen Fassungen wären unschlagbar und werden deshalb einmalig gelöscht.
	[1] = function(data)
		if type(data.Levels) == "table" then
			for _, progress in data.Levels do
				if type(progress) == "table" then
					progress.BestTime = nil
				end
			end
		end
	end,
	-- 2 -> 3 (Phase 3): Geheimausgänge, Cutscenes, Weltkarte und Weltfortschritt.
	-- Die neuen Tabellen legt Reconcile aus der Vorlage an; hier nur absichern,
	-- falls ein Feld mit falschem Typ existiert. Der Weltfortschritt wird beim
	-- Laden ohnehin neu berechnet (DataService).
	[2] = function(data)
		for _, key in { "Secrets", "Cutscenes", "MapRevealed", "World" } do
			if type(data[key]) ~= "table" then
				data[key] = {}
			end
		end
		if type(data.LastLevel) ~= "string" then
			data.LastLevel = ""
		end
	end,
	-- 3 -> 4 (Phase 4): Freundessterne pro Level und Koop-Statistiken. Level-Einträge
	-- sind frei benannt (Reconcile kennt sie nicht), darum hier jedes Level ergänzen.
	[3] = function(data)
		if type(data.Levels) == "table" then
			for _, progress in data.Levels do
				if type(progress) == "table" and type(progress.FriendStars) ~= "table" then
					progress.FriendStars = {}
				end
			end
		end
		if type(data.Coop) ~= "table" then
			data.Coop = { Levels = 0, Rescues = 0, Dragons = 0 }
		end
		for _, key in { "Levels", "Rescues", "Dragons" } do
			if type(data.Coop[key]) ~= "number" then
				data.Coop[key] = 0
			end
		end
	end,
}

-- 4 -> 5 (Phase 5): Sternwesen, Kapseln, Katalog, Tausch-Verlauf. Die neuen Tabellen legt
-- Reconcile aus der Vorlage an; hier nur absichern, falls ein Feld den falschen Typ hat.
Migrations[4] = function(data)
	for _, key in { "Creatures", "Capsules", "Cages", "Rewards", "Titles", "AppliedTrades", "Trades" } do
		if type(data[key]) ~= "table" then
			data[key] = {}
		end
	end
	if type(data.Equipped) ~= "table" then
		data.Equipped = { "", "", "" }
	end
	if type(data.Catalog) ~= "table" then
		data.Catalog = { Seen = {}, Nova = {}, Claimed = {} }
	end
	for _, key in { "Seen", "Nova", "Claimed" } do
		if type(data.Catalog[key]) ~= "table" then
			data.Catalog[key] = {}
		end
	end
	if type(data.InventorySlots) ~= "number" then
		data.InventorySlots = Creatures.InventorySlots
	end
	if type(data.PlayTime) ~= "number" then
		data.PlayTime = 0
	end
	if type(data.Collection) ~= "table" then
		data.Collection = { Capsules = 0, Trades = 0, Forges = 0 }
	end
end

-- 5 -> 6 (Phase 6): Himmelsrisse und Himmelsinsel. Die neuen Tabellen legt Reconcile aus
-- der Vorlage an; hier nur absichern, falls ein Feld den falschen Typ hat.
Migrations[5] = function(data)
	if type(data.Rifts) ~= "table" then
		data.Rifts = nil -- Reconcile hat es schon angelegt, sonst kommt es aus der Vorlage
	else
		local rifts = data.Rifts
		for _, key in { "Cleared", "Best" } do
			if type(rifts[key]) ~= "table" then
				rifts[key] = {}
			end
		end
		for _, key in { "Runs", "Flawless", "Guardians", "Splinters" } do
			if type(rifts[key]) ~= "number" then
				rifts[key] = 0
			end
		end
		if type(rifts.Unlocked) ~= "number" or rifts.Unlocked < 1 then
			rifts.Unlocked = 1
		end
		if type(rifts.Daily) ~= "table" then
			rifts.Daily = { Day = 0, Rewarded = false, RankDay = 0 }
		end
	end
	if type(data.Island) == "table" then
		local island = data.Island
		for _, key in { "Deco", "Pedestals" } do
			if type(island[key]) ~= "table" then
				island[key] = {}
			end
		end
		if type(island.Liked) ~= "table" or type(island.Liked.Ids) ~= "table" then
			island.Liked = { Day = 0, Ids = {} }
		end
		for key, fallback in { Level = 1, NextId = 1, Since = 0, Stored = 0, Likes = 0 } do
			if type(island[key]) ~= "number" then
				island[key] = fallback
			end
		end
	else
		data.Island = nil
	end
end

-- 6 -> 7 (Phase 7): Arena. Die Tabelle legt Reconcile aus der Vorlage an; ein kaputter
-- Eintrag wird verworfen (kommt dann frisch), ein vorhandener ergänzt – so überstehen auch
-- später hinzugefügte Modi und Kosmetik-Arten alte Spielstände.
Migrations[6] = function(data)
	if type(data.Arena) ~= "table" or type(data.Arena.Modes) ~= "table" then
		data.Arena = nil
	else
		ArenaCore.repair(data.Arena)
	end
end

-- 7 -> 8 (Phase 8): Live-Teil (Events, Kalender, Aufgaben, Erfolge, Codes, Sternenpass, Shop).
-- Die Tabelle legt Reconcile aus der Vorlage an; ein kaputter Eintrag kommt frisch, ein
-- vorhandener wird ergänzt. Wer schon gespielt hat, ist kein neuer Spieler mehr: die
-- Lobby-Tour und der Einstiegs-Funnel gelten für ihn als erledigt.
Migrations[7] = function(data)
	if type(data.Live) ~= "table" then
		data.Live = LiveCore.fresh()
	else
		LiveCore.repair(data.Live)
	end
	local played = type(data.Levels) == "table" and next(data.Levels) ~= nil
	if played then
		data.Live.Onboarding.Tour = -1
		data.Live.Onboarding.Funnel.Veteran = true
	end
end

-- 8 -> 9: Sternenarena 2.0. Die alten Modi (Sternenrennen, Letzter Stern, Sternraub) gibt es
-- nicht mehr. Damit niemand Fortschritt verliert, wird der beste alte Stand (einsortiert vor
-- nicht einsortiert, dann die meisten Rangpunkte, dann das höhere Rating) zum Startstand aller
-- neuen Modi: Rating, Rangpunkte, Platzierung, Saison-Höchststand. Spiele und Siege beginnen
-- je Modus neu (sie gehören zu den alten Modi). Die alten Einträge fallen weg.
Migrations[8] = function(data)
	local arena = data.Arena
	if type(arena) ~= "table" or type(arena.Modes) ~= "table" then
		return -- (kommt frisch aus der Vorlage)
	end
	local best: any = nil
	local function better(state: any): boolean
		if not best then
			return true
		end
		local placed = state.Placed >= state.Need
		local bestPlaced = best.Placed >= best.Need
		if placed ~= bestPlaced then
			return placed
		end
		if state.Points ~= best.Points then
			return state.Points > best.Points
		end
		return state.Rating > best.Rating
	end
	for _, id in Ranks.LegacyModes do
		local state = arena.Modes[id]
		if
			type(state) == "table"
			and type(state.Rating) == "number"
			and type(state.Points) == "number"
			and type(state.Placed) == "number"
			and type(state.Need) == "number"
			and better(state)
		then
			best = state
		end
		arena.Modes[id] = nil
	end
	for _, id in Ranks.Modes do
		local state = RankCore.fresh() :: any
		if best then
			state.Rating = best.Rating
			state.Points = best.Points
			state.Placed = best.Placed
			state.Need = best.Need
			state.Peak = if type(best.Peak) == "number" then best.Peak else best.Points
		end
		arena.Modes[id] = state
	end
	if best and RankCore.standing(best).Ranked and RankCore.standing(best).Rank == "Galaxy" then
		arena.Seed = true
	end
end

-- 9 -> 10: Abzeichen über dem Kopf (Gameplay.BadgeCore). Bisher hieß "kein Saison-Abzeichen
-- gewählt" (Arena.Selected.Badge = ""): über dem Kopf steht der Arena-Rang. Jetzt ist "" wirklich
-- "nichts" und der Rang ein eigener Wert ("Rank") – wer nichts gewählt hatte, sieht weiter seinen
-- Rang. (Arena.Selected fehlt oder ist kaputt: kommt danach frisch aus der Vorlage.)
Migrations[9] = function(data)
	local arena = data.Arena
	if type(arena) == "table" and type(arena.Selected) == "table" and arena.Selected.Badge == "" then
		arena.Selected.Badge = "Rank"
	end
end

-- 10 -> 11: VIP-Namensstil (NameStyle). Die Tabelle legt Reconcile aus der Vorlage an; hier nur
-- absichern, dass Colors eine gültige Liste ist (sonst: kein eigener Stil). Ob der Spieler VIP
-- ist, prüft erst Cosmetics.publish – der Stil bleibt gespeichert, auch wenn der Pass wegfällt.
Migrations[10] = function(data)
	local style = data.NameStyle
	if type(style) ~= "table" then
		data.NameStyle = { Colors = {} }
	else
		style.Colors = NameStyleCore.stored(data)
	end
end

local Schema = {}

Schema.Version = VERSION
Schema.Template = Template

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

-- Frischer Spielstand (unabhängige Kopie der Vorlage)
function Schema.fresh(): PlayerData
	return deepCopy(Template)
end

function Schema.newLevelProgress(): LevelProgress
	return { Completed = false, Shards = {}, Message = false, BestTime = nil, FriendStars = {} }
end

-- Bringt alte Daten schrittweise auf die aktuelle Version.
function Schema.migrate(data: any)
	local version = tonumber(data.Version) or 1
	while version < VERSION do
		local step = Migrations[version]
		if step then
			step(data)
		end
		version += 1
	end
	-- hat eine Migration ein kaputtes Feld verworfen, kommt es frisch aus der Vorlage. Ein
	-- oberstes Feld mit falschem Typ (Tabelle statt Zahl o. Ä.) wäre ebenso kaputt – die
	-- Reparaturen unten und jeder Service würden daran scheitern.
	for key, value in Template :: any do
		if data[key] == nil or type(data[key]) ~= type(value) then
			data[key] = deepCopy(value)
		end
	end
	-- neue Modi oder Kosmetik-Arten seit dem letzten Besuch
	ArenaCore.repair(data.Arena)
	-- neue Felder im Live-Teil seit dem letzten Besuch
	LiveCore.repair(data.Live)
	data.Version = VERSION
end

return Schema
