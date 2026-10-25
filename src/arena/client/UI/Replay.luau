--!strict
-- Oberfläche der Wiederholung (Highlight) – wie eine Sportübertragung für Kinder:
--   Einstieg   Weißblitz (Player über Feel), Kinobalken fahren von oben und unten herein,
--              "WIEDERHOLUNG" schlägt Buchstabe für Buchstabe in Gold ein und fliegt dann als
--              kleines Abzeichen mit pulsierendem Stern nach links oben in den Balken
--   Bauchbinde links unten: runder Avatar im Teamfarben-Ring, Name, der Moment ("TOR!" …),
--              gleitet mit Federung herein, Funken, Glanz
--   Zeitlupe   Chip "ZEITLUPE" mit tickender Uhr, Vignette, ein Akzent-Glanz zieht übers Bild
--              (das Entsättigen macht der Player)
--   Zeitleiste unten im Balken: Fortschritt in Spielzeit (wird in der Zeitlupe langsam), ein
--              Stern beim Moment, der beim Passieren mit Ring und Funken zerplatzt
--   Ausstieg   Balken fahren hinaus, Blitz
-- Die Uhr (useMotion.useClock) startet mit der Wiederholung; die Zeitpunkte stehen im Plan
-- des Players (Replay/Player.plan) – Kamera, Töne und Oberfläche laufen so im Gleichtakt.
-- "Bewegung reduzieren": weiche Einblendungen statt Federn, Funken und Glanz.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Arena)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local ArenaController = require(script.Parent.Parent.ArenaController)
local Feel = require(script.Parent.Parent.Feel)
local ReplayPlayer = require(script.Parent.Parent.Replay.Player)
local ArenaUI = require(script.Parent.ArenaUI)
local Fx = require(script.Parent.Fx)
local TitleText = require(script.Parent.TitleText)

local e = React.createElement

local TEAM_COLORS = { Theme.Colors.Coral, Theme.Colors.Cyan }

-- Zeitpunkte des Einstiegs (Sekunden ab dem Start)
local BARS_IN = 0.05
local TITLE_AT = 0.08
local FLY_AT = 1.2 -- der Titel fliegt ins Abzeichen
local FLY_TIME = 0.5
local CARD_AT = 1.0 -- Bauchbinde

local Replay = {}

-- 0..1: wie weit die Balken am Ende schon hinausgefahren sind (was in ihnen sitzt, fährt mit)
local function barsOut(plan: ReplayPlayer.Plan, time: number): number
	return Fx.ease(
		Fx.span(time, plan.OutroAt - 0.05, plan.Total - plan.OutroAt),
		Enum.EasingStyle.Cubic,
		Enum.EasingDirection.In
	)
end

local function useCalm(): boolean
	return useApp.useSetting("ReduceMotion") == true
end

local function accentOf(mode: string): Color3
	local def = Config.ModeById[mode]
	return if def then (Theme.Colors :: any)[def.Accent] or Theme.Colors.Star else Theme.Colors.Star
end

-- Zeilen der Bauchbinde: groß der Moment ("Schweif trifft – TOR!", der Name steckt schon
-- drin), klein darunter das Team bzw. der Modus
local function cardTexts(state: ArenaController.State, highlight: { [string]: any }): (string, string)
	local id = highlight.Id
	local member = if type(id) == "number" then state.members[id] else nil
	local by = if type(highlight.By) == "number" then state.members[highlight.By] else nil
	local team = tonumber(highlight.Team) or 0
	local name = if member
		then member.Name
		elseif team >= 1 then ArenaUI.text("arena.replay.team" .. team)
		else ArenaUI.text("arena.mode." .. state.mode)
	local args: { [string]: any } = {}
	for key, value in highlight.Args or {} do
		if type(value) == "number" or type(value) == "string" then
			args[key] = value
		end
	end
	args.name = name
	args.a = name
	args.b = if by then by.Name else "?"
	local key = `arena.{state.mode}.replay.{highlight.Kind}`
	if not ArenaUI.has(key) then
		key = "arena.replay.moment"
	end
	local sub = if team >= 1
		then ArenaUI.text("arena.replay.team" .. team)
		else ArenaUI.text("arena.mode." .. state.mode)
	return ArenaUI.text(key, args), sub
