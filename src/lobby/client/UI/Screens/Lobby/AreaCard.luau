--!strict
-- Hinweis-Karte, die erscheint, wenn der Spieler einem Lobby-Bereich nahe ist.
-- Kleine Sternwarten-Plakette mit dem Medaillon des Bereichs.
-- Offene Bereiche bekommen einen "Betreten"-Button (E / Controller X).
-- Bereiche, die der Spieler noch nicht kennt (Config.Unlocks), zeigen stattdessen freundlich,
-- wann sie aufgehen ("Kommt nach Level 1-3"). Steht der Spieler in der Runde mit Pip am
-- Ziel eines Schritts mit eigenem Knopf, weicht die Karte der Karte der Runde (GuideCard).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local LobbyAreas = require(ReplicatedStorage.Shared.Config.LobbyAreas)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local AreaController = require(script.Parent.Parent.Parent.Parent.Controllers.AreaController)
local Badge = require(ReplicatedStorage.Shared.UI.Components.Badge)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Medallion = require(ReplicatedStorage.Shared.UI.Components.Medallion)
local OnboardingController = require(script.Parent.Parent.Parent.Parent.Controllers.OnboardingController)
local Plaque = require(ReplicatedStorage.Shared.UI.Components.Plaque)
local TourCore = require(ReplicatedStorage.Shared.Gameplay.TourCore)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

local Gamepad = require(ReplicatedStorage.Shared.Client.Gamepad)

local e = React.createElement

local CARD_WIDTH = 460
local OPEN_CARD_WIDTH = 560
local ENTER_WIDTH = 150
local CARD_HEIGHT = 112
local EMBLEM = 76

local function AreaCard()
	local t = useApp.useLocale()
	local areaId = useApp.useAppState(function(state)
		return state.nearbyArea
	end)
	local input = useApp.useAppState(function(state)
		return state.input
	end)

	local lastId = React.useRef(nil :: string?)
	if areaId then
		lastId.current = areaId
	end
	-- Hinter offenen Menüs und dem Ladebildschirm ausblenden
	local covered = useApp.useAppState(function(state)
		return state.modal ~= nil or state.travel ~= nil
	end)
	-- Einstieg: was der Spieler schon kennt und wo die Runde mit Pip gerade steht
	local onboarding: OnboardingController.State = useStore(
		OnboardingController.Store,
		function(state: OnboardingController.State)
			return state
		end
	)
	local step = TourCore.step(onboarding.tour)
	local guided = step ~= nil
		and areaId ~= nil
		and step.ActionKey ~= nil
		and step.Area == areaId
		and onboarding.near
		and not onboarding.quiet
	local progress =
		useMotion.useAnimatedValue(if areaId and not covered and not guided then 1 else 0, Theme.Motion.Pop)

	React.useEffect(function()
		if areaId then
			AudioController.play("Notice")
		end
	end, { areaId })

	local area = lastId.current and LobbyAreas.ById[lastId.current]
	if not area then
		return nil
	end
	local accent = (Theme.Colors :: any)[area.Accent] or Theme.Colors.Star
	-- noch gesperrt: kein "Betreten", stattdessen der Hinweis, wann es so weit ist
	local unlocked = OnboardingController.areaOpen(onboarding, area.Id)
	local lockKey: string?, lockName: string? = nil, nil
	if not unlocked then
		lockKey, lockName = OnboardingController.areaHint(area.Id)
	end
	local hint = if lockKey then (string.gsub(t(lockKey), "{name}", lockName or "")) else t(area.HintKey)
	local open = area.Status == "Open" and area.Opens ~= nil and unlocked
	local width = if open then OPEN_CARD_WIDTH else CARD_WIDTH
	local keyHint = if input == "Keyboard"
		then "E"
		elseif input == "Gamepad" then Gamepad.name(Enum.KeyCode.ButtonX)
		else nil

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, CARD_HEIGHT),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL + (1 - value) * (CARD_HEIGHT + 60))
		end),
		AnchorPoint = Vector2.new(0.5, 1),
	}, {
		Scale = e("UIScale", {
			Scale = progress:map(function(value: number)
				return 0.9 + value * 0.1
			end),
		}),
		Plaque = e(Plaque, { Radius = Theme.Radius.L }),

		Emblem = e(Medallion, {
			Icon = area.Icon,
			Accent = accent,
			Size = EMBLEM,
			Position = UDim2.new(0, Theme.Spacing.L, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),

		Texts = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(
				1,
				-(EMBLEM + Theme.Spacing.L * 3 + (if open then ENTER_WIDTH + Theme.Spacing.M else 0)),
				1,
				-Theme.Spacing.M * 2
			),
			Position = UDim2.new(0, EMBLEM + Theme.Spacing.L * 2, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 2),
			}),
			Name = e(Label, {
				Text = t(area.NameKey),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Brass,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, 30),
				LayoutOrder = 1,
			}),
			Hint = e(Label, {
				Text = hint,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = if unlocked then Theme.Colors.Cream else Theme.Colors.StarPale,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 22),
				LayoutOrder = 2,
			}),
			Soon = area.Status == "ComingSoon" and e(Badge, {
				Text = t("common.comingSoon"),
				TextSize = 14,
				LayoutOrder = 3,
			}),
		}),

		Enter = open and e(Button, {
			Text = t("area.enter"),
			Variant = "Primary",
			Size = UDim2.fromOffset(ENTER_WIDTH, 56),
			TextSize = Theme.TextSize.Small,
			Position = UDim2.new(1, -Theme.Spacing.L, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Sound = "Open",
			OnActivated = AreaController.enter,
		}),
		Key = open and keyHint and e(Badge, {
			Text = keyHint,
			TextSize = 13,
			Position = UDim2.new(1, -Theme.Spacing.L + 6, 0.5, -34),
			AnchorPoint = Vector2.new(1, 0.5),
		}),
	})
end

return AreaCard
