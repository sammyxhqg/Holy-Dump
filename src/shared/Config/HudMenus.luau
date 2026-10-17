--!strict
-- Menü-Buttons im Lobby-HUD. Jeder Eintrag öffnet einen Screen über seine Id.
-- "Placeholder" sind Menüs, die erst in späteren Phasen gefüllt werden.

export type HudMenu = {
	Id: string,
	LabelKey: string,
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	-- "Island" öffnet kein Menü: der Knopf bringt direkt zur eigenen Himmelsinsel
	Screen: "Settings"
		| "Memories"
		| "Creatures"
		| "Catalog"
		| "Placeholder"
		| "Island"
		| "Live"
		| "Pass"
		| "Shop",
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
		Icon = "Album",
		Accent = "Cyan",
		Screen = "Catalog",
		KeyCode = Enum.KeyCode.B,
	},
	{
		Id = "Shop",
		LabelKey = "hud.shop",
		Icon = "Shop",
		Accent = "Mint",
		Screen = "Shop",
		KeyCode = Enum.KeyCode.N,
	},
	{
		Id = "Pass",
		LabelKey = "hud.pass",
		Icon = "Pass",
		Accent = "Violet",
		Screen = "Pass",
		KeyCode = Enum.KeyCode.P,
	},
	{
		Id = "Live",
		LabelKey = "hud.live",
		Icon = "Logbook",
		Accent = "Star",
		Screen = "Live",
		KeyCode = Enum.KeyCode.L,
	},
	{
		Id = "Memories",
		LabelKey = "hud.memories",
		Icon = "Letter",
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

-- Reihenfolge im HUD: vorn steht, was am häufigsten gebraucht wird. Reicht die Breite nicht
-- für alle, wandert der hintere Teil hinter "Mehr" (Lobby: HudMenuRow / HudLayout). Welche
-- Knöpfe ein Spieler überhaupt schon sieht, regelt Config.Unlocks.
local ORDER = { "Creatures", "Live", "Pass", "Shop", "Island", "Catalog", "Memories", "Settings" }
table.sort(Menus, function(a, b)
	return (table.find(ORDER, a.Id) or math.huge) < (table.find(ORDER, b.Id) or math.huge)
end)

return table.freeze(Menus)
