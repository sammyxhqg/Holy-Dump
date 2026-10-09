--!strict
-- Kleines Pill-Label, z. B. "Bald verfügbar".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Label = require(script.Parent.Label)

local e = React.createElement

export type Props = {
	Text: string,
	Color: Color3?,
	TextColor: Color3?,
	TextSize: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
}

local function Badge(props: Props)
	local color = props.Color or Theme.Colors.Star
	return e("Frame", {
		BackgroundColor3 = color,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, (props.TextSize or Theme.TextSize.Small) + 14),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Medium }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, Theme.Spacing.M),
			PaddingRight = UDim.new(0, Theme.Spacing.M),
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = props.TextSize or Theme.TextSize.Small,
			TextColor3 = props.TextColor or Theme.Colors.TextDark,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
end

return Badge
