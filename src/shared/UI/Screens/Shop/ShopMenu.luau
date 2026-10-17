--!strict
-- Shop: vier Reiter.
--   Angebote    wechselnde Kosmetik für Sternenstaub (täglich / wöchentlich, echte Restzeit)
--   Sternenpass kurzer Stand und der Weg zum Pass-Menü
--   Pässe       Game Passes mit klarem Nutzen
--   Pakete      Developer Products (Sternenstaub, Kapseln, Pass-Stufen)
-- Während der Kürbisnacht (Halloween) kommt der Reiter "Kürbisnacht" dazu: der Event-Shop für
-- Kürbislichter (HalloweenTab) – außerhalb des Events gibt es ihn nicht.
-- Überall dasselbe Muster: links wählen, rechts groß ansehen (3D-Vorschau, wo es ein Modell
-- gibt) – und erst dort steht der Kauf-Knopf. Bei Kapsel-Paketen stehen direkt über dem Knopf
-- alle Chancen (Pflicht bei bezahltem Zufall). Kein Countdown außer der echten Restzeit der
-- Angebote, keine Hinweise, die drängen. Was der Besitzer noch nicht im Creator Dashboard
-- angelegt hat (Id = 0) oder was Roblox diesem Spieler nicht anbieten lässt, fehlt einfach.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local CapsuleCore = require(Shared.Gameplay.CapsuleCore)
local Capsules = require(Shared.Config.Capsules)
local Config = require(Shared.Config.Shop)
local Creatures = require(Shared.Config.Creatures)
local PassConfig = require(Shared.Config.Pass)
local PassCore = require(Shared.Gameplay.PassCore)
local ShopCore = require(Shared.Gameplay.ShopCore)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local CreatureCell = require(Shared.UI.Components.CreatureCell)
local Icon = require(Shared.UI.Components.Icon)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local Pressable = require(Shared.UI.Components.Pressable)
local RewardView = require(Shared.UI.Components.RewardView)
local StardustCounter = require(Shared.UI.Components.StardustCounter)
local VirtualGrid = require(Shared.UI.Components.VirtualGrid)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)
local useWorld = require(Shared.UI.Hooks.useWorld)

local EventController = require(Shared.Client.Controllers.EventController)
local HalloweenController = require(Shared.Client.Controllers.HalloweenController)
local HalloweenTab = require(script.Parent.HalloweenTab)
local PassController = require(Shared.Client.Controllers.PassController)
local ShopController = require(Shared.Client.Controllers.ShopController)

local e = React.createElement

local WIDTH = 1120
local HEIGHT = 640
local TABS = { "Offers", "Pass", "Passes", "Packs" }
-- ... und während der Kürbisnacht (Halloween) dazu der Event-Shop für Kürbislichter
local TABS_HALLOWEEN = { "Offers", "Halloween", "Pass", "Passes", "Packs" }
local TAB_ROW = 48
local DETAIL = 340 -- Breite der Ansicht rechts
local ODDS_CELL = Vector2.new(78, 98)
local CARD_GAP = 10
-- Modal-Id des Sternenpass-Menüs (so mountet es die App)
local PASS_MODAL = "Pass"

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

type Translate = (key: string) -> string

-- 12500 -> "12.500" (bzw. "12,500")
local function thousands(value: number, language: string): string
	local text = tostring(math.floor(value))
	local separator = if language == "de" then "." else ","
	local result = text
	while true do
		local replaced, count = string.gsub(result, "^(%d+)(%d%d%d)", "%1" .. separator .. "%2")
		result = replaced
		if count == 0 then
			break
		end
	end
	return result
end

-- Uhr des Servers, alle paar Sekunden neu (für Restzeiten – ohne Sekunden-Ticker)
local function useServerClock(active: boolean): number
	local now, setNow = React.useState(ShopController.now())
	React.useEffect(function()
		if not active then
			return
		end
		setNow(ShopController.now())
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 10 then
				elapsed = 0
				setNow(ShopController.now())
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { active })
	return now
