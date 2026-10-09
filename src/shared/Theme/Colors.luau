--!strict
-- Zentrale Farbpalette. Nirgendwo sonst werden Farben definiert.

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local Colors = {
	-- Nachthimmel
	NightDeep = hex("#0E0832"),
	Night = hex("#1B1458"),
	NightSoft = hex("#2A2280"),
	NightLift = hex("#3B33A6"),

	-- Sternenlicht
	Star = hex("#FFD54A"),
	StarWarm = hex("#FFAE2E"),
	StarPale = hex("#FFF3B8"),
	StarWhite = hex("#FFFDF2"),

	-- Akzente
	Pink = hex("#FF6FB5"),
	Violet = hex("#A374FF"),
	Cyan = hex("#5EE6FF"),
	Mint = hex("#6BF2B4"),
	Coral = hex("#FF7A59"),
	Danger = hex("#FF5A6E"),

	-- Text & Linien
	Text = hex("#FFFFFF"),
	TextMuted = hex("#C7C0FF"),
	TextDark = hex("#2B1A00"),
	Outline = hex("#0A0526"),
	Shadow = hex("#000000"),

	-- Welt (Lobby)
	WorldGrass = hex("#5BD07A"),
	WorldGrassDark = hex("#2E9C6A"),
	WorldPath = hex("#F3D9A4"),
	WorldStone = hex("#B9B3E6"),
	WorldStoneDark = hex("#6E66B8"),
	WorldRock = hex("#5A4C9E"),
	WorldWood = hex("#B5703F"),
	WorldDome = hex("#4D6CFF"),
	WorldBrass = hex("#FFC23D"),
	WorldMoonlight = hex("#A9C2FF"),
	WorldLampGlow = hex("#FFB75E"),
}

return table.freeze(Colors)
