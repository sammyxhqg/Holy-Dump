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
local useViewport = require(script.Parent.Parent.Parent.Hooks.useViewport)

local e = React.createElement

local VERSION_TEXT = "Phase 1 · v0.1"
-- Unterhalb dieser Canvas-Höhe (Referenz-Pixel) wird das kompakte Layout genutzt
local COMPACT_HEIGHT = 600

type LayoutSpec = {
	LogoSize: number,
	LogoY: number,
	Tagline: number,
	MenuY: number,
	Play: Vector2,
	Button: Vector2,
	Gap: number,
}

local REGULAR: LayoutSpec = {
	LogoSize = Theme.TextSize.Logo,
	LogoY = 0.06,
	Tagline = Theme.TextSize.H3,
	MenuY = 0.56,
	Play = Vector2.new(340, 82),
	Button = Vector2.new(300, 64),
	Gap = Theme.Spacing.M,
}

-- Kleine Handys im Querformat: Topbar + Safe Area lassen wenig Höhe übrig
local COMPACT: LayoutSpec = {
	LogoSize = 96,
	LogoY = 0.0,
	Tagline = Theme.TextSize.Body,
	MenuY = 0.5,
	Play = Vector2.new(300, 68),
	Button = Vector2.new(260, 54),
	Gap = Theme.Spacing.S,
}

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
	local scale = useViewport.useUIScale()
	local height, setHeight = React.useState(720)
	local layout = if height < COMPACT_HEIGHT then COMPACT else REGULAR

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
		-- Tatsächlich verfügbare Höhe (nach Topbar/Safe Area) in Referenz-Pixeln
		[React.Change.AbsoluteSize] = function(frame: Frame)
			setHeight(frame.AbsoluteSize.Y / scale)
		end,
	}, {
		LogoGroup = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0.4),
			Position = logoShown:map(function(value: number)
				return UDim2.new(0, 0, layout.LogoY, (1 - value) * -260)
			end),
		}, {
			Logo = e(Logo, {
				TextSize = layout.LogoSize,
				Position = UDim2.fromScale(0.5, 0.48),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ReduceMotion = reduceMotion,
			}),
			Tagline = e(Label, {
				Text = t("title.tagline"),
				Font = Theme.Fonts.Display,
				TextSize = layout.Tagline,
				TextColor3 = Theme.Colors.StarPale,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = Theme.Stroke.Medium,
				Size = UDim2.new(1, 0, 0, 34),
				Position = UDim2.new(0.5, 0, 0.48, layout.LogoSize / 2 + layout.Gap * 1.5),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
		}),

		Menu = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(layout.Play.X, 240),
			Position = menu:map(function(value: number)
				return UDim2.new(0.5, 0, layout.MenuY, (1 - value) * 520)
			end),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, layout.Gap),
			}),
			Play = e(Button, {
				Text = t("title.play"),
				Icon = "Star",
				Variant = "Primary",
				Size = UDim2.fromOffset(layout.Play.X, layout.Play.Y),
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
				Size = UDim2.fromOffset(layout.Button.X, layout.Button.Y),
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
				Size = UDim2.fromOffset(layout.Button.X, layout.Button.Y),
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
