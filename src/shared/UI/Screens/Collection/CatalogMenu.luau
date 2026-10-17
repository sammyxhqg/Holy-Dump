--!strict
-- Sternenkatalog: alle Sternwesen, die es gibt. Entdeckte in Farbe, alle anderen als
-- Umriss mit einem Hinweis, wo man sie findet. Rechts die Meilensteine mit Belohnungen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local CreatureCore = require(ReplicatedStorage.Shared.Gameplay.CreatureCore)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Trading = require(ReplicatedStorage.Shared.Config.Trading)

local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Common = require(script.Parent.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local CreatureView = require(ReplicatedStorage.Shared.UI.Components.CreatureView)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local VirtualGrid = require(ReplicatedStorage.Shared.UI.Components.VirtualGrid)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

local e = React.createElement

local SIDE = 340
local CELL = Vector2.new(86, 86)

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

-- Reihenfolge im Katalog: nach Seltenheit, darin wie in der Config
local ordered = table.clone(Creatures.List)
table.sort(ordered, function(a: Creatures.CreatureDef, b: Creatures.CreatureDef)
	local ra, rb = Creatures.Rarities[a.Rarity].Order, Creatures.Rarities[b.Rarity].Order
	if ra ~= rb then
		return ra < rb
	end
	return a.Id < b.Id
end)

local function rewardText(t: (key: string) -> string, reward: { [string]: any }): string
	if type(reward.Stardust) == "number" then
		return string.format(t("catalog.reward.stardust"), reward.Stardust)
	elseif type(reward.Capsule) == "string" then
		return string.format(t("catalog.reward.capsule"), t("capsule." .. reward.Capsule .. ".name"))
	elseif type(reward.Title) == "string" then
		return string.format(t("catalog.reward.title"), t("title.name." .. reward.Title))
	end
	return ""
end

local function Milestone(props: {
	Id: string,
	Order: number,
	State: string,
	Have: number,
	Need: number,
	Title: string,
	Reward: string,
	ClaimText: string,
	DoneText: string,
})
	local ready = props.State == "Ready"
	local claimed = props.State == "Claimed"
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = if ready then 0 else 0.35,
		Size = UDim2.new(1, 0, 0, 64),
		LayoutOrder = props.Order,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
		Rim = e("UIStroke", {
			Color = if ready then Theme.Colors.Star else Theme.Colors.Brass,
			Thickness = if ready then 2 else 1.5,
			Transparency = if ready then 0 else 0.7,
		}),
		Title = e(Common.Text, {
			Text = props.Title,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			Color = if claimed then Theme.Colors.CreamMuted else Theme.Colors.Cream,
			Left = true,
			Wrapped = true,
			Size = UDim2.new(1, -124, 0, 34),
			Position = UDim2.fromOffset(10, 4),
		}),
		Reward = e(Common.Text, {
			Text = props.Reward,
			TextSize = Theme.TextSize.Tiny,
			Color = Theme.Colors.StarPale,
			Left = true,
			Size = UDim2.new(1, -124, 0, 18),
			Position = UDim2.fromOffset(10, 40),
		}),
		Claim = ready and e(Button, {
			Text = props.ClaimText,
			Variant = "Primary",
			TextSize = Theme.TextSize.Tiny + 1,
			Size = UDim2.fromOffset(104, 46),
			Position = UDim2.new(1, -8, 0.5, -3),
			AnchorPoint = Vector2.new(1, 0.5),
			Sound = "Reveal",
			OnActivated = function()
				CreatureController.claim(props.Id)
			end,
		}),
		Status = not ready and e(Common.Text, {
			Text = if claimed
				then props.DoneText
				else math.min(props.Have, props.Need) .. " / " .. props.Need,
			Font = Theme.Fonts.BodyBold,
			Color = if claimed then Theme.Colors.Mint else Theme.Colors.CreamMuted,
			Size = UDim2.fromOffset(104, 46),
			Position = UDim2.new(1, -8, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
		}),
	})
end

