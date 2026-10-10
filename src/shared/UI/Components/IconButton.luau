--!strict
-- Runder Medaillon-Button (HUD, Schließen): Messingring, Emaille-Kern,
-- Edelstein-Icon. Optional mit Beschriftung und Tasten-Hinweis (Tastatur).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Label = require(script.Parent.Label)
local Medallion = require(script.Parent.Medallion)
local Pressable = require(script.Parent.Pressable)

local e = React.createElement

local LIP = 4

export type Props = {
	Icon: string,
	Label: string?,
	Accent: Color3?,
	Size: number?, -- Durchmesser
	KeyHint: string?,
	KeyImage: string?, -- Bild einer Controller-Taste statt des Buchstabens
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
	local labelHeight = if props.Label then Theme.TextSize.Small + 6 else 0

	local faceProps = {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(diameter, diameter),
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
		Size = UDim2.fromOffset(diameter, diameter + LIP + labelHeight),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Scale = e("UIScale", { Scale = press.scale }),

		-- Dunkle Unterkante unter dem Messingring
		Lip = e("Frame", {
			BackgroundColor3 = Theme.Colors.BrassDark,
			Size = UDim2.fromOffset(diameter, diameter),
			Position = UDim2.new(0.5, 0, 0, LIP),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),

		Face = e("TextButton", faceProps, {
			Medallion = e(Medallion, {
				Icon = props.Icon,
				Accent = props.Accent,
				Size = diameter,
				Lit = press.hovered,
			}),
			Focus = press.selected and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 6, 1, 6),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Ring = e("UIStroke", { Color = Theme.Colors.Cream, Thickness = 3 }),
			}),
			KeyImage = props.KeyImage and props.KeyImage ~= "" and e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = props.KeyImage,
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromOffset(26, 26),
				Position = UDim2.new(1, 5, 0, -5),
				AnchorPoint = Vector2.new(1, 0),
				ZIndex = 3,
			}),
			KeyHint = props.KeyHint and e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				Size = UDim2.fromOffset(22, 22),
				Position = UDim2.new(1, 3, 0, -3),
				AnchorPoint = Vector2.new(1, 0),
				ZIndex = 3,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Text = e(Label, {
					Text = props.KeyHint,
					Font = Theme.Fonts.Heavy,
					TextSize = 13,
					TextColor3 = Theme.Colors.TextDark,
					ZIndex = 3,
				}),
			}),
		}),

		Caption = props.Label and e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Soft = true,
			Size = UDim2.new(1, 40, 0, labelHeight),
			Position = UDim2.new(0.5, 0, 0, diameter + LIP + 2),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
	})
end

return IconButton
