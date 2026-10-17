--!strict
-- Rundes Avatar-Bild eines Spielers mit Ring in seiner Sternfarbe. Optional mit
-- Krone (Party-Leiter), Haken (bereit) und abgedunkelt (nicht verbunden).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

export type Props = {
	UserId: number,
	Size: number?, -- Durchmesser
	Color: Color3?, -- Ringfarbe (Sternfarbe)
	Crown: boolean?,
	Ready: boolean?,
	Dimmed: boolean?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
}

local function Badge(props: {
	Shown: boolean,
	Text: string,
	Icon: string?,
	Color: Color3,
	TextColor: Color3,
	Corner: Vector2,
	Size: number,
})
	local shown = useMotion.useAnimatedValue(if props.Shown then 1 else 0, Theme.Motion.Pop)
	return e("Frame", {
		BackgroundColor3 = props.Color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(props.Corner.X, props.Corner.Y),
		Size = shown:map(function(value: number)
			return UDim2.fromOffset(props.Size * value, props.Size * value)
		end),
		Visible = shown:map(function(value: number)
			return value > 0.05
		end),
		ZIndex = 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 2 }),
		Glyph = if props.Icon
			then e(Icon, {
				Name = props.Icon,
				Color = props.TextColor,
				Tint = true,
				Size = UDim2.fromScale(0.72, 0.72),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 4,
			})
			else e(Label, {
				Text = props.Text,
				Font = Theme.Fonts.Heavy,
				TextSize = props.Size * 0.62,
				TextColor3 = props.TextColor,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 4,
			}),
	})
end

local function Avatar(props: Props)
	local size = props.Size or 52
	local color = props.Color or Theme.Colors.Brass
	local badge = math.max(18, size * 0.42)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		Size = UDim2.fromOffset(size, size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ring = e("UIStroke", { Color = color, Thickness = math.max(2.5, size * 0.06) }),
		Image = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = `rbxthumb://type=AvatarHeadShot&id={props.UserId}&w=150&h=150`,
			ImageTransparency = if props.Dimmed then 0.55 else 0,
			Size = UDim2.fromScale(1, 1),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
		-- (Abzeichen nur einhängen, wo der Aufrufer sie überhaupt nutzt: in langen Listen –
		-- Bestenlisten, Freunde – wären das sonst zwei unsichtbare Schilder pro Zeile)
		Crown = props.Crown ~= nil and e(Badge, {
			Shown = props.Crown == true,
			Text = "★",
			Icon = "Crown",
			Color = Theme.Colors.Star,
			TextColor = Theme.Colors.TextDark,
			Corner = Vector2.new(0.12, 0.1),
			Size = badge,
		}),
		Ready = props.Ready ~= nil and e(Badge, {
			Shown = props.Ready == true,
			Text = "✓",
			Color = Theme.Colors.Mint,
			TextColor = Theme.Colors.TextDark,
			Corner = Vector2.new(0.88, 0.88),
			Size = badge,
		}),
	})
end

return Avatar
