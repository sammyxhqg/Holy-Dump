--!strict
-- Neues Abzeichen: kleine Karte oben rechts (eigene Ebene SF_BadgeUnlock, in allen Places).
-- Die runde Medaille springt federnd herein, ein Lichtring und Funken platzen um sie herum,
-- ein Glanz streicht über sie; daneben "Neues Abzeichen!" und der Name in den Farben seiner
-- Seltenheit (Client.BadgeLook: legendär Gold-Rosa-Violett, episch zweifarbig, sonst einfarbig).
-- "Zeigen" legt es gleich übers Namensschild. Nach ein paar Sekunden gleitet sie hinaus.
--
-- Wann und was gezeigt wird, entscheidet der BadgeUnlockController (Schlange, warten auf Menüs
-- und Cutscenes). Die Karte liegt unter den HUD-Knöpfen oben rechts (Client.HudSpace).
-- "Bewegung reduzieren": kein Federn, keine Funken, kein Glanz – sie blendet nur sanft ein.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local BadgeLook = require(Shared.Client.BadgeLook)
local BadgeMedal = require(Shared.UI.Components.BadgeMedal)
local BadgeUnlockController = require(Shared.Client.Controllers.BadgeUnlockController)
local Button = require(Shared.UI.Components.Button)
local HudSpace = require(Shared.Client.HudSpace)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local ScaledScreen = require(Shared.UI.Components.ScaledScreen)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local e = React.createElement

local WIDTH, HEIGHT = 340, 100
local MEDAL = 92
-- Medaille ragt links über die Karte hinaus
local MEDAL_X = 30
local TEXT_LEFT = 86
local SPARKS = 8
-- Ablauf (Sekunden nach dem Erscheinen)
local POP_AT, RING_AT, SPARK_AT = 0.12, 0.22, 0.2
local RING_TIME, SPARK_TIME = 0.75, 0.95
local SHINES = { 0.75, 3.1 }
local SHINE_TIME = 0.65

local localPlayer = Players.LocalPlayer

-- 0..1 im Zeitfenster [start, start + length]
local function phase(clock: number, start: number, length: number): number
	return math.clamp((clock - start) / length, 0, 1)
end

-- gedämpfte Feder: 0 -> über 1 hinaus -> 1
local function spring(t: number): number
	if t <= 0 then
		return 0
	end
	return 1 - math.exp(-7 * t) * math.cos(12 * t)
end

local function easeOut(t: number): number
	return 1 - (1 - t) ^ 3
end

local function sequence(colors: { Color3 }): ColorSequence
	if #colors <= 1 then
		return ColorSequence.new(colors[1] or Theme.Colors.Cream)
	end
	local keys = {}
	for index, color in colors do
		table.insert(keys, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keys)
end

-- Lichtring, der sich ausbreitet und verblasst
local function Ring(props: { Clock: any, Start: number, Color: Color3, Grow: number })
	local function progress(clock: number): number
		return easeOut(phase(clock, props.Start, RING_TIME))
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = props.Clock:map(function(clock: number)
			local size = MEDAL * 0.7 + progress(clock) * props.Grow
			return UDim2.fromOffset(size, size)
		end),
		Visible = props.Clock:map(function(clock: number)
			return clock >= props.Start and clock <= props.Start + RING_TIME
		end),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Stroke = e("UIStroke", {
			Color = props.Color,
			Thickness = props.Clock:map(function(clock: number)
				return 1 + (1 - progress(clock)) * 5
			end),
			Transparency = props.Clock:map(function(clock: number)
				return 0.1 + progress(clock) * 0.9
			end),
		}),
	})
end

-- Ein Funke: fliegt im Winkel angle nach außen, dreht sich, verblasst
local function Spark(props: { Clock: any, Angle: number, Color: Color3, Reach: number, Delay: number })
	local direction = Vector2.new(math.cos(props.Angle), math.sin(props.Angle))
	local function progress(clock: number): number
		return phase(clock, SPARK_AT + props.Delay, SPARK_TIME)
	end
	return e(Icon, {
		Name = "Sparkle",
		Color = props.Color,
		Tint = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = props.Clock:map(function(clock: number)
			local offset = direction * (MEDAL * 0.32 + easeOut(progress(clock)) * props.Reach)
			return UDim2.new(0.5, offset.X, 0.5, offset.Y)
		end),
		Size = props.Clock:map(function(clock: number)
			local t = progress(clock)
			local size = 22 * math.sin(math.min(t * 1.4, 1) * math.pi * 0.5 + 0.2) * (1 - t * 0.55)
			return UDim2.fromOffset(size, size)
		end),
		Rotation = props.Clock:map(function(clock: number)
			return progress(clock) * 200
		end),
		Transparency = props.Clock:map(function(clock: number)
			local t = progress(clock)
			return if t <= 0 or t >= 1 then 1 else t * t
		end),
	})
