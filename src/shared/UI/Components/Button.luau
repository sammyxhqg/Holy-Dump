--!strict
-- Button im Sternwarten-Stil: Messing (Hauptaktion) oder Emaille mit
-- Messingrand (Nebenaktion). Solide Unterkante für Tiefe, feine Innenlinie
-- als Detail. Hover hebt leicht an, Drücken senkt auf die Unterkante.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)

local e = React.createElement

local LIP = 6
local INSET = 4

export type Variant = "Primary" | "Secondary"

export type Props = {
	Text: string,
	Icon: string?,
	Variant: Variant?,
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

local DISABLED: Theme.Surface = {
	Fill = Theme.Colors.EnamelDeep,
	Shadow = Theme.Colors.NightDeep,
	Rim = Theme.Colors.NightLift,
	Inner = Theme.Colors.Enamel,
	Text = Theme.Colors.CreamMuted,
}

local function Button(props: Props)
	local press = Pressable.usePressable({
		OnActivated = props.OnActivated,
		Disabled = props.Disabled,
		AutoSelect = props.AutoSelect,
		Sound = props.Sound,
	})
	local surface: Theme.Surface = if props.Disabled
		then DISABLED
		else (Theme.Surfaces :: any)[props.Variant or "Primary"] or Theme.Surfaces.Primary
	local radius = Theme.Radius.M
	local fill = if press.hovered then surface.Fill:Lerp(Theme.Colors.Cream, 0.1) else surface.Fill
	local rim = if press.selected then Theme.Colors.Cream else surface.Rim

	local faceProps = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = fill,
		Size = UDim2.new(1, 0, 1, -LIP),
		Position = press.sink:map(function(value: number)
			return UDim2.fromOffset(0, value * (LIP - 1))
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

		Lip = e("Frame", {
			BackgroundColor3 = surface.Shadow,
			Size = UDim2.new(1, 0, 1, -LIP),
			Position = UDim2.fromOffset(0, LIP),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
			Rim = rim and e("UIStroke", { Color = surface.Shadow, Thickness = 2 }),
		}),

		Face = e("TextButton", faceProps, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
			Rim = rim and e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = rim,
				Thickness = if press.selected then 3 else 2,
			}),
			-- Feine Innenlinie: das "gefertigte" Detail statt Glanzstreifen
			Inner = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -INSET * 2, 1, -INSET * 2),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, radius - INSET) }),
				Line = e("UIStroke", {
					Color = surface.Inner,
					Thickness = 1.5,
					Transparency = 0.35,
				}),
			}),
			Content = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, Theme.Spacing.S + 2),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				-- Bedien-Glyphen in der Schriftfarbe, vollfarbige 3D-Icons bleiben bunt (etwas größer)
				Icon = props.Icon and e(Icon, {
					Name = props.Icon,
					Size = if Icons[props.Icon] and Icons[props.Icon].Color
						then UDim2.fromOffset(Theme.Size.Icon - 2, Theme.Size.Icon - 2)
						else UDim2.fromOffset(Theme.Size.Icon - 8, Theme.Size.Icon - 8),
					Color = surface.Text,
					Tint = true,
					Art = true,
					LayoutOrder = 1,
				}),
				Text = e(Label, {
					Text = props.Text,
					Font = Theme.Fonts.Display,
					TextSize = props.TextSize or Theme.TextSize.Button,
					TextColor3 = surface.Text,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					LayoutOrder = 2,
				}),
			}),
		}),
	})
end

return Button