local function CatalogMenu(props: Props)
	local t = useApp.useLocale()
	local state: CreatureController.CreatureState = useStore(
		CreatureController.Store,
		function(value: CreatureController.CreatureState)
			return value
		end
	)
	local selected, setSelected = React.useState(ordered[1].Id)
	local def = Creatures.ById[selected] or ordered[1]
	local seen = state.catalog.Seen[def.Id] == true

	local found = 0
	for kind in state.catalog.Seen do
		if Creatures.ById[kind] then
			found += 1
		end
	end

	-- milestoneState erwartet die Sammlung in der Form des Spielstands
	local collection = {
		Creatures = state.creatures,
		Equipped = state.equipped,
		InventorySlots = state.slots,
		Catalog = state.catalog,
	} :: any
	local milestones: { [string]: any } = {}
	for index, milestone in Trading.Milestones do
		local status, have, need = CreatureCore.milestoneState(collection, milestone.Id)
		milestones[milestone.Id] = e(Milestone, {
			Id = milestone.Id,
			-- abholbare zuerst, abgeholte zuletzt
			Order = index + (if status == "Ready" then 0 elseif status == "Claimed" then 200 else 100),
			State = status,
			Have = have,
			Need = need,
			Title = string.format(t("catalog.milestone." .. milestone.Id), need),
			Reward = rewardText(t, milestone.Reward),
			ClaimText = t("catalog.claim"),
			DoneText = t("catalog.claimed"),
		})
	end

	local abilities = {}
	if seen then
		for _, ability in def.Abilities do
			table.insert(
				abilities,
				"• "
					.. Common.abilityText(
						t,
						ability,
						{ Kind = def.Id, Level = 1, Origin = "Capsule", At = 0 }
					)
			)
		end
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("catalog.title"),
		Accent = Theme.Colors.Cyan,
		Width = 1060,
		Height = 620,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Left = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(SIDE + Theme.Spacing.M), 1, 0),
		}, {
			Progress = e(Common.Text, {
				Text = string.format(t("catalog.progress"), found, #ordered),
				Font = Theme.Fonts.Display,
				Color = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 28),
			}),
			Grid = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, -34),
				Position = UDim2.fromOffset(0, 34),
			}, {
				Cells = e(VirtualGrid, {
					Count = #ordered,
					Cell = CELL,
					KeyOf = function(index: number)
						return ordered[index].Id
					end,
					Render = function(index: number)
						local entry = ordered[index]
						return e(CreatureCell, {
							Kind = entry.Id,
							Unknown = state.catalog.Seen[entry.Id] ~= true,
							Nova = state.catalog.Nova[entry.Id] == true,
							Selected = entry.Id == def.Id,
							AutoSelect = index == 1,
							OnActivated = function()
								setSelected(entry.Id)
							end,
						})
					end,
				}),
			}),
		}),

		Detail = e(Common.Well, {
			Size = UDim2.fromOffset(SIDE, 214),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = if seen then Creatures.Rarities[def.Rarity].Color else nil,
		}, {
			View = e(CreatureView, {
				Kind = def.Id,
				Silhouette = not seen,
				Spin = seen,
				Size = UDim2.fromOffset(120, 120),
				Position = UDim2.fromOffset(6, 6),
			}),
			Name = e(Common.Text, {
				Text = if seen then t("creature." .. def.Id .. ".name") else "? ? ?",
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				Color = if seen then Creatures.Rarities[def.Rarity].Color else Theme.Colors.CreamMuted,
				Left = true,
				Size = UDim2.new(1, -140, 0, 30),
				Position = UDim2.fromOffset(132, 10),
			}),
			Rarity = e(Common.Text, {
				Text = t("rarity." .. def.Rarity)
					.. (if state.catalog.Nova[def.Id] then "  ·  " .. t("rarity.nova") else ""),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				Color = Theme.Colors.CreamMuted,
				Left = true,
				Size = UDim2.new(1, -140, 0, 20),
				Position = UDim2.fromOffset(132, 42),
			}),
			Source = e(Common.Text, {
				Text = Common.sourceText(t, def),
				TextSize = Theme.TextSize.Tiny + 1,
				Color = Theme.Colors.StarPale,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, -140, 0, 56),
				Position = UDim2.fromOffset(132, 66),
			}),
			-- (feste Höhe: längere Beschreibungen werden kleiner, statt in die Meilensteine
			-- darunter zu laufen)
			Body = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = if seen
					then t("creature." .. def.Id .. ".desc") .. "\n" .. table.concat(abilities, "\n")
					else t("catalog.unknown"),
				FontFace = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Tiny + 1,
				TextScaled = true,
				TextWrapped = true,
				TextColor3 = if seen then Theme.Colors.Cream else Theme.Colors.CreamMuted,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, -24, 0, 78),
				Position = UDim2.fromOffset(12, 130),
			}, {
				Limit = e(
					"UITextSizeConstraint",
					{ MaxTextSize = Theme.TextSize.Tiny + 1, MinTextSize = 10 }
				),
			}),
		}),

		Milestones = e(Common.Well, {
			Size = UDim2.new(0, SIDE, 1, -222),
			Position = UDim2.fromScale(1, 1),
			AnchorPoint = Vector2.new(1, 1),
		}, {
			Title = e(Common.Text, {
				Text = t("catalog.milestones"),
				Font = Theme.Fonts.Display,
				Color = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 30),
			}),
			List = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -12, 1, -36),
				Position = UDim2.fromOffset(6, 30),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				Selectable = false,
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
				}),
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, 3),
					PaddingRight = UDim.new(0, 8),
					PaddingTop = UDim.new(0, 3),
					PaddingBottom = UDim.new(0, 3),
				}),
				Rows = e(React.Fragment, nil, milestones),
			}),
		}),
	})
end

return CatalogMenu
