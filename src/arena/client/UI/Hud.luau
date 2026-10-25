--!strict
-- Rahmen-HUD eines Arena-Matches:
--   Clock     Uhr oben in der Mitte; letzte 30 Sekunden pulsiert sie in Gold-Rot, in der
--             Verlängerung zählt sie mit "Verlängerung"-Schild
--   Feed      Ereignisse als Sternenbänder rechts oben (gleiten herein, verglimmen)
--   Widget    die Anzeige des Modus (Teamleiste, Rangliste ...) – Client-Modus .widget
--   Banner    große Ansagen in der Mitte (ArenaUI.banner)
--   Flash     Bildschirm-Blitz (Feel.flash)
--   Countdown 3-2-1-LOS mit Einschlag, Ringen und Funken
--   Notes     ausgeschieden / gleich inaktiv

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Arena)
local Format = require(Shared.Util.Format)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local ArenaController = require(script.Parent.Parent.ArenaController)
local Feel = require(script.Parent.Parent.Feel)
local ArenaUI = require(script.Parent.ArenaUI)
local Fx = require(script.Parent.Fx)
local TitleText = require(script.Parent.TitleText)

local e = React.createElement

local TEAM_COLORS = { Theme.Colors.Coral, Theme.Colors.Cyan }

local Hud = {}

local function useCalm(): boolean
	return useApp.useSetting("ReduceMotion") == true
end

local function useArenaState(): ArenaController.State
	return useStore(ArenaController.Store, function(value)
		return value
	end)
end

-- Serverzeit, mehrmals pro Sekunde neu
function Hud.useServerTime(interval: number): number
	local now, setNow = React.useState(workspace:GetServerTimeNow())
	React.useEffect(function()
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= interval then
				elapsed = 0
				setNow(workspace:GetServerTimeNow())
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return now
end

---------------------------------------------------------------------------
-- Uhr
---------------------------------------------------------------------------

local function Clock(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local now = Hud.useServerTime(0.1)
	local state = props.State
	local left = math.max(0, state.endAt - now)
	local seconds = math.ceil(left)
	local urgent = left <= Config.Match.Urgent and left > 0
	local overtime = state.overtime
	local lastTick = React.useRef(-1)

	-- Ticken in den letzten zehn Sekunden (höher, je näher das Ende)
	React.useEffect(function()
		if seconds <= 10 and seconds >= 1 and seconds ~= lastTick.current and state.phase == "Playing" then
			lastTick.current = seconds
			Feel.sound("Ar2Tick", "ArenaCount", 1 + (10 - seconds) * 0.03)
		end
	end, { seconds })

	local color = if overtime
		then Theme.Colors.Danger
		elseif urgent then Theme.Colors.StarWarm
		else Theme.Colors.Cream
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(176, 56),
		Position = UDim2.new(0.5, 0, 0, Theme.Spacing.M),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Pulse = e("UIScale", {
			Scale = clock:map(function(time: number)
				if calm or not (urgent or overtime) then
					return 1
				end
				-- Herzschlag einmal pro Sekunde, kräftiger in den letzten zehn
				local beat = 1 - (left % 1)
				local strength = if left <= 10 then 0.12 else 0.06
				return 1 + strength * math.max(0, 1 - beat * 4) ^ 2
			end),
		}),
		Glow = (urgent or overtime) and e(Fx.Glow, {
			Color = if overtime then Theme.Colors.Danger else Theme.Colors.StarWarm,
			Size = UDim2.fromOffset(280, 130),
			Transparency = clock:map(function(time: number)
				return if calm then 0.6 else 0.45 + 0.25 * math.sin(time * 6)
			end),
		}),
		Pill = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Fill = e("UIGradient", {
				Rotation = 90,
				Color = if overtime
					then ColorSequence.new(Color3.fromRGB(120, 30, 60), Color3.fromRGB(60, 10, 40))
					elseif urgent then ColorSequence.new(
						Color3.fromRGB(110, 50, 30),
						Theme.Colors.NightDeep
					)
					else ColorSequence.new(Theme.Colors.NightLift, Theme.Colors.NightDeep),
			}),
			Rim = e("UIStroke", {
				Color = if urgent or overtime then color else Theme.Colors.Brass,
				Thickness = 2.5,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Icon = e(Icon, {
				Name = "Timer",
				Size = UDim2.fromOffset(28, 28),
				Position = UDim2.new(0, 16, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				ZIndex = 3,
			}),
			Time = e(Label, {
				Text = if overtime and left <= 0 then "0:00" else Format.clock(seconds),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3 + 2,
				TextColor3 = color,
				Size = UDim2.new(1, -56, 1, 0),
				Position = UDim2.fromOffset(48, 0),
				ZIndex = 3,
			}),
		}),
		Overtime = overtime and e("Frame", {
			BackgroundColor3 = Theme.Colors.Danger,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 24),
			Position = UDim2.new(0.5, 0, 1, 4),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 3,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
			Text = e(Label, {
				Text = t("arena.hud.overtime"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.StarWhite,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				ZIndex = 4,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Feed: Sternenbänder
---------------------------------------------------------------------------

local function FeedLine(props: { Line: any, Index: number, Calm: boolean, Width: number })
	local clock = useMotion.useClock()
	local line = props.Line
	local color = line.Color or Theme.Colors.Cream
	local life = ArenaUI.FeedLife
	-- (keine CanvasGroup: die hätte mit AutomaticSize eine veraltete Größe und schnitte den Text ab)
	local fade = clock:map(function(time: number)
		return math.max(1 - Fx.span(time, 0, 0.2), Fx.span(time, life - 0.6, 0.6))
	end)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Width, 32),
		LayoutOrder = line.Id,
	}, {
		Ribbon = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = fade,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 30),
			Position = clock:map(function(time: number)
				local a = if props.Calm then 1 else Fx.pop(Fx.span(time, 0, 0.4))
				return UDim2.new(1, (1 - a) * 160, 0.5, 0)
			end),
			AnchorPoint = Vector2.new(1, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Fill = e("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, color:Lerp(Theme.Colors.NightDeep, 0.35)),
					ColorSequenceKeypoint.new(0.25, Theme.Colors.NightDeep),
					ColorSequenceKeypoint.new(1, Theme.Colors.NightDeep),
				}),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.05),
					NumberSequenceKeypoint.new(1, 0.25),
				}),
			}),
			Rim = line.Mine and e("UIStroke", {
				Color = Theme.Colors.Star,
				Thickness = 2,
				Transparency = fade,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 14) }),
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Star = e(Icon, {
				Name = line.Icon or "Star",
				Color = color,
				Tint = true,
				Transparency = fade,
				Size = UDim2.fromOffset(20, 20),
				LayoutOrder = 1,
			}),
			Text = e(Label, {
				Text = line.Text,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = if line.Mine then Theme.Colors.StarPale else Theme.Colors.Cream,
				TextTransparency = fade,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 30),
				LayoutOrder = 2,
			}),
		}),
	})
