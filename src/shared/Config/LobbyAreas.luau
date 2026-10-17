--!strict
-- Bereiche der Sternwarte. In der Welt ist jeder Bereich ein Model mit dem Tag
-- "SF_Area" und dem Attribut AreaId. Offene Bereiche öffnen beim Betreten
-- (E / Controller X / Button auf der Karte) das Menü aus "Opens";
-- "WorldMap" führt stattdessen mit einem Übergang auf die Weltkarte, "HollowMap" durchs
-- Kürbistor auf die Karte des Laternentals (das Tor baut der Client selbst, MomentController).

local Icons = require(script.Parent.Icons)

export type AreaStatus = "ComingSoon" | "Open"

export type AreaDef = {
	Id: string,
	NameKey: string,
	HintKey: string,
	Status: AreaStatus,
	Accent: string, -- Schlüssel in Theme.Colors
	Icon: string, -- Schlüssel in Config.Icons
	PromptRadius: number, -- Studs, ab wann der Hinweis erscheint
	Opens: string?, -- Modal-Id, die beim Betreten aufgeht
}

local Areas: { AreaDef } = {
	{
		Id = "Story",
		NameKey = "area.story.name",
		HintKey = "area.story.hint",
		Status = "Open",
		Opens = "WorldMap", -- Sonderfall: führt auf die begehbare Weltkarte
		Accent = "Star",
		Icon = "Map",
		PromptRadius = 18,
	},
	{
		Id = "Rift",
		NameKey = "area.rift.name",
		HintKey = "area.rift.hint",
		Status = "Open",
		Opens = "Rift",
		Accent = "Violet",
		Icon = "Rift",
		PromptRadius = 18,
	},
	{
		Id = "Arena",
		NameKey = "area.arena.name",
		HintKey = "area.arena.hint",
		Status = "Open",
		Opens = "Arena",
		Accent = "Coral",
		Icon = "Arena",
		PromptRadius = 18,
	},
	{
		Id = "Trading",
		NameKey = "area.trading.name",
		HintKey = "area.trading.hint",
		Status = "Open",
		Opens = "Trade",
		Accent = "Mint",
		Icon = "Trade",
		PromptRadius = 18,
	},
	-- Kürbisnacht (Phase 9): das Kürbistor hinter der Sternwarte, nur solange das Laternental offen ist
	{
		Id = "Hollow",
		NameKey = "area.hollow.name",
		HintKey = "area.hollow.hint",
		Status = "Open",
		Opens = "HollowMap",
		Accent = "Coral",
		Icon = if Icons.Lantern then "Lantern" else "Map",
		PromptRadius = 14,
	},
	-- Sammlung (Phase 5): Kapsel-Maschine und Sternschmiede am Südweg
	{
		Id = "Capsules",
		NameKey = "area.capsules.name",
		HintKey = "area.capsules.hint",
		Status = "Open",
		Opens = "Capsules",
		Accent = "Cyan",
		Icon = "Capsule",
		PromptRadius = 12,
	},
	{
		Id = "Forge",
		NameKey = "area.forge.name",
		HintKey = "area.forge.hint",
		Status = "Open",
		Opens = "Forge",
		Accent = "Coral",
		Icon = "Hammer",
		PromptRadius = 12,
	},
}

local byId: { [string]: AreaDef } = {}
for _, area in Areas do
	byId[area.Id] = table.freeze(area)
end

return table.freeze({
	List = table.freeze(Areas),
	ById = table.freeze(byId),
})
