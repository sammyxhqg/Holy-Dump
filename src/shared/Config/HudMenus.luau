--!strict
-- Menü-Buttons im Lobby-HUD. Jeder Eintrag öffnet einen Screen über seine Id.
-- Phase 1: alle außer Settings sind Platzhalter-Screens.

export type HudMenu = {
	Id: string,
	LabelKey: string,
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	Screen: "Settings" | "Memories" | "Placeholder",
	KeyCode: Enum.KeyCode?, -- PC-Shortcut
}

local Menus: { HudMenu } = {
	{
		Id = "Creatures",
		LabelKey = "hud.creatures",
		Icon = "Creature",
		Accent = "Pink",
		Screen = "Placeholder",
		KeyCode = Enum.KeyCode.C,
	},
	{
		Id = "Inventory",
		LabelKey = "hud.inventory",
		Icon = "Bag",
		Accent = "Cyan",
		Screen = "Placeholder",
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
