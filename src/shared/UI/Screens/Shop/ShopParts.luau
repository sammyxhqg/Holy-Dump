--!strict
-- Bausteine des Shops: Karten mit Tiefe (Emaille-Verlauf, Edelstein-Rand, Glasglanz oben,
-- Lichtstreif beim Darüberfahren), Preisschilder mit Sternenstaub- bzw. Robux-Zeichen,
-- "Gehört dir", Restzeit-Chip, Abschnittstitel, Bühne mit Strahlenkranz für die große Ansicht,
-- die Ansicht rechts und der Hinweis "fair".
-- Alles, was sich bewegt, ruht bei "Bewegung reduzieren" (Calm): kein Anheben, kein Glanz,
-- stehende Strahlen. Nichts hier drängt: kein Blinken, keine falschen Rabatte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Creatures = require(Shared.Config.Creatures)
local Icons = require(Shared.Config.Icons)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Pressable = require(Shared.UI.Components.Pressable)
local RewardView = require(Shared.UI.Components.RewardView)
local useApp = require(Shared.UI.Hooks.useApp)

local ShopController = require(Shared.Client.Controllers.ShopController)

local e = React.createElement

local Parts = {}

-- Robux-Zeichen, das Roblox mit jedem Client ausliefert (einfärbbar)
Parts.RobuxImage = "rbxasset://textures/ui/common/robux.png"

local GLOW = Icons.Glow and Icons.Glow.Image or nil
local LIP = 5 -- Unterkante der Karten (Tiefe)

type Translate = (key: string) -> string

---------------------------------------------------------------------------
-- Helfer
---------------------------------------------------------------------------

-- 12500 -> "12.500" (bzw. "12,500")
function Parts.thousands(value: number, language: string): string
	local text = tostring(math.floor(value))
	local separator = if language == "de" then "." else ","
	local result = text
	while true do
		local replaced, count = string.gsub(result, "^(%d+)(%d%d%d)", "%1" .. separator .. "%2")
		result = replaced
		if count == 0 then
			break
		end
	end
	return result
end

-- "449 Robux" ohne das Wort: nur die Zahl (das Zeichen steht davor)
function Parts.robux(value: number, language: string): string
	return Parts.thousands(value, language)
end

-- Uhr des Servers, alle paar Sekunden neu (für Restzeiten – ohne Sekunden-Ticker)
function Parts.useServerClock(active: boolean): number
	local now, setNow = React.useState(ShopController.now())
	React.useEffect(function()
		if not active then
			return
		end
		setNow(ShopController.now())
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 10 then
				elapsed = 0
				setNow(ShopController.now())
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { active })
	return now
end

