--!strict
-- Was die Eröffnung (Client.Opening) über das Bild legt – unter den Kinobalken und dem Knopf
-- "Halten zum Überspringen" der CutsceneOverlay:
--   Schwarz am Anfang, Vignette je Stimmung, die zarte Einblendung "Hoch über den Wolken …",
--   Untertitel mit Schreibmaschine (gemeinsame Dialog-Anzeige), die Hinweiskarten des
--   Rundflugs, Bewegungsstreifen beim Wisch-Schwenk, die Weißblende und der Titel STARFALL.
-- Der Teaser "NextWorld" nutzt dieselbe Ebene: dazu die Wasserlinie (Tönung unter Wasser,
-- die Linie beim Auftauchen, Tropfen auf der Linse) und sein eigener Titel (NextWorldTitle).
-- Liest Opening.State; Zeiten sind Szenenzeit (die Uhr läuft mit der Musik).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Dialogue = require(Shared.UI.Components.Dialogue)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local OpeningState = require(script.Parent.Parent.Parent.Parent.Opening.State)
local HintCard = require(script.Parent.HintCard)
local NextWorldTitle = require(script.Parent.NextWorldTitle)
local TitleSlam = require(script.Parent.TitleSlam)
local useFrame = require(script.Parent.useFrame)

local e = React.createElement

local CHARS_PER_SECOND = 32 -- wie der Regisseur (Fantasie-Stimme)
local CAPTION_CPS = 16
local BAR_HEIGHT = 64

local function span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 0.001), 0, 1)
end

local function graphemes(text: string): number
	local count = 0
	for _ in utf8.graphemes(text) do
		count += 1
	end
	return count
end

---------------------------------------------------------------------------
-- Einblendung (ohne Sprecher)
---------------------------------------------------------------------------

-- tippt sich langsam auf, schwebt sacht nach oben; darunter wächst eine feine Messinglinie
local function Caption(props: { Caption: OpeningState.Caption, Clock: any })
	local t = useApp.useLocale()
	local caption = props.Caption
	local text = t(caption.Key)
	local total = graphemes(text)
	local alpha = props.Clock:map(function(now: number)
		return span(now, caption.At - 0.1, 0.6) * (1 - span(now, caption.Until - 0.5, 0.8))
	end)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(900, 90),
		Position = props.Clock:map(function(now: number)
			return UDim2.new(0.5, 0, 0.44, -span(now, caption.At, 6) * 14)
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 3,
	}, {
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = text,
			FontFace = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H2 + 2,
			TextColor3 = Theme.Colors.StarPale,
			TextTransparency = alpha:map(function(value: number)
				return 1 - value
			end),
			MaxVisibleGraphemes = props.Clock:map(function(now: number)
				return math.max(0, math.floor((now - caption.At) * CAPTION_CPS))
			end),
			Size = UDim2.new(1, 0, 0, 50),
		}, {
			Soft = e("UIStroke", {
				Color = Theme.Colors.Shadow,
				Thickness = 1.5,
				Transparency = alpha:map(function(value: number)
					return 1 - value * 0.4
				end),
			}),
		}),
		Line = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BorderSizePixel = 0,
			BackgroundTransparency = alpha:map(function(value: number)
				return 1 - value * 0.8
			end),
			Size = props.Clock:map(function(now: number)
				local grow = span(now, caption.At + 0.3, total / CAPTION_CPS + 0.8)
				return UDim2.fromOffset(360 * grow, 2)
			end),
			Position = UDim2.new(0.5, 0, 0, 58),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Fade = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Untertitel
---------------------------------------------------------------------------

