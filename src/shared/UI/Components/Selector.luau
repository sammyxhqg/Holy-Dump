--!strict
-- Auswahl zwischen Optionen: eingelassene Emaille-Plakette mit Messing-
-- Pfeilen links/rechts. Touch: Pfeile oder Mitte antippen. Gamepad: Steuerkreuz.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)

local e = React.createElement

local WIDTH = 250
local HEIGHT = 44

export type Option = { Value: string, Label: string }

export type Props = {
	Value: string,
	Options: { Option },
	LayoutOrder: number?,
	OnChange: (value: string) -> (),
}

local function Arrow(props: { Text: string, Side: number, OnActivated: () -> () })
	local press = Pressable.usePressable({ OnActivated = props.OnActivated })
	local buttonProps = {
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundColor3 = if press.hovered then Theme.Colors.BrassLight else Theme.Colors.Brass,
		Size = UDim2.fromOffset(HEIGHT - 12, HEIGHT - 12),
		Position = UDim2.new(if props.Side < 0 then 0 else 1, props.Side * -6, 0.5, 0),
		AnchorPoint = Vector2.new(if props.Side < 0 then 0 else 1, 0.5),
		ZIndex = 2,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Scale = e("UIScale", { Scale = press.scale }),
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Glyph = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.TextDark,
			Position = UDim2.fromOffset(props.Side, -1),
			ZIndex = 2,
		}),
	})
end

local function Selector(props: Props)
	local selected, setSelected = React.useState(false)

	local index = 1
	for i, option in props.Options do
		if option.Value == props.Value then
			index = i
		end
	end
	local function shift(direction: number)
		local count = #props.Options
		local nextIndex = ((index - 1 + direction) % count) + 1
		props.OnChange(props.Options[nextIndex].Value)
	end

	React.useEffect(function()
		if not selected then
			return
		end
		local connection = UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.DPadRight then
				shift(1)
				AudioController.play("Hover")
			elseif input.KeyCode == Enum.KeyCode.DPadLeft then
				shift(-1)
				AudioController.play("Hover")
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { selected, props.Value } :: { any })

	local center = Pressable.usePressable({
		OnActivated = function()
			shift(1)
		end,
	})
	local centerProps = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		Size = UDim2.fromScale(1, 1),
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = function(instance: GuiObject?)
			center.ref.current = instance
			if instance then
				instance.NextSelectionLeft = instance
				instance.NextSelectionRight = instance
			end
		end,
	}
	for key, handler in center.events do
		centerProps[key] = handler
	end
	centerProps[React.Event.SelectionGained] = function()
		setSelected(true)
	end
	centerProps[React.Event.SelectionLost] = function()
		setSelected(false)
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		LayoutOrder = props.LayoutOrder,
	}, {
		Center = e("TextButton", centerProps, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Edge = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = if selected then Theme.Colors.Cream else Theme.Colors.Brass,
				Thickness = if selected then 2.5 else 1,
				Transparency = if selected or center.hovered then 0 else 0.55,
			}),
			Value = e(Label, {
				Text = props.Options[index].Label,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.new(1, -HEIGHT * 2, 1, 0),
				Position = UDim2.fromScale(0.5, 0),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
		}),
		Left = e(Arrow, {
			Text = "‹",
			Side = -1,
			OnActivated = function()
				shift(-1)
			end,
		}),
		Right = e(Arrow, {
			Text = "›",
			Side = 1,
			OnActivated = function()
				shift(1)
			end,
		}),
	})
end

return Selector