end

-- Medaille mit Leuchten, Ring, Funken und Glanz
local function Medal(props: {
	Look: BadgeLook.Look,
	Colors: { Color3 },
	Rarity: string,
	Clock: any,
	Calm: boolean,
	Fade: any,
})
	local clock = props.Clock
	local calm = props.Calm
	local accent = props.Colors[1] or Theme.Colors.Star
	local children: { [string]: any } = {
		-- weiches Leuchten in der Farbe der Seltenheit (pulsiert leicht)
		Glow = e(Icon, {
			Name = "Glow",
			Color = accent,
			Tint = true,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(MEDAL * 1.9, MEDAL * 1.9),
			Transparency = React.joinBindings({ clock = clock, fade = props.Fade }):map(function(values)
				local pulse = if calm then 0 else math.sin(values.clock * 2.4) * 0.08
				local appear = if calm then 1 else phase(values.clock, POP_AT, 0.4)
				return 1 - (1 - (0.42 + pulse)) * appear * (1 - values.fade)
			end),
			ZIndex = 1,
		}),
		Body = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(MEDAL, MEDAL),
			GroupTransparency = props.Fade,
			Rotation = if calm
				then 0
				else clock:map(function(value: number)
					return (1 - spring(value - POP_AT)) * -18
				end),
			ZIndex = 3,
		}, {
			-- (rund beschnitten: so bleibt der Glanz auf der Medaille)
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Scale = not calm and e("UIScale", {
				Scale = clock:map(function(value: number)
					return math.max(0.01, spring(value - POP_AT))
				end),
			}),
			Medal = e(BadgeMedal, { Look = props.Look, Size = UDim2.fromScale(1, 1) }),
			Shine = not calm and e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromScale(0.34, 1.8),
				Rotation = 24,
				Position = clock:map(function(value: number)
					for _, start in SHINES do
						local t = phase(value, start, SHINE_TIME)
						if t > 0 and t < 1 then
							return UDim2.fromScale(-0.4 + easeOut(t) * 1.8, 0.5)
						end
					end
					return UDim2.fromScale(-1, 0.5)
				end),
				ZIndex = 4,
			}, {
				Soft = e("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.35),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
		}),
	}
	if not calm then
		children.Ring = e(Ring, { Clock = clock, Start = RING_AT, Color = accent, Grow = 120 })
		if props.Rarity == "Legendary" then
			children.Ring2 = e(Ring, {
				Clock = clock,
				Start = RING_AT + 0.22,
				Color = props.Colors[#props.Colors] or accent,
				Grow = 90,
			})
		end
		for index = 1, SPARKS do
			local angle = (index - 1) / SPARKS * math.pi * 2 - math.pi / 2 + (index % 2) * 0.3
			children["Spark" .. index] = e(Spark, {
				Clock = clock,
				Angle = angle,
				Color = props.Colors[(index - 1) % #props.Colors + 1] or accent,
				Reach = if index % 2 == 0 then 40 else 62,
				Delay = (index % 3) * 0.04,
			})
		end
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, MEDAL_X, 0.5, 0),
		Size = UDim2.fromOffset(MEDAL, MEDAL),
		ZIndex = 3,
	}, children)
end