-- Sprechzeile in der gemeinsamen Dialog-Anzeige (UI/Components/Dialogue): getippt wird nach
-- Szenenzeit, ab line.Until blendet sie aus (der Regisseur hält die Zeile noch FADE_OUT länger
-- im Zustand – die Anzeige geht schon vorher, damit Zeit und Bild zusammenpassen wie bisher)
local function Speech(props: { Line: OpeningState.Line?, Clock: any, Width: number })
	local t = useApp.useLocale()
	local line = props.Line
	local endedLine, setEndedLine = React.useState(nil :: OpeningState.Line?)
	React.useEffect(function()
		if not line then
			return
		end
		local current = line
		local function check(frame: OpeningState.Frame)
			if frame.t >= current.Until then
				setEndedLine(current)
			end
		end
		check(OpeningState.Frame)
		return OpeningState.listen(check)
	end, { line } :: { any })
	local shown: Dialogue.Line? = if line and endedLine ~= line
		then {
			Id = line,
			Speaker = line.Speaker,
			Text = t(line.Key),
			Face = line.Face,
			Typed = props.Clock:map(function(now: number)
				return math.max(0, (now - line.At) * CHARS_PER_SECOND)
			end),
		}
		else nil
	return e(Dialogue, {
		Line = shown,
		Bottom = BAR_HEIGHT + 16,
		Width = math.min(760, props.Width),
		ZIndex = 6,
	})
end

---------------------------------------------------------------------------
-- Vignette, Wisch-Streifen
---------------------------------------------------------------------------

local function Vignette(props: { Amount: any })
	local function edge(rotation: number, size: UDim2, position: UDim2, anchor: Vector2)
		return e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			BackgroundTransparency = props.Amount:map(function(value: number)
				return 1 - math.clamp(value, 0, 1) * 0.85
			end),
			Size = size,
			Position = position,
			AnchorPoint = anchor,
			ZIndex = 2,
		}, {
			Fade = e("UIGradient", {
				Rotation = rotation,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.05),
					NumberSequenceKeypoint.new(0.45, 0.7),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end
	return e(React.Fragment, nil, {
		Top = edge(90, UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0), Vector2.zero),
		Bottom = edge(-90, UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 1), Vector2.new(0, 1)),
		Left = edge(0, UDim2.fromScale(0.22, 1), UDim2.fromScale(0, 0), Vector2.zero),
		Right = edge(180, UDim2.fromScale(0.22, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0)),
	})
end

local STREAKS = {
	{ y = 0.18, length = 0.55, thick = 3, speed = 1.0 },
	{ y = 0.31, length = 0.35, thick = 2, speed = 1.4 },
	{ y = 0.44, length = 0.7, thick = 4, speed = 0.8 },
	{ y = 0.52, length = 0.4, thick = 2, speed = 1.2 },
	{ y = 0.63, length = 0.6, thick = 3, speed = 0.9 },
	{ y = 0.76, length = 0.45, thick = 2, speed = 1.3 },
	{ y = 0.86, length = 0.5, thick = 3, speed = 1.1 },
}

local function Whip(props: { Amount: any })
	local children: { [string]: any } = {}
	for index, streak in STREAKS do
		children["S" .. index] = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarWhite,
			BorderSizePixel = 0,
			BackgroundTransparency = props.Amount:map(function(value: number)
				return 1 - math.abs(value) * 0.55
			end),
			Size = UDim2.new(streak.length, 0, 0, streak.thick),
			Position = props.Amount:map(function(value: number)
				-- die Streifen ziehen gegen die Schwenkrichtung durchs Bild
				local x = 0.5 - value * streak.speed * 0.6
				return UDim2.fromScale(x, streak.y)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = props.Amount:map(function(value: number)
				return math.abs(value) > 0.03
			end),
			ZIndex = 7,
		}, {
			Fade = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0.2),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end
	children.Haze = e("Frame", {
		BackgroundColor3 = Color3.fromRGB(230, 230, 255),
		BorderSizePixel = 0,
		BackgroundTransparency = props.Amount:map(function(value: number)
			return 1 - math.abs(value) * 0.16
		end),
		Size = UDim2.fromScale(1, 1),
		Visible = props.Amount:map(function(value: number)
			return math.abs(value) > 0.03
		end),
		ZIndex = 7,
	})
	return e(React.Fragment, nil, children)
end

