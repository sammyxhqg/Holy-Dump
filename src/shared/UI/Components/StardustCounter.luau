--!strict
-- Sternenstaub-Anzeige. Liest das Spieler-Attribut "Stardust" (Server) und
-- zählt Änderungen weich hoch. Flache, dunkle Pille mit Gold-Stern.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(ReplicatedStorage.Shared.UI.Components.Icon)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useWorld = require(ReplicatedStorage.Shared.UI.Hooks.useWorld)

local e = React.createElement

local HEIGHT = 52

local function formatNumber(language: string, value: number): string
	local text = tostring(math.floor(value + 0.5))
	local separator = if language == "de" then "." else ","
	local formatted = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1" .. separator)))
	return (string.gsub(formatted, "^[%.,]", ""))
end

-- Value: fester Wert (z. B. im Level gesammelt); ohne Value -> Spieler-Attribut
local function StardustCounter(props: { LayoutOrder: number?, Value: number? })
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local attribute = useWorld.usePlayerAttribute("Stardust", 0)
	local stardust = if props.Value ~= nil then props.Value else attribute
	local shown = useMotion.useAnimatedValue(stardust, Theme.Motion.Gentle)

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(0, HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, Theme.Spacing.L),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, Theme.Spacing.S),
		}),
		Star = e(Icon, {
			Name = "Stardust",
			Size = UDim2.fromOffset(HEIGHT - 14, HEIGHT - 14),
			LayoutOrder = 1,
		}),
		Texts = e("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}, {
			Caption = e(Label, {
				Text = string.upper(t("hud.stardust")),
				Font = Theme.Fonts.Heavy,
				TextSize = 12,
				TextColor3 = Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Left,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 14),
				Position = UDim2.fromOffset(0, 7),
			}),
			Value = e(Label, {
				Text = shown:map(function(value: number)
					return formatNumber(language, value)
				end),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				XAlignment = Enum.TextXAlignment.Left,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 26),
				Position = UDim2.fromOffset(0, 20),
			}),
		}),
	})
end

return StardustCounter