end

local function Feed(props: { Compact: boolean })
	local calm = useCalm()
	local lines = useStore(ArenaUI.Store, function(current)
		return current.feed
	end)
	local children: { [string]: any } = {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Top,
			Padding = UDim.new(0, 4),
		}),
	}
	local width = if props.Compact then 260 else 330
	-- auf dem Handy nur die letzten drei
	local first = if props.Compact then math.max(1, #lines - 2) else 1
	for index = first, #lines do
		local line = lines[index]
		children[tostring(line.Id)] = e(FeedLine, { Line = line, Index = index, Calm = calm, Width = width })
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, 200),
		Position = UDim2.new(1, -Theme.Spacing.M, 0, 100),
		AnchorPoint = Vector2.new(1, 0),
	}, children)
end

---------------------------------------------------------------------------
-- Ansagen
---------------------------------------------------------------------------

local function toneColor(style: any, mode: string): (Color3?, boolean)
	if style.Color then
		return style.Color, false
	end
	local tone = style.Tone or "Gold"
	if tone == "Team1" then
		return TEAM_COLORS[1], false
	elseif tone == "Team2" then
		return TEAM_COLORS[2], false
	elseif tone == "Danger" then
		return Theme.Colors.Danger, false
	elseif tone == "Mint" then
		return Theme.Colors.Mint, false
	elseif tone == "Accent" then
		local def = Config.ModeById[mode]
		return if def then (Theme.Colors :: any)[def.Accent] else Theme.Colors.Star, false
	end
	return nil, true -- Gold
end

