--!strict
-- Sternenstaub-Anzeige. Liest das Spieler-Attribut "Stardust" (Server) und
-- zählt Änderungen weich hoch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Parent.Parent.Components.Icon)
local Label = require(script.Parent.Parent.Parent.Components.Label)
local useApp = require(script.Parent.Parent.Parent.Hooks.useApp)
local useMotion = require(script.Parent.Parent.Parent.Hooks.useMotion)
local useWorld = require(script.Parent.Parent.Parent.Hooks.useWorld)

local e = React.createElement

local function formatNumber(value: number): string
	local text = tostring(math.floor(value + 0.5))
	-- Tausenderpunkte: 12500 -> 12.500
	local formatted = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1.")))
	return (string.gsub(formatted, "^%.", ""))
end

local function StardustCounter(props: { LayoutOrder: number? })
	local t = useApp.useLocale()
	local stardust = useWorld.usePlayerAttribute("Stardust", 0)
	local shown = useMotion.useAnimatedValue(stardust, Theme.Motion.Gentle)

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(0, Theme.Size.HudPillHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Stroke = e("UIStroke", { Color = Theme.Colors.Star, Thickness = Theme.Stroke.Medium }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, Theme.Spacing.L),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, Theme.Spacing.S),
		}),
		Coin = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromOffset(Theme.Size.HudPillHeight - 12, Theme.Size.HudPillHeight - 12),
			LayoutOrder = 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gradient = e("UIGradient", { Color = Theme.Gradients.Gold, Rotation = 90 }),
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Thin }),
			Icon = e(Icon, {
				Name = "Stardust",
				Color = Theme.Colors.StarWarm,
				Size = UDim2.fromScale(0.72, 0.72),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Texts = e("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}, {
			Caption = e(Label, {
				Text = t("hud.stardust"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Left,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.new(0, 0, 0, 18),
				Position = UDim2.fromOffset(0, 5),
			}),
			Value = e(Label, {
				Text = shown:map(formatNumber),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.StarPale,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = Theme.Stroke.Thin,
				XAlignment = Enum.TextXAlignment.Left,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.new(0, 0, 0, 30),
				Position = UDim2.fromOffset(0, 22),
			}),
		}),
	})
end

return StardustCounter
