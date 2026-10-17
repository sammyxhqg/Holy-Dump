--!strict
-- Rundes Medaillon: Messingring, Emaille-Kern, Icon in Edelsteinfarbe.
-- Reine Optik – wird von IconButton, Bereichs-Karte und Platzhaltern genutzt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icons = require(ReplicatedStorage.Shared.Config.Icons)

local Icon = require(script.Parent.Icon)

local e = React.createElement

export type Props = {
	Icon: string,
	Accent: Color3?, -- Farbe des Icons ("Edelstein")
	Size: number,
	Lit: boolean?, -- Hover/Fokus: hellerer Ring
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
}

local function Medallion(props: Props)
	local ring = math.max(3, math.floor(props.Size * 0.07))
	local accent = props.Accent or Theme.Colors.Cream
	-- Edelsteinfarbe etwas aufhellen, damit sie auf dunklem Emaille leuchtet
	local gem = accent:Lerp(Theme.Colors.Cream, 0.15)
	local def = Icons[props.Icon]
	local art = def ~= nil and def.Color

	return e("Frame", {
		BackgroundColor3 = if props.Lit then Theme.Colors.BrassLight else Theme.Colors.Brass,
		Size = UDim2.fromOffset(props.Size, props.Size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Core = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(1, -ring * 2, 1, -ring * 2),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = props.ZIndex,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Shade = e("UIGradient", {
				Color = ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.EnamelDeep),
				Rotation = 90,
			}),
			-- Feiner innerer Lichtring
			Inner = e("UIStroke", {
				Color = Theme.Colors.BrassLight,
				Thickness = 1,
				Transparency = 0.7,
			}),
			-- vollfarbige 3D-Icons bleiben bunt (etwas größer: sie haben eigene Kontur und Rand),
			-- Bedien-Glyphen bekommen die Edelsteinfarbe
			Icon = e(Icon, {
				Name = props.Icon,
				Color = gem,
				Tint = true,
				Art = true,
				Size = if art then UDim2.fromScale(0.74, 0.74) else UDim2.fromScale(0.56, 0.56),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = props.ZIndex,
			}),
		}),
	})
end

return Medallion
