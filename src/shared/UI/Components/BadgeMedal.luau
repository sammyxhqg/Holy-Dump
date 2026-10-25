--!strict
-- Abzeichen als Medaille (Logbuch: Erfolge, Auswahl fürs Namensschild). Aussehen aus
-- Client.BadgeLook: die eigene Medaille eines Erfolgs oder – Saison, Rang, noch nicht
-- hochgeladen – ein Emblem auf einer Emaille-Scheibe.
--   Locked  noch nicht erreicht: dunkler Schattenriss

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local BadgeLook = require(Shared.Client.BadgeLook)
local Theme = require(Shared.Theme)

local Label = require(script.Parent.Label)

local e = React.createElement

export type Props = {
	Look: BadgeLook.Look,
	Locked: boolean?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
}

local LOCKED = Color3.fromRGB(70, 64, 120)

local function BadgeMedal(props: Props)
	local look = props.Look
	local locked = props.Locked == true
	local tint = if locked then LOCKED else look.Tint or Color3.new(1, 1, 1)
	local zIndex = props.ZIndex or 1
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = zIndex,
	}, {
		Ratio = e("UIAspectRatioConstraint", { AspectRatio = 1 }),
		Disc = not look.Medal and e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			BackgroundTransparency = if locked then 0.3 else 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.9, 0.9),
			ZIndex = zIndex,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = if locked then LOCKED else look.Accent,
				Thickness = 3,
			}),
		}),
		Image = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = look.Image or "",
			ImageColor3 = tint,
			ImageTransparency = if locked then 0.15 else 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = if look.Medal then UDim2.fromScale(1, 1) else UDim2.fromScale(0.78, 0.78),
			ZIndex = zIndex,
		}),
		Note = look.Note and not locked and e(Label, {
			Text = look.Note,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = look.Accent,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 2,
			XAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 4, 1, 2),
			Size = UDim2.fromScale(0.7, 0.4),
			ZIndex = zIndex + 1,
		}),
	})
end

return BadgeMedal