-- Restzeit in Worten: "2 T 5 Std", "5 Std 12 Min", "12 Min"
function Parts.leftText(t: Translate, seconds: number): string
	local left = math.max(0, math.floor(seconds))
	if left >= 86400 then
		return string.format(t("shop.left.days"), left // 86400, (left % 86400) // 3600)
	elseif left >= 3600 then
		return string.format(t("shop.left.hours"), left // 3600, (left % 3600) // 60)
	end
	return string.format(t("shop.left.minutes"), math.max(1, math.ceil(left / 60)))
end

-- "Bewegung reduzieren" (Einstellungen)
function Parts.useCalm(): boolean
	return useApp.useSetting("ReduceMotion") == true
end

-- Akzentfarbe aus einem Schlüssel in Theme.Colors
function Parts.accent(name: string?, fallback: Color3?): Color3
	return (name and (Theme.Colors :: any)[name]) or fallback or Theme.Colors.Brass
end

-- Edelstein-Farbe eines Angebots nach seinem Preis (Sternenstaub): der Rahmen zeigt auf einen
-- Blick, was ein kleines und was ein großes Stück ist – in den Farben der Seltenheiten
function Parts.tierColor(price: number): Color3
	local rarity = if price >= 2000 then "Legendary" elseif price >= 1000 then "Epic" else "Rare"
	return Creatures.Rarities[rarity :: Creatures.Rarity].Color
end

-- Lichtstreif: läuft einmal über die Fläche, sobald active true wird (0 -> 1 als Binding).
-- Ruht bei Calm.
function Parts.useSweep(active: boolean, calm: boolean, duration: number?): any
	local binding, setBinding = React.useBinding(1)
	React.useEffect(function()
		if not active or calm then
			return
		end
		local value = Instance.new("NumberValue")
		value.Value = 0
		setBinding(0)
		local connection = value.Changed:Connect(setBinding)
		local tween = TweenService:Create(
			value,
			TweenInfo.new(duration or 0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
			{ Value = 1 }
		)
		tween:Play()
		return function()
			tween:Cancel()
			connection:Disconnect()
			value:Destroy()
			setBinding(1)
		end
	end, { active, calm })
	return binding
end

-- Einmal von 0 nach 1 nach dem Mount (Einblenden, Balken füllen); Calm: sofort 1
function Parts.useEntrance(calm: boolean, motion: Theme.MotionToken?): any
	local binding, setBinding = React.useBinding(if calm then 1 else 0)
	React.useEffect(function()
		if calm then
			setBinding(1)
			return
		end
		local token = motion or Theme.Motion.Slide
		local value = Instance.new("NumberValue")
		local connection = value.Changed:Connect(setBinding)
		local tween =
			TweenService:Create(value, TweenInfo.new(token.Time, token.Style, token.Direction), { Value = 1 })
		tween:Play()
		return function()
			tween:Cancel()
			connection:Disconnect()
			value:Destroy()
		end
	end, {})
	return binding
end

---------------------------------------------------------------------------
-- Licht
---------------------------------------------------------------------------

-- Glanzband, das schräg über das Elternteil streicht (Alpha 0..1 als Binding)
function Parts.Shine(props: { Alpha: any, Radius: number?, Strength: number?, ZIndex: number? })
	local strength = props.Strength or 0.55
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 8,
	}, {
		Round = e("UICorner", { CornerRadius = UDim.new(0, props.Radius or Theme.Radius.M) }),
		Band = e("UIGradient", {
			Rotation = 24,
			Offset = props.Alpha:map(function(alpha: number)
				return Vector2.new(-1.25 + 2.5 * alpha, 0)
			end),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.38, 1),
				NumberSequenceKeypoint.new(0.47, strength + 0.2),
				NumberSequenceKeypoint.new(0.5, strength),
				NumberSequenceKeypoint.new(0.53, strength + 0.2),
				NumberSequenceKeypoint.new(0.62, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

-- Weicher Lichthof (Glow-Textur); Fit: rund bleiben statt sich der Fläche anzupassen
function Parts.Glow(props: {
	Color: Color3,
	Size: UDim2,
	Position: UDim2?,
	Transparency: any?,
	Fit: boolean?,
	ZIndex: number?,
})
	if not GLOW then
		return nil
	end
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = GLOW,
		ImageColor3 = props.Color,
		ImageTransparency = props.Transparency or 0.3,
		ScaleType = if props.Fit then Enum.ScaleType.Fit else Enum.ScaleType.Stretch,
		Size = props.Size,
		Position = props.Position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex,
	})
end

-- Strahlenkranz: langsam drehende Lichtstrahlen (Clock = Uhr-Bindung; Calm: stehen still).
-- Füllt ein Quadrat in der Mitte des Elternteils (Scale = Anteil an dessen kürzerer Seite).
-- Jeder Balken geht durch die Mitte und dreht sich um sie: zwei Strahlen je Balken.
function Parts.Rays(
	props: {
		Clock: any,
		Color: Color3,
		Scale: number?,
		Count: number?, -- Zahl der Strahlen (gerade)
		Transparency: number?,
		Calm: boolean?,
		Position: UDim2?,
		ZIndex: number?,
	}
)
	local beams = math.max(1, math.floor((props.Count or 12) / 2))
	local strength = props.Transparency or 0.55
	local rays: { [string]: any } = {
		Ratio = e("UIAspectRatioConstraint", { AspectRatio = 1 }),
	}
	for index = 1, beams do
		local base = index / beams * 180
		rays["R" .. index] = e("Frame", {
			BackgroundColor3 = props.Color,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(if index % 2 == 0 then 0.05 else 0.08, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = if props.Calm
				then base
				else props.Clock:map(function(time: number)
					return base + time * 7
				end),
			ZIndex = props.ZIndex,
		}, {
			Fade = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.3, 1 - (1 - strength) * 0.45),
					NumberSequenceKeypoint.new(0.5, strength),
					NumberSequenceKeypoint.new(0.7, 1 - (1 - strength) * 0.45),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
			Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
	end
	local scale = props.Scale or 1.3
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(scale, scale),
		Position = props.Position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex,
	}, rays)
end

---------------------------------------------------------------------------
-- Karte
---------------------------------------------------------------------------

export type CardProps = {
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Active: boolean,
	Accent: Color3, -- Leitfarbe des Inhalts (Verlauf oben)
	Rim: Color3?, -- Edelstein-Rand (Standard: Accent)
	LayoutOrder: number?,
	AutoSelect: boolean?,
	Calm: boolean?,
	Radius: number?,
	OnActivated: () -> (),
	children: any?,
}

-- Karte zum Antippen: Emaille-Verlauf in der Akzentfarbe, Edelstein-Rand, feine Innenlinie,
-- Glasglanz oben und eine dunkle Unterkante. Darüberfahren hebt sie an und lässt einen
-- Lichtstreif darüberlaufen, Drücken senkt sie. Gamepad-Auswahl: cremefarbener Ring.
function Parts.Card(props: CardProps)
	local calm = props.Calm == true
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, AutoSelect = props.AutoSelect })
	local sweep = Parts.useSweep(press.hovered, calm)
	local rim = props.Rim or props.Accent
	local radius = props.Radius or Theme.Radius.M
	local lit = props.Active or press.hovered

	local faceProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 1, -LIP),
		Position = press.sink:map(function(value: number)
			return UDim2.fromOffset(0, value * (LIP - 1))
		end),
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		faceProps[key] = handler
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Scale = not calm and e("UIScale", {
			Scale = press.scale:map(function(value: number)
				-- (etwas sanfter als bei Knöpfen: große Flächen wirken sonst unruhig)
				return 1 + (value - 1) * 0.6
			end),
		}),
		-- Unterkante: dunkle Emaille in der Randfarbe – gibt der Karte Tiefe
		Lip = e("Frame", {
			BackgroundColor3 = Theme.shadowOf(rim):Lerp(Theme.Colors.NightDeep, 0.55),
			Size = UDim2.new(1, 0, 1, -LIP),
			Position = UDim2.fromOffset(0, LIP),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
		}),
		-- Lichthof unter der aktiven Karte
		Halo = props.Active and Parts.Glow({
			Color = rim,
			Size = UDim2.new(1, 46, 1, 46),
			Transparency = 0.55,
			ZIndex = 0,
		}),
		Face = e("TextButton", faceProps, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
			Fill = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(
						0,
						props.Accent:Lerp(Theme.Colors.EnamelDeep, if lit then 0.5 else 0.66)
					),
					ColorSequenceKeypoint.new(0.55, Theme.Colors.Enamel:Lerp(Theme.Colors.EnamelDeep, 0.35)),
					ColorSequenceKeypoint.new(1, Theme.Colors.EnamelDeep),
				}),
			}),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = if press.selected then Theme.Colors.Cream else rim,
				Thickness = if press.selected then 3.5 elseif props.Active then 3 else 2,
				Transparency = if props.Active or press.selected then 0 elseif press.hovered then 0.1 else 0.4,
			}),
			-- feine helle Innenlinie: wie ein gefasster Edelstein
			Inner = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -8, 1, -8),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, math.max(2, radius - 4)) }),
				Line = e("UIStroke", {
					Color = rim:Lerp(Color3.new(1, 1, 1), 0.5),
					Thickness = 1,
					Transparency = if lit then 0.55 else 0.8,
				}),
			}),
			-- Glasglanz auf der oberen Hälfte
			Gloss = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
				Fade = e("UIGradient", {
					Rotation = 90,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.86),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
			Content = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 2,
			}, props.children),
			Shine = not calm and Parts.Shine({ Alpha = sweep, Radius = radius, ZIndex = 6 }),
		}),
	})