---------------------------------------------------------------------------
-- Wasser (Teaser): Tönung unter Wasser, Wasserlinie, Tropfen auf der Linse
---------------------------------------------------------------------------

local WATER_DEEP = Color3.fromRGB(16, 70, 112)
local WATER_LIGHT = Color3.fromRGB(110, 210, 235)

local DROPS = {
	{ x = 0.12, y = 0.18, size = 26, speed = 0.05 },
	{ x = 0.27, y = 0.62, size = 18, speed = 0.08 },
	{ x = 0.36, y = 0.3, size = 34, speed = 0.04 },
	{ x = 0.48, y = 0.78, size = 14, speed = 0.1 },
	{ x = 0.58, y = 0.12, size = 22, speed = 0.06 },
	{ x = 0.66, y = 0.52, size = 30, speed = 0.05 },
	{ x = 0.74, y = 0.24, size = 16, speed = 0.09 },
	{ x = 0.83, y = 0.68, size = 28, speed = 0.05 },
	{ x = 0.91, y = 0.36, size = 20, speed = 0.07 },
	{ x = 0.2, y = 0.86, size = 22, speed = 0.06 },
	{ x = 0.05, y = 0.5, size = 16, speed = 0.08 },
	{ x = 0.95, y = 0.82, size = 24, speed = 0.05 },
}

local function Water(props: { Clock: any, Water: any, Under: any, Drops: any })
	local children: { [string]: any } = {}
	-- unter Wasser: blaugrüne Tönung, oben heller (das Licht kommt von der Oberfläche)
	children.Tint = e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		BackgroundTransparency = props.Under:map(function(value: number)
			return 1 - math.clamp(value, 0, 1) * 0.3
		end),
		Visible = props.Under:map(function(value: number)
			return value > 0.01
		end),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
	}, {
		Shade = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(WATER_LIGHT, WATER_DEEP),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(0.5, 0.6),
				NumberSequenceKeypoint.new(1, 0.15),
			}),
			-- (das Licht wogt sacht: der Verlauf schwankt mit der Szenenzeit)
			Offset = props.Clock:map(function(now: number)
				return Vector2.new(0, math.sin(now * 0.9) * 0.06)
			end),
		}),
	})
	-- die Wasserlinie wandert beim Auftauchen von oben nach unten durchs Bild
	local function lineY(value: number): number
		return 0.5 + value * 0.62
	end
	children.Body = e("Frame", {
		BackgroundColor3 = WATER_DEEP,
		BorderSizePixel = 0,
		BackgroundTransparency = 0.45,
		Visible = props.Water:map(function(value: number)
			return math.abs(value) < 1
		end),
		Size = UDim2.fromScale(1.2, 1.3),
		Position = props.Water:map(function(value: number)
			return UDim2.fromScale(-0.1, lineY(value))
		end),
		Rotation = props.Clock:map(function(now: number)
			return math.sin(now * 3.1) * 1.6
		end),
		ZIndex = 4,
	}, {
		Shade = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(WATER_LIGHT, WATER_DEEP),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.15, 0.55),
				NumberSequenceKeypoint.new(1, 0.4),
			}),
		}),
		Edge = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarWhite,
			BorderSizePixel = 0,
			BackgroundTransparency = 0.25,
			Size = UDim2.new(1, 0, 0, 5),
			Position = UDim2.fromOffset(0, -2),
			ZIndex = 4,
		}, {
			Fade = e("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.8),
					NumberSequenceKeypoint.new(0.3, 0.1),
					NumberSequenceKeypoint.new(0.7, 0.3),
					NumberSequenceKeypoint.new(1, 0.8),
				}),
			}),
		}),
	})
	-- Tropfen auf der Linse: rinnen langsam nach unten und trocknen
	for index, drop in DROPS do
		children["Drop" .. index] = e("Frame", {
			BackgroundColor3 = Color3.fromRGB(200, 240, 255),
			BorderSizePixel = 0,
			BackgroundTransparency = props.Drops:map(function(value: number)
				return 1 - math.clamp(value, 0, 1) * 0.18
			end),
			Visible = props.Drops:map(function(value: number)
				return value > 0.02
			end),
			Size = props.Drops:map(function(value: number)
				local s = drop.size * (0.7 + 0.3 * math.clamp(value, 0, 1))
				return UDim2.fromOffset(s, s * 1.15)
			end),
			Position = props.Clock:map(function(now: number)
				local slide = (now * drop.speed) % 1 * 0.25
				return UDim2.fromScale(drop.x, drop.y + slide)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 5,
		}, {
			Round = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = Theme.Colors.StarWhite,
				Thickness = 1.5,
				Transparency = props.Drops:map(function(value: number)
					return 1 - math.clamp(value, 0, 1) * 0.6
				end),
			}),
			Shine = e("Frame", {
				BackgroundColor3 = Theme.Colors.StarWhite,
				BorderSizePixel = 0,
				BackgroundTransparency = props.Drops:map(function(value: number)
					return 1 - math.clamp(value, 0, 1) * 0.7
				end),
				Size = UDim2.fromScale(0.28, 0.24),
				Position = UDim2.fromScale(0.28, 0.22),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 5,
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			}),
		})
	end
	return e(React.Fragment, nil, children)
