--!strict
-- Kleines Messing-Schild, z. B. "Coming soon".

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
	local size = props.TextSize or Theme.TextSize.Small
	return e("Frame", {
		BackgroundColor3 = props.Color or Theme.Colors.Brass,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size + 12),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, Theme.Spacing.M),
			PaddingRight = UDim.new(0, Theme.Spacing.M),
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = size,
			TextColor3 = props.TextColor or Theme.Colors.TextDark,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
end

return Badge