end

-- Restzeit in Worten: "2 T 5 Std", "5 Std 12 Min", "12 Min"
local function leftText(t: Translate, seconds: number): string
	local left = math.max(0, math.floor(seconds))
	if left >= 86400 then
		return string.format(t("shop.left.days"), left // 86400, (left % 86400) // 3600)
	elseif left >= 3600 then
		return string.format(t("shop.left.hours"), left // 3600, (left % 3600) // 60)
	end
	return string.format(t("shop.left.minutes"), math.max(1, math.ceil(left / 60)))
end

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------

-- Karte in einer Auswahl links (Rahmen, Hover, Gamepad-Auswahl)
local function Card(props: {
	Size: UDim2,
	Active: boolean,
	Accent: Color3,
	LayoutOrder: number?,
	AutoSelect: boolean?,
	OnActivated: () -> (),
	children: any?,
})
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, AutoSelect = props.AutoSelect })
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if props.Active then Theme.Colors.EnamelLight else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Active then 0 else 0.25,
		Size = props.Size,
		LayoutOrder = props.LayoutOrder,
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
			Color = if press.selected then Theme.Colors.Cream else props.Accent,
			Thickness = if props.Active or press.selected then 3 else 2,
			Transparency = if props.Active or press.hovered then 0 else 0.5,
		}),
		Content = e(React.Fragment, nil, props.children),
	})
end

-- Großer, gut lesbarer Preis: Symbol und Zahl (Sternenstaub) oder "199 Robux"
local function Price(props: {
	Text: string,
	Icon: string?,
	Color: Color3?,
	TextSize: number?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
})
	local size = props.TextSize or Theme.TextSize.Body
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, size + 8),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon = props.Icon and e(Icon, {
			Name = props.Icon,
			Size = UDim2.fromOffset(size + 2, size + 2),
			LayoutOrder = 1,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = size,
			TextColor3 = props.Color or Theme.Colors.Star,
			Size = UDim2.fromOffset(0, size + 8),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
		}),
	})
end

-- Ansicht rechts: Rahmen mit Titelzeile, Inhalt frei
local function Detail(props: { Width: number, Color: Color3?, children: any? })
	return e(Common.Well, {
		Size = UDim2.new(0, props.Width, 1, 0),
		Position = UDim2.fromScale(1, 0),
		AnchorPoint = Vector2.new(1, 0),
		Color = props.Color,
	}, {
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 16),
			PaddingRight = UDim.new(0, 16),
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 12),
		}),
		Content = e(React.Fragment, nil, props.children),
	})
end

local function Fair(props: { Position: UDim2?, AnchorPoint: Vector2?, Size: UDim2? })
	local t = useApp.useLocale()
	return e(Common.Text, {
		Text = t("shop.fair"),
		Color = Theme.Colors.CreamMuted,
		TextSize = Theme.TextSize.Tiny,
		Wrapped = true,
		Size = props.Size or UDim2.new(1, 0, 0, 34),
		Position = props.Position or UDim2.fromScale(0, 1),
		AnchorPoint = props.AnchorPoint or Vector2.new(0, 1),
	})
end

