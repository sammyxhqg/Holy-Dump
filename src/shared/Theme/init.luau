--!strict
-- Theme: einziger Einstiegspunkt für Farben, Fonts, Abstände und Animationen.

local Colors = require(script.Colors)
local Typography = require(script.Typography)
local Motion = require(script.Motion)
local Layout = require(script.Layout)

-- Button-Stile: Füllung, Unterkante (Tiefe), Rand, Innenlinie, Textfarbe
export type Surface = { Fill: Color3, Shadow: Color3, Rim: Color3?, Inner: Color3, Text: Color3 }

local Surfaces = table.freeze({
	-- Sternengold wie das Logo: Hauptaktion (Play)
	Primary = table.freeze({
		Fill = Colors.Star,
		Shadow = Colors.StarShadow,
		Rim = nil,
		Inner = Colors.BrassLight,
		Text = Colors.TextDark,
	}),
	-- Emaille mit Messingrand: Nebenaktionen
	Secondary = table.freeze({
		Fill = Colors.Enamel,
		Shadow = Colors.EnamelDeep,
		Rim = Colors.Brass,
		Inner = Colors.EnamelLight,
		Text = Colors.Cream,
	}),
})

-- Unterkante zu einer beliebigen Akzentfarbe
local function shadowOf(color: Color3): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.1), v * 0.68)
end

local Theme = {
	Colors = Colors,
	Surfaces = Surfaces,
	Fonts = Typography.Fonts,
	TextSize = Typography.Sizes,
	Motion = Motion,
	Spacing = Layout.Spacing,
	Radius = Layout.Radius,
	Stroke = Layout.Stroke,
	Size = Layout.Size,
	ZIndex = Layout.ZIndex,
	Scale = table.freeze({
		ReferenceHeight = Layout.ReferenceHeight,
		Min = Layout.MinScale,
		Max = Layout.MaxScale,
	}),
	-- Panels: Emaille-Plakette mit Messing-Doppelkante
	Panel = table.freeze({
		Transparency = 0,
		RimThickness = 2.5,
		InnerInset = 7,
		InnerTransparency = 0.6,
		Backdrop = 0.45,
	}),
	shadowOf = shadowOf,
}

export type MotionToken = Motion.MotionToken

return table.freeze(Theme)
