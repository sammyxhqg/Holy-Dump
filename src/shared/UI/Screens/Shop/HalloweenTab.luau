--!strict
-- Reiter "Kürbisnacht" im Shop: der Event-Shop für Kürbislichter (Config.Halloween.Shop).
-- Dasselbe Muster wie die Angebote: links die Karten, rechts groß ansehen (3D-Vorschau, wo es
-- ein Modell gibt) – und erst dort steht der Kauf-Knopf. Oben der Stand der Kürbislichter und
-- bis wann die Kürbisnacht läuft: ein echtes Datum, kein Countdown, nichts, was drängt.
-- Den Reiter gibt es nur, solange das Event läuft (ShopMenu); gekauft wird über den
-- HalloweenController, entschieden auf dem Server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local CapsuleCore = require(Shared.Gameplay.CapsuleCore)
local Capsules = require(Shared.Config.Capsules)
local Config = require(Shared.Config.Halloween)
local Events = require(Shared.Config.Events)
local HalloweenCore = require(Shared.Gameplay.HalloweenCore)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local CurrencyCounter = require(Shared.UI.Components.CurrencyCounter)
local Icon = require(Shared.UI.Components.Icon)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local Pressable = require(Shared.UI.Components.Pressable)
local RewardView = require(Shared.UI.Components.RewardView)
local VirtualGrid = require(Shared.UI.Components.VirtualGrid)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)
local useWorld = require(Shared.UI.Hooks.useWorld)

local EventController = require(Shared.Client.Controllers.EventController)
local HalloweenController = require(Shared.Client.Controllers.HalloweenController)
local ShopController = require(Shared.Client.Controllers.ShopController)

local e = React.createElement

local DETAIL = 340 -- Breite der Ansicht rechts (wie im Reiter "Angebote")
local HEAD = 52 -- Zeile über den Karten: Kürbislichter und Datum
local CELL = Vector2.new(156, 196)

export type Props = {
	State: ShopController.State,
}

type Translate = (key: string) -> string

-- Preis in Kürbislichtern: Symbol der Währung und Zahl
local function Price(props: {
	Amount: number,
	Color: Color3,
	TextSize: number,
	Size: UDim2,
	Position: UDim2,
})
	local currency = Events.Currencies[Config.Currency]
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size,
		Position = props.Position,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon = currency and e(Icon, {
			Name = currency.Icon,
			Size = UDim2.fromOffset(props.TextSize + 8, props.TextSize + 8),
			LayoutOrder = 1,
		}),
		Text = e(Label, {
			Text = tostring(props.Amount),
			Font = Theme.Fonts.Display,
			TextSize = props.TextSize,
			TextColor3 = props.Color,
			Size = UDim2.fromOffset(0, props.TextSize + 8),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
		}),
	})
end

