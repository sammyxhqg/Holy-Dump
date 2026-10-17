--!strict
-- Kapsel-Maschine: links die Kapseln, rechts ihr Inhalt mit allen Chancen – sichtbar,
-- bevor man etwas öffnet. Gekauft wird nur mit Sternenstaub; gewürfelt wird auf dem Server.
-- Die Öffnung selbst spielt CapsuleOpening.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local CapsuleCore = require(ReplicatedStorage.Shared.Gameplay.CapsuleCore)
local Capsules = require(ReplicatedStorage.Shared.Config.Capsules)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Common = require(script.Parent.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local CreatureView = require(ReplicatedStorage.Shared.UI.Components.CreatureView)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local Pressable = require(ReplicatedStorage.Shared.UI.Components.Pressable)
local StardustCounter = require(ReplicatedStorage.Shared.UI.Components.StardustCounter)
local VirtualGrid = require(ReplicatedStorage.Shared.UI.Components.VirtualGrid)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)
local EventController = require(ReplicatedStorage.Shared.Client.Controllers.EventController)
local useWorld = require(ReplicatedStorage.Shared.UI.Hooks.useWorld)

local e = React.createElement

local LIST = 290
local CELL = Vector2.new(78, 98)

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local sorted = table.clone(Capsules.List)
table.sort(sorted, function(a: Capsules.CapsuleDef, b: Capsules.CapsuleDef)
	return a.Order < b.Order
end)

-- Farbe der Kapsel-Kappe je Kapsel (feste Tabellen, damit die Vorschau nicht neu baut)
local recolors: { [string]: { [string]: Color3 } } = {}
for _, capsule in sorted do
	local accent = (Theme.Colors :: any)[capsule.Accent] or Theme.Colors.Cyan
	recolors[capsule.Id] = { CoCapA = accent }
end

local CapsuleMenu = {}

function CapsuleMenu.recolor(capsuleId: string): { [string]: Color3 }?
	return recolors[capsuleId]
end

local function today(): { month: number, day: number }
	-- (Serverzeit: die Uhr des Geräts kann falsch gehen)
	local date = os.date("!*t", math.floor(workspace:GetServerTimeNow())) :: any
	return { month = date.month, day = date.day }
end

local function Card(props: {
	Capsule: Capsules.CapsuleDef,
	Order: number,
	Name: string,
	Info: string,
	Owned: string?,
	Active: boolean,
	OnActivated: () -> (),
})
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, AutoSelect = props.Order == 1 })
	local accent = (Theme.Colors :: any)[props.Capsule.Accent] or Theme.Colors.Cyan
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if props.Active then Theme.Colors.EnamelLight else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Active then 0 else 0.25,
		Size = UDim2.new(1, 0, 0, 96),
		LayoutOrder = props.Order,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected then Theme.Colors.Cream else accent,
			Thickness = if props.Active or press.selected then 3 else 2,
			Transparency = if props.Active or press.hovered then 0 else 0.5,
		}),
		View = e(CreatureView, {
			Kind = props.Capsule.Id,
			Model = "StarCapsule",
			Recolor = recolors[props.Capsule.Id],
			Size = UDim2.fromOffset(84, 84),
			Position = UDim2.fromOffset(4, 6),
		}),
		Name = e(Common.Text, {
			Text = props.Name,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 1,
			Left = true,
			Wrapped = true,
			Size = UDim2.new(1, -100, 0, 44),
			Position = UDim2.fromOffset(92, 8),
		}),
		Info = e(Common.Text, {
			Text = props.Info,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			Color = Theme.Colors.StarPale,
			Left = true,
			Size = UDim2.new(1, -100, 0, 18),
			Position = UDim2.fromOffset(92, 52),
		}),
		Owned = props.Owned and e(Common.Text, {
			Text = props.Owned,
			TextSize = Theme.TextSize.Tiny,
			Color = Theme.Colors.Mint,
			Left = true,
			Size = UDim2.new(1, -100, 0, 18),
			Position = UDim2.fromOffset(92, 72),
		}),
	})
end

