--!strict
-- Alle Level des Spiels. Das Level-Model selbst liegt im Gameplay-Place unter
-- ServerStorage.Levels[Id]. Neue Level brauchen einen Eintrag hier, einen Knoten
-- in Config.WorldMap und ein Bauskript (tools/studio/levels).
--
-- Freischaltung (siehe Gameplay.Progress):
--   UnlockedBy      dieses Level muss abgeschlossen sein
--   RequiresShards  so viele Kometenscherben der Welt müssen gefunden sein
--   RequiresSecret  in diesem Level muss der geheime Ausgang gefunden sein
--
-- Welten: World 1 sind die Glühwiesen. Ab World 10 kommen Event-Welten (Worlds[n].Event):
-- 10 = das Laternental der Kürbisnacht. Sie zählen nicht zum Fortschritt der Story
-- (Gameplay.UnlockCore), haben eine eigene Weltkarte (Config.WorldMap.Maps) und sind nur
-- offen, solange ihr Event es erlaubt (Gameplay.HalloweenCore.worldOpen). Wie die Sammelsachen
-- einer Welt heißen und aussehen (Kometenscherben / Irrlichter, Lumis Botschaft /
-- Grusellas Tagebuch), steht in Worlds.

local Icons = require(script.Parent.Icons)

-- "Special": Zusatzlevel mit eigenem Spielprinzip (z. B. der Flug als Sternbild-Drache);
-- zählt nicht zum Weltfortschritt
export type LevelKind = "Level" | "Boss" | "Secret" | "Special"

export type LevelDef = {
	Id: string,
	World: number,
	Order: number, -- Reihenfolge innerhalb der Welt
	Kind: LevelKind,
	NameKey: string,
	UnlockedBy: string?,
	RequiresShards: number?,
	RequiresSecret: string?,
	Shards: number, -- Anzahl Kometenscherben
	HasMessage: boolean, -- versteckte Lumi-Botschaft
	MessageKey: string, -- Text von Lumis Botschaft
	TipKeys: { string }, -- Tipps für den Ladebildschirm
	Music: string?, -- Schlüssel in Config.Sounds (sonst LevelTheme)
	-- Cutscenes (Config.Cutscenes), die beim ersten Mal von selbst spielen:
	CutsceneBefore: string?, -- beim Start des Levels, bevor die Zeit läuft
	CutsceneAfter: string?, -- nach dem Ziel, vor dem Ergebnis
	Built: boolean, -- false: Level ist noch in Arbeit und nicht startbar
	Boss: string?, -- Bossgegner des Levels (Config.Boss); nil = Umbra bei Kind "Boss"
}

-- Wie eine Welt ihre Sammelsachen nennt und zeigt (Locale-Schlüssel, Config.Icons-Namen)
export type WorldDef = {
	Number: number,
	NameKey: string, -- "Welt 1 · Glühwiesen"
	Map: string, -- Karte in Config.WorldMap.Maps
	Event: string?, -- Event-Welt: nur offen, solange das Event es erlaubt (z. B. "Halloween")
	ShardIcon: string, -- Icon der Scherben dieser Welt
	ShardColor: Color3, -- Farbe gefundener Scherben in Anzeigen
	ShardsKey: string, -- Bezeichnung (Mehrzahl), z. B. im Ergebnis
	ShardHintKey: string, -- Pip beim ersten Fund
	MessageIcon: string, -- Icon der versteckten Botschaft
	MessageTitleKey: string, -- Überschrift beim Fund
	MessageMissingKey: string, -- Ergebnis: Botschaft nicht gefunden
	MessageHintKey: string, -- Pip beim Fund
}

local function level(def: {
	Id: string,
	World: number?,
	Order: number,
	Kind: LevelKind?,
	UnlockedBy: string?,
	RequiresShards: number?,
	RequiresSecret: string?,
	Shards: number?,
	HasMessage: boolean?,
	TipKeys: { string },
	Music: string?,
	CutsceneBefore: string?,
	CutsceneAfter: string?,
	Built: boolean?,
	Boss: string?,
}): LevelDef
	return {
		Id = def.Id,
		World = def.World or 1,
		Order = def.Order,
		Kind = def.Kind or "Level",
		NameKey = "level." .. def.Id .. ".name",
		UnlockedBy = def.UnlockedBy,
		RequiresShards = def.RequiresShards,
		RequiresSecret = def.RequiresSecret,
		Shards = def.Shards or 3,
		HasMessage = def.HasMessage ~= false,
		MessageKey = "level." .. def.Id .. ".message",
		TipKeys = def.TipKeys,
		Music = def.Music,
		CutsceneBefore = def.CutsceneBefore,
		CutsceneAfter = def.CutsceneAfter,
		Built = def.Built == true,
		Boss = def.Boss,
	}
