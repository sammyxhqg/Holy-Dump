--!strict
-- Himmelsrisse: zufällig zusammengesetzte Läufe aus Level-Stücken (Config.RiftChunks).
-- Alle Zahlen des Systems stehen hier: Stufen, Themen, Modifikatoren, Belohnungen,
-- Tages-Riss. Zusammengesetzt wird in Gameplay.RiftCore (rein rechnerisch, aus dem Seed),
-- gebaut und gewertet auf dem Server (game/server/Services/RiftService).
--
-- Neue Stufe: Eintrag in Tiers. Neues Thema: Eintrag in Themes plus Stücke in
-- Config.RiftChunks. Neuer Modifikator: Eintrag in Modifiers – was er bewirkt, steht in
-- Effects (Schlüssel, die RiftService und die Client-Controller kennen).

export type TierDef = {
	Chunks: number, -- Stücke zwischen Start und Ende
	Difficulty: { number }, -- Schwierigkeit der Stücke von (Anfang) bis (Ende des Laufs), 1..5
	Modifiers: number, -- so viele Modifikatoren gleichzeitig
	Stardust: number, -- Grundbelohnung
	CapsuleChance: number, -- Chance auf eine Kapsel (0..1); beim ersten Abschluss immer
	SplinterChance: number, -- Chance auf einen Riss-Splitter
	Guardian: string?, -- Riss-Wächter am Ende (Config.RiftGuardians)
}

export type ThemeDef = {
	Id: string,
	NameKey: string,
	FromTier: number, -- ab dieser Stufe kann das Thema vorkommen
	Weight: number,
	Capsule: string, -- Kapsel-Belohnung dieses Themas (Config.Capsules)
	Look: string, -- Lichtstimmung (Config.LevelLooks)
	Music: string?, -- Musikstück (Config.Music), sonst das Standardstück der Risse
	-- Wolkenmeer bzw. Leere unter dem Lauf (wie Ground im Level-Baukasten)
	Sea: string?,
	SeaColor: Color3?,
	SeaBase: Color3?,
	-- Saison-Thema: kommt nur in diesem Zeitraum vor (Unix-Sekunden UTC, To ausschließlich).
	-- Gerechnet wird allein mit dem Datum (Gameplay.RiftCore), nie mit dem Zustand eines Servers.
	Window: { From: number, To: number }?,
}

export type ModifierDef = {
	Id: string,
	NameKey: string,
	DescKey: string,
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	FromTier: number,
	Weight: number,
	Bonus: number, -- Anteil mehr Sternenstaub am Ende (0.1 = +10 %)
	Effects: { [string]: any },
}

local rgb = Color3.fromRGB

local Halloween = require(script.Parent.Halloween)
-- Riss-Thema "Kürbisnacht": Hauptschalter und eigener Schalter müssen beide an sein
local pumpkinNight = Halloween.Enabled and Halloween.Rift.Enabled

local Tiers: { TierDef } = {
	{
		Chunks = 6,
		Difficulty = { 1, 2 },
		Modifiers = 0,
		Stardust = 60,
		CapsuleChance = 0.2,
		SplinterChance = 0.04,
	},
	{
		Chunks = 6,
		Difficulty = { 1, 2 },
		Modifiers = 0,
		Stardust = 80,
		CapsuleChance = 0.25,
		SplinterChance = 0.06,
	},
	{
		Chunks = 7,
		Difficulty = { 1, 3 },
		Modifiers = 1,
		Stardust = 105,
		CapsuleChance = 0.3,
		SplinterChance = 0.08,
	},
	{
		Chunks = 7,
		Difficulty = { 2, 3 },
		Modifiers = 1,
		Stardust = 135,
		CapsuleChance = 0.35,
		SplinterChance = 0.1,
	},
	{
		Chunks = 8,
		Difficulty = { 2, 4 },
		Modifiers = 1,
		Stardust = 170,
		CapsuleChance = 0.45,
		SplinterChance = 0.14,
		Guardian = "Warden",
	},
	{
		Chunks = 8,
		Difficulty = { 2, 4 },
		Modifiers = 2,
		Stardust = 210,
		CapsuleChance = 0.5,
		SplinterChance = 0.16,
	},
	{
		Chunks = 9,
		Difficulty = { 3, 5 },
		Modifiers = 2,
		Stardust = 255,
		CapsuleChance = 0.55,
		SplinterChance = 0.19,
	},
	{
		Chunks = 9,
		Difficulty = { 3, 5 },
		Modifiers = 2,
		Stardust = 305,
		CapsuleChance = 0.6,
		SplinterChance = 0.22,
	},
	{
		Chunks = 10,
		Difficulty = { 4, 5 },
		Modifiers = 3,
		Stardust = 360,
		CapsuleChance = 0.7,
		SplinterChance = 0.26,
	},
	{
		Chunks = 10,
		Difficulty = { 4, 5 },
		Modifiers = 3,
		Stardust = 430,
		CapsuleChance = 0.85,
		SplinterChance = 0.32,
		Guardian = "Devourer",
	},
}

