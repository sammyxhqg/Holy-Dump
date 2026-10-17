--!strict
-- Kleine Bühne für ein Icon (Shop, Sternenpass, Logbuch): dunkle Emaille-Fläche mit einem
-- weichen Lichthof in der Akzentfarbe (Seltenheit / Art), darauf das vollfarbige Icon.
-- Optional ein Mengen-Abzeichen unten rechts ("5.000", "3x", "+5"). Ohne Name ist es nur die
-- Bühne – children liegen dann über dem Lichthof (z. B. eine 3D-Vorschau).
--   Shape   "Tile" (abgerundetes Quadrat, Standard) | "Round" (Kreis) | "Bare" (nur Lichthof)
--   Lit     aktiv / ausgewählt: hellerer Lichthof
--   Dim     gesperrt oder schon abgeholt: blasser

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)

local e = React.createElement

export type Props = {
	Name: string?,
	Accent: Color3?,
	Size: UDim2?, -- Standard: füllt das Elternelement (quadratisch)
	Shape: ("Tile" | "Round" | "Bare")?,
	Amount: string?,
	Lit: boolean?,
	Dim: boolean?,
	IconScale: number?, -- Anteil des Icons an der Bühne (Standard 0.86)
	Free: boolean?, -- true: Seitenverhältnis frei (Bühne für eine 3D-Vorschau in einer Karte)
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
	children: any?,
}

local function IconStage(props: Props)
	local accent = props.Accent or Theme.Colors.Brass
	local shape = props.Shape or "Tile"
	local fade = if props.Dim then 0.5 else 0
	local glow = Icons.Glow and Icons.Glow.Image
	local scale = props.IconScale or 0.86

	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = if shape == "Bare" then 1 else 0.05 + fade * 0.5,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Ratio = not props.Free and e("UIAspectRatioConstraint", { AspectRatio = 1 }),
		Corner = shape ~= "Bare" and e("UICorner", {
			CornerRadius = if shape == "Round"
				then UDim.new(0.5, 0)
				elseif props.Free then UDim.new(0, Theme.Radius.S)
				else UDim.new(0.24, 0),
		}),
		-- Emaille: oben ein Hauch der Akzentfarbe, unten tiefes Nachtblau
		Shade = shape ~= "Bare" and e("UIGradient", {
			Color = ColorSequence.new(accent:Lerp(Theme.Colors.EnamelDeep, 0.62), Theme.Colors.EnamelDeep),
			Rotation = 90,
		}),
		Rim = shape ~= "Bare" and e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = accent,
			Thickness = 1.5,
			Transparency = if props.Lit then 0.15 else 0.6,
		}),
		Glow = glow and e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = glow,
			ImageColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.15),
			ImageTransparency = (if props.Lit then 0.2 else 0.45) + fade * 0.4,
			ScaleType = Enum.ScaleType.Fit,
			Size = if props.Free then UDim2.fromScale(1.1, 1.1) else UDim2.fromScale(1.05, 1.05),
			Position = UDim2.fromScale(0.5, 0.46),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = props.ZIndex,
		}),
		Icon = props.Name and e(Icon, {
			Name = props.Name,
			Size = UDim2.fromScale(scale, scale),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Transparency = fade,
			ZIndex = props.ZIndex,
		}),
		Content = props.children and e(React.Fragment, nil, props.children),
		Amount = props.Amount and e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.05,
			Size = UDim2.fromScale(0, 0.3),
			AutomaticSize = Enum.AutomaticSize.X,
			Position = UDim2.new(1, 4, 1, 4),
			AnchorPoint = Vector2.new(1, 1),
			ZIndex = (props.ZIndex or 1) + 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = accent,
				Thickness = 1.5,
			}),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 7),
				PaddingRight = UDim.new(0, 7),
			}),
			Text = e(Label, {
				Text = props.Amount,
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				ZIndex = (props.ZIndex or 1) + 1,
			}),
		}),
	})
end

return IconStage
