--!strict
-- Schriften und Textgrößen (Referenzgröße 720p, wird per UIScale skaliert).

local function family(name: string, weight: Enum.FontWeight?): Font
	return Font.new("rbxasset://fonts/families/" .. name .. ".json", weight or Enum.FontWeight.Regular)
end

local Typography = {
	Fonts = table.freeze({
		Logo = family("LuckiestGuy"),
		Display = family("FredokaOne"),
		Body = family("Nunito", Enum.FontWeight.SemiBold),
		BodyBold = family("Nunito", Enum.FontWeight.ExtraBold),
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
