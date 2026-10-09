--!strict
-- Bereiche der Sternwarte. In der Welt ist jeder Bereich ein Model mit dem Tag
-- "SF_Area" und dem Attribut AreaId. Phase 2 ergänzt hier nur Status/Ziel.

export type AreaStatus = "ComingSoon" | "Open"

export type AreaDef = {
	Id: string,
	NameKey: string,
	HintKey: string,
	Status: AreaStatus,
	Accent: string, -- Schlüssel in Theme.Colors
	Icon: string, -- Schlüssel in Config.Icons
	PromptRadius: number, -- Studs, ab wann der Hinweis erscheint
}

local Areas: { AreaDef } = {
	{
		Id = "Story",
		NameKey = "area.story.name",
		HintKey = "area.story.hint",
		Status = "ComingSoon",
		Accent = "Star",
		Icon = "Map",
		PromptRadius = 18,
	},
	{
		Id = "Rift",
		NameKey = "area.rift.name",
		HintKey = "area.rift.hint",
		Status = "ComingSoon",
		Accent = "Violet",
		Icon = "Rift",
		PromptRadius = 18,
	},
	{
		Id = "Arena",
		NameKey = "area.arena.name",
		HintKey = "area.arena.hint",
		Status = "ComingSoon",
		Accent = "Coral",
		Icon = "Arena",
		PromptRadius = 18,
	},
	{
		Id = "Trading",
		NameKey = "area.trading.name",
		HintKey = "area.trading.hint",
		Status = "ComingSoon",
		Accent = "Mint",
		Icon = "Trade",
		PromptRadius = 18,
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
