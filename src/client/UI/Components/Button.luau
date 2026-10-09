--!strict
-- Knuffiger, "dicker" Button mit Unterkante, Glanzlicht und weicher
-- Hover-/Press-Animation. Varianten: Primary (Sternengold), Secondary (Nacht), Accent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)

local e = React.createElement

local LIP = 7

export type Variant = "Primary" | "Secondary" | "Accent"

export type Props = {
	Text: string,
	Icon: string?,
	Variant: Variant?,
	Accent: Color3?, -- Farbe für Variant "Accent"
	Size: UDim2?,
	TextSize: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	Disabled: boolean?,
	AutoSelect: boolean?,
	Sound: string?,
	OnActivated: () -> (),
}

type Style = { Fill: ColorSequence, Lip: Color3, Text: Color3, TextStroke: Color3? }

local function styleFor(variant: Variant, accent: Color3?): Style
	if variant == "Secondary" then
		return {
			Fill = Theme.Gradients.Secondary,
			Lip = Theme.Colors.NightDeep,
			Text = Theme.Colors.Text,
			TextStroke = Theme.Colors.Outline,
		}
	elseif variant == "Accent" then
		local color = accent or Theme.Colors.Pink
		return {
			Fill = Theme.sequence(color:Lerp(Theme.Colors.StarWhite, 0.35), color),
			Lip = color:Lerp(Theme.Colors.Outline, 0.55),
			Text = Theme.Colors.Text,
			TextStroke = Theme.Colors.Outline,
		}
	end
	return {
		Fill = Theme.Gradients.Primary,
		Lip = Theme.Colors.StarWarm:Lerp(Theme.Colors.Outline, 0.45),
		Text = Theme.Colors.TextDark,
		TextStroke = nil,
	}
end

local DISABLED: Style = {
	Fill = Theme.sequence(Theme.Colors.TextMuted, Theme.Colors.NightLift),
	Lip = Theme.Colors.NightDeep,
	Text = Theme.Colors.Night,
	TextStroke = nil,
}

local function Button(props: Props)
	local press = Pressable.usePressable({
		OnActivated = props.OnActivated,
		Disabled = props.Disabled,
		AutoSelect = props.AutoSelect,
		Sound = props.Sound,
	})
	local style = if props.Disabled then DISABLED else styleFor(props.Variant or "Primary", props.Accent)
	local corner = UDim.new(0, Theme.Radius.Pill)

	local faceProps = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 1, -LIP),
		Position = press.sink:map(function(value: number)
			return UDim2.fromOffset(0, value * (LIP - 2))
		end),
		Selectable = not props.Disabled,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		faceProps[key] = handler
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromOffset(Theme.Size.ButtonWidth, Theme.Size.ButtonHeight),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Scale = e("UIScale", { Scale = press.scale }),

		-- Dunkle Unterkante gibt dem Button Tiefe
		Lip = e("Frame", {
			BackgroundColor3 = style.Lip,
			Size = UDim2.new(1, 0, 1, -LIP),
			Position = UDim2.fromOffset(0, LIP),
		}, {
			Corner = e("UICorner", { CornerRadius = corner }),
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Medium }),
		}),

		Face = e("TextButton", faceProps, {
			Corner = e("UICorner", { CornerRadius = corner }),
			Gradient = e("UIGradient", { Color = style.Fill, Rotation = 90 }),
			Stroke = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = if press.hovered then Theme.Colors.StarWhite else Theme.Colors.Outline,
				Thickness = if press.hovered then Theme.Stroke.Thick else Theme.Stroke.Medium,
			}),
			-- Glanzlicht oben
			Shine = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = if props.Variant == "Secondary" then 0.88 else 0.65,
				Size = UDim2.new(1, -36, 0, 8),
				Position = UDim2.new(0.5, 0, 0, 7),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Corner = e("UICorner", { CornerRadius = corner }),
			}),
			Content = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, Theme.Spacing.S),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Icon = props.Icon and e(Icon, {
					Name = props.Icon,
					Size = UDim2.fromOffset(Theme.Size.Icon, Theme.Size.Icon),
					Color = style.Text,
					LayoutOrder = 1,
				}),
				Text = e(Label, {
					Text = props.Text,
					Font = Theme.Fonts.Display,
					TextSize = props.TextSize or Theme.TextSize.Button,
					TextColor3 = style.Text,
					Stroke = style.TextStroke,
					StrokeThickness = Theme.Stroke.Thin,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					LayoutOrder = 2,
				}),
			}),
		}),
	})
end

return Button