end

---------------------------------------------------------------------------
-- Preise und Zustände
---------------------------------------------------------------------------

-- Preisschild: Zeichen und Zahl, auf Wunsch als dunkle Pille (Plate).
--   Currency  "Robux" | Icon-Name (Stardust, Pumpkin ...) | nil (nur Text)
function Parts.Price(props: {
	Text: string,
	Currency: string?,
	Color: Color3?,
	TextSize: number?,
	Plate: boolean?,
	Rim: Color3?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
})
	local size = props.TextSize or Theme.TextSize.Small + 2
	local color = props.Color or Theme.Colors.Star
	local height = size + (if props.Plate then 14 else 8)
	local glyph: any = nil
	if props.Currency == "Robux" then
		glyph = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = Parts.RobuxImage,
			ImageColor3 = color,
			Size = UDim2.fromOffset(size, size),
			LayoutOrder = 1,
			ZIndex = props.ZIndex,
		})
	elseif props.Currency then
		glyph = e(Icon, {
			Name = props.Currency,
			Size = UDim2.fromOffset(size + 8, size + 8),
			LayoutOrder = 1,
			ZIndex = props.ZIndex,
		})
	end
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = if props.Plate then 0.12 else 1,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = props.Plate and e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = props.Plate and e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = props.Rim or color,
			Thickness = 1.5,
			Transparency = 0.45,
		}),
		Padding = props.Plate and e("UIPadding", {
			PaddingLeft = UDim.new(0, if glyph then 6 else 12),
			PaddingRight = UDim.new(0, 12),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Glyph = glyph,
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = size,
			TextColor3 = color,
			Size = UDim2.fromOffset(0, height),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			ZIndex = props.ZIndex,
		}),
	})