-- Zeile in einer Liste links (Pässe, Pakete): Symbol auf seiner Bühne (mit Menge), Name,
-- Unterzeile, rechts Preis oder Zustand
local function Row(props: {
	Icon: string,
	Amount: string?,
	Accent: Color3,
	Title: string,
	Sub: string,
	Note: string?,
	NoteColor: Color3?,
	Active: boolean,
	LayoutOrder: number,
	AutoSelect: boolean?,
	OnActivated: () -> (),
})
	return e(Card, {
		Size = UDim2.new(1, 0, 0, 82),
		Active = props.Active,
		Accent = props.Accent,
		LayoutOrder = props.LayoutOrder,
		AutoSelect = props.AutoSelect,
		OnActivated = props.OnActivated,
	}, {
		Stage = e(IconStage, {
			Name = props.Icon,
			Accent = props.Accent,
			Amount = props.Amount,
			Lit = props.Active,
			Size = UDim2.fromOffset(64, 64),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -262, 0, 30),
			Position = UDim2.fromOffset(90, 12),
		}),
		Sub = e(Label, {
			Text = props.Sub,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -262, 0, 22),
			Position = UDim2.fromOffset(90, 44),
		}),
		Note = props.Note and e(Label, {
			Text = props.Note,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = props.NoteColor or Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 150, 1, 0),
			Position = UDim2.new(1, -16, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

local function List(props: { Width: UDim2, children: any? })
	return e("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = props.Width,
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
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 4),
		}),
		Rows = e(React.Fragment, nil, props.children),
	})
end

local function Empty(props: { Text: string })
	return e(Common.Text, {
		Text = props.Text,
		Color = Theme.Colors.CreamMuted,
		Wrapped = true,
		Size = UDim2.new(1, -80, 1, 0),
		Position = UDim2.fromOffset(40, 0),
	})
end

---------------------------------------------------------------------------
-- Angebote
---------------------------------------------------------------------------

local function OfferCard(props: {
	Offer: ShopCore.Offer,
	Owned: boolean,
	Active: boolean,
	Width: number,
	Height: number,
	LayoutOrder: number,
	AutoSelect: boolean?,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local reward = props.Offer.Reward
	return e(Card, {
		Size = UDim2.fromOffset(props.Width, props.Height),
		Active = props.Active,
		Accent = RewardView.color(reward),
		LayoutOrder = props.LayoutOrder,
		AutoSelect = props.AutoSelect,
		OnActivated = props.OnActivated,
	}, {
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
			-- die Art als kleines Symbol in der Ecke (Aura, Spur, Titel ...)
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
				Text = thousands(props.Offer.Price, language),
				Icon = "Stardust",
				TextSize = Theme.TextSize.Small + 2,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.new(0, 0, 1, -36),
			}),
	})
end