local Themes: { ThemeDef } = {
	-- Glühwiesen-Risse: die Welt-1-Bausteine, verfremdet (schwebend, verschobene Farben)
	{
		Id = "Meadow",
		NameKey = "rift.theme.Meadow",
		FromTier = 1,
		Weight = 10,
		Capsule = "Meadow",
		Look = "Rift.Meadow",
		Sea = "Clouds",
		SeaColor = rgb(196, 150, 255),
		SeaBase = rgb(46, 24, 96),
	},
	-- Zwischenhimmel: nur in Rissen. Inseln im violett-blauen Nichts, gläserne Sternbrücken
	{
		Id = "Between",
		NameKey = "rift.theme.Between",
		FromTier = 1,
		Weight = 10,
		Capsule = "Between",
		Look = "Rift.Between",
	},
	-- Kürbisnacht (Halloween): Kürbisfeld-Inseln bei Nacht, violetter Dunst darunter. Nur im
	-- Zeitraum aus Config.Halloween (dort auch der eigene Schalter Rift.Enabled und das
	-- Gewicht); außerhalb davon wählt kein Seed dieses Thema. Belohnung: die Halloween-Kapsel.
	{
		Id = "Pumpkin",
		NameKey = "rift.theme.Pumpkin",
		FromTier = 1,
		Weight = Halloween.Rift.Weight,
		Capsule = Halloween.Capsule,
		Look = "Rift.Pumpkin",
		Sea = "Clouds",
		SeaColor = rgb(170, 120, 240),
		SeaBase = rgb(40, 20, 78),
		Window = {
			From = if pumpkinNight then Halloween.From else 0,
			To = if pumpkinNight then Halloween.To else 0,
		},
	},
}

local Modifiers: { ModifierDef } = {
	{
		Id = "LowGravity",
		NameKey = "rift.mod.LowGravity",
		DescKey = "rift.mod.LowGravity.desc",
		Icon = "Feather",
		Accent = "Cyan",
		FromTier = 3,
		Weight = 10,
		Bonus = 0.05,
		Effects = { Gravity = 0.5 },
	},
	{
		Id = "EternalNight",
		NameKey = "rift.mod.EternalNight",
		DescKey = "rift.mod.EternalNight.desc",
		Icon = "Moon",
		Accent = "Violet",
		FromTier = 3,
		Weight = 10,
		Bonus = 0.15,
		Effects = { Dark = true },
	},
	{
		Id = "Brittle",
		NameKey = "rift.mod.Brittle",
		DescKey = "rift.mod.Brittle.desc",
		Icon = "Crack",
		Accent = "Coral",
		FromTier = 4,
		Weight = 8,
		Bonus = 0.2,
		-- feste Plattformen zerfallen so viele Sekunden nach dem Betreten (und kommen wieder)
		Effects = { BrittleDelay = 1.6, BrittleRespawn = 3 },
	},
	{
		Id = "ShadowStorm",
		NameKey = "rift.mod.ShadowStorm",
		DescKey = "rift.mod.ShadowStorm.desc",
		Icon = "Wind",
		Accent = "Violet",
		FromTier = 4,
		Weight = 8,
		Bonus = 0.15,
		-- Böen quer zur Laufrichtung: Stärke (Studs/s), Takt (s), Anteil der Zeit mit Wind
		Effects = { Wind = 9, WindPeriod = 7, WindOnTime = 0.4 },
	},
	{
		Id = "StarRain",
		NameKey = "rift.mod.StarRain",
		DescKey = "rift.mod.StarRain.desc",
		Icon = "Star",
		Accent = "Star",
		FromTier = 3,
		Weight = 9,
		Bonus = 0,
		-- mehr Sternenstaub aus Sammelobjekten, dafür fallen Meteore (Abstand in Sekunden)
		Effects = { StardustFactor = 1.5, MeteorInterval = 2.4 },
	},
	{
		Id = "GlassStars",
		NameKey = "rift.mod.GlassStars",
		DescKey = "rift.mod.GlassStars.desc",
		Icon = "Constellation",
		Accent = "Cyan",
		FromTier = 5,
		Weight = 8,
		Bonus = 0.15,
		Effects = { ConstellationTime = 0.5 },
	},
}

