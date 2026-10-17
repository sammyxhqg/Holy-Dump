--!strict
-- Sternwesen: gerettete Sterne, die als kleine Begleiter neben dem Spieler herfliegen.
-- Jedes Sternwesen ist ein Eintrag in List plus ein Modell gleichen Namens in
-- ReplicatedStorage.Creatures (tools/studio/08_build_creatures.luau). Texte stehen in
-- Locale unter "creature.<Id>.name" und "creature.<Id>.desc".
--
-- Neues Sternwesen: Eintrag hier, Modell bauen, Texte ergänzen – und es in eine
-- Kapsel (Config.Capsules) oder einen Käfig (Level-Skript) legen.
--
-- Seltenheiten: Common < Rare < Epic < Legendary. "Season" gibt es nur zeitlich begrenzt,
-- "BlackStar" ist vorbereitet, aber noch nirgends erhältlich. Supernova ist keine eigene
-- Seltenheit, sondern eine sehr seltene leuchtende Variante jedes Sternwesens.

export type Rarity = "Common" | "Rare" | "Epic" | "Legendary" | "Season" | "BlackStar"

-- Fähigkeiten: kleine, spürbare Boni. Value gilt für Stufe 1 (siehe Levels unten).
--   BridgeTime    Lichtbrücken halten länger (Anteil, 0.2 = +20 %)
--   RopeTime      Sternenseile halten länger (Anteil)
--   ShieldTime    Schilde halten länger (Anteil)
--   ShieldSize    Schilde sind größer (Anteil)
--   ArrowRange    der Sternenschuss fliegt weiter (Anteil)
--   ArrowPierce   der Sternenschuss durchschlägt so viele Ziele zusätzlich (Anzahl)
--   Magnet        Sternenstaub wird aus dieser Entfernung angezogen (Studs)
--   StardustBonus mehr Sternenstaub am Levelende (Anteil)
--   RespawnGuard  Schonfrist nach dem Wiedereinstieg (Sekunden)
--   Lantern       Pips Licht reicht weiter (Anteil)
export type AbilityType =
	"BridgeTime"
	| "RopeTime"
	| "ShieldTime"
	| "ShieldSize"
	| "ArrowRange"
	| "ArrowPierce"
	| "Magnet"
	| "StardustBonus"
	| "RespawnGuard"
	| "Lantern"

export type Ability = { Type: AbilityType, Value: number }

export type CreatureDef = {
	Id: string,
	Rarity: Rarity,
	Abilities: { Ability },
	-- Wo man es bekommt (für den Hinweis im Sternenkatalog): "Capsule", "Level:<Id>",
	-- "Boss", "Season:<Kapsel>", "Rift" (nur aus Riss-Kapseln), "RiftGuardian" (Belohnung
	-- eines Riss-Wächters) oder "Unknown". Alles mit "Rift…" steckt in keiner normalen Kapsel.
	Source: string,
	-- Besonderheiten der Darstellung (FollowerController)
	Trick: string?, -- eigene Animation ab Episch: "Flip" | "Spin" | "Loop" | "Bounce" | "Dash"
	Aura: Color3?, -- eigene Partikel (Legendär)
	Voice: string?, -- eigener Ruf (Schlüssel in Config.Sounds)
	Scale: number?, -- Größe neben dem Spieler (Standard 1)
}

local rgb = Color3.fromRGB

local Rarities: { [Rarity]: { Order: number, Color: Color3, Value: number } } = {
	Common = { Order = 1, Color = rgb(196, 204, 226), Value = 1 },
	Rare = { Order = 2, Color = rgb(96, 190, 255), Value = 5 },
	Epic = { Order = 3, Color = rgb(196, 122, 255), Value = 25 },
	Legendary = { Order = 4, Color = rgb(255, 196, 70), Value = 150 },
	Season = { Order = 5, Color = rgb(255, 138, 60), Value = 60 },
	BlackStar = { Order = 6, Color = rgb(90, 80, 130), Value = 1000 },
}

local function creature(def: CreatureDef): CreatureDef
	return table.freeze(def)
end

local function one(kind: AbilityType, value: number): { Ability }
	return { { Type = kind, Value = value } }
end

