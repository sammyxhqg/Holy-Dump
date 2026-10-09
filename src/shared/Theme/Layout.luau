--!strict
-- Abstände, Radien, Konturen, Größen und Ebenen. Alle Pixelwerte beziehen sich
-- auf die Referenzhöhe und werden über UIScale an den Bildschirm angepasst.

local Layout = {
	ReferenceHeight = 720,
	-- Untergrenze sorgt für große Touch-Flächen auf kleinen Handys
	MinScale = 0.62,
	MaxScale = 1.6,

	Spacing = table.freeze({
		XS = 4,
		S = 8,
		M = 14,
		L = 22,
		XL = 34,
		XXL = 52,
	}),

	Radius = table.freeze({
		S = 10,
		M = 18,
		L = 28,
		Pill = 999,
	}),

	Stroke = table.freeze({
		Thin = 2,
		Medium = 3,
		Thick = 5,
	}),

	Size = table.freeze({
		ButtonHeight = 74,
		ButtonWidth = 300,
		IconButton = 82,
		HudPillHeight = 58,
		PanelWidth = 640,
		PanelMaxHeight = 560,
		SliderHeight = 54,
		RowHeight = 68,
		Icon = 40,
	}),

	ZIndex = table.freeze({
		World = 0,
		Hud = 10,
		Toast = 30,
		Modal = 50,
		Transition = 100,
	}),
}

return table.freeze(Layout)
