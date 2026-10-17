--!strict
-- Kleine Bausteine des Logbuchs (tägliche Belohnung, Aufgaben, Erfolge, Codes):
-- Fortschrittsbalken, eine Reihe Belohnungen, Reiter mit Zähler, Zeit bis zum Wechsel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local RewardChip = require(Shared.UI.Components.RewardChip)
local useMotion = require(Shared.UI.Hooks.useMotion)

local e = React.createElement

local LiveParts = {}

-- Fortschrittsbalken: füllt sich weich bis Value / Goal
function LiveParts.Bar(props: {
	Value: number,
	Goal: number,
	Color: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
})
	local share = if props.Goal > 0 then math.clamp(props.Value / props.Goal, 0, 1) else 0
	local fill = useMotion.useAnimatedValue(share, Theme.Motion.Smooth)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		Size = props.Size or UDim2.new(1, 0, 0, 10),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Fill = e("Frame", {
			BackgroundColor3 = props.Color or Theme.Colors.Star,
			BorderSizePixel = 0,
			Visible = share > 0,
			Size = fill:map(function(value: number)
				return UDim2.fromScale(math.clamp(value, 0.03, 1), 1)
			end),
		}, { Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }) }),
	})
end

-- Belohnungen nebeneinander (Compact: nur Symbol und Menge)
function LiveParts.RewardRow(
	props: {
		Rewards: { RewardCore.Reward },
		Compact: boolean?,
		Dim: boolean?,
		Align: Enum.HorizontalAlignment?,
		Vertical: boolean?, -- untereinander statt nebeneinander
		Size: UDim2?,
		Position: UDim2?,
		AnchorPoint: Vector2?,
		LayoutOrder: number?,
	}
)
	local chips: { [string]: any } = {}
	for index, reward in props.Rewards do
		chips["Reward" .. index] = e(RewardChip, {
			Reward = reward,
			Compact = props.Compact,
			Dim = props.Dim,
			LayoutOrder = index,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, 34),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = if props.Vertical
				then Enum.FillDirection.Vertical
				else Enum.FillDirection.Horizontal,
			HorizontalAlignment = props.Align or Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Chips = e(React.Fragment, nil, chips),
	})
end

-- Reiter mit kleinem Zähler: so viel wartet dort aufs Abholen. Icon ragt links über den Rand.
function LiveParts.Tab(props: {
	Text: string,
	Icon: string?,
	Active: boolean,
	Count: number,
	Color: Color3,
	Width: number,
	LayoutOrder: number,
	AutoSelect: boolean?,
	OnActivated: () -> (),
})
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Width, 38),
		LayoutOrder = props.LayoutOrder,
	}, {
		Chip = e(Common.Chip, {
			Text = props.Text,
			Active = props.Active,
			Color = props.Color,
			Width = props.Width,
			AutoSelect = props.AutoSelect,
			OnActivated = props.OnActivated,
		}),
		Symbol = props.Icon and e(Icon, {
			Name = props.Icon,
			Size = UDim2.fromOffset(40, 40),
			Position = UDim2.new(0, -8, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Transparency = if props.Active then 0 else 0.15,
			ZIndex = 2,
		}),
		Dot = props.Count > 0 and e("Frame", {
			BackgroundColor3 = Theme.Colors.Danger,
			Size = UDim2.fromOffset(22, 22),
			Position = UDim2.new(1, 4, 0, -6),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 3,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.EnamelDeep, Thickness = 2 }),
			Text = e(Label, {
				Text = tostring(math.min(props.Count, 99)),
				Font = Theme.Fonts.Heavy,
				TextSize = 13,
				TextColor3 = Theme.Colors.StarWhite,
				ZIndex = 3,
			}),
		}),
	})
end

-- Zeit bis zu einem Wechsel in Worten: "neu in 5 Std." (keine tickende Uhr)
function LiveParts.resetText(t: (key: string) -> string, seconds: number): string
	local left = math.max(0, seconds)
	if left >= 2 * 86400 then
		local days = math.floor(left / 86400)
		return string.format(t(Locale.countKey("live.reset.days", days)), days)
	elseif left >= 3600 then
		return string.format(t("live.reset.hours"), math.ceil(left / 3600))
	end
	return string.format(t("live.reset.minutes"), math.max(1, math.ceil(left / 60)))
end

-- Hebt ein Feld hervor, wenn dort etwas abzuholen ist
function LiveParts.rowColors(ready: boolean, claimed: boolean): (Color3, number)
	if ready then
		return Theme.Colors.Enamel, 0
	elseif claimed then
		return Theme.Colors.EnamelDeep, 0.6
	end
	return Theme.Colors.EnamelDeep, 0.25
end

return LiveParts