local List: { CreatureDef } = {
	-- Gewöhnlich ---------------------------------------------------------------------
	creature({ Id = "Twinkle", Rarity = "Common", Abilities = one("Magnet", 5), Source = "Level:1-1" }),
	creature({ Id = "Snooze", Rarity = "Common", Abilities = one("BridgeTime", 0.12), Source = "Level:1-8" }),
	creature({ Id = "Pebble", Rarity = "Common", Abilities = one("ShieldSize", 0.08), Source = "Level:1-2" }),
	creature({ Id = "Sprout", Rarity = "Common", Abilities = one("Magnet", 6), Source = "Level:1-4" }),
	creature({ Id = "Dewdrop", Rarity = "Common", Abilities = one("ShieldTime", 0.12), Source = "Capsule" }),
	creature({ Id = "Flicker", Rarity = "Common", Abilities = one("Lantern", 0.15), Source = "Level:1-B" }),
	creature({ Id = "Button", Rarity = "Common", Abilities = one("StardustBonus", 0.03), Source = "Capsule" }),
	creature({ Id = "Puff", Rarity = "Common", Abilities = one("RespawnGuard", 0.6), Source = "Capsule" }),
	creature({
		Id = "Zip",
		Rarity = "Common",
		Abilities = one("ArrowRange", 0.1),
		Source = "Capsule",
		Scale = 0.8,
	}),
	creature({ Id = "Acorn", Rarity = "Common", Abilities = one("RopeTime", 0.15), Source = "Level:1-5" }),

	-- Rar -----------------------------------------------------------------------------
	creature({ Id = "Beacon", Rarity = "Rare", Abilities = one("Lantern", 0.3), Source = "Level:1-3" }),
	creature({ Id = "Crystal", Rarity = "Rare", Abilities = one("ShieldSize", 0.15), Source = "Level:1-S" }),
	creature({ Id = "Captain", Rarity = "Rare", Abilities = one("StardustBonus", 0.06), Source = "Capsule" }),
	creature({ Id = "Bloom", Rarity = "Rare", Abilities = one("BridgeTime", 0.22), Source = "Capsule" }),
	creature({ Id = "Shell", Rarity = "Rare", Abilities = one("ShieldTime", 0.22), Source = "Level:1-6" }),
	creature({ Id = "Scarf", Rarity = "Rare", Abilities = one("ArrowRange", 0.2), Source = "Level:1-7" }),
	creature({ Id = "Mossy", Rarity = "Rare", Abilities = one("RopeTime", 0.28), Source = "Capsule" }),
	creature({ Id = "Bubble", Rarity = "Rare", Abilities = one("Magnet", 10), Source = "Capsule" }),

	-- Episch (eigene Animation) ----------------------------------------------------------
	creature({
		Id = "Comet",
		Rarity = "Epic",
		Abilities = one("ArrowPierce", 1),
		Source = "Capsule",
		Trick = "Dash",
	}),
	creature({
		Id = "Clockwork",
		Rarity = "Epic",
		Abilities = one("BridgeTime", 0.35),
		Source = "Capsule",
		Trick = "Spin",
	}),
	creature({
		Id = "Wizard",
		Rarity = "Epic",
		Abilities = one("ShieldTime", 0.35),
		Source = "Capsule",
		Trick = "Flip",
	}),
	creature({
		Id = "Knight",
		Rarity = "Epic",
		Abilities = one("ShieldSize", 0.25),
		Source = "Boss",
		Trick = "Bounce",
	}),
	creature({
		Id = "Moth",
		Rarity = "Epic",
		Abilities = one("Magnet", 15),
		Source = "Capsule",
		Trick = "Loop",
	}),

	-- Legendär (eigene Partikel und Rufe) ---------------------------------------------------
	creature({
		Id = "Phoenix",
		Rarity = "Legendary",
		Abilities = { { Type = "RespawnGuard", Value = 2 }, { Type = "ArrowRange", Value = 0.2 } },
		Source = "Capsule",
		Trick = "Loop",
		Aura = rgb(255, 140, 60),
		Voice = "CreaturePhoenix",
		Scale = 1.15,
	}),
	creature({
		Id = "Polaris",
		Rarity = "Legendary",
		Abilities = { { Type = "StardustBonus", Value = 0.12 }, { Type = "Lantern", Value = 0.3 } },
		Source = "Capsule",
		Trick = "Spin",
		Aura = rgb(140, 240, 220),
		Voice = "CreaturePolaris",
		Scale = 1.15,
	}),
	creature({
		Id = "Starwhale",
		Rarity = "Legendary",
		Abilities = {
			{ Type = "BridgeTime", Value = 0.3 },
			{ Type = "ShieldTime", Value = 0.3 },
			{ Type = "RopeTime", Value = 0.3 },
		},
		Source = "Capsule",
		Trick = "Flip",
		Aura = rgb(130, 170, 255),
		Voice = "CreatureWhale",
		Scale = 1.25,
	}),

	-- Saison ---------------------------------------------------------------------------------
	creature({
		Id = "Pumpkin",
		Rarity = "Season",
		Abilities = one("StardustBonus", 0.08),
		Source = "Season:Halloween",
		Trick = "Bounce",
		Aura = rgb(255, 150, 50),
	}),
	-- Kürbisnacht (Phase 8): vier weitere, nur in der Halloween-Kapsel. Fähigkeiten wie bei
	-- raren bis epischen Wesen, nichts Neues. (Der Wachsstern heißt "Waxy": "Flicker" gibt es
	-- schon – Flacker aus 1-B bleibt, wie er ist.)
	creature({
		Id = "Batty",
		Rarity = "Season",
		Abilities = one("ArrowRange", 0.2),
		Source = "Season:Halloween",
		Trick = "Loop",
	}),
	creature({
		Id = "Boo",
		Rarity = "Season",
		Abilities = one("RespawnGuard", 0.9),
		Source = "Season:Halloween",
		Trick = "Flip",
	}),
	creature({
		Id = "Waxy",
		Rarity = "Season",
		Abilities = one("Lantern", 0.3),
		Source = "Season:Halloween",
		Trick = "Bounce",
	}),
	creature({
		Id = "Hexa",
		Rarity = "Season",
		Abilities = one("ShieldTime", 0.3),
		Source = "Season:Halloween",
		Trick = "Spin",
	}),
	-- Laternental (Phase 9): Irrlichtstern – ein kleiner Irrlicht-Stern mit Kürbisstiel-Mütze
	-- und Flammenschweif. Nur als Belohnung für alle 13 Irrlichter und den Sieg über Kürbert
	-- (Config.Halloween.World.Creature, Gameplay-Place LevelService); in keiner Kapsel.
	creature({
		Id = "Willo",
		Rarity = "Season",
		Abilities = { { Type = "Lantern", Value = 0.3 }, { Type = "Magnet", Value = 6 } },
		Source = "Hollow",
		Trick = "Loop",
		Aura = rgb(150, 255, 200), -- (mintgrüner Flammenschweif wie das Modell)
	}),

	-- Himmelsrisse (Phase 6): nur aus Riss-Kapseln und von Riss-Wächtern -------------------------
	creature({ Id = "Wisp", Rarity = "Common", Abilities = one("Lantern", 0.18), Source = "Rift" }),
	creature({ Id = "Prism", Rarity = "Rare", Abilities = one("ShieldTime", 0.25), Source = "Rift" }),
	creature({ Id = "Shardling", Rarity = "Rare", Abilities = one("ArrowRange", 0.22), Source = "Rift" }),
	creature({
		Id = "Nebula",
		Rarity = "Epic",
		Abilities = one("BridgeTime", 0.38),
		Source = "Rift",
		Trick = "Spin",
	}),
	creature({
		Id = "Riftling",
		Rarity = "Epic",
		Abilities = one("StardustBonus", 0.1),
		Source = "Rift",
		Trick = "Flip",
	}),
	creature({
		Id = "Wardling",
		Rarity = "Epic",
		Abilities = { { Type = "ShieldSize", Value = 0.22 }, { Type = "RespawnGuard", Value = 1 } },
		Source = "RiftGuardian",
		Trick = "Bounce",
	}),
	creature({
		Id = "Eclipse",
		Rarity = "Legendary",
		Abilities = { { Type = "Magnet", Value = 14 }, { Type = "StardustBonus", Value = 0.12 } },
		Source = "RiftGuardian",
		Trick = "Loop",
		Aura = rgb(190, 130, 255),
		Scale = 1.15,
	}),

	-- Schwarze Sterne: vorbereitet, noch nirgends erhältlich ------------------------------------
	creature({
		Id = "Void",
		Rarity = "BlackStar",
		Abilities = {},
		Source = "Unknown",
		Aura = rgb(120, 90, 200),
	}),
}

