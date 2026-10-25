--!strict
-- Reiter "Pässe" (Game Passes): oben der erste Pass als breites Banner (VIP), darunter die
-- übrigen als große Karten – jede mit ihrem Symbol auf einer runden Bühne, dem Nutzen in einem
-- Satz und dem Preis in Robux (oder "Gehört dir"). Rechts die große Ansicht mit Beschreibung
-- und erst dort der Kauf-Knopf. Was im Creator Dashboard noch fehlt (Id = 0), fehlt hier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Shop)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local ShopController = require(Shared.Client.Controllers.ShopController)
local Parts = require(script.Parent.ShopParts)

local e = React.createElement

local GAP = 12

export type Props = {
	State: ShopController.State,
	Width: number,
	Height: number,
}

-- Preis bzw. Besitz eines Passes unten auf der Karte
local function priceOf(
	props: {
		Owned: boolean,
		Price: number?,
		Language: string,
		Accent: Color3,
		Position: UDim2,
		AnchorPoint: Vector2,
		TextSize: number?,
	},
	t: (key: string) -> string
): any
	if props.Owned then
		return e(Parts.Owned, {
			Text = t("shop.owned"),
			Position = props.Position,
			AnchorPoint = props.AnchorPoint,
		})
	elseif props.Price then
		return e(Parts.Price, {
			Text = Parts.robux(props.Price, props.Language),
			Currency = "Robux",
			Color = Theme.Colors.Cream,
			Rim = props.Accent,
			Plate = true,
			TextSize = props.TextSize,
			Position = props.Position,
			AnchorPoint = props.AnchorPoint,
		})
	end
	return nil
end