end

---------------------------------------------------------------------------
-- Kinobalken
---------------------------------------------------------------------------

local function Bars(props: { Clock: any, Height: number, Total: number, OutroAt: number, Calm: boolean })
	local slide = props.Clock:map(function(time: number)
		local enter = Fx.ease(Fx.span(time, BARS_IN, 0.45), Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
		local leave = Fx.ease(
			Fx.span(time, props.OutroAt - 0.05, props.Total - props.OutroAt),
			Enum.EasingStyle.Cubic,
			Enum.EasingDirection.In
		)
		return enter * (1 - leave)
	end)
	local height = props.Height
	-- (über den Rand hinaus, damit auch die CoreUI-Ränder schwarz sind)
	local function bar(top: boolean)
		return e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 400, 0, height + 200),
			Position = slide:map(function(value: number)
				local hidden = height + 200
				local shown = if top then -200 else -height
				local y = if top then shown - hidden * (1 - value) else shown + hidden * (1 - value)
				return UDim2.new(0, -200, if top then 0 else 1, y)
			end),
			ZIndex = 2,
		}, {
			-- feine Goldkante zur Bildseite hin
			Edge = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 3),
				Position = if top then UDim2.new(0, 0, 1, -3) else UDim2.fromOffset(0, 0),
				ZIndex = 3,
			}, {
				Gold = Fx.gold(0),
			}),
		})
	end
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, {
		Top = bar(true),
		Bottom = bar(false),
	})
end

---------------------------------------------------------------------------
-- Titel "WIEDERHOLUNG" -> Abzeichen
---------------------------------------------------------------------------