end

-- "Gehört dir": Minz-Pille mit Haken
function Parts.Owned(props: {
	Text: string,
	TextSize: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
})
	local size = props.TextSize or Theme.TextSize.Tiny + 1
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Mint,
		Size = UDim2.fromOffset(0, size + 14),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Shade = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Theme.Colors.Mint:Lerp(Color3.new(1, 1, 1), 0.25), Theme.Colors.Mint),
		}),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 12) }),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Check = e(Icon, {
			Name = "Check",
			Color = Theme.Colors.TextDark,
			Tint = true,
			Size = UDim2.fromOffset(size + 2, size + 2),
			LayoutOrder = 1,
			ZIndex = props.ZIndex,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Heavy,
			TextSize = size,
			TextColor3 = Theme.Colors.TextDark,
			Size = UDim2.fromOffset(0, size + 14),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			ZIndex = props.ZIndex,
		}),
	})
end

-- Kleine Pille mit Symbol und Text (Restzeit, Hinweise, Zustände)
function Parts.Chip(props: {
	Text: string,
	Icon: string?,
	Color: Color3?,
	Fill: Color3?,
	TextSize: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
})
	local size = props.TextSize or Theme.TextSize.Tiny
	local color = props.Color or Theme.Colors.BrassLight
	return e("Frame", {
		BackgroundColor3 = props.Fill or Theme.Colors.NightDeep,
		BackgroundTransparency = if props.Fill then 0 else 0.25,
		Size = UDim2.fromOffset(0, size + 14),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = not props.Fill and e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = color,
			Thickness = 1.2,
			Transparency = 0.55,
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, if props.Icon then 5 else 10),
			PaddingRight = UDim.new(0, 10),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon = props.Icon and e(Icon, {
			Name = props.Icon,
			Size = UDim2.fromOffset(size + 8, size + 8),
			LayoutOrder = 1,
			ZIndex = props.ZIndex,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = size,
			TextColor3 = color,
			Size = UDim2.fromOffset(0, size + 14),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			ZIndex = props.ZIndex,
		}),
	})
end

-- Kleines rundes Abzeichen mit einem Symbol (Art einer Belohnung in der Kartenecke)
function Parts.Badge(
	props: { Icon: string, Color: Color3, Size: number, Position: UDim2, AnchorPoint: Vector2? }
)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(props.Size, props.Size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		ZIndex = 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = props.Color,
			Thickness = 1.5,
			Transparency = 0.3,
		}),
		Icon = e(Icon, {
			Name = props.Icon,
			Size = UDim2.fromScale(0.82, 0.82),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 3,
		}),
	})
end