local function OffersTab(props: { State: ShopController.State, Width: number, Height: number })
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local now = useServerClock(true)
	local stardust = useWorld.usePlayerAttribute("Stardust", 0)
	local chosen, setChosen = React.useState(nil :: string?)

	local rotation = ShopCore.rotation(now)
	local ownership = ShopController.ownership(props.State)
	local all: { ShopCore.Offer } = {}
	for _, list in { rotation.Daily, rotation.Weekly } do
		for _, offer in list do
			table.insert(all, offer)
		end
	end
	local current = all[1]
	for _, offer in all do
		if offer.Key == chosen then
			current = offer
		end
	end

	local cardHeight = math.floor((props.Height - 2 * 30 - 10) / 2)
	-- vier Karten nebeneinander müssen neben die Ansicht rechts passen (schmale Bildschirme)
	local listWidth = props.Width - DETAIL - Theme.Spacing.M
	local cardWidth = math.clamp(math.floor((listWidth - 6 - 3 * CARD_GAP) / 4), 120, 170)
	local function section(title: string, ends: number, offers: { ShopCore.Offer }, y: number, first: boolean)
		local cards: { [string]: any } = {}
		for index, offer in offers do
			cards[offer.Key] = e(OfferCard, {
				Offer = offer,
				Owned = ShopCore.owns(ownership, offer.Reward),
				Active = offer == current,
				Width = cardWidth,
				Height = cardHeight - 6,
				LayoutOrder = index,
				AutoSelect = first and index == 1,
				OnActivated = function()
					setChosen(offer.Key)
				end,
			})
		end
		return e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(DETAIL + Theme.Spacing.M), 0, 30 + cardHeight),
			Position = UDim2.fromOffset(0, y),
		}, {
			Title = e(Label, {
				Text = title,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small + 2,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.5, 0, 0, 28),
			}),
			-- echte Restzeit bis zum Wechsel (UTC-Tag bzw. -Woche), ohne Sekunden
			Left = e(Label, {
				Text = string.format(t("shop.offers.next"), leftText(t, ends - now)),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.5, -8, 0, 28),
				Position = UDim2.fromScale(0.5, 0),
			}),
			Cards = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, cardHeight),
				Position = UDim2.fromOffset(0, 30),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, CARD_GAP),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 3) }),
				Items = e(React.Fragment, nil, cards),
			}),
		})
	end

	local detail: { [string]: any } = {}
	if current then
		local reward = current.Reward
		local owned = ShopCore.owns(ownership, reward)
		local slot = RewardView.slot(reward)
		local worn = slot ~= nil and props.State.selected[slot] == reward.Id
		local enough = stardust >= current.Price
		detail = {
			View = e(IconStage, {
				Free = true,
				Shape = "Bare",
				Accent = RewardView.color(reward),
				Lit = true,
				Size = UDim2.new(1, 0, 1, -236),
			}, {
				Preview = e(RewardView.View, { Reward = reward, Spin = true }),
			}),
			Name = e(Label, {
				Text = RewardView.name(reward, t),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 52),
				Position = UDim2.new(0, 0, 1, -232),
			}),
			Kind = e(Common.Text, {
				Text = RewardView.kind(reward, t),
				Font = Theme.Fonts.BodyBold,
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.new(1, 0, 0, 20),
				Position = UDim2.new(0, 0, 1, -180),
			}),
			Price = if owned
				then e(Label, {
					Text = t("shop.owned"),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					TextColor3 = Theme.Colors.Mint,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -156),
				})
				else e(Price, {
					Text = thousands(current.Price, language),
					Icon = "Stardust",
					TextSize = Theme.TextSize.H3,
					Color = if enough then Theme.Colors.Star else Theme.Colors.Danger,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -156),
				}),
			Buy = not owned and e(Button, {
				Text = t(if enough then "shop.buy" else "shop.tooFew"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 58),
				Position = UDim2.new(0, 0, 1, -114),
				Disabled = not enough,
				Sound = "Open",
				OnActivated = function()
					ShopController.buy(current.Key)
				end,
			}),
			Wear = owned and slot ~= nil and e(Button, {
				Text = t(if worn then "shop.unwear" else "shop.wear"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 58),
				Position = UDim2.new(0, 0, 1, -114),
				OnActivated = function()
					ShopController.wear(slot :: string, if worn then "" else reward.Id or "")
				end,
			}),
			Fair = e(Fair, { Size = UDim2.new(1, 0, 0, 44) }),
		}
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Daily = section(t("shop.offers.daily"), rotation.DailyEnds, rotation.Daily, 0, true),
		Weekly = section(
			t("shop.offers.weekly"),
			rotation.WeeklyEnds,
			rotation.Weekly,
			30 + cardHeight + 10,
			false
		),
		Detail = e(Detail, {
			Width = DETAIL,
			Color = if current then RewardView.color(current.Reward) else nil,
		}, detail),
	})
end

---------------------------------------------------------------------------
-- Sternenpass (Kurzfassung mit Weg zum Pass-Menü)
---------------------------------------------------------------------------