local function Title(props: {
	Clock: any,
	Plan: ReplayPlayer.Plan,
	Text: string,
	Canvas: Vector2,
	BarHeight: number,
	Total: number,
	OutroAt: number,
	Calm: boolean,
	Accent: Color3,
})
	local canvas = props.Canvas
	local big = TitleText.fit(props.Text, if canvas.X < 700 then 76 else 108, canvas.X - 80)
	local width = TitleText.measure(props.Text, big)
	local small = if canvas.X < 700 then 22 else 28
	local scale = small / big
	local starSize = small * 1.35
	local badgeWidth = width * scale + starSize + 34
	local badgeHeight = math.min(props.BarHeight - 14, small * 1.15 + 18)
	local badgeY = props.BarHeight * 0.5
	-- Ziel der Mitte des Titels im Abzeichen
	local endX = 18 + starSize + 18 + width * scale * 0.5
	local fly = props.Clock:map(function(time: number)
		return Fx.ease(Fx.span(time, FLY_AT, FLY_TIME), Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
	end)
	-- mit den Balken hinaus
	local away = props.Clock:map(function(time: number)
		return barsOut(props.Plan, time)
	end)
	local badgeIn = props.Clock:map(function(time: number)
		return Fx.span(time, FLY_AT + FLY_TIME * 0.6, 0.35)
	end)

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20 }, {
		-- Strahlen und Schein hinter dem Einschlag (vergehen beim Abflug)
		Burst = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(10, 10),
			Position = UDim2.fromScale(0.5, 0.42),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 20,
		}, {
			Glow = e(Fx.Glow, {
				Color = Theme.Colors.StarWarm,
				Size = UDim2.fromOffset(big * 9, big * 3.2),
				Transparency = props.Clock:map(function(time: number)
					local rise = Fx.ease(Fx.span(time, TITLE_AT, 0.3))
					local fade = Fx.span(time, FLY_AT - 0.1, 0.35)
					return 1 - 0.55 * rise * (1 - fade)
				end),
				ZIndex = 20,
			}),
			-- (die Strahlen drehen sich um ihre eigene Mitte: ihr Kranz liegt ein Viertel ihrer
			-- Größe über dem Ankerpunkt – darum tiefer ansetzen, damit er hinter dem Titel steht)
			Rays = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(10, 10),
				Position = UDim2.new(0.5, 0, 0.5, big * 5.5 * 0.25),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 20,
			}, {
				Fan = e(Fx.Rays, {
					Clock = props.Clock,
					Color = Theme.Colors.Star,
					Size = big * 5.5,
					Count = 14,
					Calm = props.Calm,
					Transparency = props.Clock:map(function(time: number)
						local rise = Fx.span(time, TITLE_AT + 0.05, 0.3)
						local fade = Fx.span(time, FLY_AT - 0.15, 0.3)
						return 1 - 0.5 * rise * (1 - fade)
					end),
					ZIndex = 20,
				}),
			}),
			Sparks = e(Fx.Sparks, {
				Clock = props.Clock,
				Start = TITLE_AT + 0.25,
				Count = Feel.budget(22),
				Distance = big * 3.4,
				Size = big * 0.32,
				Calm = props.Calm,
				Seed = 41,
				ZIndex = 24,
			}),
		}),
		-- das Abzeichen links oben im Balken
		Badge = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightLift,
			BackgroundTransparency = 0.05,
			Size = UDim2.fromOffset(badgeWidth, badgeHeight),
			Position = away:map(function(value: number)
				return UDim2.fromOffset(16, badgeY - value * (props.BarHeight + 200))
			end),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 21,
		}, {
			Scale = e("UIScale", {
				Scale = badgeIn:map(function(value: number)
					if value <= 0 then
						return 0.001
					end
					return if props.Calm then 1 else Fx.pop(value)
				end),
			}),
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Fill = Fx.blend(Theme.Colors.NightLift, Theme.Colors.NightDeep, 90),
			Rim = e("UIStroke", {
				Color = Theme.Colors.Star,
				Thickness = 2.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			-- pulsierender Stern statt REC-Punkt
			Star = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(starSize, starSize),
				Position = UDim2.new(0, 10, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				ZIndex = 23,
			}, {
				Pulse = e("UIScale", {
					Scale = props.Clock:map(function(time: number)
						if props.Calm then
							return 1
						end
						local beat = math.sin(time * 5) * 0.5 + 0.5
						return 0.9 + 0.22 * beat * beat
					end),
				}),
				Glow = e(Fx.Glow, {
					Color = props.Accent,
					Size = UDim2.fromScale(2.4, 2.4),
					Transparency = props.Clock:map(function(time: number)
						return if props.Calm then 0.5 else 0.35 + 0.3 * math.sin(time * 5)
					end),
					ZIndex = 22,
				}),
				Image = e(Icon, {
					Name = "Star",
					Color = Theme.Colors.Star,
					Tint = true,
					Size = UDim2.fromScale(1, 1),
					Rotation = props.Clock:map(function(time: number)
						return if props.Calm then 0 else time * 40
					end),
					ZIndex = 24,
				}),
			}),
			Shine = e(Fx.Shine, {
				Clock = props.Clock,
				Delay = FLY_AT + FLY_TIME + 0.4,
				Period = 2.6,
				Calm = props.Calm,
				Radius = math.floor(badgeHeight / 2),
				Transparency = 0.6,
				ZIndex = 26,
			}),
		}),
		-- der Titel selbst: schlägt in der Mitte ein, fliegt dann ins Abzeichen
		Mover = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, big * 1.15),
			Position = props.Clock:map(function(time: number)
				local a = fly:getValue()
				local outro = away:getValue()
				local startX, startY = canvas.X * 0.5, canvas.Y * 0.42
				local y = startY + (badgeY - startY) * a - outro * (props.BarHeight + 200)
				return UDim2.fromOffset(startX + (endX - startX) * a, y)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 25,
		}, {
			Scale = e("UIScale", {
				Scale = fly:map(function(value: number)
					return 1 + (scale - 1) * value
				end),
			}),
			Text = e(TitleText.Title, {
				Text = props.Text,
				TextSize = big,
				Clock = props.Clock,
				Start = TITLE_AT,
				Stagger = 0.045,
				Calm = props.Calm,
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 25,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Bauchbinde
---------------------------------------------------------------------------

local function NameCard(props: {
	Clock: any,
	State: ArenaController.State,
	Highlight: { [string]: any },
	BarHeight: number,
	Compact: boolean,
	OutroAt: number,
	Calm: boolean,
})
	local t = useApp.useLocale()
	local state = props.State
	local highlight = props.Highlight
	local id = highlight.Id
	local member = if type(id) == "number" then state.members[id] else nil
	local team = if member then member.Team else (tonumber(highlight.Team) or 0)
	local color = if team >= 1
		then TEAM_COLORS[team]
		elseif id == state.you then Theme.Colors.Star
		else Theme.Colors.StarPale
	local name, moment = cardTexts(state, highlight)
	local userId = if member and member.UserId then member.UserId else nil
	local size = if props.Compact then 66 else 86
	local height = if props.Compact then 64 else 78
	-- Breite nach der Überschrift: wächst mit dem Text bis zu einer Grenze, darüber wird die
	-- Schrift kleiner (lange Momente wie "… weckt ein Sternbild-Tier!")
	local headSize = if props.Compact then Theme.TextSize.H3 - 2 else Theme.TextSize.H2 - 2
	local textRoom = size * 0.5 + 34
	local width = math.clamp(
		TitleText.measure(name, headSize) + textRoom,
		if props.Compact then 300 else 420,
		if props.Compact then 360 else 640
	)
	headSize = TitleText.fit(name, headSize, width - textRoom)
	local leave = props.OutroAt - 0.45

	local enter = props.Clock:map(function(time: number)
		return Fx.span(time, CARD_AT, 0.6)
	end)
	local out = props.Clock:map(function(time: number)
		return Fx.ease(Fx.span(time, leave, 0.4), Enum.EasingStyle.Back, Enum.EasingDirection.In)
	end)
	local textIn = props.Clock:map(function(time: number)
		return Fx.ease(Fx.span(time, CARD_AT + 0.22, 0.4))
	end)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width + size * 0.5, size + 30),
		Position = props.Clock:map(function(time: number)
			local a = enter:getValue()
			local x = if props.Calm then 0 else (1 - Fx.pop(a)) * -(width + 120)
			return UDim2.new(0, 24 + x - out:getValue() * (width + 160), 1, -props.BarHeight - 16)
		end),
		AnchorPoint = Vector2.new(0, 1),
		Visible = enter:map(function(value: number)
			return value > 0
		end),
		ZIndex = 30,
	}, {
		-- Platte mit Teamfarbe, Goldrand und Glanz
		Plate = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = if props.Calm
				then enter:map(function(value: number)
					return 1 - value
				end)
				else 0,
			Size = UDim2.fromOffset(width, height),
			Position = UDim2.new(0, size * 0.5, 1, -size * 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 30,
		}, {
			Body = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				Size = UDim2.fromScale(1, 1),
				ZIndex = 30,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 18) }),
				Fill = e("UIGradient", {
					Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, color:Lerp(Theme.Colors.NightDeep, 0.25)),
						ColorSequenceKeypoint.new(0.35, color:Lerp(Theme.Colors.NightDeep, 0.65)),
						ColorSequenceKeypoint.new(1, Theme.Colors.NightDeep),
					}),
				}),
				Rim = e("UIStroke", {
					Color = Theme.Colors.Star,
					Thickness = 2.5,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				Shine = e(Fx.Shine, {
					Clock = props.Clock,
					Delay = CARD_AT + 0.55,
					Period = 3.2,
					Calm = props.Calm,
					Radius = 18,
					Transparency = 0.55,
					ZIndex = 36,
				}),
				Name = e(Label, {
					Text = name,
					Font = Theme.Fonts.Title,
					TextSize = headSize,
					TextColor3 = Theme.Colors.StarWhite,
					Stroke = Theme.Colors.Outline,
					StrokeThickness = 2.5,
					XAlignment = Enum.TextXAlignment.Left,
					TextTransparency = textIn:map(function(value: number)
						return 1 - value
					end),
					Size = UDim2.new(1, -(size * 0.5 + 26), 0.5, 0),
					Position = textIn:map(function(value: number)
						return UDim2.fromOffset(size * 0.5 + 16 + (1 - value) * 24, 4)
					end),
					ZIndex = 33,
				}),
				Moment = e(Label, {
					Text = moment,
					Font = Theme.Fonts.Display,
					TextSize = if props.Compact then Theme.TextSize.Small - 2 else Theme.TextSize.Body - 2,
					TextColor3 = Theme.Colors.StarPale,
					XAlignment = Enum.TextXAlignment.Left,
					TextTransparency = props.Clock:map(function(time: number)
						return 1 - Fx.span(time, CARD_AT + 0.4, 0.3)
					end),
					Size = UDim2.new(1, -(size * 0.5 + 26), 0.42, 0),
					Position = props.Clock:map(function(time: number)
						local a = Fx.ease(Fx.span(time, CARD_AT + 0.4, 0.4))
						return UDim2.new(0, size * 0.5 + 16 + (1 - a) * 30, 0.52, 0)
					end),
					ZIndex = 33,
				}),
			}),
		}),
		-- Schildchen "HIGHLIGHT" über der Platte
		Tag = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 26),
			-- (rechts oben, fast ganz über der Kante: darunter steht die Überschrift)
			Position = UDim2.new(0, size * 0.5 + width - 18, 1, -size * 0.5 - height * 0.5),
			AnchorPoint = Vector2.new(1, 0.85),
			ZIndex = 37,
		}, {
			Pop = e("UIScale", {
				Scale = props.Clock:map(function(time: number)
					local a = Fx.span(time, CARD_AT + 0.35, 0.35)
					if a <= 0 then
						return 0.001
					end
					return if props.Calm then 1 else Fx.pop(a)
				end),
			}),
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Fill = Fx.gold(),
			Rim = e("UIStroke", {
				Color = Theme.Colors.Outline,
				Thickness = 2,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
			Text = e(Label, {
				Text = t("arena.replay.tag"),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.TextDark,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				ZIndex = 38,
			}),
		}),
		-- runder Avatar im Teamfarben-Ring (Bots: Stern auf Teamfarbe)
		Face = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size),
			Position = UDim2.new(0, 0, 1, -size * 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 40,
		}, {
			Pop = e("UIScale", {
				Scale = props.Clock:map(function(time: number)
					local a = Fx.span(time, CARD_AT + 0.12, 0.45)
					if props.Calm then
						return 1
					end
					return if a <= 0 then 0.001 else Fx.slam(a, 1.7)
				end),
			}),
			Glow = e(Fx.Glow, {
				Color = color,
				Size = UDim2.fromScale(2, 2),
				Transparency = 0.45,
				ZIndex = 0,
			}),
			Picture = if userId
				then e(Avatar, {
					UserId = userId,
					Size = size,
					Color = color,
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				})
				else e("Frame", {
					BackgroundColor3 = color:Lerp(Theme.Colors.NightDeep, 0.35),
					Size = UDim2.fromScale(1, 1),
					ZIndex = 41,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Rim = e("UIStroke", { Color = color, Thickness = 4 }),
					Star = e(Icon, {
						Name = "Star",
						Color = Theme.Colors.StarWhite,
						Tint = true,
						Size = UDim2.fromScale(0.58, 0.58),
						Position = UDim2.fromScale(0.5, 0.5),
						AnchorPoint = Vector2.new(0.5, 0.5),
						ZIndex = 42,
					}),
				}),
			Sparks = e(Fx.Sparks, {
				Clock = props.Clock,
				Start = CARD_AT + 0.2,
				Count = Feel.budget(16),
				Distance = size * 1.9,
				Size = 24,
				Colors = { color, Theme.Colors.Star, Theme.Colors.StarWhite },
				Calm = props.Calm,
				Seed = 17,
				ZIndex = 45,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Zeitlupe: Chip, Vignette, Akzent-Glanz
---------------------------------------------------------------------------

local function SlowMo(props: {
	Clock: any,
	Plan: ReplayPlayer.Plan,
	BarHeight: number,
	Accent: Color3,
	Calm: boolean,
	Text: string,
})
	local plan = props.Plan
	local weight = props.Clock:map(function(time: number)
		local slow = ReplayPlayer.weights(plan, time, props.Calm)
		return slow
	end)
	local function vignette(rotation: number)
		return e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BorderSizePixel = 0,
			BackgroundTransparency = weight:map(function(value: number)
				return 1 - 0.6 * value
			end),
			Size = UDim2.new(1, 400, 1, 400),
			Position = UDim2.fromOffset(-200, -200),
			ZIndex = 1,
		}, {
			Fade = e("UIGradient", {
				Rotation = rotation,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.3, 0.85),
					NumberSequenceKeypoint.new(0.7, 0.85),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
		})
	end
	-- (über den Kinobalken: der Chip sitzt im oberen Balken)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, {
		VignetteY = vignette(90),
		VignetteX = vignette(0),
		-- ein Glanz in Akzentfarbe zieht einmal schräg übers Bild, wenn die Zeit langsam wird
		Sheen = not props.Calm and e("Frame", {
			BackgroundColor3 = props.Accent:Lerp(Color3.new(1, 1, 1), 0.4),
			BorderSizePixel = 0,
			BackgroundTransparency = 0,
			Size = UDim2.new(1, 400, 1, 400),
			Position = UDim2.fromOffset(-200, -200),
			ZIndex = 3,
		}, {
			Band = e("UIGradient", {
				Rotation = 25,
				Offset = props.Clock:map(function(time: number)
					local a = Fx.span(time, plan.SlowFrom - 0.15, 0.9)
					return Vector2.new(
						-1.2 + 2.4 * Fx.ease(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
						0
					)
				end),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.38, 1),
					NumberSequenceKeypoint.new(0.5, 0.72),
					NumberSequenceKeypoint.new(0.62, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
		-- Chip "ZEITLUPE" rechts oben im Balken, die Uhr tickt
		Chip = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, math.min(44, props.BarHeight - 14)),
			Position = UDim2.new(1, -18, 0, props.BarHeight * 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
			ZIndex = 21,
		}, {
			Scale = e("UIScale", {
				Scale = props.Clock:map(function(time: number)
					local enter = Fx.span(time, plan.SlowFrom - 0.1, 0.35)
					local leave = Fx.span(time, plan.SlowTo + 0.1, 0.25)
					if enter <= 0 or leave >= 1 then
						return 0.001
					end
					if props.Calm then
						return 1
					end
					return Fx.pop(enter)
						* (1 - Fx.ease(leave, Enum.EasingStyle.Back, Enum.EasingDirection.In))
				end),
			}),
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Fill = Fx.blend(props.Accent:Lerp(Theme.Colors.NightDeep, 0.3), Theme.Colors.NightDeep, 90),
			Rim = e("UIStroke", {
				Color = props.Accent,
				Thickness = 2.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 16) }),
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Timer = e(Icon, {
				Name = "Timer",
				Size = UDim2.fromOffset(28, 28),
				-- tickt in Schritten (wie der Ton)
				Rotation = props.Clock:map(function(time: number)
					if props.Calm then
						return 0
					end
					local ticks = math.max(0, time - plan.SlowFrom) / 0.45
					local whole = math.floor(ticks)
					local snap = Fx.ease(math.clamp((ticks - whole) * 4, 0, 1), Enum.EasingStyle.Back)
					return (whole + snap) * 30
				end),
				LayoutOrder = 1,
				ZIndex = 22,
			}),
			Text = e(Label, {
				Text = props.Text,
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.Small + 2,
				TextColor3 = Theme.Colors.StarWhite,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 2,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				ZIndex = 22,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Zeitleiste mit Stern beim Moment
---------------------------------------------------------------------------

local function Timeline(props: {
	Clock: any,
	Plan: ReplayPlayer.Plan,
	BarHeight: number,
	Width: number,
	Accent: Color3,
	Calm: boolean,
})
	local plan = props.Plan
	local mark = math.clamp((plan.Moment - plan.From) / math.max(0.01, plan.To - plan.From), 0, 1)
	local burstAt = plan.MomentAt
	local progress = props.Clock:map(function(time: number)
		return plan.progress(time)
	end)
	local shown = props.Clock:map(function(time: number)
		local enter = Fx.span(time, 0.35, 0.35)
		local leave = Fx.span(time, plan.OutroAt, 0.3)
		return enter * (1 - leave)
	end)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Width, 30),
		Position = props.Clock:map(function(time: number)
			return UDim2.new(
				0.5,
				0,
				1,
				-props.BarHeight * 0.5 + (props.BarHeight + 200) * barsOut(plan, time)
			)
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 20,
	}, {
		Track = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = shown:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 20,
		}, {
			Rail = e("Frame", {
				BackgroundColor3 = Theme.Colors.NightLift,
				Size = UDim2.new(1, 0, 0, 10),
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
				ZIndex = 20,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 1.5 }),
				Fill = e("Frame", {
					BackgroundColor3 = Color3.new(1, 1, 1),
					Size = progress:map(function(value: number)
						return UDim2.fromScale(math.max(value, 0.001), 1)
					end),
					ZIndex = 21,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Gold = Fx.gold(0),
				}),
			}),
			-- Lesekopf: leuchtender Punkt am Ende der Füllung
			HeadGlow = e(Fx.Glow, {
				Color = Theme.Colors.Star,
				Size = UDim2.fromOffset(54, 54),
				Position = progress:map(function(value: number)
					return UDim2.fromScale(value, 0.5)
				end),
				Transparency = 0.4,
				ZIndex = 22,
			}),
			Head = e("Frame", {
				BackgroundColor3 = Theme.Colors.StarWhite,
				Size = UDim2.fromOffset(16, 16),
				Position = progress:map(function(value: number)
					return UDim2.fromScale(value, 0.5)
				end),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 23,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Rim = e("UIStroke", { Color = Theme.Colors.Star, Thickness = 2 }),
			}),
		}),
		-- Stern beim Moment: wartet, zerplatzt beim Passieren, leuchtet danach
		Marker = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(34, 34),
			Position = UDim2.fromScale(mark, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = shown:map(function(value: number)
				return value > 0.02
			end),
			ZIndex = 25,
		}, {
			Scale = e("UIScale", {
				Scale = props.Clock:map(function(time: number)
					local enter = Fx.span(time, 0.5, 0.4)
					if enter <= 0 then
						return 0.001
					end
					if props.Calm then
						return if time >= burstAt then 1.15 else 1
					end
					if time < burstAt then
						-- wartet und pocht leise, je näher der Moment, desto schneller
						local near = math.clamp(1 - (burstAt - time) / 3, 0, 1)
						return Fx.pop(enter) * (1 + 0.1 * near * math.abs(math.sin(time * (4 + near * 8))))
					end
					return Fx.slam(Fx.span(time, burstAt, 0.45), 2.2) * 1.15
				end),
			}),
			Glow = e(Fx.Glow, {
				Color = props.Accent,
				Size = UDim2.fromScale(2.8, 2.8),
				Transparency = props.Clock:map(function(time: number)
					return if time >= burstAt then 0.25 else 0.7
				end),
				ZIndex = 24,
			}),
			Dim = e(Icon, {
				Name = "Star",
				Color = Theme.Colors.CreamMuted,
				Tint = true,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 26,
			}),
			Lit = e(Icon, {
				Name = "Star",
				Color = Theme.Colors.Star,
				Tint = true,
				Transparency = props.Clock:map(function(time: number)
					return 1 - Fx.span(time, burstAt, 0.08)
				end),
				Size = UDim2.fromScale(1, 1),
				ZIndex = 27,
			}),
			Ring = not props.Calm and e(Fx.Ring, {
				Clock = props.Clock,
				Start = burstAt,
				Life = 0.55,
				Color = Theme.Colors.StarWhite,
				From = 24,
				To = 150,
				Thickness = 5,
				ZIndex = 27,
			}),
			Ring2 = not props.Calm and e(Fx.Ring, {
				Clock = props.Clock,
				Start = burstAt + 0.08,
				Life = 0.6,
				Color = props.Accent,
				From = 20,
				To = 110,
				Thickness = 4,
				ZIndex = 27,
			}),
			Sparks = e(Fx.Sparks, {
				Clock = props.Clock,
				Start = burstAt,
				Count = Feel.budget(18),
				Distance = 120,
				Size = 22,
				Colors = { props.Accent, Theme.Colors.Star, Theme.Colors.StarWhite },
				Calm = props.Calm,
				Seed = 5,
				ZIndex = 28,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Wurzel
---------------------------------------------------------------------------

local function View(props: {
	State: ArenaController.State,
	Highlight: { [string]: any },
	Plan: ReplayPlayer.Plan,
	Personal: boolean,
})
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local plan = props.Plan
	local compact = canvas.X < 760
	local barHeight = math.floor(math.clamp(canvas.Y * 0.11, 52, 96))
	local accent = accentOf(props.State.mode)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, {
		-- im Moment zuckt die ganze Einblendung kurz (wie der Hit-Stop der Kamera)
		Punch = e("UIScale", {
			Scale = clock:map(function(time: number)
				if calm then
					return 1
				end
				local a = Fx.span(time, plan.MomentAt, 0.28)
				return if a <= 0 or a >= 1 then 1 else 1 + 0.035 * (1 - a) ^ 2
			end),
		}),
		Slow = e(SlowMo, {
			Clock = clock,
			Plan = plan,
			BarHeight = barHeight,
			Accent = accent,
			Calm = calm,
			Text = t("arena.replay.slow"),
		}),
		Bars = e(Bars, {
			Clock = clock,
			Height = barHeight,
			Total = plan.Total,
			OutroAt = plan.OutroAt,
			Calm = calm,
		}),
		Timeline = e(Timeline, {
			Clock = clock,
			Plan = plan,
			BarHeight = barHeight,
			Width = math.min(560, canvas.X * (if compact then 0.42 else 0.46)),
			Accent = accent,
			Calm = calm,
		}),
		Card = e(NameCard, {
			Clock = clock,
			State = props.State,
			Highlight = props.Highlight,
			BarHeight = barHeight,
			Compact = compact,
			OutroAt = plan.OutroAt,
			Calm = calm,
		}),
		Title = e(Title, {
			Clock = clock,
			Plan = plan,
			Text = t("arena.replay.title"),
			Canvas = canvas,
			BarHeight = barHeight,
			Total = plan.Total,
			OutroAt = plan.OutroAt,
			Calm = calm,
			Accent = accent,
		}),
		-- "Highlight ansehen" im Ergebnis: schließen
		Close = props.Personal and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(if compact then 130 else 156, math.min(48, barHeight - 8)),
			Position = clock:map(function(time: number)
				local enter = Fx.ease(Fx.span(time, 0.3, 0.4))
				return UDim2.new(
					1,
					-18,
					1,
					-barHeight * 0.5 * enter + (barHeight + 200) * barsOut(plan, time)
				)
			end),
			AnchorPoint = Vector2.new(1, 0.5),
			ZIndex = 40,
		}, {
			Button = e(Button, {
				Text = t("arena.replay.close"),
				Icon = "Close",
				Variant = "Secondary",
				Size = UDim2.fromScale(1, 1),
				TextSize = Theme.TextSize.Tiny + 1,
				AutoSelect = true,
				OnActivated = ArenaController.stopHighlight,
			}),
		}),
	})
end

function Replay.Root(props: { State: ArenaController.State })
	local replay = useStore(ReplayPlayer.Store, function(value)
		return value
	end)
	if not replay.active or not replay.highlight or not replay.plan then
		return nil
	end
	return e(View, {
		key = "R" .. replay.serial,
		State = props.State,
		Highlight = replay.highlight,
		Plan = replay.plan,
		Personal = replay.personal == true,
	})
end

-- läuft gerade eine Wiederholung? (Ergebnis-Screen blendet sich so lange aus)
function Replay.useActive(): boolean
	return useStore(ReplayPlayer.Store, function(value)
		return value.active == true
	end)
end

return Replay
