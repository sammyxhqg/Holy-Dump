--!strict
-- Alle Level des Spiels. Das Level-Model selbst liegt im Gameplay-Place unter
-- ServerStorage.Levels[Id]. Neue Level brauchen einen Eintrag hier, einen Knoten
-- in Config.WorldMap und ein Bauskript (tools/studio/levels).
--
-- Freischaltung (siehe Gameplay.Progress):
--   UnlockedBy      dieses Level muss abgeschlossen sein
--   RequiresShards  so viele Kometenscherben der Welt müssen gefunden sein
--   RequiresSecret  in diesem Level muss der geheime Ausgang gefunden sein

local Coop = require(script.Parent.Coop)

-- "Special": eigenes Spielprinzip abseits der Reihe (z. B. der Flug als Sternbild-Drache)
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
	FriendStars: number, -- Freundessterne auf den Freunde-Wegen (nur im Koop erreichbar)
	HasMessage: boolean, -- versteckte Lumi-Botschaft
	MessageKey: string, -- Text von Lumis Botschaft
	TipKeys: { string }, -- Tipps für den Ladebildschirm
	Music: string?, -- Schlüssel in Config.Sounds (sonst LevelTheme)
	-- Cutscenes (Config.Cutscenes), die beim ersten Mal von selbst spielen:
	CutsceneBefore: string?, -- beim Start des Levels, bevor die Zeit läuft
	CutsceneAfter: string?, -- nach dem Ziel, vor dem Ergebnis
	Built: boolean, -- false: Level ist noch in Arbeit und nicht startbar
}

local function level(def: {
	Id: string,
	Order: number,
	Kind: LevelKind?,
	UnlockedBy: string?,
	RequiresShards: number?,
	RequiresSecret: string?,
	Shards: number?,
	FriendStars: number?,
	HasMessage: boolean?,
	TipKeys: { string },
	Music: string?,
	CutsceneBefore: string?,
	CutsceneAfter: string?,
	Built: boolean?,
}): LevelDef
	return {
		Id = def.Id,
		World = 1,
		Order = def.Order,
		Kind = def.Kind or "Level",
		NameKey = "level." .. def.Id .. ".name",
		UnlockedBy = def.UnlockedBy,
		RequiresShards = def.RequiresShards,
		RequiresSecret = def.RequiresSecret,
		Shards = def.Shards or 3,
		FriendStars = if Coop.Link.Enabled then def.FriendStars or 2 else 0,
		HasMessage = def.HasMessage ~= false,
		MessageKey = "level." .. def.Id .. ".message",
		TipKeys = def.TipKeys,
		Music = def.Music,
		CutsceneBefore = def.CutsceneBefore,
		CutsceneAfter = def.CutsceneAfter,
		Built = def.Built == true,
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
	-- gemeinsam fliegt jeder seinen eigenen Drachen.
	level({
		Id = "1-D",
		Music = "MusicDragon",
		Order = 11,
		Kind = "Special",
		UnlockedBy = "1-4",
		HasMessage = false,
		TipKeys = { "tip.dragon.fly", "tip.dragon.fire", "tip.dragon.shield" },
		Built = true,
	}),
}

local byId: { [string]: LevelDef } = {}
for _, def in Levels do
	byId[def.Id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(Levels),
	ById = table.freeze(byId),
})
