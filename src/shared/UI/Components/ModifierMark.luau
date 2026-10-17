--!strict
-- Runde Marke eines Riss-Modifikators (Config.Rifts.Modifiers): Symbol in seiner Farbe.
-- Im Level-HUD, im Ergebnis und im Riss-Menü der Lobby.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Rifts = require(ReplicatedStorage.Shared.Config.Rifts)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)

local e = React.createElement

export type Props = {
	Id: string,
	Size: number?,
	LayoutOrder: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
}

local function ModifierMark(props: Props)
	local def = Rifts.ModifierById[props.Id]
	local size = props.Size or 34
	local accent = (Theme.Colors :: any)[def and def.Accent or "Violet"] or Theme.Colors.Violet
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(size, size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = accent, Thickness = 2 }),
		Icon = e(Icon, {
			Name = if def then def.Icon else "Rift",
			Color = accent,
			Tint = true,
			Art = true, -- vollfarbiges Icon, falls hochgeladen
			Size = UDim2.fromScale(0.74, 0.74),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
	})
end

return ModifierMark
