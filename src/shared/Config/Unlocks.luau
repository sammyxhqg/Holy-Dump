--!strict
-- Funktionen der Sternwarte, die ein neuer Spieler erst nach und nach zu sehen bekommt –
-- statt acht HUD-Knöpfen und sechs Bereichen auf einmal. Hier steht nur, WANN etwas
-- auftaucht (Needs); ausgewertet wird es in Gameplay.UnlockCore, gleich für Server und Client.
--
-- Das ist reine Darstellung: der Server sperrt deswegen nichts zusätzlich (seine eigenen
-- Regeln, z. B. Himmelsrisse erst nach Level 1-5 oder Tauschen erst nach einer Mindestspielzeit,
-- gelten unverändert weiter). Wer schon vor Phase 8 gespielt hat, sieht von Anfang an alles.
--
-- Neue Funktion: Eintrag in List. Hud = Knopf im Lobby-HUD (Config.HudMenus), Area = Bereich
-- der Sternwarte (Config.LobbyAreas). Was hier nicht steht (Einstellungen, Weltkarte,
-- Kapsel-Maschine), ist immer da. Alle Bedingungen in Needs müssen erfüllt sein.

export type Needs = {
	-- dieses Story-Level (oder ein späteres) ist geschafft
	Level: string?,
	-- so viele Sternwesen besitzt der Spieler oder hat er schon entdeckt
	Creatures: number?,
	-- die Runde mit Pip ist bei diesem Schritt angekommen (oder schon vorbei)
	TourStep: number?,
	-- die Runde mit Pip ist beendet oder übersprungen
	TourDone: boolean?,
}

export type UnlockDef = {
	Id: string,
	Order: number, -- Reihenfolge der Vorstellungs-Karten, wenn mehreres zugleich aufgeht
	Needs: Needs,
	Hud: string?,
	Area: string?,
	-- false: taucht still auf (die Runde mit Pip stellt es selbst vor oder es erklärt sich von allein)
	Card: boolean,
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	NameKey: string,
	TextKey: string?, -- ein Satz für die Vorstellungs-Karte
}

local List: { UnlockDef } = {
	-- Die Runde mit Pip bringt die ersten Knöpfe mit
	{
		Id = "Creatures",
		Order = 1,
		Needs = { Creatures = 1 },
		Hud = "Creatures",
		Card = false,
		Icon = "Creature",
		Accent = "Pink",
		NameKey = "hud.creatures",
	},
	{
		Id = "Live",
		Order = 2,
		Needs = { TourStep = 4 },
		Hud = "Live",
		Card = false,
		Icon = "Logbook",
		Accent = "Star",
		NameKey = "hud.live",
	},
	{
		Id = "Shop",
		Order = 3,
		Needs = { TourDone = true },
		Hud = "Shop",
		Card = false,
		Icon = "Shop",
		Accent = "Mint",
		NameKey = "hud.shop",
	},
	-- Danach Stück für Stück, immer mit einer kleinen Karte
	{
		Id = "Pass",
		Order = 4,
		Needs = { TourDone = true, Level = "1-2" },
		Hud = "Pass",
		Card = true,
		Icon = "Pass",
		Accent = "Violet",
		NameKey = "hud.pass",
		TextKey = "unlock.Pass.text",
	},
	{
		Id = "Memories",
		Order = 5,
		Needs = { TourDone = true, Level = "1-2" },
		Hud = "Memories",
		Card = false,
		Icon = "Letter",
		Accent = "Star",
		NameKey = "hud.memories",
	},
	{
		Id = "Catalog",
		Order = 6,
		Needs = { TourDone = true, Creatures = 3 },
		Hud = "Catalog",
		Card = true,
		Icon = "Album",
		Accent = "Cyan",
		NameKey = "hud.catalog",
		TextKey = "unlock.Catalog.text",
	},
	{
		Id = "Forge",
		Order = 7,
		Needs = { Creatures = 3 },
		Area = "Forge",
		Card = true,
		Icon = "Hammer",
		Accent = "Coral",
		NameKey = "area.forge.name",
		TextKey = "unlock.Forge.text",
	},
	{
		Id = "Island",
		Order = 8,
		Needs = { TourDone = true, Level = "1-3" },
		Hud = "Island",
		Card = true,
		Icon = "Island",
		Accent = "Mint",
		NameKey = "hud.island",
		TextKey = "unlock.Island.text",
	},
	{
		Id = "Arena",
		Order = 9,
		Needs = { Level = "1-4" },
		Area = "Arena",
		Card = true,
		Icon = "Arena",
		Accent = "Coral",
		NameKey = "area.arena.name",
		TextKey = "unlock.Arena.text",
	},
	-- (wie Config.Rifts.Requires: vorher ließe der Server ohnehin keinen Riss starten)
	{
		Id = "Rift",
		Order = 10,
		Needs = { Level = "1-5" },
		Area = "Rift",
		Card = true,
		Icon = "Rift",
		Accent = "Violet",
		NameKey = "area.rift.name",
		TextKey = "unlock.Rift.text",
	},
	-- (Tauschen braucht zusätzlich die Mindestspielzeit aus Config.Trading – bis hierher ist sie meist da)
	{
		Id = "Trading",
		Order = 11,
		Needs = { Level = "1-6" },
		Area = "Trading",
		Card = true,
		Icon = "Trade",
		Accent = "Mint",
		NameKey = "area.trading.name",
		TextKey = "unlock.Trading.text",
	},
}

table.sort(List, function(a, b)
	return a.Order < b.Order
end)

local byId: { [string]: UnlockDef } = {}
local byHud: { [string]: UnlockDef } = {}
local byArea: { [string]: UnlockDef } = {}
for _, def in List do
	table.freeze(def.Needs)
	table.freeze(def)
	assert(byId[def.Id] == nil, `Config.Unlocks: Id doppelt: {def.Id}`)
	byId[def.Id] = def
	if def.Hud then
		byHud[def.Hud] = def
	end
	if def.Area then
		byArea[def.Area] = def
	end
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(byId),
	ByHud = table.freeze(byHud),
	ByArea = table.freeze(byArea),
})
