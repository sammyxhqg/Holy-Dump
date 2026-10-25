--!strict
-- Reiter "Pakete" (Developer Products), nach Art in Gruppen: Sternenstaub, Kapseln,
-- Sternenpass. Jede Karte zeigt ihr Symbol mit der Menge und den Preis in Robux. Rechts die
-- große Ansicht und erst dort der Kauf-Knopf. Bei Kapsel-Paketen stehen dort direkt über dem
-- Knopf alle Chancen (Pflicht bei bezahltem Zufall) – vor jedem Kauf sichtbar.
-- Was nicht angelegt ist (Id = 0), was Roblox diesem Spieler nicht anbieten lässt
-- (ArePaidRandomItemsRestricted) oder was gerade keinen Sinn hat (Pass ohne Saison), fehlt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local CapsuleCore = require(Shared.Gameplay.CapsuleCore)
local Capsules = require(Shared.Config.Capsules)
local Config = require(Shared.Config.Shop)
local Creatures = require(Shared.Config.Creatures)
local PassCore = require(Shared.Gameplay.PassCore)
local ShopCore = require(Shared.Gameplay.ShopCore)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local CreatureCell = require(Shared.UI.Components.CreatureCell)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local VirtualGrid = require(Shared.UI.Components.VirtualGrid)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local PassController = require(Shared.Client.Controllers.PassController)
local ShopController = require(Shared.Client.Controllers.ShopController)
local Parts = require(script.Parent.ShopParts)

local e = React.createElement

local GAP = 12
local ODDS_CELL = Vector2.new(78, 98)

export type Props = {
	State: ShopController.State,
	Width: number,
	Height: number,
}

type Translate = (key: string) -> string

-- Gruppe einer Art (Reihenfolge wie in Config.ProductOrder)
local GROUP_OF: { [string]: string } = {
	Stardust = "Stardust",
	Capsules = "Capsules",
	PassPremium = "Pass",
	PassTiers = "Pass",
}

local GROUP_ACCENT: { [string]: Color3 } = {
	Stardust = Theme.Colors.Star,
	Capsules = Theme.Colors.Cyan,
	Pass = Theme.Colors.Violet,
}

-- Menge als Abzeichen am Symbol: "5.000", "12x", "+5"
local function productAmount(language: string, def: Config.ProductDef): string?
	if def.Kind == "Stardust" then
		return Parts.thousands(def.Amount or 0, language)
	elseif def.Kind == "Capsules" then
		local count = 0
		for _, n in def.Capsules or {} do
			count += n
		end
		return `{count}x`
	elseif def.Kind == "PassTiers" then
		return `+{def.Amount or 1}`
	end
	return nil
end

-- Was in einem Paket steckt, als kurze Zeile
local function productSub(t: Translate, language: string, def: Config.ProductDef): string
	if def.Kind == "Stardust" then
		return Parts.thousands(def.Amount or 0, language) .. " " .. t("reward.Stardust")
	elseif def.Kind == "Capsules" then
		local list = {}
		for _, capsule in Capsules.List do
			local count = (def.Capsules or {})[capsule.Id]
			if count then
				table.insert(list, `{count}x {t("capsule." .. capsule.Id .. ".name")}`)
			end
		end
		return table.concat(list, " + ")
	elseif def.Kind == "PassTiers" then
		return string.format(t("shop.product.tiers"), def.Amount or 1)
	end
	return t("shop.product.premium")
end

