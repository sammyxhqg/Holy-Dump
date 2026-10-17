--!strict
-- Icon aus Config.Icons: hochgeladenes Bild oder Glyph-Fallback.
-- Vollfarbige Icons (Color = true) werden nie eingefärbt. Wer Tint setzt, will eine Farbe
-- (z. B. Zustand "gefunden / fehlt"): dann kommt die einfärbbare graue Fassung (Mono) –
-- gibt es keine, bleibt das vollfarbige Bild. Art = true bevorzugt das vollfarbige Bild auch
-- bei Tint (Edelstein-Knöpfe: Glyphen bekommen die Farbe, 3D-Icons bleiben bunt).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local e = React.createElement

export type Props = {
	Name: string,
	Size: UDim2?,
	Color: Color3?, -- färbt den Glyph-Fallback bzw. (mit Tint) das einfärbbare Bild
	Tint: boolean?, -- true: einfärbbare Fassung mit Color einfärben
	Art: boolean?, -- true: vollfarbiges Bild auch bei Tint (nur Glyphen werden eingefärbt)
	Transparency: any?,
	Position: any?,
	AnchorPoint: Vector2?,
	Rotation: any?,
	LayoutOrder: number?,
	ZIndex: number?,
}

local function Icon(props: Props)
	local def = Icons[props.Name]
	local size = props.Size or UDim2.fromOffset(Theme.Size.Icon, Theme.Size.Icon)

	if def and def.Image then
		local tinted = props.Tint == true and props.Color ~= nil
		-- vollfarbig zeigen: ohne Wunschfarbe, auf Wunsch (Art) oder wenn es nichts Einfärbbares gibt
		local full = def.Color and (not tinted or props.Art == true or def.Mono == nil)
		return e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = if full then def.Image else (def.Mono or def.Image),
			ImageColor3 = if not full and tinted then props.Color else Color3.new(1, 1, 1),
			ImageTransparency = props.Transparency,
			ScaleType = Enum.ScaleType.Fit,
			Size = size,
			Position = props.Position,
			AnchorPoint = props.AnchorPoint,
			Rotation = props.Rotation,
			LayoutOrder = props.LayoutOrder,
			ZIndex = props.ZIndex,
		})
	end

	return e("TextLabel", {
		BackgroundTransparency = 1,
		Text = if def then def.Glyph else "?",
		FontFace = Theme.Fonts.Display,
		TextScaled = true,
		TextColor3 = props.Color or Theme.Colors.Text,
		TextTransparency = props.Transparency,
		Size = size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		Rotation = props.Rotation,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Stroke = e("UIStroke", {
			Color = Theme.Colors.Outline,
			Thickness = Theme.Stroke.Thin,
			Transparency = props.Transparency,
		}),
	})
end

return Icon