end

local Levels: { LevelDef } = {
	level({
		Id = "1-1",
		Music = "MusicDawn",
		Order = 1,
		TipKeys = { "tip.jump", "tip.longjump", "tip.stomp" },
		CutsceneAfter = "FirstMessage",
		Built = true,
	}),
	level({
		Id = "1-2",
		Order = 2,
		UnlockedBy = "1-1",
		TipKeys = { "tip.constellation", "tip.shield", "tip.arrow" },
		Built = true,
	}),
	level({
		Id = "1-3",
		Music = "MusicForest",
		Order = 3,
		UnlockedBy = "1-2",
		TipKeys = { "tip.dark", "tip.sprint" },
		CutsceneAfter = "ShadowInTheSky",
		Built = true,
	}),
	level({
		Id = "1-4",
		Music = "MusicDandelion",
		Order = 4,
		UnlockedBy = "1-3",
		TipKeys = { "tip.dandelion", "tip.glide" },
		Built = true,
	}),
	level({
		Id = "1-5",
		Music = "MusicCanyon",
		Order = 5,
		UnlockedBy = "1-4",
		TipKeys = { "tip.rope", "tip.constellation" },
		CutsceneAfter = "UmbraAppears",
		Built = true,
	}),
	level({
		Id = "1-6",
		Music = "MusicShadow",
		Order = 6,
		UnlockedBy = "1-5",
		TipKeys = { "tip.shield", "tip.archer" },
		CutsceneAfter = "MeadowsDarken",
		Built = true,
	}),
	level({
		Id = "1-7",
		Music = "MusicWindmill",
		Order = 7,
		UnlockedBy = "1-6",
		TipKeys = { "tip.wind", "tip.secret" },
		Built = true,
	}),
	level({
		Id = "1-8",
		Music = "MusicNight",
		Order = 8,
		UnlockedBy = "1-7",
		TipKeys = { "tip.arrow", "tip.sprint", "tip.shield" },
		Built = true,
	}),
	level({
		Id = "1-B",
		Order = 9,
		Kind = "Boss",
		UnlockedBy = "1-8",
		RequiresShards = 12,
		Shards = 1, -- gibt es für den Sieg über Umbra (Config.Boss, Reward)
		HasMessage = false,
		TipKeys = { "tip.boss", "tip.shield" },
		Music = "MusicTower",
		CutsceneBefore = "BeforeTheTower",
		CutsceneAfter = "AfterVictory",
		Built = true,
	}),
	level({
		Id = "1-S",
		Music = "MusicSecret",
		Order = 10,
		Kind = "Secret",
		RequiresSecret = "1-7",
		TipKeys = { "tip.secretlevel" },
		Built = true,
	}),
	-- Speziallevel: Flug als Sternbild-Drache (Config.DragonFlight). Allein spielbar;
	-- gemeinsam fliegt jeder seinen eigenen Drachen. Ein Zusatzlevel: es zählt nicht zum
	-- Weltfortschritt (Gameplay.Progress) und muss nicht gespielt werden.
	-- Noch gesperrt (Built = false): auf der Karte steht "Bald verfügbar".
	level({
		Id = "1-D",
		Music = "MusicDragon",
		Order = 11,
		Kind = "Special",
		UnlockedBy = "1-4",
		HasMessage = false,
		TipKeys = { "tip.dragon.fly", "tip.dragon.fire", "tip.dragon.shield" },
		Built = false,
	}),

	-- Welt 10: das Laternental (Kürbisnacht, Config.Halloween.World). Je Level drei Irrlichter
	-- (die Kometenscherben dieser Welt) und eine Seite aus Grusellas Tagebuch (Lumis Botschaft
	-- dieser Welt). Für Kürbert braucht man 8 der 12 Irrlichter; sein Sieg bringt das 13.
	-- Built = false, bis die Level-Modelle gebaut sind (tools/studio/levels): dann steht auf
	-- der Karte "Bald verfügbar".
	level({
		Id = "H-1",
		World = 10,
		Order = 1,
		Music = "MusicHw1",
		TipKeys = { "tip.hw.wisps", "tip.hw.roller", "tip.hw.hay" },
		CutsceneBefore = "HollowArrival",
		Built = true,
	}),
	level({
		Id = "H-2",
		World = 10,
		Order = 2,
		UnlockedBy = "H-1",
		Music = "MusicHw2",
		TipKeys = { "tip.hw.lantern", "tip.hw.glass", "tip.hw.shy" },
		CutsceneAfter = "GrusellaWarning",
		Built = true,
	}),
	level({
		Id = "H-3",
		World = 10,
		Order = 3,
		UnlockedBy = "H-2",
		Music = "MusicHw3",
		TipKeys = { "tip.hw.candle", "tip.hw.bell", "tip.hw.cauldron" },
		Built = true,
	}),
	level({
		Id = "H-4",
		World = 10,
		Order = 4,
		UnlockedBy = "H-3",
		Music = "MusicHw4",
		TipKeys = { "tip.hw.broom", "tip.hw.bats", "tip.hw.diary" },
		CutsceneAfter = "CastleInSight",
		Built = true,
	}),
	level({
		Id = "H-5",
		World = 10,
		Order = 5,
		Kind = "Boss",
		UnlockedBy = "H-4",
		RequiresShards = 8,
		Shards = 1, -- das 13. Irrlicht gibt es für den Sieg über Kürbert
		HasMessage = false,
		Music = "MusicHw5",
		TipKeys = { "tip.hw.boss", "tip.hw.lantern", "tip.hw.bell" },
		CutsceneAfter = "LanternForGrusella",
		Boss = "Kuerbert",
		Built = true,
	}),
}