-- Abschnittstitel: Edelstein-Raute, Titel und eine feine Linie, die nach rechts ausläuft;
-- rechts optional etwas (z. B. die Restzeit)
function Parts.Section(props: {
	Title: string,
	Accent: Color3?,
	Height: number?,
	Size: UDim2?,
	Position: UDim2?,
	LayoutOrder: number?,
	Right: any?,
})
	local accent = props.Accent or Theme.Colors.Brass
	local height = props.Height or 32
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, height),
		Position = props.Position,
		LayoutOrder = props.LayoutOrder,
	}, {
		Gem = e("Frame", {
			BackgroundColor3 = accent,
			Size = UDim2.fromOffset(11, 11),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = 45,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 2) }),
			Shine = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.55), accent),
			}),
		}),
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 2,
			TextColor3 = Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromOffset(0, height),
			AutomaticSize = Enum.AutomaticSize.X,
			Position = UDim2.fromOffset(24, 0),
		}),
		Line = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -24, 0, 1),
			Position = UDim2.new(0, 24, 1, -2),
		}, {
			Fade = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.35),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
		Right = props.Right and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0.6, 0, 1, -4),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
			Item = props.Right,
		}),
	})
end

---------------------------------------------------------------------------
-- Große Ansicht
---------------------------------------------------------------------------

-- Fläche der großen Ansicht: Verlauf in der Akzentfarbe, Messing-Rand, Innenlinie
function Parts.Panel(props: {
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Accent: Color3,
	Padding: number?,
	LayoutOrder: number?,
	children: any?,
})
	local pad = props.Padding or 14
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
		Fill = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, props.Accent:Lerp(Theme.Colors.EnamelDeep, 0.7)),
				ColorSequenceKeypoint.new(0.5, Theme.Colors.EnamelDeep:Lerp(Theme.Colors.Enamel, 0.4)),
				ColorSequenceKeypoint.new(1, Theme.Colors.EnamelDeep),
			}),
		}),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.Colors.Brass,
			Thickness = 2,
			Transparency = 0.35,
		}),
		Inner = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 1, -10),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L - 5) }),
			Line = e("UIStroke", { Color = props.Accent, Thickness = 1, Transparency = 0.7 }),
		}),
		Body = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, pad),
				PaddingRight = UDim.new(0, pad),
				PaddingTop = UDim.new(0, pad),
				PaddingBottom = UDim.new(0, pad - 2),
			}),
			Content = e(React.Fragment, nil, props.children),
		}),
	})
end

-- Bühne für die große Vorschau: Strahlenkranz und Lichthof in der Akzentfarbe, darunter ein
-- kleiner Messing-Sockel; children liegen obenauf (3D-Vorschau, Icon)
function Parts.Stage(props: {
	Accent: Color3,
	Clock: any,
	Calm: boolean,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Pedestal: boolean?,
	children: any?,
})
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
	}, {
		Rays = Parts.Rays({
			Clock = props.Clock,
			Color = props.Accent:Lerp(Theme.Colors.StarPale, 0.2),
			Scale = 1.3,
			Position = UDim2.fromScale(0.5, 0.46),
			Calm = props.Calm,
			Transparency = 0.5,
		}),
		Glow = Parts.Glow({
			Color = props.Accent,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromScale(0.5, 0.46),
			Transparency = 0.25,
			Fit = true,
		}),
		-- Sockel: ein flacher Lichtfleck unter der Vorschau
		Pedestal = props.Pedestal ~= false and Parts.Glow({
			Color = props.Accent:Lerp(Theme.Colors.BrassLight, 0.4),
			Size = UDim2.fromScale(0.8, 0.16),
			Position = UDim2.fromScale(0.5, 0.88),
			Transparency = 0.35,
		}),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}, props.children),
	})
end