local themeById: { [string]: ThemeDef } = {}
for _, def in Themes do
	themeById[def.Id] = table.freeze(def)
end
local modifierById: { [string]: ModifierDef } = {}
for _, def in Modifiers do
	modifierById[def.Id] = table.freeze(def)
end

return table.freeze({
	Tiers = table.freeze(Tiers),
	MaxTier = #Tiers,
	Themes = table.freeze(Themes),
	ThemeById = table.freeze(themeById),
	Modifiers = table.freeze(Modifiers),
	ModifierById = table.freeze(modifierById),

	-- Risse öffnen sich, sobald dieses Story-Level geschafft ist (alle Sternbilder gelernt)
	Requires = "1-5",

	-- Je höher die Stufe, desto schneller bewegte Plattformen (Anteil je Stufe über 1)
	SpeedPerTier = 0.025,

	-- Boni am Ende (Anteil der Grundbelohnung)
	FlawlessBonus = 0.25, -- niemand der Gruppe ist gescheitert
	FastBonus = 0.15, -- schneller als FastShare der Richtzeit
	FastShare = 0.8,
	-- Erster Abschluss einer Stufe: immer eine Kapsel
	FirstClearCapsule = true,
	-- Riss-Wächter besiegt: so viele Splitter sicher, dazu die Chance auf sein Sternwesen
	GuardianSplinters = 2,
	GuardianCreatureChance = 0.2,

	-- Sternschmiede: ein Riss-Splitter als Zutat hebt die Supernova-Chance auf diesen Wert
	SplinterNovaChance = 1 / 8,

	-- Tages-Riss: für alle gleich, wechselt um Mitternacht UTC
	Daily = table.freeze({
		Tier = 4,
		Modifiers = 2,
		Stardust = 250, -- erste Teilnahme des Tages
		Capsule = "Between", -- erste Teilnahme des Tages
		-- Platzierung am Ende des Tages (wird beim nächsten Besuch gutgeschrieben)
		Ranks = table.freeze({
			table.freeze({ Top = 1, Stardust = 3000, Capsules = 3, Splinters = 3 }),
			table.freeze({ Top = 10, Stardust = 1500, Capsules = 2, Splinters = 1 }),
			table.freeze({ Top = 100, Stardust = 600, Capsules = 1, Splinters = 0 }),
		}),
		BoardSize = 50, -- so viele Plätze zeigt das Leaderboard
	}),

	-- Anti-Cheat: schneller als so viele Studs pro Sekunde kommt niemand durch ein Stück
	-- (Sprint, Sprungpilze und Rückenwind eingerechnet). Unterschreitet ein Lauf die daraus
	-- folgende Mindestzeit, zählt er nicht für Bestzeiten und Leaderboards.
	MaxSpeed = 60,

	-- Level-Kennung eines Risses: "rift:<Stufe>:<Seed>" bzw. "rift:daily:<Tag>"
	Prefix = "rift:",
})