local function Menu(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local state: CreatureController.CreatureState = useStore(
		CreatureController.Store,
		function(value: CreatureController.CreatureState)
			return value
		end
	)
	local stardust = useWorld.usePlayerAttribute("Stardust", 0)
	-- Live-Events (Meteorschauer, Supernova-Regen): die Anzeige rechnet mit denselben
	-- Faktoren wie der Server
	local modifiers = useStore(EventController.Store, function(value)
		return value.modifiers
	end)
	local selected, setSelected = React.useState(sorted[1].Id)

	-- im Angebot: was es gerade zu kaufen gibt – oder wovon man noch einen Vorrat hat
	local date = today()
	local offered: { Capsules.CapsuleDef } = {}
	for _, capsule in sorted do
		if CapsuleCore.available(capsule, date) or (state.capsules[capsule.Id] or 0) > 0 then
			table.insert(offered, capsule)
		end
	end
	local capsule = Capsules.ById[selected]
	if not capsule or not table.find(offered, capsule) then
		capsule = offered[1] or sorted[1]
	end
	local odds = CapsuleCore.odds(capsule, modifiers.CapsuleLuck, modifiers.NovaChance)
	local buyable = CapsuleCore.available(capsule, date)
	local owned = state.capsules[capsule.Id] or 0
	local price = capsule.Price.Stardust or 0

	local total = 0
	for _ in state.creatures do
		total += 1
	end
	local space = state.slots - total
	local ownedBatch = math.min(owned, Capsules.MaxBatch, math.max(space, 1))

	local cards: { [string]: any } = {}
	for index, entry in offered do
		local count = state.capsules[entry.Id] or 0
		cards[entry.Id] = e(Card, {
			Capsule = entry,
			Order = index,
			Name = t("capsule." .. entry.Id .. ".name"),
			Info = if CapsuleCore.available(entry, date)
				then string.format(t("capsule.price"), entry.Price.Stardust or 0)
				elseif entry.RewardOnly then t("capsule.rewardOnly")
				else t("capsule.soldOut"),
			Owned = if count > 0 then string.format(t("capsule.owned"), count) else nil,
			Active = entry == capsule,
			OnActivated = function()
				setSelected(entry.Id)
			end,
		})
	end

	local rarityRows: { [string]: any } = {}
	for index, entry in odds.Rarities do
		if entry.Chance > 0 then
			rarityRows[entry.Rarity] = e(Label, {
				Text = t("rarity." .. entry.Rarity) .. " " .. Common.percent(entry.Chance, language),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Creatures.Rarities[entry.Rarity :: Creatures.Rarity].Color,
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = index,
			})
		end
	end

	local function open(amount: number, pay: "Stardust" | "Owned")
		CreatureController.open(capsule.Id, amount, pay)
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("capsule.title"),
		Accent = Theme.Colors.Cyan,
		Width = 1020,
		Height = 620,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		List = e("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(0, LIST, 1, -64),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.Colors.Brass,
			Selectable = false,
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 4),
				PaddingRight = UDim.new(0, 8),
				PaddingTop = UDim.new(0, 4),
				PaddingBottom = UDim.new(0, 4),
			}),
			Cards = e(React.Fragment, nil, cards),
		}),
		Wallet = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(LIST, 56),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
		}, {
			Layout = e("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
			Counter = e(StardustCounter, {}),
		}),

		Odds = e(Common.Well, {
			Size = UDim2.new(1, -(LIST + Theme.Spacing.M), 1, -74),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = (Theme.Colors :: any)[capsule.Accent],
		}, {
			Title = e(Common.Text, {
				Text = t("capsule.odds"),
				Font = Theme.Fonts.Display,
				Color = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.fromOffset(0, 4),
			}),
			Rarities = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -20, 0, 26),
				Position = UDim2.fromOffset(10, 36),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, Theme.Spacing.M),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Rows = e(React.Fragment, nil, rarityRows),
			}),
			Nova = e(Common.Text, {
				Text = string.format(t("capsule.nova"), Common.percent(odds.Nova, language)),
				TextSize = Theme.TextSize.Tiny + 1,
				Color = Theme.Colors.StarPale,
				Size = UDim2.new(1, -20, 0, 20),
				Position = UDim2.fromOffset(10, 64),
			}),
			Kinds = e(VirtualGrid, {
				Count = #odds.Kinds,
				Cell = CELL,
				Size = UDim2.new(1, -8, 1, -92),
				Position = UDim2.fromOffset(4, 88),
				KeyOf = function(index: number)
					return capsule.Id .. odds.Kinds[index].Kind
				end,
				Render = function(index: number)
					local entry = odds.Kinds[index]
					return e(CreatureCell, {
						Kind = entry.Kind,
						Caption = Common.percent(entry.Chance, language),
						Mark = if state.catalog.Seen[entry.Kind] then nil else t("capsule.new"),
					})
				end,
			}),
		}),

		-- (Sammlung voll: nur der Hinweis – die Knöpfe gingen ohnehin nicht und die Reihe
		-- liefe über den Rand)
		Actions = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(LIST + Theme.Spacing.M), 0, 64),
			Position = UDim2.fromScale(1, 1),
			AnchorPoint = Vector2.new(1, 1),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, Theme.Spacing.M),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			One = buyable and space >= 1 and e(Button, {
				Text = string.format(t("capsule.open"), 1, price),
				Icon = "Stardust",
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(200, 58),
				LayoutOrder = 1,
				Disabled = stardust < price or space < 1,
				OnActivated = function()
					open(1, "Stardust")
				end,
			}),
			Many = buyable and space >= 1 and e(Button, {
				Text = string.format(t("capsule.open"), Capsules.MaxBatch, price * Capsules.MaxBatch),
				Icon = "Stardust",
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(220, 58),
				LayoutOrder = 2,
				Disabled = stardust < price * Capsules.MaxBatch or space < Capsules.MaxBatch,
				OnActivated = function()
					open(Capsules.MaxBatch, "Stardust")
				end,
			}),
			Owned = owned > 0 and space >= 1 and e(Button, {
				-- (dieselbe Zahl, die auch geöffnet wird: höchstens so viele, wie Platz ist)
				Text = string.format(t("capsule.openOwned"), ownedBatch),
				Variant = if buyable then "Secondary" else "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(200, 58),
				LayoutOrder = 3,
				OnActivated = function()
					open(ownedBatch, "Owned")
				end,
			}),
			Full = space < 1 and e(Common.Text, {
				Text = t("capsule.error.full"),
				Color = Theme.Colors.Danger,
				Size = UDim2.fromOffset(420, 58),
				Wrapped = true,
				LayoutOrder = 4,
			}),
		}),
	})
end

CapsuleMenu.Menu = Menu

return CapsuleMenu
