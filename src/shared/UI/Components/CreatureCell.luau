--!strict
-- Karte eines Sternwesens im Raster: 3D-Vorschau auf einem Feld in der Farbe der
-- Seltenheit, dazu kleine Marken (Stufe, Supernova, gesperrt, ausgerüstet).
-- Ohne OnActivated ist die Karte nur Anzeige (z. B. das Angebot des Tauschpartners).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Theme = require(ReplicatedStorage.Shared.Theme)

local CreatureView = require(script.Parent.CreatureView)
local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)
local Pressable = require(script.Parent.Pressable)

local e = React.createElement

local NOVA = Color3.fromRGB(255, 236, 160)

export type Props = {
	Kind: string,
	Level: number?,
	Nova: boolean?,
	Locked: boolean?,
	Slot: number?, -- ausgerüstet auf diesem Platz
	Unknown: boolean?, -- noch nicht entdeckt: nur der Umriss
	Selected: boolean?,
	Dimmed: boolean?,
	Mark: string?, -- kleine Marke unten rechts (z. B. "NEU" oder "x3")
	Caption: string?, -- Text unter der Vorschau (z. B. eine Chance)
	AutoSelect: boolean?,
	Sound: string?,
	OnActivated: (() -> ())?,
}

local function Tag(props: { Text: string, Color: Color3, Position: UDim2, AnchorPoint: Vector2 })
	return e("Frame", {
		BackgroundColor3 = props.Color,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		ZIndex = 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 8) }),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Heavy,
			TextSize = 13,
			TextColor3 = Theme.Colors.TextDark,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 3,
		}),
	})
end

local function Content(props: Props & { Lit: boolean, Focus: boolean })
	local def = Creatures.ById[props.Kind]
	local rarity = if def then Creatures.Rarities[def.Rarity].Color else Theme.Colors.CreamMuted
	local level = props.Level or 1
	local caption = if props.Caption then 20 else 0
	return e(React.Fragment, nil, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if props.Selected or props.Focus
				then Theme.Colors.Cream
				elseif props.Nova and not props.Unknown then NOVA
				else rarity,
			Thickness = if props.Selected or props.Focus then 3 else 2,
			Transparency = if props.Unknown then 0.7 elseif props.Lit or props.Selected then 0 else 0.25,
		}),
		Wash = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(
				Theme.Colors.EnamelLight:Lerp(rarity, if props.Unknown then 0.05 else 0.4),
				Theme.Colors.EnamelDeep:Lerp(rarity, if props.Unknown then 0 else 0.12)
			),
		}),
		View = e(CreatureView, {
			Kind = props.Kind,
			Nova = props.Nova,
			Silhouette = props.Unknown,
			Size = UDim2.new(1, -8, 1, -8 - caption),
			Position = UDim2.fromOffset(4, 4),
			Transparency = if props.Dimmed then 0.6 else 0,
		}),
		Level = level > 1 and not props.Unknown and e(Tag, {
			Text = "Lv " .. level,
			Color = Theme.Colors.Star,
			Position = UDim2.fromOffset(5, 5),
			AnchorPoint = Vector2.new(0, 0),
		}),
		Nova = props.Nova and not props.Unknown and e(Tag, {
			Text = "NOVA",
			Color = NOVA,
			Position = UDim2.new(1, -5, 0, 5),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Lock = props.Locked and e(Icon, {
			Name = "Lock",
			Color = Theme.Colors.Cream,
			Tint = true,
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(1, -5, 0, if props.Nova then 28 else 6),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 3,
		}),
		Slot = props.Slot and e(Tag, {
			Text = tostring(props.Slot),
			Color = Theme.Colors.Mint,
			Position = UDim2.new(0, 5, 1, -5 - caption),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Mark = props.Mark and e(Tag, {
			Text = props.Mark,
			Color = Theme.Colors.Pink,
			Position = UDim2.new(1, -5, 1, -5 - caption),
			AnchorPoint = Vector2.new(1, 1),
		}),
		Caption = props.Caption and e(Label, {
			Text = props.Caption,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, 0, 0, caption),
			Position = UDim2.new(0, 0, 1, -2),
			AnchorPoint = Vector2.new(0, 1),
			ZIndex = 3,
		}),
	})
end

-- Der Inhalt (Rand, Verlauf, 3D-Vorschau, Marken) wird nur neu gerendert, wenn sich an der
-- Karte etwas ändert – nicht bei jedem Rendern des Rasters (Scrollen, Auswahl einer anderen).
-- Dafür dürfen keine Funktionen in seinen Props stehen: die sind bei jedem Rendern neu.
local MemoContent = React.memo(Content)

local function contentProps(props: Props, lit: boolean, focus: boolean): any
	local content = table.clone(props) :: any
	content.OnActivated = nil
	content.AutoSelect = nil
	content.Sound = nil
	content.Lit = lit
	content.Focus = focus
	return content
end

local function Interactive(props: Props)
	local press = Pressable.usePressable({
		OnActivated = props.OnActivated :: () -> (),
		AutoSelect = props.AutoSelect,
		Sound = props.Sound,
	})
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Scale = e("UIScale", { Scale = press.scale }),
		Content = e(MemoContent, contentProps(props, press.hovered, press.selected)),
	})
end

local function CreatureCell(props: Props)
	if props.OnActivated then
		return e(Interactive, props)
	end
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
	}, {
		Content = e(MemoContent, contentProps(props, false, false)),
	})
end

return CreatureCell
