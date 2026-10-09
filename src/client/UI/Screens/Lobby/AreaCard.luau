--!strict
-- Hinweis-Karte, die erscheint, wenn der Spieler einem Lobby-Bereich nahe ist.
-- Kleine Sternwarten-Plakette mit dem Medaillon des Bereichs.
-- Phase 1: alle Bereiche zeigen "Coming soon".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local LobbyAreas = require(ReplicatedStorage.Shared.Config.LobbyAreas)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(script.Parent.Parent.Parent.Parent.Controllers.AudioController)
local Badge = require(script.Parent.Parent.Parent.Components.Badge)
local Label = require(script.Parent.Parent.Parent.Components.Label)
local Medallion = require(script.Parent.Parent.Parent.Components.Medallion)
local Plaque = require(script.Parent.Parent.Parent.Components.Plaque)
local useApp = require(script.Parent.Parent.Parent.Hooks.useApp)
local useMotion = require(script.Parent.Parent.Parent.Hooks.useMotion)

local e = React.createElement

local CARD_WIDTH = 460
local CARD_HEIGHT = 112
local EMBLEM = 76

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

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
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
			Size = UDim2.new(1, -(EMBLEM + Theme.Spacing.L * 3), 1, -Theme.Spacing.M * 2),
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
				Text = t(area.HintKey),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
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
	})
end

return AreaCard
