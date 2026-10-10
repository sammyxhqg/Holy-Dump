--!strict
-- Hinweis für Controller-Spieler im HUD von Sternwarte und Weltkarte: welche Taste die
-- Auswahl ins HUD holt ("Menü") und – solange sie dort liegt – wieder abgibt ("Zurück").
-- Zeigt das Tastenbild des angeschlossenen Controllers (Xbox / PlayStation).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local FocusController = require(Shared.Client.Controllers.FocusController)
local Gamepad = require(Shared.Client.Gamepad)
local Label = require(script.Parent.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

export type Props = {
	LayoutOrder: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
}

local function PadHint(props: Props)
	local t = useApp.useLocale()
	local focus = useStore(FocusController.Store, function(state: FocusController.FocusState)
		return state
	end)
	if not focus.canFocus and not focus.focused then
		return nil
	end
	local keyCode = if focus.focused then Enum.KeyCode.ButtonB else Enum.KeyCode.ButtonSelect
	local image = Gamepad.image(keyCode)

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.4 }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 16),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
		Key = if image ~= ""
			then e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = image,
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromOffset(28, 28),
				LayoutOrder = 1,
			})
			else e(Label, {
				Text = Gamepad.name(keyCode),
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.Brass,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 28),
				LayoutOrder = 1,
			}),
		Text = e(Label, {
			Text = t(if focus.focused then "pad.back" else "pad.menu"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 28),
			LayoutOrder = 2,
		}),
	})
end

return PadHint
