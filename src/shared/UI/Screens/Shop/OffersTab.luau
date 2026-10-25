--!strict
-- Reiter "Angebote": wechselnde Kosmetik für Sternenstaub. Oben die Angebote des Tages, darunter
-- die der Woche (größere Karten), jeweils mit der echten Restzeit bis zum Wechsel. Der Rahmen
-- jeder Karte zeigt in den Farben der Seltenheiten, wie groß ein Stück ist. Rechts die große
-- Ansicht mit drehender Vorschau – erst dort steht der Kauf-Knopf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local ShopCore = require(Shared.Gameplay.ShopCore)
local Theme = require(Shared.Theme)

local RewardView = require(Shared.UI.Components.RewardView)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useWorld = require(Shared.UI.Hooks.useWorld)

local ShopController = require(Shared.Client.Controllers.ShopController)
local Parts = require(script.Parent.ShopParts)

local e = React.createElement

local GAP = 12

export type Props = {
	State: ShopController.State,
	Width: number,
	Height: number,
}

local function OffersTab(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local calm = Parts.useCalm()
	local clock = useMotion.useClock(not calm)
	local now = Parts.useServerClock(true)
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

	-- Breite der Ansicht rechts und Höhe der Kartenreihen (flache Bildschirme: flachere Karten)
	local detailWidth = math.clamp(math.floor(props.Width * 0.31), 262, 340)
	local listWidth = props.Width - detailWidth - GAP
	local head = if props.Height < 360 then 28 else 34
	local rowHeight = math.floor((props.Height - 2 * head - GAP) / 2)

	local function row(
		title: string,
		ends: number,
		offers: { ShopCore.Offer },
		y: number,
		first: boolean,
		maxWidth: number
	)
		local count = math.max(1, #offers)
		local cardWidth = math.min(maxWidth, math.floor((listWidth - 8 - (count - 1) * GAP) / count))
		local cards: { [string]: any } = {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 4) }),
		}
		for index, offer in offers do
			local reward = offer.Reward
			local slot = RewardView.slot(reward)
			cards[offer.Key] = e(Parts.OfferCard, {
				Reward = reward,
				Price = Parts.thousands(offer.Price, language),
				Currency = "Stardust",
				Rim = Parts.tierColor(offer.Price),
				Owned = ShopCore.owns(ownership, reward),
				Worn = slot ~= nil and props.State.selected[slot] == reward.Id,
				Active = offer == current,
				Width = cardWidth,
				Height = rowHeight - 4,
				LayoutOrder = index,
				AutoSelect = first and index == 1,
				Calm = calm,
				OnActivated = function()
					setChosen(offer.Key)
				end,
			})
		end
		return e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(listWidth, head + rowHeight),
			Position = UDim2.fromOffset(0, y),
		}, {
			Title = e(Parts.Section, {
				Title = title,
				Height = head - 4,
				-- echte Restzeit bis zum Wechsel (UTC-Tag bzw. -Woche), ohne Sekunden
				Right = e(Parts.Chip, {
					Text = string.format(t("shop.offers.next"), Parts.leftText(t, ends - now)),
					Icon = "Timer",
				}),
			}),
			Cards = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, rowHeight),
				Position = UDim2.fromOffset(0, head),
			}, cards),
		})
	end

	local detail: any = nil
	if current then
		local reward = current.Reward
		local owned = ShopCore.owns(ownership, reward)
		local slot = RewardView.slot(reward)
		local worn = slot ~= nil and props.State.selected[slot] == reward.Id
		local have = if type(stardust) == "number" then stardust else 0
		local enough = have >= current.Price
		detail = e(Parts.RewardDetail, {
			Reward = reward,
			Rim = Parts.tierColor(current.Price),
			Height = props.Height,
			Sub = RewardView.kind(reward, t),
			Price = Parts.thousands(current.Price, language),
			Currency = "Stardust",
			PriceColor = Theme.Colors.Star,
			Owned = owned,
			Enough = enough,
			Missing = string.format(t("shop.ui.missing"), Parts.thousands(current.Price - have, language)),
			TooFew = t("shop.tooFew"),
			Worn = worn,
			Slot = slot,
			Clock = clock,
			Calm = calm,
			OnBuy = function()
				ShopController.buy(current.Key)
			end,
			OnWear = function()
				ShopController.wear(slot :: string, if worn then "" else reward.Id or "")
			end,
		})
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Daily = row(t("shop.offers.daily"), rotation.DailyEnds, rotation.Daily, 0, true, 200),
		Weekly = row(
			t("shop.offers.weekly"),
			rotation.WeeklyEnds,
			rotation.Weekly,
			head + rowHeight + GAP,
			false,
			260
		),
		Detail = e(Parts.Panel, {
			Size = UDim2.new(0, detailWidth, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Accent = if current then RewardView.color(current.Reward) else Theme.Colors.Brass,
		}, { Detail = detail }),
	})
end

return OffersTab