local function OfferCard(props: {
	Offer: HalloweenCore.Offer,
	Owned: boolean,
	Active: boolean,
	Accent: Color3,
	AutoSelect: boolean?,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, AutoSelect = props.AutoSelect })
	local reward = props.Offer.Reward
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if props.Active then Theme.Colors.EnamelLight else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Active then 0 else 0.25,
		Size = UDim2.fromScale(1, 1),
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
			Color = if press.selected then Theme.Colors.Cream else RewardView.color(reward),
			Thickness = if props.Active or press.selected then 3 else 2,
			Transparency = if props.Active or press.hovered then 0 else 0.5,
		}),
		Stage = e(IconStage, {
			Free = true,
			Accent = RewardView.color(reward),
			Lit = props.Active,
			Size = UDim2.new(1, -16, 1, -84),
			Position = UDim2.fromOffset(8, 8),
		}, {
			View = e(RewardView.View, {
				Reward = reward,
				Size = UDim2.new(1, -8, 1, -8),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
			-- die Art als kleines Symbol in der Ecke (Kapsel, Spur, Titel ...)
			Kind = e(Icon, {
				Name = RewardView.icon(reward),
				Size = UDim2.fromOffset(30, 30),
				Position = UDim2.new(1, -3, 0, 3),
				AnchorPoint = Vector2.new(1, 0),
			}),
		}),
		Name = e(Label, {
			Text = RewardView.name(reward, t),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.Cream,
			Wrapped = true,
			Size = UDim2.new(1, -12, 0, 38),
			Position = UDim2.new(0, 6, 1, -76),
		}),
		Price = if props.Owned
			then e(Label, {
				Text = t("shop.owned"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Mint,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.new(0, 0, 1, -36),
			})
			else e(Price, {
				Amount = props.Offer.Price,
				Color = props.Accent,
				TextSize = Theme.TextSize.Small + 2,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.new(0, 0, 1, -36),
			}),
	})
end

-- Was in der Kapsel Besonderes steckt: die herausgehobenen Sternwesen mit ihrer Chance
local function featuredText(t: Translate, language: string, capsuleId: string): string?
	local capsule = Capsules.ById[capsuleId]
	if not capsule or not capsule.Featured then
		return nil
	end
	local parts: { string } = {}
	for _, entry in CapsuleCore.odds(capsule).Kinds do
		if capsule.Featured[entry.Kind] then
			table.insert(
				parts,
				`{t("creature." .. entry.Kind .. ".name")} {Common.percent(entry.Chance, language)}`
			)
		end
	end
	return table.concat(parts, "  ·  ")
end

local function HalloweenTab(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local events: EventController.State = useStore(EventController.Store, function(value)
		return value
	end)
	local lights = useWorld.usePlayerAttribute(HalloweenCore.Attribute, 0)
	local chosen, setChosen = React.useState(nil :: string?)

	React.useEffect(function()
		-- (falls die App den Controller noch nicht gestartet hat: Hinweise nach dem Kauf)
		HalloweenController.start()
	end, {})

	if not HalloweenController.activeIn(events) then
		return e(Common.Text, {
			Text = t("halloween.shop.closed"),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -80, 1, 0),
			Position = UDim2.fromOffset(40, 0),
		})
	end

	local currency = Events.Currencies[Config.Currency]
	local accent: Color3 = (currency and (Theme.Colors :: any)[currency.Color]) or Theme.Colors.Coral
	local ownership = ShopController.ownership(props.State)
	local offers = HalloweenCore.Offers
	local current = offers[1]
	for _, offer in offers do
		if offer.Key == chosen then
			current = offer
		end
	end
	-- (die Kürbisnacht endet um 0:00 Uhr UTC: der letzte Tag ist der davor)
	local lastDay = os.date(
		"!" .. t("halloween.dateFormat"),
		math.max(0, HalloweenController.endsIn(events) - 1)
	) :: string

	local detail: { [string]: any } = {}
	if current then
		local reward = current.Reward
		local owned = HalloweenCore.owns(ownership, current)
		local slot = RewardView.slot(reward)
		local worn = slot ~= nil and props.State.selected[slot] == reward.Id
		local enough = (if type(lights) == "number" then lights else 0) >= current.Price
		local featured = if reward.Kind == "Capsule" then featuredText(t, language, reward.Id or "") else nil
		detail = {
			View = e(IconStage, {
				Free = true,
				Shape = "Bare",
				Accent = RewardView.color(reward),
				Lit = true,
				Size = UDim2.new(1, 0, 1, -258),
			}, {
				Preview = e(RewardView.View, { Reward = reward, Spin = true }),
			}),
			Name = e(Label, {
				Text = RewardView.name(reward, t),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 48),
				Position = UDim2.new(0, 0, 1, -254),
			}),
			-- Kapsel: was Besonderes darin steckt (alle Chancen zeigt das Kapsel-Menü vor dem Öffnen)
			Kind = e(Common.Text, {
				Text = featured or RewardView.kind(reward, t),
				Font = Theme.Fonts.BodyBold,
				Color = Theme.Colors.CreamMuted,
				TextSize = if featured then Theme.TextSize.Tiny else Theme.TextSize.Tiny + 1,
				Wrapped = featured ~= nil,
				Size = UDim2.new(1, 0, 0, 44),
				Position = UDim2.new(0, 0, 1, -204),
			}),
			Price = if owned
				then e(Label, {
					Text = t("shop.owned"),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					TextColor3 = Theme.Colors.Mint,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -158),
				})
				else e(Price, {
					Amount = current.Price,
					Color = if enough then accent else Theme.Colors.Danger,
					TextSize = Theme.TextSize.H3,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -158),
				}),
			Buy = not owned and e(Button, {
				Text = t(if enough then "shop.buy" else "halloween.shop.tooFew"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 58),
				Position = UDim2.new(0, 0, 1, -116),
				Disabled = not enough,
				Sound = "Open",
				OnActivated = function()
					HalloweenController.buy(current.Key)
				end,
			}),
			Wear = owned and slot ~= nil and e(Button, {
				Text = t(if worn then "shop.unwear" else "shop.wear"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 58),
				Position = UDim2.new(0, 0, 1, -116),
				OnActivated = function()
					ShopController.wear(slot :: string, if worn then "" else reward.Id or "")
				end,
			}),
			Keep = e(Common.Text, {
				Text = t(if current.Repeat then "halloween.shop.repeat" else "halloween.shop.keep"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 44),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
			}),
		}
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Head = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(DETAIL + Theme.Spacing.M), 0, HEAD),
		}, {
			Lights = e(CurrencyCounter, {
				Currency = Config.Currency,
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			-- sachlich: bis wann das Event läuft und dass die Lichter danach nichts mehr kaufen
			Info = e(Common.Text, {
				Text = string.format(t("halloween.shop.info"), lastDay),
				Font = Theme.Fonts.BodyBold,
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, -212, 1, 0),
				Position = UDim2.fromOffset(212, 0),
			}),
		}),
		Cards = e(VirtualGrid, {
			Count = #offers,
			Cell = CELL,
			Gap = 10,
			Size = UDim2.new(1, -(DETAIL + Theme.Spacing.M), 1, -(HEAD + 6)),
			Position = UDim2.fromOffset(0, HEAD + 6),
			KeyOf = function(index: number)
				return offers[index].Key
			end,
			Render = function(index: number)
				local offer = offers[index]
				return e(OfferCard, {
					Offer = offer,
					Owned = HalloweenCore.owns(ownership, offer),
					Active = offer == current,
					Accent = accent,
					AutoSelect = index == 1,
					OnActivated = function()
						setChosen(offer.Key)
					end,
				})
			end,
		}),
		Detail = e(Common.Well, {
			Size = UDim2.new(0, DETAIL, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = if current then RewardView.color(current.Reward) else accent,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 16),
				PaddingRight = UDim.new(0, 16),
				PaddingTop = UDim.new(0, 12),
				PaddingBottom = UDim.new(0, 12),
			}),
			Content = e(React.Fragment, nil, detail),
		}),
	})
end

return HalloweenTab