local function Card(props: { Entry: BadgeUnlockController.Entry, Visible: boolean, Top: number })
	local t = useApp.useLocale()
	local calm = useApp.useSetting("ReduceMotion") == true
	local mounted = useMotion.useMounted()
	local shown = props.Visible and mounted
	local progress = useMotion.useAnimatedValue(if shown then 1 else 0, Theme.Motion.Slide)
	local top = useMotion.useAnimatedValue(props.Top, Theme.Motion.Smooth)
	local clock = useMotion.useClock(props.Visible)
	local id = props.Entry.Id
	local worn, setWorn = React.useState(BadgeUnlockController.isWorn(localPlayer, id))

	React.useEffect(function()
		local connection = localPlayer:GetAttributeChangedSignal("SF_Badge"):Connect(function()
			setWorn(BadgeUnlockController.isWorn(localPlayer, id))
		end)
		return function()
			connection:Disconnect()
		end
	end, { id })

	local look = BadgeLook.of({ Kind = "Achievement", Id = id })
	if not look then
		return nil
	end
	local rarity = BadgeLook.rarity(id)
	local fade = progress:map(function(value: number)
		return 1 - value
	end)
	local slide = if calm then 24 else WIDTH + MEDAL

	return e("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Position = React.joinBindings({ progress = progress, top = top }):map(function(values)
			return UDim2.new(1, -Theme.Spacing.M + (1 - values.progress) * slide, 0, values.top)
		end),
		ZIndex = Theme.ZIndex.Toast,
	}, {
		Body = e("CanvasGroup", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			GroupTransparency = fade,
			ZIndex = 1,
		}, {
			Plaque = e(Plaque, { Radius = 30 }),
			-- feiner Schimmer in der Farbe der Seltenheit am oberen Rand
			Edge = rarity ~= "Common" and e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 10, 0, 5),
				Size = UDim2.new(1, -90, 0, 3),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Colors = e("UIGradient", {
					Color = sequence(look.Colors),
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.1),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
			Title = e(Label, {
				Text = t("badgeUnlock.title"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.StarPale,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -TEXT_LEFT - 14, 0, 20),
				Position = UDim2.fromOffset(TEXT_LEFT, 12),
			}),
			Name = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = t(look.NameKey),
				FontFace = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextScaled = true,
				TextColor3 = if #look.Colors > 1 then Color3.new(1, 1, 1) else look.Colors[1],
				TextXAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -TEXT_LEFT - 14, 0, 30),
				Position = UDim2.fromOffset(TEXT_LEFT, 31),
			}, {
				Limit = e("UITextSizeConstraint", { MaxTextSize = Theme.TextSize.H3, MinTextSize = 14 }),
				Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 2 }),
				-- Verlauf für seltene Abzeichen; er wandert sanft hin und her
				Colors = #look.Colors > 1 and e("UIGradient", {
					Color = sequence(look.Colors),
					Offset = if calm
						then Vector2.zero
						else clock:map(function(value: number)
							return Vector2.new(math.sin(value * 1.3) * 0.12, 0)
						end),
				}),
			}),
			Rarity = e(Label, {
				Text = t("badgeUnlock.rarity." .. rarity),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = if rarity == "Common" then Theme.Colors.CreamMuted else look.Colors[1],
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -TEXT_LEFT - 118, 0, 26),
				Position = UDim2.fromOffset(TEXT_LEFT, 64),
			}),
			Worn = worn and e(Label, {
				Text = t("badge.worn"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.Star,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(130, 26),
				Position = UDim2.new(1, -16, 0, 64),
				AnchorPoint = Vector2.new(1, 0),
			}),
			Show = not worn and e(Button, {
				Text = t("badge.show"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.fromOffset(100, 36),
				Position = UDim2.new(1, -14, 0, 58),
				AnchorPoint = Vector2.new(1, 0),
				Sound = "Sparkle",
				OnActivated = function()
					BadgeUnlockController.wear(id)
				end,
			}),
		}),
		Medal = e(Medal, {
			Look = look,
			Colors = look.Colors,
			Rarity = rarity,
			Clock = clock,
			Calm = calm,
			Fade = fade,
		}),
	})
end

local function BadgeUnlock()
	local state: BadgeUnlockController.State = useStore(
		BadgeUnlockController.Store,
		function(value: BadgeUnlockController.State)
			return value
		end
	)
	local space = useStore(HudSpace.Store, function(value: { [string]: number })
		return HudSpace.bottom(value)
	end)
	local scale = useViewport.useUIScale()
	-- Lage dieser Ebene auf dem Bildschirm (HudSpace meldet Bildschirm-Pixel)
	local origin, setOrigin = React.useState(0)
	local top = Theme.Spacing.M
	if space then
		top = math.max(top, (space - origin) / scale + Theme.Spacing.S)
	end
	local current = state.current

	return e(ScaledScreen, {
		Name = "SF_BadgeUnlock",
		DisplayOrder = 6,
		Insets = Enum.ScreenInsets.CoreUISafeInsets,
	}, {
		Root = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			[React.Change.AbsolutePosition] = function(frame: Frame)
				setOrigin(frame.AbsolutePosition.Y)
			end,
		}, {
			-- (neuer Schlüssel je Karte: jede beginnt ihre Animation von vorn)
			[if current then "Badge" .. current.Serial else "None"] = current and e(Card, {
				Entry = current,
				Visible = state.visible,
				Top = top,
			}),
		}),
	})
end

return BadgeUnlock