local function PassTab()
	local t = useApp.useLocale()
	local state: PassController.State = useStore(PassController.Store, function(value: PassController.State)
		return value
	end)
	local reached = PassCore.tier(state.points)
	local inTier, perTier = PassCore.progress(state.points)
	local waiting = #PassCore.claimable(PassController.pass(state))
	local running = state.season ~= 0

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Well = e(Common.Well, {
			Size = UDim2.fromScale(1, 1),
			Color = Theme.Colors.Violet,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 40),
				PaddingRight = UDim.new(0, 40),
				PaddingTop = UDim.new(0, 26),
				PaddingBottom = UDim.new(0, 20),
			}),
			Symbol = e(IconStage, {
				Name = if state.premium then "PassPremium" else "Pass",
				Accent = Theme.Colors.Violet,
				Shape = "Round",
				Lit = true,
				Size = UDim2.fromOffset(92, 92),
				Position = UDim2.fromOffset(0, -4),
			}),
			Title = e(Label, {
				Text = if running
					then t("pass.title") .. "  ·  " .. t("season." .. state.season)
					else t("pass.title"),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Violet,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -110, 0, 38),
				Position = UDim2.fromOffset(110, 2),
			}),
			Info = e(Common.Text, {
				Text = t(if running then "shop.pass.info" else "pass.none"),
				Color = Theme.Colors.Cream,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, -110, 0, 48),
				Position = UDim2.fromOffset(110, 42),
			}),
			Tier = running and e(Label, {
				Text = string.format(t("pass.tier"), reached)
					.. (if state.premium then "  ·  " .. t("pass.premium.active") else ""),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Star,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.6, 0, 0, 30),
				Position = UDim2.fromOffset(0, 120),
			}),
			Points = running and e(Label, {
				Text = if reached >= PassConfig.Tiers
					then t("pass.complete")
					else string.format(t("pass.points"), inTier, perTier),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.4, 0, 0, 30),
				Position = UDim2.new(0.6, 0, 0, 120),
			}),
			Bar = running and e("Frame", {
				BackgroundColor3 = Theme.Colors.NightDeep,
				Size = UDim2.new(1, 0, 0, 18),
				Position = UDim2.fromOffset(0, 158),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Fill = e("Frame", {
					BackgroundColor3 = Theme.Colors.Star,
					BorderSizePixel = 0,
					Size = UDim2.fromScale(math.clamp(inTier / perTier, 0.02, 1), 1),
				}, { Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }) }),
			}),
			Waiting = running and waiting > 0 and e(Common.Text, {
				Text = string.format(t(Locale.countKey("shop.pass.waiting", waiting)), waiting),
				Font = Theme.Fonts.BodyBold,
				Color = Theme.Colors.Mint,
				Left = true,
				Size = UDim2.new(1, 0, 0, 24),
				Position = UDim2.fromOffset(0, 188),
			}),
			Open = e(Button, {
				Text = t("shop.pass.open"),
				Icon = "Pass",
				Variant = "Primary",
				Size = UDim2.fromOffset(340, 64),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
				AutoSelect = true,
				Sound = "Open",
				OnActivated = function()
					AppStore:set({ modal = PASS_MODAL })
				end,
			}),
			Fair = e(Fair, {
				Size = UDim2.new(1, -380, 0, 44),
				Position = UDim2.fromScale(1, 1),
				AnchorPoint = Vector2.new(1, 1),
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Pässe (Game Passes)
---------------------------------------------------------------------------

local function PassesTab(props: { State: ShopController.State })
	local t = useApp.useLocale()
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
		return e(Empty, { Text = t("shop.soon") })
	end
	local current = if chosen and table.find(keys, chosen) then chosen else keys[1]
	local def = Config.Passes[current]
	local owned = props.State.passes[current] == true
	local price = props.State.prices["Pass:" .. current]
	local accent = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Brass

	local rows: { [string]: any } = {}
	for index, key in keys do
		local entry = Config.Passes[key]
		local has = props.State.passes[key] == true
		local cost = props.State.prices["Pass:" .. key]
		rows[key] = e(Row, {
			Icon = entry.Icon,
			Accent = (Theme.Colors :: any)[entry.Accent] or Theme.Colors.Brass,
			Title = t("shop.pass." .. key .. ".name"),
			Sub = t("shop.pass." .. key .. ".short"),
			Note = if has then t("shop.owned") elseif cost then string.format(t("shop.robux"), cost) else nil,
			NoteColor = if has then Theme.Colors.Mint else nil,
			Active = key == current,
			LayoutOrder = index,
			AutoSelect = index == 1,
			OnActivated = function()
				setChosen(key)
			end,
		})
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		List = e(List, { Width = UDim2.new(1, -(DETAIL + 60 + Theme.Spacing.M), 1, 0) }, rows),
		Detail = e(Detail, { Width = DETAIL + 60, Color = accent }, {
			Symbol = e(IconStage, {
				Name = def.Icon,
				Accent = accent,
				Shape = "Round",
				Lit = true,
				Size = UDim2.fromOffset(120, 120),
				Position = UDim2.fromScale(0.5, 0),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
			Name = e(Label, {
				Text = t("shop.pass." .. current .. ".name"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent,
				Size = UDim2.new(1, 0, 0, 36),
				Position = UDim2.fromOffset(0, 126),
			}),
			-- klarer Nutzen in zwei, drei Sätzen
			Desc = e(Label, {
				Text = t("shop.pass." .. current .. ".desc"),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				YAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, 0, 1, -350),
				Position = UDim2.fromOffset(0, 168),
			}),
			Forever = e(Common.Text, {
				Text = t("shop.pass.forever"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.new(1, 0, 0, 20),
				Position = UDim2.new(0, 0, 1, -176),
			}),
			Price = if owned
				then e(Label, {
					Text = t("shop.owned"),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					TextColor3 = Theme.Colors.Mint,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -152),
				})
				else price and e(Price, {
					Text = string.format(t("shop.robux"), price),
					TextSize = Theme.TextSize.H3,
					Color = Theme.Colors.Cream,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -152),
				}),
			Buy = not owned and e(Button, {
				Text = t("shop.buy"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 58),
				Position = UDim2.new(0, 0, 1, -110),
				Sound = "Open",
				OnActivated = function()
					ShopController.promptPass(current)
				end,
			}),
			Fair = e(Fair, { Size = UDim2.new(1, 0, 0, 44) }),
		}),
	})
end

---------------------------------------------------------------------------
-- Pakete (Developer Products)
---------------------------------------------------------------------------

-- Chancen einer Kapsel: Seltenheiten, Supernova und jedes Sternwesen mit seiner Chance
local function Odds(props: { Capsule: Capsules.CapsuleDef, Position: UDim2, Size: UDim2 })
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local odds = CapsuleCore.odds(props.Capsule)
	local parts = {}
	for _, entry in odds.Rarities do
		if entry.Chance > 0 then
			local color = Creatures.Rarities[entry.Rarity :: Creatures.Rarity].Color
			table.insert(
				parts,
				`<font color="#{color:ToHex()}">{t("rarity." .. entry.Rarity)} {Common.percent(
					entry.Chance,
					language
				)}</font>`
			)
		end
	end
	local heading = `<font color="#{Theme.Colors.Brass:ToHex()}">{t("capsule.odds")}:</font>  `
	return e("Frame", { BackgroundTransparency = 1, Size = props.Size, Position = props.Position }, {
		Rarities = e(Common.Text, {
			Text = heading .. table.concat(parts, "  ·  "),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			RichText = true,
			Wrapped = true,
			Size = UDim2.new(1, 0, 0, 36),
		}),
		Nova = e(Common.Text, {
			Text = string.format(t("capsule.nova"), Common.percent(odds.Nova, language)),
			Color = Theme.Colors.StarPale,
			TextSize = Theme.TextSize.Tiny,
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.fromOffset(0, 36),
		}),
		Kinds = e(VirtualGrid, {
			Count = #odds.Kinds,
			Cell = ODDS_CELL,
			Size = UDim2.new(1, 0, 1, -58),
			Position = UDim2.fromOffset(0, 58),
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

-- Menge als Abzeichen am Symbol: "5.000", "12x", "+5"
local function productAmount(language: string, def: Config.ProductDef): string?
	if def.Kind == "Stardust" then
		return thousands(def.Amount or 0, language)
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
		return thousands(def.Amount or 0, language) .. " " .. t("reward.Stardust")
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

local function PacksTab(props: { State: ShopController.State })
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local pass: PassController.State = useStore(PassController.Store, function(value: PassController.State)
		return value
	end)
	local chosen, setChosen = React.useState(nil :: string?)
	local capsuleId, setCapsule = React.useState(nil :: string?)
	local now = ShopController.now()
	local limits: ShopCore.Limits = { Random = props.State.random, Trading = props.State.trading }
	local season = PassCore.current(now)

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
		return e(Empty, { Text = t("shop.soon") })
	end
	local current = if chosen and table.find(keys, chosen) then chosen else keys[1]
	local def = Config.Products[current]
	local accent = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Brass
	local price = props.State.prices["Product:" .. current]

	-- Warum sich etwas gerade nicht kaufen lässt (Premium schon aktiv, Stufen passen nicht mehr)
	local blocked: string? = nil
	local passData = PassController.pass(pass)
	if def.Kind == "PassPremium" and not PassCore.canBuyPremium(passData, now) then
		blocked = t("pass.premium.active")
	elseif def.Kind == "PassTiers" and not PassCore.canBuyTiers(passData, def.Amount or 1, now) then
		blocked = t("shop.product.tiersFull")
	end

	local rows: { [string]: any } = {}
	for index, key in keys do
		local entry = Config.Products[key]
		local cost = props.State.prices["Product:" .. key]
		rows[key] = e(Row, {
			Icon = entry.Icon,
			Amount = productAmount(language, entry),
			Accent = (Theme.Colors :: any)[entry.Accent] or Theme.Colors.Brass,
			Title = t("shop.product." .. key),
			Sub = productSub(t, language, entry),
			Note = if cost then string.format(t("shop.robux"), cost) else nil,
			Active = key == current,
			LayoutOrder = index,
			AutoSelect = index == 1,
			OnActivated = function()
				setChosen(key)
			end,
		})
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
	local chips: { [string]: any } = {}
	for index, capsule in bundle do
		chips[capsule.Id] = e(Common.Chip, {
			Text = `{(def.Capsules or {})[capsule.Id]}x {t("capsule." .. capsule.Id .. ".name")}`,
			Active = capsule == shown,
			Color = (Theme.Colors :: any)[capsule.Accent] or Theme.Colors.Cyan,
			LayoutOrder = index,
			OnActivated = function()
				setCapsule(capsule.Id)
			end,
		})
	end

	local wide = DETAIL + 90
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		List = e(List, { Width = UDim2.new(1, -(wide + Theme.Spacing.M), 1, 0) }, rows),
		Detail = e(Detail, { Width = wide, Color = accent }, {
			Name = e(Label, {
				Text = t("shop.product." .. current),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent,
				Size = UDim2.new(1, 0, 0, 34),
			}),
			-- (bei Kapseln nennen die Knöpfe darunter den Inhalt)
			Sub = not shown and e(Common.Text, {
				Text = productSub(t, language, def),
				Font = Theme.Fonts.BodyBold,
				Color = Theme.Colors.Cream,
				Size = UDim2.new(1, 0, 0, 24),
				Position = UDim2.fromOffset(0, 36),
			}),

			-- Kapseln: alle Chancen, direkt über dem Kauf-Knopf
			Chips = shown and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 38),
				Position = UDim2.fromOffset(0, 40),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Items = e(React.Fragment, nil, chips),
			}),
			Odds = shown and e(Odds, {
				Capsule = shown,
				Position = UDim2.fromOffset(0, 84),
				Size = UDim2.new(1, 0, 1, -(84 + 150)),
			}),

			-- alles andere: Symbol und ein Satz dazu
			Symbol = not shown and e(IconStage, {
				Name = def.Icon,
				Accent = accent,
				Amount = productAmount(language, def),
				Shape = "Round",
				Lit = true,
				Size = UDim2.fromOffset(120, 120),
				Position = UDim2.new(0.5, 0, 0, 70),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
			Desc = not shown and e(Label, {
				Text = t("shop.product.desc." .. def.Kind),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				YAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, 0, 1, -(200 + 150)),
				Position = UDim2.fromOffset(0, 200),
			}),

			Price = if blocked
				then e(Label, {
					Text = blocked,
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.Mint,
					Wrapped = true,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -146),
				})
				else price and e(Price, {
					Text = string.format(t("shop.robux"), price),
					TextSize = Theme.TextSize.H3,
					Color = Theme.Colors.Cream,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.new(0, 0, 1, -146),
				}),
			Buy = e(Button, {
				Text = t("shop.buy"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 58),
				Position = UDim2.new(0, 0, 1, -106),
				Disabled = blocked ~= nil,
				Sound = "Open",
				OnActivated = function()
					ShopController.prompt(current)
				end,
			}),
			Fair = e(Fair, { Size = UDim2.new(1, 0, 0, 40) }),
		}),
	})
