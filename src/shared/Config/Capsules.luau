--!strict
-- Sternkapseln: jede Kapsel hat eine eigene Wahrscheinlichkeitstabelle. Die Auswahl
-- trifft ausschließlich der Server (Gameplay.CapsuleCore); die UI zeigt dieselben
-- Wahrscheinlichkeiten IMMER vor dem Öffnen an (CapsuleCore.odds).
--
-- Neue Kapsel: Eintrag in List. Rarities gibt die Chance je Seltenheit (Summe beliebig,
-- es wird normiert); innerhalb einer Seltenheit sind alle Sternwesen aus Pool gleich
-- wahrscheinlich. Featured hebt einzelne Wesen heraus (eigene, feste Chance).
--
-- Bezahlen: Price nennt die Währung(en). In dieser Phase nur Sternenstaub. Später kommen
-- hier weitere Bezahlarten dazu (z. B. Robux = Developer-Product-Id); die Anzeige der
-- Wahrscheinlichkeiten bleibt dann Pflicht (Roblox-Richtlinie für bezahlte Zufallsitems).

local Creatures = require(script.Parent.Creatures)
local Halloween = require(script.Parent.Halloween)

export type Price = { Stardust: number? }

export type CapsuleDef = {
	Id: string,
	Order: number,
	Price: Price,
	Accent: string, -- Schlüssel in Theme.Colors
	Rarities: { [string]: number }, -- Seltenheit -> Gewicht
	Pool: { string }, -- Sternwesen-Ids, die in dieser Kapsel stecken können
	Featured: { [string]: number }?, -- Sternwesen-Id -> feste Chance (0..1)
	-- Nur als Belohnung (z. B. aus Himmelsrissen): nicht für Sternenstaub zu kaufen
	RewardOnly: boolean?,
	-- Saison: nur in diesem Zeitraum erhältlich (Monat, Tag – jedes Jahr)
	From: { number }?,
	Until: { number }?,
	-- Event: nur in genau diesem Zeitraum erhältlich (Unix-Sekunden UTC, To ausschließlich)
	Window: { From: number, To: number }?,
}

-- Alle Sternwesen dieser Seltenheiten, die es regulär gibt
local function standard(exclude: { [string]: boolean }?): { string }
	local pool = {}
	for _, def in Creatures.List do
		if
			def.Rarity ~= "Season"
			and def.Rarity ~= "BlackStar"
			-- Sternwesen aus den Himmelsrissen stecken nur in Riss-Kapseln
			and string.sub(def.Source, 1, 4) ~= "Rift"
			and not (exclude and exclude[def.Id])
		then
			table.insert(pool, def.Id)
		end
	end
	return pool
end

local List: { CapsuleDef } = {
	-- Normale Kapsel: alles, mit den üblichen Chancen
	{
		Id = "Normal",
		Order = 1,
		Price = { Stardust = 120 },
		Accent = "Cyan",
		Rarities = { Common = 70, Rare = 23, Epic = 6, Legendary = 1 },
		Pool = standard(),
	},
	-- Glühwiesen-Kapsel: die Wesen der ersten Welt, deutlich bessere Chancen
	{
		Id = "Meadow",
		Order = 2,
		Price = { Stardust = 300 },
		Accent = "Mint",
		Rarities = { Common = 48, Rare = 36, Epic = 13, Legendary = 3 },
		Pool = {
			"Twinkle",
			"Sprout",
			"Acorn",
			"Flicker",
			"Puff",
			"Beacon",
			"Bloom",
			"Mossy",
			"Scarf",
			"Shell",
			"Moth",
			"Knight",
			"Clockwork",
			"Polaris",
		},
	},
	-- Zwischenhimmel-Kapsel: Belohnung aus den Himmelsrissen (nicht zu kaufen). Nur hier
	-- stecken die Sternwesen des Zwischenhimmels; die der Riss-Wächter sind sehr selten dabei.
	{
		Id = "Between",
		Order = 3,
		Price = {},
		Accent = "Violet",
		RewardOnly = true,
		-- (kein Legendary-Anteil: im Pool steckt keins – die Legendären hier sind die Wächter-
		-- Sternwesen unter Featured)
		Rarities = { Common = 46, Rare = 38, Epic = 16 },
		Pool = { "Wisp", "Prism", "Shardling", "Nebula", "Riftling", "Dewdrop", "Zip", "Bubble", "Comet" },
		Featured = { Wardling = 0.02, Eclipse = 0.004 },
	},
	-- Halloween-Kapsel: nur während der Kürbisnacht (Zeitraum und Schalter: Config.Halloween),
	-- mit dem Kürbis-Stern und den vier Sternwesen der Kürbisnacht. Zusammen ein Drittel:
	-- wer drei Kapseln öffnet, bekommt im Schnitt eines davon. Dieselbe Kapsel gibt es im
	-- Event-Shop für Kürbislichter und als Belohnung im Riss-Thema "Kürbisnacht".
	{
		Id = "Halloween",
		Order = 4,
		Price = { Stardust = 250 },
		Accent = "Coral",
		Rarities = { Common = 55, Rare = 32, Epic = 11, Legendary = 2 },
		Pool = standard(),
		Featured = { Pumpkin = 0.12, Batty = 0.06, Boo = 0.06, Waxy = 0.05, Hexa = 0.04 },
		Window = {
			From = if Halloween.Enabled then Halloween.From else 0,
			To = if Halloween.Enabled then Halloween.To else 0,
		},
	},
}

local byId: { [string]: CapsuleDef } = {}
for _, def in List do
	byId[def.Id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(byId),

	-- Chance, dass ein Sternwesen aus einer Kapsel als Supernova erscheint
	NovaChance = 1 / 400,
	-- So viele Kapseln lassen sich auf einmal öffnen
	MaxBatch = 10,
	-- Ab dieser Seltenheit erfährt es der ganze Server (Supernova immer)
	AnnounceFrom = "Legendary",

	-- Kapseln als Belohnung (welche Kapsel es wofür gibt)
	Rewards = table.freeze({
		LevelComplete100 = "Normal", -- alle Scherben eines Levels gefunden
		BossVictory = "Meadow",
		BossCreature = "Knight", -- festes Sternwesen für den Sieg über Umbra
	}),
})
