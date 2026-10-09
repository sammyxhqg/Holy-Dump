--!strict
-- An/Aus-Schalter mit gleitendem Stern-Knopf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)
local useMotion = require(script.Parent.Parent.Hooks.useMotion)

local e = React.createElement

local WIDTH = 108
local HEIGHT = 48

export type Props = {
	Value: boolean,
	OnLabel: string,
	OffLabel: string,
	LayoutOrder: number?,
	OnChange: (value: boolean) -> (),
}

local function Toggle(props: Props)
	local press = Pressable.usePressable({
		OnActivated = function()
			props.OnChange(not props.Value)
		end,
	})
	local progress = useMotion.useAnimatedValue(if props.Value then 1 else 0, Theme.Motion.Pop)

	local buttonProps = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end

	return e("TextButton", buttonProps, {
		Scale = e("UIScale", { Scale = press.scale }),
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Gradient = e("UIGradient", {
			Color = if props.Value then Theme.Gradients.Gold else Theme.Gradients.Night,
			Rotation = 90,
		}),
		Stroke = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.hovered then Theme.Colors.StarWhite else Theme.Colors.Outline,
			Thickness = Theme.Stroke.Medium,
		}),
		State = e(Label, {
			Text = if props.Value then props.OnLabel else props.OffLabel,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if props.Value then Theme.Colors.TextDark else Theme.Colors.TextMuted,
			Size = UDim2.new(1, -HEIGHT, 1, 0),
			Position = progress:map(function(value: number)
				return UDim2.fromOffset(if value > 0.5 then 6 else HEIGHT - 6, 0)
			end),
		}),
		Knob = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarWhite,
			Size = UDim2.fromOffset(HEIGHT - 10, HEIGHT - 10),
			Position = progress:map(function(value: number)
				return UDim2.new(0, 5 + value * (WIDTH - HEIGHT), 0.5, 0)
			end),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Thin }),
			Star = e(Label, {
				Text = "★",
				Font = Theme.Fonts.Display,
				TextSize = 20,
				TextColor3 = if props.Value then Theme.Colors.StarWarm else Theme.Colors.TextMuted,
			}),
		}),
	})
end

return Toggle