local byId: { [string]: CreatureDef } = {}
for _, def in List do
	assert(not byId[def.Id], `Sternwesen doppelt: {def.Id}`)
	byId[def.Id] = def
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(byId),
	Rarities = table.freeze(Rarities),
	-- Reihenfolge für Filter und Katalog
	RarityOrder = table.freeze(
		{ "Common", "Rare", "Epic", "Legendary", "Season", "BlackStar" } :: { Rarity }
	),

	MaxEquipped = 3,
	-- Stufen (Sternschmiede): Stufe n verstärkt jede Fähigkeit um LevelBonus pro Stufe über 1
	MaxLevel = 5,
	LevelBonus = 0.35,
	-- Supernova: leuchtende Variante, etwas stärker
	NovaBonus = 0.25,
	-- Obergrenzen der aufaddierten Boni (damit drei gleiche Wesen kein Level aushebeln)
	Caps = table.freeze({
		BridgeTime = 0.8,
		RopeTime = 0.8,
		ShieldTime = 0.8,
		ShieldSize = 0.45,
		ArrowRange = 0.5,
		ArrowPierce = 2,
		Magnet = 22,
		StardustBonus = 0.25,
		RespawnGuard = 3,
		Lantern = 0.8,
	} :: { [string]: number }),

	-- Inventar
	InventorySlots = 200, -- Startgröße; später erweiterbar (Spielstand: InventorySlots)

	-- Spieler-Attribut mit den ausgerüsteten Sternwesen ("Kind:Stufe:N;..."), für alle sichtbar
	EquippedAttribute = "SF_Creatures",
})