end

---------------------------------------------------------------------------

local function ShopMenu(props: Props)
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	local state: ShopController.State = useStore(ShopController.Store, function(value: ShopController.State)
		return value
	end)
	local chosenTab, setTab = React.useState("Offers")
	-- Reiter "Kürbisnacht": nur solange das Event läuft (endet es bei offenem Shop, geht es
	-- zurück zu den Angeboten)
	local halloween = useStore(EventController.Store, HalloweenController.activeIn)
	local tabs = if halloween then TABS_HALLOWEEN else TABS
	local tab = if chosenTab == "Halloween" and not halloween then "Offers" else chosenTab

	React.useEffect(function()
		if props.Visible then
			ShopController.open(true)
			PassController.sync()
		end
	end, { props.Visible })

	-- Höhe des Inhalts unter den Reitern (auf flachen Bildschirmen wird das Panel niedriger)
	local inner = math.min(HEIGHT, canvas.Y - Theme.Spacing.L * 2) - 126
	local contentHeight = inner - TAB_ROW
	local innerWidth = math.min(WIDTH, canvas.X - Theme.Spacing.L * 2) - Theme.Spacing.L * 2

	local chips: { [string]: any } = {}
	for index, id in tabs do
		chips[id] = e(Common.Chip, {
			Text = t("shop.tab." .. id),
			Active = tab == id,
			Color = if id == "Halloween" then Theme.Colors.Coral else Theme.Colors.Mint,
			LayoutOrder = index,
			OnActivated = function()
				setTab(id)
			end,
		})
	end

	local content: any
	if not state.loaded then
		content = e(Empty, { Text = t("shop.loading") })
	elseif tab == "Offers" then
		content = e(OffersTab, { State = state, Width = innerWidth, Height = contentHeight })
	elseif tab == "Halloween" then
		content = e(HalloweenTab, { State = state })
	elseif tab == "Pass" then
		content = e(PassTab)
	elseif tab == "Passes" then
		content = e(PassesTab, { State = state })
	else
		content = e(PacksTab, { State = state })
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("shop.title"),
		Accent = Theme.Colors.Mint,
		Width = WIDTH,
		Height = HEIGHT,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Tabs = e("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -200, 0, 40) }, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Chips = e(React.Fragment, nil, chips),
		}),
		Wallet = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(190, 40),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
			Counter = e(StardustCounter, {}),
		}),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -TAB_ROW),
			Position = UDim2.fromOffset(0, TAB_ROW),
		}, {
			-- eigener Schlüssel je Reiter: beim Wechsel baut React den Inhalt frisch auf
			[tab] = content,
		}),
	})
end

return ShopMenu
