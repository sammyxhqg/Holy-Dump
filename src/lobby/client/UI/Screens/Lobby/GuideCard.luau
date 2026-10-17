--!strict
-- Karte unten in der Mitte des Lobby-HUD für den Einstieg (OnboardingController):
--   * Runde mit Pip: der Satz zum laufenden Schritt, Punkte für den Fortschritt, immer
--     "Überspringen" – und am Ziel ein Knopf, der die Sache gleich erledigt (Kapsel öffnen)
--   * Vorstellungs-Karte einer neuen Funktion: Symbol, ein Satz, "Zeig mir" / "Später"
-- Steht schon die Bereichs-Karte da (AreaCard), rückt diese Karte darüber. Hinter offenen
-- Menüs, beim Reisen und solange die Runde ruht (Raid, Himmelsinsel), ist sie weg.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Onboarding = require(Shared.Config.Onboarding)
local Theme = require(Shared.Theme)
local TourCore = require(Shared.Gameplay.TourCore)
local Unlocks = require(Shared.Config.Unlocks)

local Button = require(Shared.UI.Components.Button)
local Label = require(Shared.UI.Components.Label)
local Medallion = require(Shared.UI.Components.Medallion)
local OnboardingController = require(script.Parent.Parent.Parent.Parent.Controllers.OnboardingController)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

local WIDTH = 520
local MIN_WIDTH = 480
local TOUR_HEIGHT = 134
local UNLOCK_HEIGHT = 156
local PADDING = 16
local BUTTON_HEIGHT = 46
-- Höhe der Bereichs-Karte samt Abstand: so weit rückt diese Karte nach oben
local AREA_LIFT = 112 + Theme.Spacing.M
-- flache Bildschirme (Handy): schmaler, damit die Karte neben der Event-Anzeige Platz hat
local SHORT_CANVAS = 600
local SIDE_RESERVE = 355

export type Props = {
	Width: number, -- Größe der HUD-Canvas in Referenz-Pixeln
	Height: number,
}

-- Rahmen: gleitet von unten herein, rückt über die Bereichs-Karte
local function Shell(props: { Visible: boolean, Width: number, Height: number, Lift: number, children: any })
	local mounted = useMotion.useMounted()
	local progress = useMotion.useAnimatedValue(if props.Visible and mounted then 1 else 0, Theme.Motion.Pop)
	local lift = useMotion.useAnimatedValue(props.Lift, Theme.Motion.Smooth)
	local render = useMotion.useDelayedUnmount(props.Visible, Theme.Motion.Pop.Time)
	if not render then
		return nil
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Width, props.Height),
		Position = React.joinBindings({ progress = progress, lift = lift }):map(function(value)
			local hidden = (1 - value.progress) * (props.Height + value.lift + 80)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL - value.lift + hidden)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = 3,
	}, {
		Scale = e("UIScale", {
			Scale = progress:map(function(value: number)
				return 0.9 + value * 0.1
			end),
		}),
		Plaque = e(Plaque, { Radius = Theme.Radius.L }),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -PADDING * 2, 1, -PADDING * 2),
			Position = UDim2.fromOffset(PADDING, PADDING),
		}, props.children),
	})
end

-- Punkte: wie weit die Runde ist
local function Steps(props: { Current: number })
	local dots: { [string]: any } = {}
	for index = 1, #Onboarding.Steps do
		dots["Dot" .. index] = e("Frame", {
			BackgroundColor3 = if index <= props.Current then Theme.Colors.Brass else Theme.Colors.NightLift,
			Size = UDim2.fromOffset(if index == props.Current then 22 else 12, 12),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(120, 12),
		Position = UDim2.new(0, 0, 1, -BUTTON_HEIGHT / 2),
		AnchorPoint = Vector2.new(0, 0.5),
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
		}),
		Dots = e(React.Fragment, nil, dots),
	})
end

-- Knöpfe unten rechts
local function Actions(props: { children: any })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -130, 0, BUTTON_HEIGHT),
		Position = UDim2.fromScale(1, 1),
		AnchorPoint = Vector2.new(1, 1),
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, Theme.Spacing.S),
		}),
		Buttons = e(React.Fragment, nil, props.children),
	})
end