-- Chancen einer Kapsel: Seltenheiten, Supernova und jedes Sternwesen mit seiner Chance
local function Odds(props: { Capsule: Capsules.CapsuleDef, Position: UDim2, Size: UDim2 })
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local scale = useViewport.useUIScale()
	local headHeight, setHeadHeight = React.useBinding(58)
	local odds = CapsuleCore.odds(props.Capsule)
	local parts = {}
	for _, entry in odds.Rarities do
		if entry.Chance > 0 then
			local color = Creatures.Rarities[entry.Rarity :: Creatures.Rarity].Color
			table.insert(
				parts,
				`<font color="#{color:ToHex()}">{t("rarity." .. entry.Rarity)}\u{00A0}{Common.percent(
					entry.Chance,
					language
				)}</font>`
			)
		end
	end
	local heading = `<font color="#{Theme.Colors.Brass:ToHex()}">{t("capsule.odds")}:</font>  `
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.35,
		Size = props.Size,
		Position = props.Position,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.Colors.Brass,
			Thickness = 1,
			Transparency = 0.6,
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 8),
			PaddingRight = UDim.new(0, 4),
			PaddingTop = UDim.new(0, 6),
		}),
		-- Seltenheiten und Supernova: so hoch, wie der Text es braucht (auf schmalen Ansichten
		-- zwei, drei Zeilen) – das Raster mit den Sternwesen beginnt darunter
		Head = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -4, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			[React.Change.AbsoluteSize] = function(frame: Frame)
				setHeadHeight(math.ceil(frame.AbsoluteSize.Y / scale) + 4)
			end,
		}, {
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
			Rarities = e(Common.Text, {
				Text = heading .. table.concat(parts, "  ·  "),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				RichText = true,
				Wrapped = true,
				Auto = true,
				Size = UDim2.new(1, 0, 0, 18),
				LayoutOrder = 1,
			}),
			Nova = e(Common.Text, {
				Text = string.format(t("capsule.nova"), Common.percent(odds.Nova, language)),
				Color = Theme.Colors.StarPale,
				TextSize = Theme.TextSize.Tiny,
				Wrapped = true,
				Auto = true,
				Size = UDim2.new(1, 0, 0, 18),
				LayoutOrder = 2,
			}),
		}),
		Kinds = e(VirtualGrid, {
			Count = #odds.Kinds,
			Cell = ODDS_CELL,
			-- (VirtualGrid reicht Größe und Lage nur durch: Bindings gehen auch)
			Size = headHeight:map(function(height: number)
				return UDim2.new(1, 0, 1, -height)
			end) :: any,
			Position = headHeight:map(function(height: number)
				return UDim2.fromOffset(0, height)
			end) :: any,
			KeyOf = function(index: number)
				return props.Capsule.Id .. odds.Kinds[index].Kind
			end,
			Render = function(index: number)
				local entry = odds.Kinds[index]
				return e(CreatureCell, {
					Kind = entry.Kind,
					Caption = Common.percent(entry.Chance, language),
				})
			end,
		}),
	})
end

