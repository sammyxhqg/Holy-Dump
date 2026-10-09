--!strict
-- Runder Icon-Button für HUD und Panels, optional mit Beschriftung darunter
-- und Tasten-Hinweis (nur bei Tastatur sichtbar).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)

local e = React.createElement

local LIP = 5

export type Props = {
	Icon: string,
	Label: string?,
	Accent: Color3?,
	Size: number?, -- Durchmesser
	KeyHint: string?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	AutoSelect: boolean?,
	Sound: string?,
	OnActivated: () -> (),
}

local function IconButton(props: Props)
	local press = Pressable.usePressable({
		OnActivated = props.OnActivated,
		AutoSelect = props.AutoSelect,
		Sound = props.Sound,
	})
	local diameter = props.Size or Theme.Size.IconButton
	local accent = props.Accent or Theme.Colors.Violet
	local labelHeight = if props.Label then Theme.TextSize.Small + 6 else 0

	local faceProps = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(diameter, diameter - LIP),
		Position = press.sink:map(function(value: number)
			return UDim2.new(0.5, 0, 0, value * (LIP - 1))
		end),
		AnchorPoint = Vector2.new(0.5, 0),
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		faceProps[key] = handler
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(diameter, diameter + labelHeight),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Scale = e("UIScale", { Scale = press.scale }),

		Lip = e("Frame", {
			BackgroundColor3 = accent:Lerp(Theme.Colors.Outline, 0.6),
			Size = UDim2.fromOffset(diameter, diameter - LIP),
			Position = UDim2.new(0.5, 0, 0, LIP),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Medium }),
		}),

		Face = e("TextButton", faceProps, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gradient = e("UIGradient", {
				Color = Theme.sequence(accent:Lerp(Theme.Colors.StarWhite, 0.4), accent),
				Rotation = 90,
			}),
			Stroke = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = if press.hovered then Theme.Colors.StarWhite else Theme.Colors.Outline,
				Thickness = if press.hovered then Theme.Stroke.Thick else Theme.Stroke.Medium,
			}),
			Shine = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.7,
				Size = UDim2.fromScale(0.5, 0.22),
				Position = UDim2.fromScale(0.5, 0.1),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			}),
			Icon = e(Icon, {
				Name = props.Icon,
				Size = UDim2.fromScale(0.58, 0.58),
				Position = UDim2.fromScale(0.5, 0.52),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
			KeyHint = props.KeyHint and e("Frame", {
				BackgroundColor3 = Theme.Colors.NightDeep,
				Size = UDim2.fromOffset(26, 26),
				Position = UDim2.new(1, 2, 0, -2),
				AnchorPoint = Vector2.new(1, 0),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
				Stroke = e("UIStroke", { Color = Theme.Colors.TextMuted, Thickness = Theme.Stroke.Thin }),
				Text = e(Label, {
					Text = props.KeyHint,
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Tiny,
				}),
			}),
		}),

		Caption = props.Label and e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = Theme.Stroke.Medium,
			Size = UDim2.new(1, 40, 0, labelHeight),
			Position = UDim2.new(0.5, 0, 0, diameter + 2),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
	})
end

return IconButton