-- Hinweis unten in jeder Ansicht: alles Wichtige gibt es auch ohne Robux
function Parts.Fair(props: { Text: string?, Size: UDim2?, Position: UDim2?, AnchorPoint: Vector2? })
	local t = useApp.useLocale()
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, 34),
		Position = props.Position or UDim2.fromScale(0, 1),
		AnchorPoint = props.AnchorPoint or Vector2.new(0, 1),
	}, {
		Heart = e(Icon, {
			Name = "Heart",
			Size = UDim2.fromOffset(20, 20),
			Position = UDim2.fromScale(0, 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Text = e(Label, {
			Text = props.Text or t("shop.fair"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -26, 1, 0),
			Position = UDim2.fromOffset(26, 0),
		}),
	})
end

function Parts.Empty(props: { Text: string, Icon: string? })
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Icon = e(Icon, {
			Name = props.Icon or "Shop",
			Size = UDim2.fromOffset(96, 96),
			Position = UDim2.new(0.5, 0, 0.5, -30),
			AnchorPoint = Vector2.new(0.5, 1),
			Transparency = 0.3,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -80, 0, 60),
			Position = UDim2.new(0.5, 0, 0.5, -20),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
	})
end

---------------------------------------------------------------------------
-- Angebote (Sternenstaub, Kürbislichter): Karte und große Ansicht
---------------------------------------------------------------------------

-- Karte eines Angebots: Vorschau auf ihrem Lichthof, Art als Abzeichen in der Ecke, Name und
-- Preisschild (oder "Gehört dir"). Auf flachen Karten (Handy) steht der Name nur rechts.
function Parts.OfferCard(props: {
	Reward: RewardCore.Reward,
	Price: string,
	Currency: string,
	PriceColor: Color3?,
	Rim: Color3,
	Owned: boolean,
	Worn: boolean?,
	Active: boolean,
	Width: number,
	Height: number,
	LayoutOrder: number?,
	AutoSelect: boolean?,
	Calm: boolean,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local reward = props.Reward
	local accent = RewardView.color(reward)
	local flat = props.Height < 150
	local foot = if flat then 34 else 70
	return e(Parts.Card, {
		Size = UDim2.fromOffset(props.Width, props.Height),
		Active = props.Active,
		Accent = accent,
		Rim = props.Rim,
		LayoutOrder = props.LayoutOrder,
		AutoSelect = props.AutoSelect,
		Calm = props.Calm,
		OnActivated = props.OnActivated,
	}, {
		Glow = Parts.Glow({
			Color = accent,
			Size = UDim2.new(1, 10, 1, -foot + 16),
			Position = UDim2.new(0.5, 0, 0, (props.Height - LIP - foot) / 2 + 4),
			Transparency = if props.Active then 0.15 else 0.4,
		}),
		View = e(RewardView.View, {
			Reward = reward,
			Size = UDim2.new(1, -20, 1, -(foot + 10)),
			Position = UDim2.fromOffset(10, 8),
		}),
		Kind = e(Parts.Badge, {
			Icon = RewardView.icon(reward),
			Color = props.Rim,
			Size = if flat then 24 else 30,
			Position = UDim2.fromOffset(7, 7),
		}),
		Worn = props.Worn and e(Parts.Badge, {
			Icon = "Check",
			Color = Theme.Colors.Mint,
			Size = if flat then 24 else 30,
			Position = UDim2.new(1, -7, 0, 7),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Name = not flat and e(Label, {
			Text = RewardView.name(reward, t),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.Cream,
			Wrapped = true,
			Size = UDim2.new(1, -14, 0, 34),
			Position = UDim2.new(0, 7, 1, -(LIP + 68)),
		}),
		Price = if props.Owned
			then e(Parts.Owned, {
				Text = t("shop.owned"),
				TextSize = Theme.TextSize.Tiny,
				Position = UDim2.new(0.5, 0, 1, -(LIP + 5)),
				AnchorPoint = Vector2.new(0.5, 1),
			})
			else e(Parts.Price, {
				Text = props.Price,
				Currency = props.Currency,
				Color = props.PriceColor,
				Rim = props.Rim,
				TextSize = Theme.TextSize.Small,
				Plate = true,
				Position = UDim2.new(0.5, 0, 1, -(LIP + 4)),
				AnchorPoint = Vector2.new(0.5, 1),
			}),
	})
end

-- Große Ansicht einer Belohnung rechts: Bühne mit drehender Vorschau, Name, Art, Preis und
-- erst hier der Kauf-Knopf (bzw. Anlegen, wenn sie schon dir gehört)
function Parts.RewardDetail(
	props: {
		Reward: RewardCore.Reward,
		Rim: Color3,
		Height: number,
		Sub: string,
		SubWrapped: boolean?,
		Price: string,
		Currency: string,
		PriceColor: Color3,
		Owned: boolean,
		Enough: boolean,
		Missing: string?, -- "Dir fehlen noch 250" (nur wenn es nicht reicht)
		TooFew: string,
		Worn: boolean,
		Slot: string?,
		Note: string?, -- Hinweis ganz unten (Standard: fair)
		Clock: any,
		Calm: boolean,
		OnBuy: () -> (),
		OnWear: () -> (),
	}
)
	local t = useApp.useLocale()
	local reward = props.Reward
	local accent = RewardView.color(reward)
	local compact = props.Height < 400
	-- Maße von unten nach oben: Hinweis, Knopf, (fehlt noch), Preis, Art, Name, Bühne
	-- (ein eigener Hinweis ist oft länger als "fair": dann drei Zeilen)
	local noteHeight = if props.Note then (if compact then 46 else 52) elseif compact then 34 else 40
	local buttonHeight = if compact then 50 else 60
	local buttonBottom = noteHeight + 6
	local missingBottom = buttonBottom + buttonHeight + 2
	local priceCenter = buttonBottom + buttonHeight + (if compact then 34 else 44)
	local subHeight = if props.SubWrapped then 50 else 20
	local subBottom = priceCenter + (if compact then 20 else 26)
	local nameHeight = if compact then 28 else 34
	local nameBottom = subBottom + subHeight
	local stageBottom = nameBottom + nameHeight + 4
	return e(React.Fragment, nil, {
		Stage = e(Parts.Stage, {
			Accent = accent,
			Clock = props.Clock,
			Calm = props.Calm,
			Size = UDim2.new(1, 0, 1, -stageBottom),
		}, {
			Preview = e(RewardView.View, {
				Reward = reward,
				Spin = not props.Calm,
				Size = UDim2.fromScale(0.9, 0.9),
				Position = UDim2.fromScale(0.5, 0.46),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Kind = e(Parts.Chip, {
			Text = RewardView.kind(reward, t),
			Icon = RewardView.icon(reward),
			Color = props.Rim,
			ZIndex = 3,
		}),
		Name = e(Label, {
			Text = RewardView.name(reward, t),
			Font = Theme.Fonts.Display,
			TextSize = if compact then Theme.TextSize.Body else Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, 0, 0, nameHeight),
			Position = UDim2.new(0, 0, 1, -nameBottom),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Sub = e(Label, {
			Text = props.Sub,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = props.SubWrapped,
			Size = UDim2.new(1, 0, 0, subHeight),
			Position = UDim2.new(0, 0, 1, -subBottom),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Price = if props.Owned
			then e(Parts.Owned, {
				Text = t("shop.owned"),
				TextSize = Theme.TextSize.Small,
				Position = UDim2.new(0.5, 0, 1, -priceCenter),
				AnchorPoint = Vector2.new(0.5, 0.5),
			})
			else e(Parts.Price, {
				Text = props.Price,
				Currency = props.Currency,
				Color = if props.Enough then props.PriceColor else Theme.Colors.Danger,
				TextSize = if compact then Theme.TextSize.Body else Theme.TextSize.H3,
				Position = UDim2.new(0.5, 0, 1, -priceCenter),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		Missing = not props.Owned and not props.Enough and props.Missing and e(Label, {
			Text = props.Missing,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Danger:Lerp(Theme.Colors.Cream, 0.45),
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.new(0, 0, 1, -missingBottom),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Buy = not props.Owned and e(Button, {
			Text = if props.Enough then t("shop.buy") else props.TooFew,
			Variant = "Primary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.new(1, 0, 0, buttonHeight),
			Position = UDim2.new(0, 0, 1, -buttonBottom),
			AnchorPoint = Vector2.new(0, 1),
			Disabled = not props.Enough,
			Sound = "Open",
			OnActivated = props.OnBuy,
		}),
		Wear = props.Owned and props.Slot ~= nil and e(Button, {
			Text = t(if props.Worn then "shop.unwear" else "shop.wear"),
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.new(1, 0, 0, buttonHeight),
			Position = UDim2.new(0, 0, 1, -buttonBottom),
			AnchorPoint = Vector2.new(0, 1),
			OnActivated = props.OnWear,
		}),
		Note = e(Parts.Fair, {
			Text = props.Note,
			Size = UDim2.new(1, 0, 0, noteHeight),
		}),
	})
end

return Parts