-- Karte eines Pakets: Symbol mit Menge, Name, Preis; bei bezahltem Zufall ein Hinweis
-- "Chancen" in der Ecke (die Chancen selbst stehen in der großen Ansicht)
local function ProductCard(props: {
	Key: string,
	State: ShopController.State,
	Blocked: string?,
	Active: boolean,
	Width: number,
	Height: number,
	LayoutOrder: number,
	AutoSelect: boolean,
	Calm: boolean,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local def = Config.Products[props.Key]
	local accent = Parts.accent(def.Accent)
	local cost = props.State.prices["Product:" .. props.Key]
	local flat = props.Height < 150
	local art = props.Height - (if flat then 76 else 84)
	return e(Parts.Card, {
		Size = UDim2.fromOffset(props.Width, props.Height),
		Active = props.Active,
		Accent = accent,
		LayoutOrder = props.LayoutOrder,
		AutoSelect = props.AutoSelect,
		Calm = props.Calm,
		OnActivated = props.OnActivated,
	}, {
		Glow = Parts.Glow({
			Color = accent,
			Size = UDim2.fromOffset(art * 1.6, art * 1.6),
			Position = UDim2.new(0.5, 0, 0, 8 + art / 2),
			Transparency = if props.Active then 0.2 else 0.45,
		}),
		Symbol = e(IconStage, {
			Name = def.Icon,
			Accent = accent,
			Shape = "Bare",
			Amount = productAmount(language, def),
			Lit = props.Active,
			Size = UDim2.fromOffset(art, art),
			Position = UDim2.new(0.5, 0, 0, 8),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
		Odds = def.Random and e(Parts.Chip, {
			Text = t("shop.ui.odds"),
			TextSize = 12,
			Color = Theme.Colors.Cyan,
			Position = UDim2.fromOffset(7, 7),
			ZIndex = 3,
		}),
		Name = e(Label, {
			Text = t("shop.product." .. props.Key),
			Font = Theme.Fonts.Display,
			TextSize = if flat then Theme.TextSize.Tiny + 1 else Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Wrapped = true,
			Size = UDim2.new(1, -12, 0, 22),
			Position = UDim2.fromOffset(6, 10 + art),
		}),
		Price = if props.Blocked
			then e(Label, {
				Text = props.Blocked,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.Mint,
				Wrapped = true,
				Size = UDim2.new(1, -12, 0, 30),
				Position = UDim2.new(0.5, 0, 1, -9),
				AnchorPoint = Vector2.new(0.5, 1),
			})
			elseif cost then e(Parts.Price, {
				Text = Parts.robux(cost, language),
				Currency = "Robux",
				Color = Theme.Colors.Cream,
				Rim = accent,
				TextSize = Theme.TextSize.Tiny + 1,
				Plate = true,
				Position = UDim2.new(0.5, 0, 1, -9),
				AnchorPoint = Vector2.new(0.5, 1),
			})
			else nil,
	})
end

local function PacksTab(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local calm = Parts.useCalm()
	local clock = useMotion.useClock(not calm)
	local pass: PassController.State = useStore(PassController.Store, function(value: PassController.State)
		return value
	end)
	local chosen, setChosen = React.useState(nil :: string?)
	local capsuleId, setCapsule = React.useState(nil :: string?)
	local now = ShopController.now()
	local limits: ShopCore.Limits = { Random = props.State.random, Trading = props.State.trading }
	local season = PassCore.current(now)
	local passData = PassController.pass(pass)

	-- angelegt (Id), für diesen Spieler erlaubt (Richtlinien) und gerade sinnvoll (Pass-Saison)
	local keys: { string } = {}
	for _, key in Config.ProductOrder do
		local def = Config.Products[key]
		local passProduct = def ~= nil and (def.Kind == "PassPremium" or def.Kind == "PassTiers")
		if
			def
			and def.Id ~= 0
			and not ShopCore.restricted(def, limits)
			and (not passProduct or season ~= nil)
		then
			table.insert(keys, key)
		end
	end
	if #keys == 0 then
		return e(Parts.Empty, { Text = t("shop.soon"), Icon = "Gift" })
	end
	local current = if chosen and table.find(keys, chosen) then chosen else keys[1]
	local def = Config.Products[current]
	local accent = Parts.accent(def.Accent)
	local price = props.State.prices["Product:" .. current]

	-- Warum sich etwas gerade nicht kaufen lässt (Premium schon aktiv, Stufen passen nicht mehr)
	local function blockedOf(entry: Config.ProductDef): string?
		if entry.Kind == "PassPremium" and not PassCore.canBuyPremium(passData, now) then
			return t("pass.premium.active")
		elseif entry.Kind == "PassTiers" and not PassCore.canBuyTiers(passData, entry.Amount or 1, now) then
			return t("shop.product.tiersFull")
		end
		return nil
	end
	local blocked = blockedOf(def)

	local detailWidth = math.clamp(math.floor(props.Width * 0.4), 300, 430)
	local listWidth = props.Width - detailWidth - GAP
	local compact = props.Height < 400
	local cardWidth = math.floor((listWidth - 22 - 2 * GAP) / 3)
	local cardHeight = if compact then 132 else 176

	-- Gruppen in der Reihenfolge der Produkte
	local groups: { { Name: string, Keys: { string } } } = {}
	for _, key in keys do
		local name = GROUP_OF[Config.Products[key].Kind] or "Pass"
		local last = groups[#groups]
		if last and last.Name == name then
			table.insert(last.Keys, key)
		else
			table.insert(groups, { Name = name, Keys = { key } })
		end
	end
	local list: { [string]: any } = {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 4),
			PaddingRight = UDim.new(0, 14),
			PaddingTop = UDim.new(0, 2),
			PaddingBottom = UDim.new(0, 10),
		}),
	}
	local first = true
	for groupIndex, group in groups do
		local cards: { [string]: any } = {
			Grid = e("UIGridLayout", {
				CellSize = UDim2.fromOffset(cardWidth, cardHeight),
				CellPadding = UDim2.fromOffset(GAP, GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		}
		for index, key in group.Keys do
			cards[key] = e(ProductCard, {
				Key = key,
				State = props.State,
				Blocked = blockedOf(Config.Products[key]),
				Active = key == current,
				Width = cardWidth,
				Height = cardHeight,
				LayoutOrder = index,
				AutoSelect = first,
				Calm = calm,
				OnActivated = function()
					setChosen(key)
				end,
			})
			first = false
		end
		list["Head" .. groupIndex] = e(Parts.Section, {
			Title = t("shop.ui.group." .. group.Name),
			Accent = GROUP_ACCENT[group.Name],
			Height = 30,
			LayoutOrder = groupIndex * 2 - 1,
		})
		list["Group" .. groupIndex] = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, cardHeight),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = groupIndex * 2,
		}, cards)
	end

	-- Kapsel-Paket: welche Kapsel zeigt die Chancen-Ansicht gerade?
	local bundle: { Capsules.CapsuleDef } = {}
	if def.Kind == "Capsules" then
		for _, capsule in Capsules.List do
			if (def.Capsules or {})[capsule.Id] then
				table.insert(bundle, capsule)
			end
		end
	end
	local shown = bundle[1]
	for _, capsule in bundle do
		if capsule.Id == capsuleId then
			shown = capsule
		end
	end
	local chips: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, capsule in bundle do
		chips[capsule.Id] = e(Common.Chip, {
			Text = `{(def.Capsules or {})[capsule.Id]}x {t("capsule." .. capsule.Id .. ".name")}`,
			Active = capsule == shown,
			Color = Parts.accent(capsule.Accent, Theme.Colors.Cyan),
			LayoutOrder = index,
			OnActivated = function()
				setCapsule(capsule.Id)
			end,
		})
	end

	-- unten: Hinweis, Knopf, Preis (von unten gemessen)
	local noteHeight = if compact then 34 else 40
	local buttonHeight = if compact then 50 else 60
	local buttonBottom = noteHeight + 6
	local priceCenter = buttonBottom + buttonHeight + (if compact then 22 else 28)
	local bottom = priceCenter + (if compact then 20 else 24)
	local art = if compact then 84 else 120

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		List = e("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(0, listWidth, 1, 0),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.Colors.Brass,
			ScrollBarImageTransparency = 0.3,
			Selectable = false,
		}, list),
		Detail = e(Parts.Panel, {
			Size = UDim2.new(0, detailWidth, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Accent = accent,
		}, {
			Name = e(Label, {
				Text = t("shop.product." .. current),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent:Lerp(Theme.Colors.Cream, 0.2),
				Size = UDim2.new(1, 0, 0, 32),
			}),
			-- (bei Kapseln nennen die Knöpfe darunter den Inhalt)
			Sub = not shown and e(Label, {
				Text = productSub(t, language, def),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.CreamMuted,
				Size = UDim2.new(1, 0, 0, 22),
				Position = UDim2.fromOffset(0, 32),
			}),

			-- Kapseln: alle Chancen, direkt über dem Kauf-Knopf
			Chips = shown and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 38),
				Position = UDim2.fromOffset(0, 36),
			}, chips),
			Odds = shown and e(Odds, {
				Capsule = shown,
				Position = UDim2.fromOffset(0, 80),
				Size = UDim2.new(1, 0, 1, -(80 + bottom)),
			}),

			-- alles andere: Symbol auf der Bühne und ein Satz dazu
			Stage = not shown and e(Parts.Stage, {
				Accent = accent,
				Clock = clock,
				Calm = calm,
				Size = UDim2.fromOffset(art + 40, art + 40),
				Position = UDim2.new(0.5, 0, 0, 52),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Symbol = e(IconStage, {
					Name = def.Icon,
					Accent = accent,
					Amount = productAmount(language, def),
					Shape = "Round",
					Lit = true,
					Size = UDim2.fromOffset(art, art),
					Position = UDim2.fromScale(0.5, 0.48),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
			}),
			Desc = not shown and e(Label, {
				Text = t("shop.product.desc." .. def.Kind),
				Font = Theme.Fonts.Body,
				TextSize = if compact then Theme.TextSize.Tiny else Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				YAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, 0, 1, -(art + 100 + bottom)),
				Position = UDim2.fromOffset(0, art + 98),
			}),

			Price = if blocked
				then e(Parts.Owned, {
					Text = blocked,
					TextSize = Theme.TextSize.Tiny + 1,
					Position = UDim2.new(0.5, 0, 1, -priceCenter),
					AnchorPoint = Vector2.new(0.5, 0.5),
				})
				else price and e(Parts.Price, {
					Text = Parts.robux(price, language),
					Currency = "Robux",
					Color = Theme.Colors.Cream,
					TextSize = if compact then Theme.TextSize.Body else Theme.TextSize.H3,
					Position = UDim2.new(0.5, 0, 1, -priceCenter),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
			Buy = e(Button, {
				Text = t("shop.buy"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, buttonHeight),
				Position = UDim2.new(0, 0, 1, -buttonBottom),
				AnchorPoint = Vector2.new(0, 1),
				Disabled = blocked ~= nil,
				Sound = "Open",
				OnActivated = function()
					ShopController.prompt(current)
				end,
			}),
			Fair = e(Parts.Fair, { Size = UDim2.new(1, 0, 0, noteHeight) }),
		}),
	})
end

return PacksTab
