--!strict
-- An/Aus-Schalter: Emaille-Rille mit Messingrand. An = Messing-Füllung und
-- ein kleiner Stern im Knopf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

local WIDTH = 68
local HEIGHT = 36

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
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH + 70, Theme.Size.SliderHeight),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end

	return e("TextButton", buttonProps, {
		State = e(Label, {
			Text = if props.Value then props.OnLabel else props.OffLabel,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if props.Value then Theme.Colors.Brass else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 60, 1, 0),
		}),
		Track = e("Frame", {
			BackgroundColor3 = if props.Value then Theme.Colors.Brass else Theme.Colors.EnamelDeep,
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
		}, {
			Scale = e("UIScale", { Scale = press.scale }),
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Edge = e("UIStroke", {
				Color = if press.selected then Theme.Colors.Cream else Theme.Colors.Brass,
				Thickness = if press.selected then 2.5 else 1.5,
				Transparency = if props.Value or press.selected then 0 else 0.4,
			}),
			Knob = e("Frame", {
				BackgroundColor3 = Theme.Colors.Cream,
				Size = UDim2.fromOffset(HEIGHT - 8, HEIGHT - 8),
				Position = progress:map(function(value: number)
					return UDim2.new(0, 4 + value * (WIDTH - HEIGHT), 0.5, 0)
				end),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Star = props.Value and e(Icon, {
					Name = "Star",
					Size = UDim2.fromScale(0.7, 0.7),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
			}),
		}),
	})
end

return Toggle
