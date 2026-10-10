--!strict
-- Slider im Sternwarten-Stil: eingelassene Emaille-Rille, Messing-Füllung,
-- ein goldener Stern als Knopf (dreht sich beim Verschieben ein wenig mit).
-- Maus, Touch und Gamepad (Steuerkreuz links/rechts, wenn ausgewählt).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

local TRACK_WIDTH = 220
local TRACK_HEIGHT = 10
local KNOB = 36

export type Props = {
	Value: number,
	Min: number,
	Max: number,
	Step: number,
	Format: ("Percent" | "Multiplier")?,
	LayoutOrder: number?,
	OnChange: (value: number) -> (),
}

local function format(value: number, kind: ("Percent" | "Multiplier")?): string
	if kind == "Percent" then
		return `{math.round(value * 100)}%`
	elseif kind == "Multiplier" then
		return string.format("%.1f×", value)
	end
	return tostring(value)
end

local function Slider(props: Props)
	local trackRef = React.useRef(nil :: GuiObject?)
	local dragging, setDragging = React.useState(false)
	local selected, setSelected = React.useState(false)

	local alpha = (props.Value - props.Min) / (props.Max - props.Min)
	local animated = useMotion.useAnimatedValue(alpha, Theme.Motion.Snappy)
	local knobScale = useMotion.useAnimatedValue(if dragging or selected then 1.18 else 1, Theme.Motion.Pop)

	local function setFromX(x: number)
		local track = trackRef.current
		if not track then
			return
		end
		local relative = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		props.OnChange(props.Min + relative * (props.Max - props.Min))
	end

	-- Ziehen: global verfolgen, damit der Finger die Trefferfläche verlassen darf
	React.useEffect(function()
		if not dragging then
			return
		end
		local moved = UserInputService.InputChanged:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			then
				setFromX(input.Position.X)
			end
		end)
		local ended = UserInputService.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				setDragging(false)
				AudioController.play("Click")
			end
		end)
		return function()
			moved:Disconnect()
			ended:Disconnect()
		end
	end, { dragging, props.OnChange } :: { any })

	-- Gamepad: links/rechts verändert den Wert, solange ausgewählt
	React.useEffect(function()
		if not selected then
			return
		end
		local connection = UserInputService.InputBegan:Connect(function(input)
			local direction = if input.KeyCode == Enum.KeyCode.DPadRight
				then 1
				elseif input.KeyCode == Enum.KeyCode.DPadLeft then -1
				else 0
			if direction ~= 0 then
				props.OnChange(props.Value + direction * props.Step)
				AudioController.play("Hover")
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { selected, props.Value } :: { any })

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(TRACK_WIDTH + 76, Theme.Size.SliderHeight),
		LayoutOrder = props.LayoutOrder,
	}, {
		Hit = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, TRACK_WIDTH, 1, 0),
			SelectionImageObject = Pressable.NoSelectionImage,
			ref = function(instance: GuiObject?)
				trackRef.current = instance
				if instance then
					instance.NextSelectionLeft = instance
					instance.NextSelectionRight = instance
				end
			end,
			[React.Event.InputBegan] = function(_: GuiObject, input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					setDragging(true)
					setFromX(input.Position.X)
				end
			end,
			[React.Event.SelectionGained] = function()
				setSelected(true)
			end,
			[React.Event.SelectionLost] = function()
				setSelected(false)
			end,
		}, {
			Groove = e("Frame", {
				BackgroundColor3 = Theme.Colors.EnamelDeep,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, TRACK_HEIGHT),
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Edge = e("UIStroke", {
					Color = if selected then Theme.Colors.Cream else Theme.Colors.Brass,
					Thickness = 1,
					Transparency = if selected then 0 else 0.55,
				}),
				Fill = e("Frame", {
					BackgroundColor3 = Theme.Colors.Brass,
					BorderSizePixel = 0,
					Size = animated:map(function(value: number)
						return UDim2.fromScale(value, 1)
					end),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				}),
			}),
			Knob = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(KNOB, KNOB),
				Position = animated:map(function(value: number)
					return UDim2.fromScale(value, 0.5)
				end),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 2,
			}, {
				Scale = e("UIScale", { Scale = knobScale }),
				Star = e(Icon, {
					Name = "Star",
					Size = UDim2.fromScale(1, 1),
					Rotation = animated:map(function(value: number)
						return (value - 0.5) * 40
					end),
					ZIndex = 2,
				}),
			}),
		}),
		Value = e(Label, {
			Text = format(props.Value, props.Format),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Brass,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 60, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

return Slider
