--!strict
-- Zentrale Farbpalette. Nirgendwo sonst werden Farben definiert.
-- Leitidee "Sternwarte": dunkelblaues Emaille, Messing-Beschläge, cremefarbene
-- Schrift – wie die Instrumente im Turm. Akzentfarben wirken wie Edelsteine.

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local Colors = {
	-- Emaille (Panels, Medaillons, Zweit-Buttons)
	Enamel = hex("#1D1B52"),
	EnamelLight = hex("#2B2873"),
	EnamelDeep = hex("#110F35"),

	-- Messing (Rahmen, Haupt-Button, Akzentlinien)
	Brass = hex("#F0B848"),
	BrassLight = hex("#FFE1A0"),
	BrassDark = hex("#A16B22"),

	-- Creme (Schrift auf Emaille)
	Cream = hex("#FFF2D9"),
	CreamMuted = hex("#B9B0D9"),

	-- Nachthimmel (HUD-Pillen, Hintergründe)
	NightDeep = hex("#0B0828"),
	Panel = hex("#120E33"),
	NightLift = hex("#2C2570"),

	-- Sternenlicht
	Star = hex("#FFC93C"),
	StarShadow = hex("#D98A1C"),
	StarWarm = hex("#FFAE2E"),
	StarPale = hex("#FFF1BF"),
	StarWhite = hex("#FFFDF4"),

	-- Edelstein-Akzente (HUD-Icons, Bereiche)
	Pink = hex("#FF7AB6"),
	Violet = hex("#A58CFF"),
	Cyan = hex("#62D6FF"),
	Mint = hex("#5BE3B0"),
	Coral = hex("#FF8A63"),
	Danger = hex("#FF5A6E"),

	-- Text
	Text = hex("#FFF2D9"),
	TextMuted = hex("#B9B0D9"),
	TextDark = hex("#1D1B52"),
	Shadow = hex("#000000"),
	Outline = hex("#140A33"),
}

return table.freeze(Colors)