local function BannerView(props: { Banner: any, Mode: string })
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local banner = props.Banner
	local style = banner.Style or {}
	local color, gold = toneColor(style, props.Mode)
	local length = banner.Until - banner.At
	local kind = style.Size or "Big"
	local base = if kind == "Huge" then 96 elseif kind == "Big" then 68 else 0
	local out = clock:map(function(time: number)
		return Fx.ease(Fx.span(time, length - 0.3, 0.3), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)
	local accent = color or Theme.Colors.Star
	local content: any
	if kind == "Small" then
		content = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 46),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Scale = e("UIScale", {
				Scale = clock:map(function(time: number)
					return if calm then 1 else Fx.pop(Fx.span(time, 0, 0.35))
				end),
			}),
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Fill = Fx.blend(accent:Lerp(Theme.Colors.NightDeep, 0.25), Theme.Colors.NightDeep, 90),
			Rim = e(
				"UIStroke",
				{ Color = accent, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
			),
			Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22) }),
			Text = e(Label, {
				Text = banner.Text,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.StarWhite,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
			}),
		})
	else
		local size = TitleText.fit(banner.Text, if canvas.X < 700 then base * 0.75 else base, canvas.X - 60)
		content = e(TitleText.Title, {
			Text = banner.Text,
			TextSize = size,
			Clock = clock,
			Start = 0,
			Stagger = 0.04,
			Color = color,
			Calm = calm,
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 10,
		})
	end
	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = out,
		Size = UDim2.fromScale(1, 1),
	}, {
		Scale = e("UIScale", {
			Scale = out:map(function(value: number)
				return 1 + value * 0.2
			end),
		}),
		Anchor = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, math.max(60, base * 1.2)),
			Position = UDim2.fromScale(0.5, if kind == "Small" then 0.3 else 0.34),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Glow = kind ~= "Small" and e(Fx.Glow, {
				Color = if gold then Theme.Colors.StarWarm else accent,
				Size = UDim2.fromOffset(base * 9, base * 3),
				Transparency = clock:map(function(time: number)
					return 1 - 0.5 * Fx.ease(Fx.span(time, 0.05, 0.3))
				end),
			}),
			Content = content,
			Sparks = kind ~= "Small" and e(Fx.Sparks, {
				Clock = clock,
				Start = 0.15,
				Count = Feel.budget(if kind == "Huge" then 18 else 12),
				Distance = base * 3,
				Size = base * 0.3,
				Colors = if gold then nil else { accent, Theme.Colors.StarWhite },
				Calm = calm,
				Seed = banner.Id,
				ZIndex = 12,
			}),
			Sub = banner.Sub and e(Label, {
				Text = banner.Sub,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.StarWhite,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 2.5,
				TextTransparency = clock:map(function(time: number)
					return 1 - Fx.span(time, 0.25, 0.25)
				end),
				Size = UDim2.fromOffset(900, 30),
				Position = clock:map(function(time: number)
					local a = Fx.ease(Fx.span(time, 0.25, 0.35))
					return UDim2.new(0.5, 0, 1, 6 + (1 - a) * 16)
				end),
				AnchorPoint = Vector2.new(0.5, 0),
				ZIndex = 11,
			}),
		}),
	})
end

function Hud.Banner()
	local current = useArenaState()
	local banner = useStore(ArenaUI.Store, function(value)
		return value.banner
	end)
	if not banner then
		return nil
	end
	return e(BannerView, { key = "B" .. banner.Id, Banner = banner, Mode = current.mode })
end

---------------------------------------------------------------------------
-- Blitz
---------------------------------------------------------------------------

function Hud.Flash()
	local flash = useStore(Feel.Store, function(value)
		return value.flash
	end)
	local binding, setBinding = React.useBinding(1)
	React.useEffect(function()
		if not flash then
			setBinding(1)
			return
		end
		local connection = RunService.RenderStepped:Connect(function()
			local a = math.clamp((os.clock() - flash.At) / flash.Time, 0, 1)
			setBinding(1 - flash.Strength * (1 - a) ^ 2)
		end)
		return function()
			connection:Disconnect()
		end
	end, { flash })
	if not flash then
		return nil
	end
	return e("Frame", {
		BackgroundColor3 = flash.Color,
		BorderSizePixel = 0,
		BackgroundTransparency = binding,
		Size = UDim2.new(1, 400, 1, 400),
		Position = UDim2.fromOffset(-200, -200),
		ZIndex = 50,
	})
end

---------------------------------------------------------------------------
-- 3-2-1-LOS
---------------------------------------------------------------------------