local function GuideCard(props: Props)
	local t = useApp.useLocale()
	local onboarding: OnboardingController.State = useStore(
		OnboardingController.Store,
		function(state: OnboardingController.State)
			return state
		end
	)
	local covered = useApp.useAppState(function(state)
		return state.modal ~= nil or state.travel ~= nil
	end)
	local nearby = useApp.useAppState(function(state)
		return state.nearbyArea
	end)

	local step = TourCore.step(onboarding.tour)
	local cardDef = if onboarding.card then Unlocks.ById[onboarding.card] else nil
	local calm = not onboarding.quiet and not covered
	local tourVisible = step ~= nil and calm
	local unlockVisible = step == nil and cardDef ~= nil and calm

	-- zuletzt Gezeigtes merken, damit die Karte beim Ausblenden ihren Inhalt behält
	local lastStep = React.useRef(nil :: Onboarding.Step?)
	local lastIndex = React.useRef(1)
	local lastNear = React.useRef(false)
	if step then
		lastStep.current = step
		lastIndex.current = onboarding.tour
		lastNear.current = onboarding.near
	end
	local lastCard = React.useRef(nil :: Unlocks.UnlockDef?)
	if cardDef then
		lastCard.current = cardDef
	end

	local width = WIDTH
	if props.Height < SHORT_CANVAS then
		width = math.clamp(props.Width - SIDE_RESERVE * 2, MIN_WIDTH, WIDTH)
	end
	-- am Ziel eines Schritts mit eigenem Knopf weicht die Bereichs-Karte (siehe AreaCard)
	local shownStep = lastStep.current
	local near = lastNear.current
	local ownsArea = shownStep ~= nil and near and shownStep.ActionKey ~= nil and tourVisible
	local lift = if nearby ~= nil and not ownsArea then AREA_LIFT else 0

	local shownCard = lastCard.current
	local accent = if shownCard
		then (Theme.Colors :: any)[shownCard.Accent] or Theme.Colors.Star
		else Theme.Colors.Star

	return e(React.Fragment, nil, {
		Tour = e(Shell, {
			Visible = tourVisible,
			Width = width,
			Height = TOUR_HEIGHT,
			Lift = lift,
		}, {
			Pip = e(Medallion, {
				Icon = "Sparkle",
				Accent = Theme.Colors.Star,
				Size = 48,
			}),
			Text = shownStep and e(Label, {
				Text = t(if near and shownStep.NearKey then shownStep.NearKey else shownStep.TextKey),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, -(48 + Theme.Spacing.M), 0, 48),
				Position = UDim2.fromOffset(48 + Theme.Spacing.M, 0),
			}),
			Steps = e(Steps, { Current = lastIndex.current }),
			Actions = e(Actions, nil, {
				Act = shownStep and near and shownStep.ActionKey and e(Button, {
					Text = t(shownStep.ActionKey),
					Variant = "Primary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(170, BUTTON_HEIGHT),
					LayoutOrder = 1,
					Sound = "Sparkle",
					OnActivated = OnboardingController.act,
				}),
				Skip = e(Button, {
					Text = t("tour.skip"),
					Variant = "Secondary",
					TextSize = Theme.TextSize.Tiny + 1,
					Size = UDim2.fromOffset(140, BUTTON_HEIGHT - 4),
					LayoutOrder = 2,
					Sound = "Close",
					OnActivated = OnboardingController.skipTour,
				}),
			}),
		}),

		Unlock = e(Shell, {
			Visible = unlockVisible,
			Width = width,
			Height = UNLOCK_HEIGHT,
			Lift = lift,
		}, {
			Emblem = shownCard and e(Medallion, {
				Icon = shownCard.Icon,
				Accent = accent,
				Size = 64,
			}),
			Title = shownCard and e(Label, {
				Text = (string.gsub(t("unlock.new"), "{name}", t(shownCard.NameKey))),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Brass,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -(64 + Theme.Spacing.M), 0, 28),
				Position = UDim2.fromOffset(64 + Theme.Spacing.M, 0),
			}),
			Text = shownCard and shownCard.TextKey and e(Label, {
				Text = t(shownCard.TextKey),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				YAlignment = Enum.TextYAlignment.Top,
				Wrapped = true,
				Size = UDim2.new(1, -(64 + Theme.Spacing.M), 0, 44),
				Position = UDim2.fromOffset(64 + Theme.Spacing.M, 30),
			}),
			Actions = e(Actions, nil, {
				Show = e(Button, {
					Text = t("unlock.show"),
					Variant = "Primary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(170, BUTTON_HEIGHT),
					LayoutOrder = 1,
					Sound = "Open",
					OnActivated = function()
						OnboardingController.dismissCard(true)
					end,
				}),
				Later = e(Button, {
					Text = t("unlock.later"),
					Variant = "Secondary",
					TextSize = Theme.TextSize.Tiny + 1,
					Size = UDim2.fromOffset(130, BUTTON_HEIGHT - 4),
					LayoutOrder = 2,
					Sound = "Close",
					OnActivated = function()
						OnboardingController.dismissCard(false)
					end,
				}),
			}),
		}),
	})
end

return GuideCard
