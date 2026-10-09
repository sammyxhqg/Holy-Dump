--!strict
-- Text mit Theme-Defaults.
--   Soft   – dezenter, halbtransparenter Schatten für Lesbarkeit über der 3D-Welt
--   Stroke – echte Kontur (nur fürs Logo / große Display-Schrift gedacht)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local e = React.createElement

export type Props = {
	Text: any, -- string oder Binding
	Font: Font?,
	TextSize: number?,
	TextColor3: Color3?,
	TextTransparency: any?,
	Soft: boolean?,
	Stroke: Color3?,
	StrokeThickness: number?,
	Size: UDim2?,
	Position: any?,
	AnchorPoint: Vector2?,
	AutomaticSize: Enum.AutomaticSize?,
	XAlignment: Enum.TextXAlignment?,
	YAlignment: Enum.TextYAlignment?,
	Wrapped: boolean?,
	RichText: boolean?,
	LayoutOrder: number?,
	ZIndex: number?,
	Rotation: any?,
	children: any?,
}

local function Label(props: Props)
	local children = {}
	if props.Stroke then
		children.Stroke = e("UIStroke", {
			Color = props.Stroke,
			Thickness = props.StrokeThickness or Theme.Stroke.Medium,
			LineJoinMode = Enum.LineJoinMode.Round,
			Transparency = props.TextTransparency,
		})
	elseif props.Soft then
		children.Soft = e("UIStroke", {
			Color = Theme.Colors.Shadow,
			Thickness = 1.5,
			Transparency = 0.6,
		})
	end
	if props.children then
		for key, child in props.children do
			children[key] = child
		end
	end

	return e("TextLabel", {
		BackgroundTransparency = 1,
		Text = props.Text,
		FontFace = props.Font or Theme.Fonts.Body,
		TextSize = props.TextSize or Theme.TextSize.Body,
		TextColor3 = props.TextColor3 or Theme.Colors.Text,
		TextTransparency = props.TextTransparency,
		TextXAlignment = props.XAlignment or Enum.TextXAlignment.Center,
		TextYAlignment = props.YAlignment or Enum.TextYAlignment.Center,
		TextWrapped = props.Wrapped,
		RichText = props.RichText,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		AutomaticSize = props.AutomaticSize,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
		Rotation = props.Rotation,
	}, children)
end

return Label
