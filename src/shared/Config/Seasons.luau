--!strict
-- Arena-Saisons und ihre Belohnungen. Eine Saison läuft parallel zu einem Story-Kapitel.
--
-- Belohnungen sind rein kosmetisch (Kosmetik unten): Titel, Namensfarben, Sternbild-Farben,
-- Auren, Rangabzeichen mit Saisonnummer, ein Sternwesen-Look für Galaxie. Es zählt der höchste
-- Rang, den ein Spieler in der Saison in irgendeinem Modus erreicht hat; jeder Rang bringt
-- auch die Belohnungen aller Ränge darunter.
--
-- Neue Saison: Eintrag in Seasons (Number fortlaufend, Start = Ende der vorigen), Kosmetik
-- dazu in Cosmetics, Texte in Locale ("season.<n>", "cosmetic.<Id>").

-- Weitere Kosmetik (Sternenpass, Shop, Events) steht in Config.Cosmetics und wird hier
-- eingemischt: CosmeticById kennt alles, was man tragen kann.
export type Kind =
	"Title"
	| "NameColor"
	| "StarColor"
	| "Aura"
	| "Badge"
	| "Skin"
	| "Trail" -- Spur hinter der Figur
	| "PipOutfit" -- Pips Aufmachung

export type Cosmetic = {
	Id: string,
	Kind: Kind,
	NameKey: string,
	Color: Color3?, -- Namensfarbe, Sternbild-Farbe, Aura
	Color2: Color3?, -- Aura: zweite Farbe
	Rank: string?, -- Abzeichen: Rang, den es zeigt
	Season: number?, -- Abzeichen: Saisonnummer im Abzeichen
	Creature: string?, -- Skin: für dieses Sternwesen (Config.Creatures)
	Tint: Color3?, -- Skin: Körperfarbe
	Style: string?, -- Trail / PipOutfit: Machart (siehe Config.Cosmetics)
}

export type Season = {
	Number: number,
	NameKey: string,
	Start: number, -- Unix-Zeit (UTC)
	End: number,
	-- Rang -> Kosmetik-Ids, die es für diesen Rang gibt
	Rewards: { [string]: { string } },
}

local rgb = Color3.fromRGB

local function utc(year: number, month: number, day: number): number
	return os.time({ year = year, month = month, day = day, hour = 0, min = 0, sec = 0 })
end

local Cosmetics: { Cosmetic } = {
	-- Saison 1 -------------------------------------------------------------------------
	{ Id = "S1Spark", Kind = "Title", NameKey = "cosmetic.S1Spark" },
	{ Id = "S1BadgeSpark", Kind = "Badge", NameKey = "cosmetic.S1BadgeSpark", Rank = "Spark", Season = 1 },
	{ Id = "S1Gold", Kind = "NameColor", NameKey = "cosmetic.S1Gold", Color = rgb(255, 214, 110) },
	{ Id = "S1BadgeStar", Kind = "Badge", NameKey = "cosmetic.S1BadgeStar", Rank = "Star", Season = 1 },
	{ Id = "S1CometBlue", Kind = "StarColor", NameKey = "cosmetic.S1CometBlue", Color = rgb(120, 220, 255) },
	{ Id = "S1Comet", Kind = "Title", NameKey = "cosmetic.S1Comet" },
	{ Id = "S1BadgeComet", Kind = "Badge", NameKey = "cosmetic.S1BadgeComet", Rank = "Comet", Season = 1 },
	{
		Id = "S1NovaGlow",
		Kind = "Aura",
		NameKey = "cosmetic.S1NovaGlow",
		Color = rgb(255, 130, 190),
		Color2 = rgb(255, 214, 110),
	},
	{ Id = "S1Rose", Kind = "NameColor", NameKey = "cosmetic.S1Rose", Color = rgb(255, 150, 200) },
	{
		Id = "S1BadgeSupernova",
		Kind = "Badge",
		NameKey = "cosmetic.S1BadgeSupernova",
		Rank = "Supernova",
		Season = 1,
	},
	{
		Id = "S1GalaxySwirl",
		Kind = "Aura",
		NameKey = "cosmetic.S1GalaxySwirl",
		Color = rgb(190, 150, 255),
		Color2 = rgb(120, 220, 255),
	},
	{ Id = "S1Galaxy", Kind = "Title", NameKey = "cosmetic.S1Galaxy" },
	{ Id = "S1Violet", Kind = "StarColor", NameKey = "cosmetic.S1Violet", Color = rgb(200, 160, 255) },
	{ Id = "S1BadgeGalaxy", Kind = "Badge", NameKey = "cosmetic.S1BadgeGalaxy", Rank = "Galaxy", Season = 1 },
	{
		Id = "S1TwinkleGalaxy",
		Kind = "Skin",
		NameKey = "cosmetic.S1TwinkleGalaxy",
		Creature = "Twinkle",
		Tint = rgb(150, 110, 240),
		Color = rgb(190, 150, 255),
	},
}

local Seasons: { Season } = {
	{
		Number = 1,
		NameKey = "season.1",
		Start = utc(2026, 10, 12),
		End = utc(2027, 1, 11),
		Rewards = {
			Spark = { "S1Spark", "S1BadgeSpark" },
			Star = { "S1Gold", "S1BadgeStar" },
			Comet = { "S1CometBlue", "S1Comet", "S1BadgeComet" },
			Supernova = { "S1NovaGlow", "S1Rose", "S1BadgeSupernova" },
			Galaxy = { "S1GalaxySwirl", "S1Galaxy", "S1Violet", "S1BadgeGalaxy", "S1TwinkleGalaxy" },
		},
	},
}

for _, cosmetic in require(script.Parent.Cosmetics) :: { Cosmetic } do
	table.insert(Cosmetics, cosmetic)
end

local cosmeticById: { [string]: Cosmetic } = {}
for _, cosmetic in Cosmetics do
	assert(not cosmeticById[cosmetic.Id], `Kosmetik doppelt: {cosmetic.Id}`)
	cosmeticById[cosmetic.Id] = table.freeze(cosmetic)
end
local seasonByNumber: { [number]: Season } = {}
for index, season in Seasons do
	assert(season.Number == index, "Saisons müssen fortlaufend nummeriert sein")
	assert(season.End > season.Start, `Saison {season.Number}: Ende vor Start`)
	for _, ids in season.Rewards do
		for _, id in ids do
			assert(cosmeticById[id], `Saison {season.Number}: unbekannte Kosmetik {id}`)
		end
	end
	seasonByNumber[season.Number] = season
end

local Config = {
	Seasons = Seasons,
	ByNumber = seasonByNumber,
	Cosmetics = Cosmetics,
	CosmeticById = cosmeticById,
	-- Was man an Kosmetik gleichzeitig tragen kann: je eine pro Art
	Slots = table.freeze({ "Title", "NameColor", "StarColor", "Aura", "Badge", "Skin", "Trail", "PipOutfit" }),
}

-- Laufende Saison zu einem Zeitpunkt (nil = Zwischensaison: nur ungewertete Spiele)
function Config.current(now: number): Season?
	for _, season in Seasons do
		if now >= season.Start and now < season.End then
			return season
		end
	end
	return nil
end

-- Die zuletzt begonnene Saison (läuft oder ist vorbei); nil vor der ersten
function Config.latest(now: number): Season?
	local found: Season? = nil
	for _, season in Seasons do
		if now >= season.Start then
			found = season
		end
	end
	return found
end

return table.freeze(Config)