-- Banner des ersten Passes: Symbol links auf seiner Bühne, Name groß, Nutzen, Preis rechts
local function HeroCard(props: {
	Key: string,
	State: ShopController.State,
	Active: boolean,
	Width: number,
	Height: number,
	Calm: boolean,
	Clock: any,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local def = Config.Passes[props.Key]
	local accent = Parts.accent(def.Accent)
	local owned = props.State.passes[props.Key] == true
	local art = props.Height - 26
	return e(Parts.Card, {
		Size = UDim2.fromOffset(props.Width, props.Height),
		Active = props.Active,
		Accent = accent,
		Radius = Theme.Radius.L,
		AutoSelect = true,
		Calm = props.Calm,
		OnActivated = props.OnActivated,
	}, {
		Stage = e(Parts.Stage, {
			Accent = accent,
			Clock = props.Clock,
			Calm = props.Calm,
			Pedestal = false,
			Size = UDim2.fromOffset(art, art),
			Position = UDim2.new(0, 14, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Symbol = e(IconStage, {
				Name = def.Icon,
				Accent = accent,
				Shape = "Round",
				Lit = true,
				Size = UDim2.fromScale(0.8, 0.8),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Name = e(Label, {
			Text = t("shop.pass." .. props.Key .. ".name"),
			Font = Theme.Fonts.Title,
			TextSize = if props.Height < 150 then Theme.TextSize.H2 else Theme.TextSize.H1,
			TextColor3 = Color3.new(1, 1, 1),
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -(art + 40), 0, if props.Height < 150 then 36 else 48),
			Position = UDim2.fromOffset(art + 30, if props.Height < 150 then 10 else 18),
		}, {
			Gold = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
					ColorSequenceKeypoint.new(0.5, accent:Lerp(Theme.Colors.StarPale, 0.3)),
					ColorSequenceKeypoint.new(1, accent),
				}),
			}),
			Depth = e("UIStroke", { Color = Theme.shadowOf(accent), Thickness = 2 }),
		}),
		Short = e(Label, {
			Text = t("shop.pass." .. props.Key .. ".short"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -(art + 190), 0, 44),
			Position = UDim2.fromOffset(art + 30, if props.Height < 150 then 48 else 70),
		}),
		Forever = props.Height >= 150 and e(Parts.Chip, {
			Text = t("shop.pass.forever"),
			Icon = "Star",
			Color = accent,
			Position = UDim2.new(0, art + 30, 1, -18),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Price = priceOf({
			Owned = owned,
			Price = props.State.prices["Pass:" .. props.Key],
			Language = language,
			Accent = accent,
			TextSize = Theme.TextSize.Body,
			Position = UDim2.new(1, -18, 1, -18),
			AnchorPoint = Vector2.new(1, 1),
		}, t),
	})
end

-- Karte eines weiteren Passes: Symbol oben, Name, Nutzen, Preis
local function PassCard(props: {
	Key: string,
	State: ShopController.State,
	Active: boolean,
	Width: number,
	Height: number,
	LayoutOrder: number,
	Calm: boolean,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local def = Config.Passes[props.Key]
	local accent = Parts.accent(def.Accent)
	local owned = props.State.passes[props.Key] == true
	local flat = props.Height < 170
	local art = math.clamp(props.Height - (if flat then 70 else 118), 40, 110)
	return e(Parts.Card, {
		Size = UDim2.fromOffset(props.Width, props.Height),
		Active = props.Active,
		Accent = accent,
		LayoutOrder = props.LayoutOrder,
		Calm = props.Calm,
		OnActivated = props.OnActivated,
	}, {
		Glow = Parts.Glow({
			Color = accent,
			Size = UDim2.fromOffset(art * 1.7, art * 1.7),
			Position = UDim2.new(0.5, 0, 0, 10 + art / 2),
			Transparency = if props.Active then 0.2 else 0.45,
		}),
		Symbol = e(IconStage, {
			Name = def.Icon,
			Accent = accent,
			Shape = "Round",
			Lit = props.Active,
			Size = UDim2.fromOffset(art, art),
			Position = UDim2.new(0.5, 0, 0, 10),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
		Name = e(Label, {
			Text = t("shop.pass." .. props.Key .. ".name"),
			Font = Theme.Fonts.Display,
			TextSize = if flat then Theme.TextSize.Small else Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, -12, 0, 26),
			Position = UDim2.fromOffset(6, 12 + art),
		}),
		Short = not flat and e(Label, {
			Text = t("shop.pass." .. props.Key .. ".short"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -16, 0, 34),
			Position = UDim2.fromOffset(8, 38 + art),
		}),
		Price = priceOf({
			Owned = owned,
			Price = props.State.prices["Pass:" .. props.Key],
			Language = language,
			Accent = accent,
			TextSize = Theme.TextSize.Small,
			Position = UDim2.new(0.5, 0, 1, -9),
			AnchorPoint = Vector2.new(0.5, 1),
		}, t),
	})
end

local function PassesTab(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local calm = Parts.useCalm()
	local clock = useMotion.useClock(not calm)
	local chosen, setChosen = React.useState(nil :: string?)

	-- nur, was im Creator Dashboard schon angelegt ist
	local keys: { string } = {}
	for _, key in Config.PassOrder do
		local def = Config.Passes[key]
		if def and def.Id ~= 0 then
			table.insert(keys, key)
		end
	end
	if #keys == 0 then
		return e(Parts.Empty, { Text = t("shop.soon"), Icon = "Vip" })
	end
	local current = if chosen and table.find(keys, chosen) then chosen else keys[1]
	local def = Config.Passes[current]
	local owned = props.State.passes[current] == true
	local price = props.State.prices["Pass:" .. current]
	local accent = Parts.accent(def.Accent)

	local detailWidth = math.clamp(math.floor(props.Width * 0.32), 270, 350)
	local listWidth = props.Width - detailWidth - GAP
	local rest = #keys - 1
	local heroHeight = if rest > 0 then math.floor((props.Height - GAP) * 0.44) else props.Height
	local cardHeight = props.Height - heroHeight - GAP
	local cardWidth = if rest > 0 then math.floor((listWidth - 8 - (rest - 1) * GAP) / rest) else 0

	local cards: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 4) }),
	}
	for index = 2, #keys do
		local key = keys[index]
		cards[key] = e(PassCard, {
			Key = key,
			State = props.State,
			Active = key == current,
			Width = cardWidth,
			Height = cardHeight,
			LayoutOrder = index,
			Calm = calm,
			OnActivated = function()
				setChosen(key)
			end,
		})
	end

	local compact = props.Height < 400
	local art = if compact then 64 else 100
	-- unten, von unten gemessen: Hinweis, Knopf, Preis, "für immer"
	local noteHeight = if compact then 34 else 40
	local buttonHeight = if compact then 50 else 60
	local buttonBottom = noteHeight + 6
	local priceCenter = buttonBottom + buttonHeight + (if compact then 22 else 30)
	local foreverBottom = priceCenter + (if compact then 18 else 22)
	local descBottom = foreverBottom + (if compact then 30 else 34)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Hero = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(listWidth - 4, heroHeight),
			Position = UDim2.fromOffset(4, 0),
		}, {
			Card = e(HeroCard, {
				Key = keys[1],
				State = props.State,
				Active = keys[1] == current,
				Width = listWidth - 4,
				Height = heroHeight,
				Calm = calm,
				Clock = clock,
				OnActivated = function()
					setChosen(keys[1])
				end,
			}),
		}),
		Cards = rest > 0 and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(listWidth, cardHeight),
			Position = UDim2.fromOffset(0, heroHeight + GAP),
		}, cards),
		Detail = e(Parts.Panel, {
			Size = UDim2.new(0, detailWidth, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Accent = accent,
		}, {
			Stage = e(Parts.Stage, {
				Accent = accent,
				Clock = clock,
				Calm = calm,
				Size = UDim2.fromOffset(art + 30, art + 30),
				Position = UDim2.new(0.5, 0, 0, -10),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Symbol = e(IconStage, {
					Name = def.Icon,
					Accent = accent,
					Shape = "Round",
					Lit = true,
					Size = UDim2.fromOffset(art, art),
					Position = UDim2.fromScale(0.5, 0.48),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
			}),
			Name = e(Label, {
				Text = t("shop.pass." .. current .. ".name"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent:Lerp(Theme.Colors.Cream, 0.25),
				Size = UDim2.new(1, 0, 0, if compact then 26 else 32),
				Position = UDim2.fromOffset(0, art + (if compact then 14 else 22)),
			}),
			-- klarer Nutzen in zwei, drei Sätzen
			Desc = e(Label, {
				Text = t("shop.pass." .. current .. ".desc"),
				Font = Theme.Fonts.Body,
				TextSize = if compact then Theme.TextSize.Tiny else Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				YAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, 0, 1, -(art + (if compact then 44 else 58) + descBottom)),
				Position = UDim2.fromOffset(0, art + (if compact then 44 else 58)),
			}),
			Forever = e(Parts.Chip, {
				Text = t("shop.pass.forever"),
				Icon = "Star",
				Color = accent,
				Position = UDim2.new(0.5, 0, 1, -foreverBottom),
				AnchorPoint = Vector2.new(0.5, 1),
			}),
			Price = if owned
				then e(Parts.Owned, {
					Text = t("shop.owned"),
					TextSize = Theme.TextSize.Small,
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
			Buy = not owned and e(Button, {
				Text = t("shop.buy"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, buttonHeight),
				Position = UDim2.new(0, 0, 1, -buttonBottom),
				AnchorPoint = Vector2.new(0, 1),
				Sound = "Open",
				OnActivated = function()
					ShopController.promptPass(current)
				end,
			}),
			Fair = e(Parts.Fair, { Size = UDim2.new(1, 0, 0, noteHeight) }),
		}),
	})
end

return PassesTab