end

---------------------------------------------------------------------------
-- Wurzel
---------------------------------------------------------------------------

local function Content()
	local frame = useFrame()
	local canvas = useViewport.useCanvasSize()
	local calm = useApp.useSetting("ReduceMotion") == true
	local caption = useStore(OpeningState.Store, function(state: OpeningState.State)
		return state.caption
	end)
	local line = useStore(OpeningState.Store, function(state: OpeningState.State)
		return state.line
	end)
	local card = useStore(OpeningState.Store, function(state: OpeningState.State)
		return state.card
	end)
	local title = useStore(OpeningState.Store, function(state: OpeningState.State)
		return state.title
	end)

	local children: { [string]: any } = {
		Black = e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			BackgroundTransparency = frame.black:map(function(value: number)
				return 1 - value
			end),
			Visible = frame.black:map(function(value: number)
				return value > 0.001
			end),
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			ZIndex = 1,
		}),
		Vignette = e(Vignette, { Amount = frame.vignette }),
		Water = e(Water, { Clock = frame.t, Water = frame.water, Under = frame.under, Drops = frame.drops }),
		Whip = not calm and e(Whip, { Amount = frame.whip }),
		White = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarWhite,
			BorderSizePixel = 0,
			BackgroundTransparency = frame.white:map(function(value: number)
				return 1 - value
			end),
			Visible = frame.white:map(function(value: number)
				return value > 0.001
			end),
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			ZIndex = 8,
		}),
	}
	-- (je Zeile, Karte, Einblendung ein eigener Schlüssel: eine neue fängt frisch an)
	if caption then
		children["Caption_" .. caption.Key] = e(Caption, { Caption = caption, Clock = frame.t })
	end
	if card then
		children["Card_" .. card.Index] = e(HintCard, {
			Card = card,
			Clock = frame.t,
			Width = canvas.X - 48,
			Calm = calm,
		})
	end
	-- (immer da: die Anzeige blendet Zeilen selbst über und aus)
	children.Speech = e(Speech, { Line = line, Clock = frame.t, Width = canvas.X - 48 })
	if title and title.Kind == "NextWorld" then
		children.Title = e(NextWorldTitle, {
			Clock = frame.t,
			At = title.At,
			Until = title.Until,
			Width = math.min(canvas.X * 0.86, 1100),
			Calm = calm,
		})
	elseif title then
		children.Title = e(TitleSlam, {
			Clock = frame.t,
			At = title.At,
			Until = title.Until,
			Width = math.min(canvas.X * 0.84, 1150),
			Calm = calm,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	}, children)
end

local function OpeningOverlay()
	local active = useStore(OpeningState.Store, function(state: OpeningState.State)
		return state.active
	end)
	if not active then
		return nil
	end
	return e(Content)
end

return OpeningOverlay
