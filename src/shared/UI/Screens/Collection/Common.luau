--!strict
-- Gemeinsames der Sammlungs-Menüs (Inventar, Katalog, Kapseln, Schmiede, Tausch):
-- Sortieren, Texte für Fähigkeiten und Chancen, kleine Bausteine.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local CreatureCore = require(ReplicatedStorage.Shared.Gameplay.CreatureCore)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Pressable = require(ReplicatedStorage.Shared.UI.Components.Pressable)

local e = React.createElement

local Common = {}

export type Entry = { Uuid: string, Creature: CreatureCore.Creature }

export type SortMode = "Rarity" | "Level" | "Newest" | "Name"

local function rarityOrder(kind: string): number
	local def = Creatures.ById[kind]
	return if def then Creatures.Rarities[def.Rarity].Order else 0
end

-- Sammlung als sortierte Liste. name(kind) liefert den angezeigten Namen (für "Name").
function Common.entries(
	creatures: { [string]: CreatureCore.Creature },
	mode: SortMode,
	name: (kind: string) -> string,
	filter: ((entry: Entry) -> boolean)?
): { Entry }
	local list: { Entry } = {}
	for uuid, creature in creatures do
		local entry = { Uuid = uuid, Creature = creature }
		if Creatures.ById[creature.Kind] and (filter == nil or filter(entry)) then
			table.insert(list, entry)
		end
	end
	table.sort(list, function(a: Entry, b: Entry)
		local ca, cb = a.Creature, b.Creature
		if mode == "Newest" and ca.At ~= cb.At then
			return ca.At > cb.At
		elseif mode == "Level" and ca.Level ~= cb.Level then
			return ca.Level > cb.Level
		elseif mode == "Name" and ca.Kind ~= cb.Kind then
			return name(ca.Kind) < name(cb.Kind)
		end
		local ra, rb = rarityOrder(ca.Kind), rarityOrder(cb.Kind)
		if ra ~= rb then
			return ra > rb
		elseif (ca.Nova == true) ~= (cb.Nova == true) then
			return ca.Nova == true
		elseif ca.Kind ~= cb.Kind then
			return ca.Kind < cb.Kind
		elseif ca.Level ~= cb.Level then
			return ca.Level > cb.Level
		end
		return a.Uuid < b.Uuid
	end)
	return list
end

-- Text einer Fähigkeit mit dem Wert dieses Sternwesens (Stufe und Supernova eingerechnet)
function Common.abilityText(
	t: (key: string) -> string,
	ability: Creatures.Ability,
	creature: CreatureCore.Creature
): string
	local value = CreatureCore.power(creature, ability.Value)
	local template = t("ability." .. ability.Type)
	if ability.Type == "Magnet" or ability.Type == "ArrowPierce" then
		return string.format(template, math.floor(value + 0.5))
	elseif ability.Type == "RespawnGuard" then
		return string.format(template, value)
	end
	return string.format(template, math.floor(value * 100 + 0.5))
end

-- Chance als Prozent: "12 %", "2,5 %", "0,25 %" (Dezimalzeichen je Sprache)
function Common.percent(chance: number, language: string): string
	local value = chance * 100
	local text = if value >= 10
		then string.format("%.0f", value)
		elseif value >= 1 then string.format("%.1f", value)
		else string.format("%.2f", value)
	text = string.gsub(text, "%.0+$", "")
	if language == "de" then
		text = string.gsub(text, "%.", ",")
	end
	-- (geschütztes Leerzeichen: "3 %" bricht nie zwischen Zahl und Zeichen um)
	return text .. "\u{00A0}%"
end

-- Wo es dieses Sternwesen gibt (Hinweis im Katalog)
function Common.sourceText(t: (key: string) -> string, def: Creatures.CreatureDef): string
	local level = string.match(def.Source, "^Level:(.+)$")
	if level then
		return string.format(t("source.Level"), t("level." .. level .. ".name"))
	elseif string.match(def.Source, "^Season") then
		return t("source.Season")
	end
	return t("source." .. def.Source)
end

function Common.rarityColor(kind: string): Color3
	local def = Creatures.ById[kind]
	return if def then Creatures.Rarities[def.Rarity].Color else Theme.Colors.CreamMuted
end

-- Kleiner Umschalter (Filter, Reiter)
function Common.Chip(props: {
	Text: string,
	Active: boolean,
	Color: Color3?,
	Width: number?,
	LayoutOrder: number?,
	AutoSelect: boolean?,
	OnActivated: () -> (),
})
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, AutoSelect = props.AutoSelect })
	local color = props.Color or Theme.Colors.Brass
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if props.Active then color else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Active then 0 else 0.2,
		Size = UDim2.fromOffset(props.Width or 0, 38),
		AutomaticSize = if props.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 19) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected then Theme.Colors.Cream else color,
			Thickness = if press.selected then 3 else 2,
			Transparency = if props.Active or press.hovered then 0 else 0.45,
		}),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
		Scale = e("UIScale", { Scale = press.scale }),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if props.Active then Theme.Colors.TextDark else Theme.Colors.Cream,
			Size = if props.Width then UDim2.fromScale(1, 1) else UDim2.fromScale(0, 1),
			AutomaticSize = if props.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		}),
	})
end

-- Eingelassenes Feld (Hintergrund für Bereiche in den breiten Menüs)
function Common.Well(props: {
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	Color: Color3?,
	children: any?,
})
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.3,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = props.Color or Theme.Colors.Brass,
			Thickness = 1.5,
			Transparency = 0.6,
		}),
		Content = e(React.Fragment, nil, props.children),
	})
end

-- Einfache Textzeile
function Common.Text(props: {
	Text: any,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	TextSize: number?,
	Font: Font?,
	Left: boolean?,
	Wrapped: boolean?,
	LayoutOrder: number?,
	Auto: boolean?,
	RichText: boolean?,
})
	return e(Label, {
		Text = props.Text,
		Font = props.Font or Theme.Fonts.Body,
		TextSize = props.TextSize or Theme.TextSize.Small,
		TextColor3 = props.Color or Theme.Colors.Cream,
		XAlignment = if props.Left then Enum.TextXAlignment.Left else nil,
		Wrapped = props.Wrapped,
		RichText = props.RichText,
		Size = props.Size or UDim2.new(1, 0, 0, 24),
		AutomaticSize = if props.Auto then Enum.AutomaticSize.Y else nil,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	})
end

return Common
