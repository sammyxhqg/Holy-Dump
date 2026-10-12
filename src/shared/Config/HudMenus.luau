--!strict
-- Menü-Buttons im Lobby-HUD. Jeder Eintrag öffnet einen Screen über seine Id.
-- "Placeholder" sind Menüs, die erst in späteren Phasen gefüllt werden.

export type HudMenu = {
	Id: string,
	LabelKey: string,
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	-- "Island" öffnet kein Menü: der Knopf bringt direkt zur eigenen Himmelsinsel
	Screen: "Settings" | "Memories" | "Creatures" | "Catalog" | "Placeholder" | "Island",
	KeyCode: Enum.KeyCode?, -- PC-Shortcut
}

local Menus: { HudMenu } = {
	{
		Id = "Island",
		LabelKey = "hud.island",
		Icon = "Island",
		Accent = "Mint",
		Screen = "Island",
		KeyCode = Enum.KeyCode.I,
	},
	{
		Id = "Creatures",
		LabelKey = "hud.creatures",
		Icon = "Creature",
		Accent = "Pink",
		Screen = "Creatures",
		KeyCode = Enum.KeyCode.C,
	},
	{
		Id = "Catalog",
		LabelKey = "hud.catalog",
		Icon = "Bag",
		Accent = "Cyan",
		Screen = "Catalog",
		KeyCode = Enum.KeyCode.B,
	},
	{
		Id = "Shop",
		LabelKey = "hud.shop",
		Icon = "Shop",
		Accent = "Mint",
		Screen = "Placeholder",
		KeyCode = Enum.KeyCode.N,
	},
	{
		Id = "Memories",
		LabelKey = "hud.memories",
		Icon = "Star",
		Accent = "Star",
		Screen = "Memories",
		KeyCode = Enum.KeyCode.J,
	},
	{
		Id = "Settings",
		LabelKey = "hud.settings",
		Icon = "Gear",
		Accent = "Violet",
		Screen = "Settings",
		KeyCode = Enum.KeyCode.M,
	},
}

return table.freeze(Menus)
