--!strict
-- Hinweis-Karte, die erscheint, wenn der Spieler einem Lobby-Bereich nahe ist.
-- Phase 1: alle Bereiche zeigen "Bald verfügbar".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local LobbyAreas = require(ReplicatedStorage.Shared.Config.LobbyAreas)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(script.Parent.Parent.Parent.Parent.Controllers.AudioController)
local Badge = require(script.Parent.Parent.Parent.Components.Badge)
local Icon = require(script.Parent.Parent.Parent.Components.Icon)
local Label = require(script.Parent.Parent.Parent.Components.Label)
local useApp = require(script.Parent.Parent.Parent.Hooks.useApp)
local useMotion = require(script.Parent.Parent.Parent.Hooks.useMotion)

local e = React.createElement

local CARD_WIDTH = 460
local CARD_HEIGHT = 112

local function AreaCard()
	local t = useApp.useLocale()
	local areaId = useApp.useAppState(function(state)
		return state.nearbyArea
	end)

	local lastId = React.useRef(nil :: string?)
	if areaId then
		lastId.current = areaId
	end
	local progress = useMotion.useAnimatedValue(if areaId then 1 else 0, Theme.Motion.Pop)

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
	local soon = area.Status == "ComingSoon"

	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL + (1 - value) * (CARD_HEIGHT + 80))
		end),
		AnchorPoint = Vector2.new(0.5, 1),
	}, {
		Scale = e("UIScale", {
			Scale = progress:map(function(value: number)
				return 0.85 + value * 0.15
			end),
		}),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
		Gradient = e("UIGradient", { Color = Theme.Gradients.Panel, Rotation = 90 }),
		Stroke = e("UIStroke", { Color = accent, Thickness = Theme.Stroke.Thick }),

		Emblem = e("Frame", {
			BackgroundColor3 = accent,
			Size = UDim2.fromOffset(84, 84),
			Position = UDim2.new(0, Theme.Spacing.M, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gradient = e("UIGradient", {
				Color = Theme.sequence(accent:Lerp(Theme.Colors.StarWhite, 0.4), accent),
				Rotation = 90,
			}),
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Medium }),
			Icon = e(Icon, {
				Name = area.Icon,
				Size = UDim2.fromScale(0.62, 0.62),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),

		Texts = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(84 + Theme.Spacing.M * 3), 1, -Theme.Spacing.M * 2),
			Position = UDim2.new(0, 84 + Theme.Spacing.M * 2, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 4),
			}),
			Name = e(Label, {
				Text = t(area.NameKey),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = Theme.Stroke.Thin,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, 30),
				LayoutOrder = 1,
			}),
			Hint = e(Label, {
				Text = t(area.HintKey),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 22),
				LayoutOrder = 2,
			}),
			Soon = soon and e(Badge, {
				Text = "🔒 " .. t("common.comingSoon"),
				Color = Theme.Colors.Star,
				TextSize = Theme.TextSize.Tiny,
				LayoutOrder = 3,
			}),
		}),
	})
end

return AreaCard
