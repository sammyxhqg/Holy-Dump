--!strict
-- Schriften und Textgrößen (Referenzgröße 720p, wird per UIScale skaliert).
-- Display (rund, verspielt) für Buttons und Titel, Builder Sans (klar,
-- modern) für Menütexte, Luckiest Guy nur fürs Logo.

local function family(name: string, weight: Enum.FontWeight?): Font
	return Font.new("rbxasset://fonts/families/" .. name .. ".json", weight or Enum.FontWeight.Regular)
end

local Typography = {
	Fonts = table.freeze({
		Logo = family("LuckiestGuy"),
		-- Panel-Titel in der Logo-Schrift, damit alles zusammengehört
		Title = family("LuckiestGuy"),
		Display = family("FredokaOne"),
		Body = family("BuilderSans", Enum.FontWeight.Medium),
		BodyBold = family("BuilderSans", Enum.FontWeight.Bold),
		Heavy = family("BuilderSans", Enum.FontWeight.ExtraBold),
	}),

	Sizes = table.freeze({
		Logo = 132,
		H1 = 44,
		H2 = 32,
		H3 = 26,
		Button = 28,
		Body = 22,
		Small = 18,
		Tiny = 15,
	}),
}

return table.freeze(Typography)
