--!strict
-- Reiter "Kürbisnacht" im Shop: der Event-Shop für Kürbislichter (Config.Halloween.Shop).
-- Dasselbe Muster wie die Angebote: links die Karten (Kürbis-Rahmen), rechts groß ansehen
-- (3D-Vorschau, wo es ein Modell gibt) – und erst dort steht der Kauf-Knopf. Oben der Stand
-- der Kürbislichter und bis wann die Kürbisnacht läuft: ein echtes Datum, kein Countdown,
-- nichts, was drängt. Den Reiter gibt es nur, solange das Event läuft (ShopMenu); gekauft wird
-- über den HalloweenController, entschieden auf dem Server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local CapsuleCore = require(Shared.Gameplay.CapsuleCore)
local Capsules = require(Shared.Config.Capsules)
local Config = require(Shared.Config.Halloween)
local Events = require(Shared.Config.Events)
local HalloweenCore = require(Shared.Gameplay.HalloweenCore)
local Theme = require(Shared.Theme)

local Common = require(Shared.UI.Screens.Collection.Common)
local CurrencyCounter = require(Shared.UI.Components.CurrencyCounter)
local RewardView = require(Shared.UI.Components.RewardView)
local VirtualGrid = require(Shared.UI.Components.VirtualGrid)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useWorld = require(Shared.UI.Hooks.useWorld)

local EventController = require(Shared.Client.Controllers.EventController)
local HalloweenController = require(Shared.Client.Controllers.HalloweenController)
local ShopController = require(Shared.Client.Controllers.ShopController)
local Parts = require(script.Parent.ShopParts)

local e = React.createElement

local GAP = 12
local HEAD = 56 -- Zeile über den Karten: Kürbislichter und Datum

export type Props = {
	State: ShopController.State,
	Width: number,
	Height: number,
}

type Translate = (key: string) -> string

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
	local calm = Parts.useCalm()
	local clock = useMotion.useClock(not calm)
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
		return e(Parts.Empty, { Text = t("halloween.shop.closed"), Icon = "Pumpkin" })
	end

	local currency = Events.Currencies[Config.Currency]
	local accent: Color3 = Parts.accent(currency and currency.Color, Theme.Colors.Coral)
	local currencyIcon = if currency then currency.Icon else "Pumpkin"
	local ownership = ShopController.ownership(props.State)
	local offers = HalloweenCore.Offers
	local current = offers[1]
	for _, offer in offers do
		if offer.Key == chosen then
			current = offer
		end
	end
	local have = if type(lights) == "number" then lights else 0
	-- (die Kürbisnacht endet um 0:00 Uhr UTC: der letzte Tag ist der davor)
	local lastDay = os.date(
		"!" .. t("halloween.dateFormat"),
		math.max(0, HalloweenController.endsIn(events) - 1)
	) :: string

	local detailWidth = math.clamp(math.floor(props.Width * 0.31), 262, 340)
	local listWidth = props.Width - detailWidth - GAP
	local compact = props.Height < 400
	local head = if compact then 46 else HEAD
	-- Karten: so breit, dass vier (Handy: drei) nebeneinander passen
	local columns = if listWidth >= 620 then 4 else 3
	local cellWidth = math.floor((listWidth - 26 - (columns - 1) * GAP) / columns)
	local cell = Vector2.new(cellWidth, if compact then 128 else math.floor(cellWidth * 1.2))

	local detail: any = nil
	if current then
		local reward = current.Reward
		local owned = HalloweenCore.owns(ownership, current)
		local slot = RewardView.slot(reward)
		local worn = slot ~= nil and props.State.selected[slot] == reward.Id
		local featured = if reward.Kind == "Capsule" then featuredText(t, language, reward.Id or "") else nil
		detail = e(Parts.RewardDetail, {
			Reward = reward,
			Rim = accent,
			Height = props.Height,
			-- Kapsel: was Besonderes darin steckt (alle Chancen zeigt das Kapsel-Menü vor dem Öffnen)
			Sub = featured or RewardView.kind(reward, t),
			SubWrapped = featured ~= nil,
			Price = tostring(current.Price),
			Currency = currencyIcon,
			PriceColor = accent,
			Owned = owned,
			Enough = have >= current.Price,
			Missing = string.format(t("shop.ui.missing"), tostring(current.Price - have)),
			TooFew = t("halloween.shop.tooFew"),
			Worn = worn,
			Slot = slot,
			Note = t(if current.Repeat then "halloween.shop.repeat" else "halloween.shop.keep"),
			Clock = clock,
			Calm = calm,
			OnBuy = function()
				HalloweenController.buy(current.Key)
			end,
			OnWear = function()
				ShopController.wear(slot :: string, if worn then "" else reward.Id or "")
			end,
		})
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Head = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromOffset(listWidth, head - 4),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
			Fill = e("UIGradient", {
				Color = ColorSequence.new(
					accent:Lerp(Theme.Colors.EnamelDeep, 0.55),
					Theme.Colors.EnamelDeep
				),
			}),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = accent,
				Thickness = 1.5,
				Transparency = 0.45,
			}),
			Lights = e(CurrencyCounter, {
				Currency = Config.Currency,
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			-- sachlich: bis wann das Event läuft und dass die Lichter danach nichts mehr kaufen
			Info = e(Common.Text, {
				Text = string.format(t("halloween.shop.info"), lastDay),
				Font = Theme.Fonts.BodyBold,
				Color = Theme.Colors.Cream,
				TextSize = Theme.TextSize.Tiny,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, -224, 1, 0),
				Position = UDim2.fromOffset(214, 0),
			}),
		}),
		Cards = e(VirtualGrid, {
			Count = #offers,
			Cell = cell,
			Gap = GAP,
			Size = UDim2.new(0, listWidth + 6, 1, -head),
			Position = UDim2.fromOffset(-6, head - 4),
			KeyOf = function(index: number)
				return offers[index].Key
			end,
			Render = function(index: number)
				local offer = offers[index]
				local reward = offer.Reward
				local slot = RewardView.slot(reward)
				return e(Parts.OfferCard, {
					Reward = reward,
					Price = tostring(offer.Price),
					Currency = currencyIcon,
					PriceColor = accent,
					Rim = accent,
					Owned = HalloweenCore.owns(ownership, offer),
					Worn = slot ~= nil and props.State.selected[slot] == reward.Id,
					Active = offer == current,
					Width = cell.X,
					Height = cell.Y,
					AutoSelect = index == 1,
					Calm = calm,
					OnActivated = function()
						setChosen(offer.Key)
					end,
				})
			end,
		}),
		Detail = e(Parts.Panel, {
			Size = UDim2.new(0, detailWidth, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Accent = accent,
		}, { Detail = detail }),
	})
end

return HalloweenTab