local byId: { [string]: LevelDef } = {}
for _, def in Levels do
	byId[def.Id] = table.freeze(def)
end

-- Welten: Sammelsachen und Karte. Icons, die es (noch) nicht gibt, fallen auf die der
-- Glühwiesen zurück – nichts zeigt ein "?".
local function icon(name: string, fallback: string): string
	return if Icons[name] then name else fallback
end

local Worlds: { [number]: WorldDef } = {
	[1] = {
		Number = 1,
		NameKey = "map.world1",
		Map = "Meadow",
		ShardIcon = "Shard",
		ShardColor = Color3.fromRGB(120, 220, 255),
		ShardsKey = "result.shards",
		ShardHintKey = "pip.hint.shard",
		MessageIcon = "Shine",
		MessageTitleKey = "message.title",
		MessageMissingKey = "result.messageMissing",
		MessageHintKey = "pip.hint.message",
	},
	[10] = {
		Number = 10,
		NameKey = "map.world10",
		Map = "Hollow",
		Event = "Halloween",
		ShardIcon = icon("Wisp", "Shard"),
		ShardColor = Color3.fromRGB(255, 170, 70),
		ShardsKey = "result.wisps",
		ShardHintKey = "pip.hint.wisp",
		MessageIcon = icon("Diary", "Shine"),
		MessageTitleKey = "message.title.diary",
		MessageMissingKey = "result.diaryMissing",
		MessageHintKey = "pip.hint.diary",
	},
}
for _, world in Worlds do
	table.freeze(world)
end

-- Welt eines Levels (unbekannt oder Welt ohne Eintrag: die Glühwiesen)
local function worldOf(levelId: string?): WorldDef
	local def = levelId and byId[levelId]
	return (def and Worlds[def.World]) or Worlds[1]
end

-- Event-Welt? (zählt nicht zur Story, ist nur zeitweise offen)
local function isEventWorld(world: number): boolean
	local def = Worlds[world]
	return def ~= nil and def.Event ~= nil
end

return table.freeze({
	List = table.freeze(Levels),
	ById = table.freeze(byId),
	Worlds = table.freeze(Worlds),
	worldOf = worldOf,
	isEventWorld = isEventWorld,
})
