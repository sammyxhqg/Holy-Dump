--!strict
-- Eine Belohnung als kleine Pille: Symbol und Text ("250 Sternenstaub", "2x Wiesenkapsel").
-- Überall gleich, wo Belohnungen gezeigt werden (Kalender, Aufgaben, Erfolge, Sternenpass, Shop).
--   Reward   Shared.Gameplay.RewardCore.Reward
--   Dim      schon abgeholt oder noch gesperrt: blasser
--   Compact  nur Symbol und Menge (für enge Raster wie die Pass-Leiste)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local RewardCore = require(ReplicatedStorage.Shared.Gameplay.RewardCore)

local Icon = require(ReplicatedStorage.Shared.UI.Components.Icon)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local RewardView = require(ReplicatedStorage.Shared.UI.Components.RewardView)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

local HEIGHT = 34

export type Props = {
	Reward: RewardCore.Reward,
	Dim: boolean?,
	Compact: boolean?,
	LayoutOrder: number?,
}

local function RewardChip(props: Props)
	local t = useApp.useLocale()
	local reward = props.Reward
	local fade = if props.Dim then 0.5 else 0
	local text = if props.Compact
		then (if RewardCore.amount(reward) > 1 then tostring(RewardCore.amount(reward)) else "")
		else RewardCore.text(reward, t)

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.2 + fade * 0.6,
		Size = UDim2.fromOffset(0, HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, if text == "" then 6 else Theme.Spacing.M),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Symbol = e(Icon, {
			Name = RewardView.icon(reward),
			Size = UDim2.fromOffset(HEIGHT - 4, HEIGHT - 4),
			Transparency = fade,
			LayoutOrder = 1,
		}),
		Text = text ~= "" and e(Label, {
			Text = text,
			Font = Theme.Fonts.Heavy,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			TextTransparency = fade,
			XAlignment = Enum.TextXAlignment.Left,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, HEIGHT),
			LayoutOrder = 2,
		}),
	})
end

return RewardChip
