--!strict
-- Title Screen: Logo, Tagline und die Buttons Spielen / Einstellungen / Credits.
-- Der 3D-Kameraflug läuft dahinter (TitleCameraController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AppStore = require(script.Parent.Parent.Parent.Parent.Stores.AppStore)
local GameFlowController = require(script.Parent.Parent.Parent.Parent.Controllers.GameFlowController)
local Button = require(script.Parent.Parent.Parent.Components.Button)
local Label = require(script.Parent.Parent.Parent.Components.Label)
local Logo = require(script.Parent.Logo)
local useApp = require(script.Parent.Parent.Parent.Hooks.useApp)
local useMotion = require(script.Parent.Parent.Parent.Hooks.useMotion)

local e = React.createElement

local VERSION_TEXT = "Phase 1 · v0.1"

local function TitleScreen()
	local t = useApp.useLocale()
	local phase = useApp.useAppState(function(state)
		return state.phase
	end)
	local modal = useApp.useAppState(function(state)
		return state.modal
	end)
	local reduceMotion = useApp.useSetting("ReduceMotion")
	local mounted = useMotion.useMounted()

	local menuShown = mounted and phase == "Title" and modal == nil
	local menu = useMotion.useAnimatedValue(if menuShown then 1 else 0, Theme.Motion.Slide)
	local logoShown =
		useMotion.useAnimatedValue(if mounted and phase == "Title" then 1 else 0, Theme.Motion.Slide)

	local function open(name: string)
		AppStore:set({ modal = name })
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		LogoGroup = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0.4),
			Position = logoShown:map(function(value: number)
				return UDim2.new(0, 0, 0.06, (1 - value) * -260)
			end),
		}, {
			Logo = e(Logo, {
				Position = UDim2.fromScale(0.5, 0.48),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ReduceMotion = reduceMotion,
			}),
			Tagline = e(Label, {
				Text = t("title.tagline"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.StarPale,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = Theme.Stroke.Medium,
				Size = UDim2.new(1, 0, 0, 34),
				Position = UDim2.new(0.5, 0, 0.48, Theme.TextSize.Logo / 2 + 26),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
		}),

		Menu = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(340, 240),
			Position = menu:map(function(value: number)
				return UDim2.new(0.5, 0, 0.56, (1 - value) * 520)
			end),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, Theme.Spacing.M),
			}),
			Play = e(Button, {
				Text = t("title.play"),
				Icon = "Star",
				Variant = "Primary",
				Size = UDim2.fromOffset(340, 82),
				TextSize = Theme.TextSize.H2,
				LayoutOrder = 1,
				AutoSelect = menuShown,
				Sound = "Sparkle",
				OnActivated = GameFlowController.beginTransition,
			}),
			Settings = e(Button, {
				Text = t("title.settings"),
				Icon = "Gear",
				Variant = "Secondary",
				Size = UDim2.fromOffset(300, 64),
				LayoutOrder = 2,
				Sound = "Open",
				OnActivated = function()
					open("Settings")
				end,
			}),
			Credits = e(Button, {
				Text = t("title.credits"),
				Icon = "Sparkle",
				Variant = "Secondary",
				Size = UDim2.fromOffset(300, 64),
				LayoutOrder = 3,
				Sound = "Open",
				OnActivated = function()
					open("Credits")
				end,
			}),
		}),

		Version = e(Label, {
			Text = VERSION_TEXT,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.TextMuted,
			TextTransparency = logoShown:map(function(value: number)
				return 1 - value * 0.6
			end),
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(240, 24),
			Position = UDim2.new(1, -Theme.Spacing.L, 1, -Theme.Spacing.M),
			AnchorPoint = Vector2.new(1, 1),
		}),
	})
end

return TitleScreen