local function CountNumber(props: { Text: string, Go: boolean })
	local clock = useMotion.useClock()
	local calm = useCalm()
	local color = if props.Go then Theme.Colors.Mint else nil
	local size = if props.Go then 120 else 150
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(500, 240),
		Position = UDim2.fromScale(0.5, 0.4),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, {
		Fade = e("UIScale", {
			Scale = clock:map(function(time: number)
				-- zum Ende des Schlags ein Hauch kleiner, dann weg
				return 1 - 0.1 * Fx.span(time, 0.6, 0.4)
			end),
		}),
		Ring1 = not calm and e(Fx.Ring, {
			Clock = clock,
			Start = 0.05,
			Life = 0.6,
			Color = color or Theme.Colors.Star,
			From = 80,
			To = 380,
			Thickness = 8,
		}),
		Ring2 = not calm and e(Fx.Ring, {
			Clock = clock,
			Start = 0.15,
			Life = 0.7,
			Color = Theme.Colors.StarWhite,
			From = 60,
			To = 300,
			Thickness = 4,
		}),
		Glow = e(Fx.Glow, {
			Color = color or Theme.Colors.StarWarm,
			Size = UDim2.fromOffset(size * 3.5, size * 2.6),
			Transparency = clock:map(function(time: number)
				return 0.4 + 0.6 * Fx.span(time, 0.4, 0.5)
			end),
		}),
		Number = e(TitleText.Title, {
			Text = props.Text,
			TextSize = size,
			Clock = clock,
			Start = 0,
			Stagger = 0.03,
			Color = color,
			Calm = calm,
			Shine = false,
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 10,
		}),
		Sparks = props.Go and e(Fx.Sparks, {
			Clock = clock,
			Start = 0.1,
			Count = Feel.budget(22),
			Distance = 300,
			Size = 34,
			Colors = { Theme.Colors.Mint, Theme.Colors.Star, Theme.Colors.StarWhite, Theme.Colors.Cyan },
			Calm = calm,
			ZIndex = 12,
		}),
	})
end

function Hud.Countdown(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local now = Hud.useServerTime(0.05)
	local left = props.State.goAt - now
	local key: string? = nil
	local text = ""
	if left > 0 and left <= Config.Match.Countdown then
		key = "N" .. math.ceil(left)
		text = tostring(math.ceil(left))
	elseif left <= 0 and left > -1.1 then
		key = "Go"
		text = t("arena.go")
	end
	if not key then
		return nil
	end
	return e(CountNumber, { key = key, Text = text, Go = key == "Go" })
end

---------------------------------------------------------------------------
-- Wurzel während der Runde
---------------------------------------------------------------------------

local function Notes(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	if not (state.out or state.afk) then
		return nil
	end
	-- ausgeschieden: ein Modus kann einen eigenen Hinweis haben ("arena.<Modus>.hud.out", leer = keiner)
	local own = `arena.{state.mode}.hud.out`
	local outText = if ArenaUI.has(own) then t(own) else t("arena.hud.out")
	if not state.afk and outText == "" then
		return nil
	end
	return e(Label, {
		Text = if state.afk then string.format(t("arena.hud.afk"), state.afk) else outText,
		Font = Theme.Fonts.Display,
		TextSize = Theme.TextSize.Body,
		TextColor3 = if state.afk then Theme.Colors.Danger else Theme.Colors.StarPale,
		Stroke = Theme.Colors.Outline,
		StrokeThickness = 2.5,
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.new(0.5, 0, 1, -120),
		AnchorPoint = Vector2.new(0.5, 1),
	})
end

-- Fehler im Widget eines Modus sollen nicht das ganze HUD mitreißen
local WidgetBoundary = React.Component:extend("ArenaWidgetBoundary")

function WidgetBoundary:init()
	self.state = { failed = false }
end

function WidgetBoundary.getDerivedStateFromError()
	return { failed = true }
end

function WidgetBoundary:componentDidCatch(err)
	warn(`[Arena] Widget des Modus: {err}`)
end

function WidgetBoundary:render()
	if self.state.failed then
		return nil
	end
	return self.props.children
end

function Hud.Root()
	local state = useArenaState()
	local canvas = useViewport.useCanvasSize()
	local now = Hud.useServerTime(0.5)
	local punch = useStore(Feel.Store, function(value)
		return value.punch
	end)
	local calm = useCalm()
	local scale, setScale = React.useBinding(1)
	-- Treffer-Stopp: die Oberfläche zuckt kurz
	React.useEffect(function()
		if calm or punch == 0 then
			return
		end
		local connection = RunService.RenderStepped:Connect(function()
			local a = math.clamp((os.clock() - punch) / 0.22, 0, 1)
			setScale(1 + 0.03 * (1 - a) ^ 2)
			if a >= 1 then
				setScale(1)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { punch })

	if not state.active or (state.phase ~= "Playing" and state.phase ~= "Ending") then
		return nil
	end
	local compact = canvas.X < 760
	local widget = ArenaController.widget()
	local ctx = ArenaController.context()
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Punch = e("UIScale", { Scale = scale }),
		Clock = e(Clock, { State = state }),
		Widget = widget and ctx and e(WidgetBoundary, nil, {
			Mode = e(widget, {
				Live = state.live,
				State = state,
				Ctx = ctx,
				Compact = compact,
				Urgent = state.endAt - now <= Config.Match.Urgent,
			}),
		}),
		Feed = e(Feed, { Compact = compact }),
		Notes = state.phase == "Playing" and e(Notes, { State = state }),
	})
end

return Hud
