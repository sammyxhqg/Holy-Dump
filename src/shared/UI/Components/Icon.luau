--!strict
-- Icon aus Config.Icons: hochgeladenes Bild oder Glyph-Fallback.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local e = React.createElement

export type Props = {
	Name: string,
	Size: UDim2?,
	Color: Color3?, -- färbt nur den Glyph-Fallback bzw. tönt das Bild
	Tint: boolean?, -- true: Bild mit Color einfärben
	Transparency: any?,
	Position: any?,
	AnchorPoint: Vector2?,
	Rotation: any?,
	LayoutOrder: number?,
	ZIndex: number?,
}

local function Icon(props: Props)
	local def = Icons[props.Name]
	local size = props.Size or UDim2.fromOffset(Theme.Size.Icon, Theme.Size.Icon)

	if def and def.Image then
		return e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = def.Image,
			ImageColor3 = if props.Tint and props.Color then props.Color else Color3.new(1, 1, 1),
			ImageTransparency = props.Transparency,
			ScaleType = Enum.ScaleType.Fit,
			Size = size,
			Position = props.Position,
			AnchorPoint = props.AnchorPoint,
			Rotation = props.Rotation,
			LayoutOrder = props.LayoutOrder,
			ZIndex = props.ZIndex,
		})
	end

	return e("TextLabel", {
		BackgroundTransparency = 1,
		Text = if def then def.Glyph else "?",
		FontFace = Theme.Fonts.Display,
		TextScaled = true,
		TextColor3 = props.Color or Theme.Colors.Text,
		TextTransparency = props.Transparency,
		Size = size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		Rotation = props.Rotation,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Stroke = e("UIStroke", {
			Color = Theme.Colors.Outline,
			Thickness = Theme.Stroke.Thin,
			Transparency = props.Transparency,
		}),
	})
end

return Icon
