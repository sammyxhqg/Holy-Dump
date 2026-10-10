--!strict
-- Spielerdaten: Vorlage, aktuelle Version und Migrationen.
-- Neue Felder kommen in die Vorlage (ProfileStore ergänzt fehlende Felder
-- automatisch per Reconcile). Strukturänderungen bekommen eine Migration.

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
}

local VERSION = 4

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
	data.Version = VERSION
end

return Schema
