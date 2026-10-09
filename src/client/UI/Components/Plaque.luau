--!strict
-- Hintergrund im Sternwarten-Stil: Emaille-Fläche mit Messing-Rand, feiner
-- Innenlinie und optionalem Sternbild-Ornament. Füllt den Parent aus und liegt
-- hinter dem Inhalt (ZIndex 0).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local e = React.createElement

export type Props = {
	Radius: number?,
	Ornament: boolean?,
	Transparency: number?,
}

local function Plaque(props: Props)
	local radius = props.Radius or Theme.Radius.L
	local rim = Theme.Panel.RimThickness
	local inset = Theme.Panel.InnerInset
	local ornament = props.Ornament and Icons.Constellation and Icons.Constellation.Image

	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = props.Transparency or Theme.Panel.Transparency,
		-- Um die Randstärke eingerückt, damit die Kante nie abgeschnitten wird
		Size = UDim2.new(1, -rim * 2, 1, -rim * 2),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 0,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
		-- Sehr dezenter Lichtverlauf von oben, wie poliertes Emaille
		Shade = e("UIGradient", {
			Color = ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.Enamel),
			Rotation = 90,
		}),
		Rim = e("UIStroke", {
			Color = Theme.Colors.Brass,
			Thickness = rim,
		}),
		Inner = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 0,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, math.max(radius - inset, 4)) }),
			Line = e("UIStroke", {
				Color = Theme.Colors.Brass,
				Thickness = 1,
				Transparency = Theme.Panel.InnerTransparency,
			}),
		}),
		Ornament = ornament and e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = ornament,
			ImageTransparency = 0.55,
			Size = UDim2.fromOffset(280, 140),
			Position = UDim2.new(1, -inset - 4, 0, inset + 4),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 0,
		}),
	})
end

return Plaque
