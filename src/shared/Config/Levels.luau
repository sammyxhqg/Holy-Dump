--!strict
-- Alle Level des Spiels. Das Level-Model selbst liegt im Gameplay-Place unter
-- ServerStorage.Levels[Id]. Neue Level brauchen einen Eintrag hier, einen Knoten
-- in Config.WorldMap und ein Bauskript (tools/studio/levels).
--
-- Freischaltung (siehe Gameplay.Progress):
--   UnlockedBy      dieses Level muss abgeschlossen sein
--   RequiresShards  so viele Kometenscherben der Welt müssen gefunden sein
--   RequiresSecret  in diesem Level muss der geheime Ausgang gefunden sein

export type LevelKind = "Level" | "Boss" | "Secret"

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
	HasMessage: boolean?,
	TipKeys: { string },
	Music: string?,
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
		HasMessage = def.HasMessage ~= false,
		MessageKey = "level." .. def.Id .. ".message",
		TipKeys = def.TipKeys,
		Music = def.Music,
		Built = def.Built == true,
	}
end

local Levels: { LevelDef } = {
	level({ Id = "1-1", Order = 1, TipKeys = { "tip.jump", "tip.longjump", "tip.stomp" }, Built = true }),
	level({
		Id = "1-2",
		Order = 2,
		UnlockedBy = "1-1",
		TipKeys = { "tip.constellation", "tip.shield", "tip.arrow" },
		Built = true,
	}),
	level({ Id = "1-3", Order = 3, UnlockedBy = "1-2", TipKeys = { "tip.dark", "tip.sprint" } }),
	level({ Id = "1-4", Order = 4, UnlockedBy = "1-3", TipKeys = { "tip.dandelion", "tip.glide" } }),
	level({ Id = "1-5", Order = 5, UnlockedBy = "1-4", TipKeys = { "tip.rope", "tip.constellation" } }),
	level({ Id = "1-6", Order = 6, UnlockedBy = "1-5", TipKeys = { "tip.shield", "tip.archer" } }),
	level({ Id = "1-7", Order = 7, UnlockedBy = "1-6", TipKeys = { "tip.wind", "tip.secret" } }),
	level({
		Id = "1-8",
		Order = 8,
		UnlockedBy = "1-7",
		TipKeys = { "tip.arrow", "tip.sprint", "tip.shield" },
	}),
	level({
		Id = "1-B",
		Order = 9,
		Kind = "Boss",
		UnlockedBy = "1-8",
		RequiresShards = 12,
		Shards = 0,
		HasMessage = false,
		TipKeys = { "tip.boss", "tip.shield" },
		Music = "BossTheme",
	}),
	level({
		Id = "1-S",
		Order = 10,
		Kind = "Secret",
		RequiresSecret = "1-7",
		TipKeys = { "tip.secretlevel" },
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
