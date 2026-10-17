--!strict
-- Rangabzeichen der Arena: Emblem des Rangs in seiner Farbe auf einer runden Plakette, darunter
-- die Stufe als Punkte (III = einer, I = drei; Galaxie hat keine Stufen). Ohne Rang
-- (Platzierungsspiele) ein blasses Fragezeichen-Feld. Season zeigt die Saisonnummer eines
-- Saison-Abzeichens.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)

local e = React.createElement

export type Props = {
	Rank: string?, -- nil = noch kein Rang
	Division: number?, -- 3..1, 0 = keine Stufen
	Season: number?,
	Size: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	Scale: any?, -- Binding für Auftritts-Animationen
}

local function RankBadge(props: Props)
	local size = props.Size or 72
	local def = props.Rank and Ranks.ById[props.Rank]
	local color = if def then def.Color else Theme.Colors.CreamMuted
	local division = props.Division or 0
	local pips = if def and def.Divisions > 0 and division > 0 then def.Divisions - division + 1 else 0

	local dots: { [string]: any } = {}
	for index = 1, pips do
		dots["Pip" .. index] = e("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(size * 0.13, size * 0.13),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 1.5 }),
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size * 1.16),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Scale = props.Scale and e("UIScale", { Scale = props.Scale }),
		Disc = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			Size = UDim2.fromOffset(size, size),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Rim = e("UIStroke", { Color = color, Thickness = math.max(2, size * 0.05) }),
			Shine = e("UIGradient", {
				Color = ColorSequence.new(Theme.Colors.Enamel, Theme.Colors.EnamelDeep),
				Rotation = 90,
			}),
			Emblem = if def
				then e(Icon, {
					Name = def.Icon,
					Color = color,
					Tint = true,
					Art = true, -- vollfarbiges Rangabzeichen, falls hochgeladen
					Size = UDim2.fromScale(0.8, 0.8),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				})
				else e(Label, {
					Text = "?",
					Font = Theme.Fonts.Display,
					TextSize = size * 0.5,
					TextColor3 = Theme.Colors.CreamMuted,
					Size = UDim2.fromScale(1, 1),
				}),
			Season = props.Season and e(Label, {
				Text = "S" .. props.Season,
				Font = Theme.Fonts.Display,
				TextSize = math.max(11, size * 0.2),
				TextColor3 = Theme.Colors.Cream,
				Stroke = Theme.Colors.Outline,
				Size = UDim2.fromScale(0.5, 0.3),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(0.75, 0.2),
			}),
		}),
		Pips = pips > 0 and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, size * 0.16),
			Position = UDim2.fromScale(0.5, 1),
			AnchorPoint = Vector2.new(0.5, 1),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, size * 0.06),
			}),
			Items = e(React.Fragment, nil, dots),
		}),
	})
end

return RankBadge
