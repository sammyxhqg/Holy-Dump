--!strict
-- Der Titel-Schlag der Eröffnung: "STARFALL" in der Logo-Schrift (wie die Titelkarten der
-- Arena): jeder Buchstabe einzeln, gekippt und versetzt, goldener Verlauf, dunkle Extrusion
-- und Kontur. Die Buchstaben knallen gestaffelt herein (groß -> mit Überschwingen), dahinter
-- ein Strahlenkranz, ein Schein und eine Druckwelle, Funken springen, Sternenstaub wirbelt in
-- einer Ellipse um das Wort, ein Glanz streicht darüber. Zum Schluss wächst das Wort sanft
-- und verblasst. Läuft an der Szenenzeit (Clock), bei "Bewegung reduzieren" ruhig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local e = React.createElement

local WORD = "STARFALL"
local TILTS = { -5, 3, -3, 4, -4, 3, -3, 5 }
local LIFTS = { 0, -0.05, 0.02, -0.04, 0.03, -0.03, 0.02, -0.05 }
local STAGGER = 0.07
local GLOW = Icons.Glow and Icons.Glow.Image or ""
local SPARK = (Icons.Sparkle and Icons.Sparkle.Image) or (Icons.Shine and Icons.Shine.Image) or ""
local STAR = Icons.Shine and Icons.Shine.Image or ""

export type Props = {
	Clock: any, -- Szenenzeit (Bindung)
	At: number, -- erster Einschlag
	Until: number, -- danach blendet der Titel aus
	Width: number, -- verfügbare Breite
	Calm: boolean,
}

local function ease(alpha: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(
		math.clamp(alpha, 0, 1),
		style or Enum.EasingStyle.Quint,
		direction or Enum.EasingDirection.Out
	)
end

local function span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 0.001), 0, 1)
end

-- groß und durchsichtig -> mit Überschwingen auf 1
local function slam(a: number, from: number): number
	if a <= 0 then
		return from
	end
	return from + (1 - from) * ease(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

local widthCache: { [string]: number } = {}
local function glyphWidth(char: string, size: number): number
	local key = char .. "|" .. size
	local cached = widthCache[key]
	if cached then
		return cached
	end
	local width = TextService:GetTextSize(char, size, Enum.Font.LuckiestGuy, Vector2.new(10000, 10000)).X
	widthCache[key] = width
	return width
end

local function measure(size: number): number
	local gap = math.floor(size * 0.02)
	local width = 0
	for first, last in utf8.graphemes(WORD) do
		width += glyphWidth(string.sub(WORD, first, last), size) + gap
	end
	return width
end

local function gold(): any
	return e("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
			ColorSequenceKeypoint.new(0.35, Theme.Colors.StarPale),
			ColorSequenceKeypoint.new(0.6, Theme.Colors.Star),
			ColorSequenceKeypoint.new(1, Theme.Colors.StarWarm),
		}),
	})
end

local function Letter(props: {
	Char: string,
	Index: number,
	Size: number,
	Clock: any,
	Start: number,
	Settled: number,
	Until: number,
	Calm: boolean,
})
	local i = props.Index
	local size = props.Size
	local depth = math.max(3, math.floor(size * 0.075))
	local outline = math.max(2, size * 0.045)
	local tilt = TILTS[(i - 1) % #TILTS + 1]
	local lift = LIFTS[(i - 1) % #LIFTS + 1] * size
	local width = glyphWidth(props.Char, size)
	local start = props.Start

	local transparency = props.Clock:map(function(t: number)
		local fade = span(t, props.Until - 0.15, 0.55)
		return math.max(1 - math.clamp(span(t, start, 0.42) * 3, 0, 1), fade)
	end)
	local scale = props.Clock:map(function(t: number)
		if props.Calm then
			return 1
		end
		return slam(span(t, start, 0.42), 2.6)
	end)
	local position = props.Clock:map(function(t: number)
		local sway = if props.Calm then 0 else math.sin(t * 1.7 + i * 0.6) * size * 0.02
		-- kurzer Ruck nach unten beim Einschlag
		local hit = span(t, start + 0.1, 0.25)
		local bump = if props.Calm then 0 else math.sin(hit * math.pi) * size * 0.06
		return UDim2.new(0.5, 0, 0.5, lift + sway + bump)
	end)
	local rotation = props.Clock:map(function(t: number)
		local spin = if props.Calm
			then 0
			else (1 - ease(span(t, start, 0.42))) * (if i % 2 == 0 then 22 else -22)
		return tilt + spin
	end)

	local function layer(color: Color3, offset: number, z: number, stroke: boolean, gradient: any?)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Char,
			FontFace = Theme.Fonts.Logo,
			TextSize = size,
			TextColor3 = color,
			TextTransparency = transparency,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromOffset(0, offset),
			ZIndex = z,
		}, {
			Outline = stroke and e("UIStroke", {
				Color = Theme.Colors.Outline,
				Thickness = outline,
				LineJoinMode = Enum.LineJoinMode.Round,
				Transparency = transparency,
			}),
			Gradient = gradient,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, size),
		LayoutOrder = i,
		ZIndex = 5,
	}, {
		Mover = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Position = position,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = rotation,
			ZIndex = 5,
		}, {
			Scale = e("UIScale", { Scale = scale }),
			Back = layer(Theme.Colors.Outline, depth, 5, true, nil),
			Depth = layer(Theme.Colors.StarShadow, depth, 6, false, nil),
			Face = layer(Color3.new(1, 1, 1), 0, 7, true, gold()),
			-- Glanz: ein helles Band zieht als Welle über die Buchstaben
			Gleam = not props.Calm and e("TextLabel", {
				BackgroundTransparency = 1,
				Text = props.Char,
				FontFace = Theme.Fonts.Logo,
				TextSize = size,
				TextColor3 = Theme.Colors.StarWhite,
				TextTransparency = transparency,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 8,
			}, {
				Band = e("UIGradient", {
					Rotation = 20,
					Offset = props.Clock:map(function(t: number)
						local since = t - props.Settled - i * 0.05
						local value = if since < 0 then 0 else span(since % 2.6, 0, 0.45)
						return Vector2.new(-1 + 2 * value, 0)
					end),
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.42, 1),
						NumberSequenceKeypoint.new(0.5, 0.1),
						NumberSequenceKeypoint.new(0.58, 1),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
		}),
	})
end

-- Funken springen aus der Mitte (einmal beim Einschlag)
local function Sparks(props: { Clock: any, Start: number, Count: number, Distance: number, Calm: boolean })
	if props.Calm or SPARK == "" then
		return nil
	end
	local random = Random.new(11)
	local colors = { Theme.Colors.StarPale, Theme.Colors.Star, Theme.Colors.StarWhite }
	local children: { [string]: any } = {}
	for index = 1, props.Count do
		local angle = (index / props.Count) * math.pi * 2 + random:NextNumber(-0.25, 0.25)
		local reach = props.Distance * random:NextNumber(0.5, 1.15)
		local life = random:NextNumber(0.7, 1.3)
		local size = random:NextNumber(16, 34)
		local spin = random:NextNumber(-260, 260)
		local dx, dy = math.cos(angle) * reach, math.sin(angle) * reach * 0.55
		local a = props.Clock:map(function(t: number)
			return span(t, props.Start, life)
		end)
		children["S" .. index] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = SPARK,
			ImageColor3 = colors[(index - 1) % #colors + 1],
			ImageTransparency = a:map(function(value: number)
				return if value <= 0 or value >= 1 then 1 else value ^ 2
			end),
			Size = a:map(function(value: number)
				local s = size * (1 - value * 0.6)
				return UDim2.fromOffset(s, s)
			end),
			Position = a:map(function(value: number)
				local eased = ease(value, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
				return UDim2.new(0.5, dx * eased, 0.5, dy * eased + value * value * 40)
			end),
			Rotation = a:map(function(value: number)
				return spin * value
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 9,
		})
	end
	return e(React.Fragment, nil, children)
end

-- Sternenstaub wirbelt in einer Ellipse um das Wort (vorn hell, hinten blass)
local function Dust(props: {
	Clock: any,
	Start: number,
	Until: number,
	Width: number,
	Height: number,
	Calm: boolean,
})
	if STAR == "" then
		return nil
	end
	local random = Random.new(3)
	local children: { [string]: any } = {}
	local count = if props.Calm then 10 else 28
	for index = 1, count do
		local phase = random:NextNumber(0, math.pi * 2)
		local speed = random:NextNumber(0.5, 1.1) * (if props.Calm then 0.3 else 1)
		local size = random:NextNumber(8, 20)
		local ring = random:NextNumber(0.85, 1.2)
		local wobble = random:NextNumber(0.1, 0.25)
		local function angleAt(t: number): number
			return phase + (t - props.Start) * speed * 1.6
		end
		children["D" .. index] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = if index % 3 == 0 then STAR else SPARK,
			ImageColor3 = if index % 2 == 0 then Theme.Colors.StarPale else Theme.Colors.Star,
			ImageTransparency = props.Clock:map(function(t: number)
				local appear = span(t, props.Start + 0.2 + index * 0.02, 0.6)
				local front = (math.sin(angleAt(t)) + 1) / 2
				local fade = span(t, props.Until - 0.15, 0.55)
				return 1 - appear * (0.25 + 0.65 * front) * (1 - fade)
			end),
			Size = props.Clock:map(function(t: number)
				local front = (math.sin(angleAt(t)) + 1) / 2
				local s = size * (0.55 + 0.6 * front)
				return UDim2.fromOffset(s, s)
			end),
			Position = props.Clock:map(function(t: number)
				local angle = angleAt(t)
				local grow = ease(span(t, props.Start, 1.2))
				local rx = props.Width * 0.55 * ring * (0.4 + 0.6 * grow)
				local ry = props.Height * 0.5 * ring * (0.4 + 0.6 * grow)
				return UDim2.new(
					0.5,
					math.cos(angle) * rx,
					0.5,
					math.sin(angle) * ry * (0.35 + wobble) + math.sin(t * 2 + phase) * 6
				)
			end),
			Rotation = props.Clock:map(function(t: number)
				return (t * 60 + phase * 50) % 360
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- (hinter dem Wort, wenn sie hinten herum fliegen)
			ZIndex = if index % 2 == 0 then 10 else 3,
		})
	end
	return e(React.Fragment, nil, children)
end

local function TitleSlam(props: Props)
	local clock = props.Clock
	local calm = props.Calm
	local size = math.max(48, math.floor(math.min(170, 170 * props.Width / measure(170))))
	local width = measure(size)
	local height = size * 1.15
	local at = props.At
	local count = #WORD
	local settled = at + count * STAGGER + 0.35

	local letters: { [string]: any } = {}
	local index = 0
	for first, last in utf8.graphemes(WORD) do
		index += 1
		letters["L" .. index] = e(Letter, {
			Char = string.sub(WORD, first, last),
			Index = index,
			Size = size,
			Clock = clock,
			Start = at + (index - 1) * STAGGER,
			Settled = settled,
			Until = props.Until,
			Calm = calm,
		})
	end

	-- (Ausklang: das Wort wächst sanft und verblasst – je Teil über die Zeit)
	-- Strahlenkranz: jeder Balken geht durch die Mitte (zwei Strahlen), dreht sich langsam
	local rays: { [string]: any } = {}
	if not calm then
		for i = 1, 7 do
			local base = i / 7 * 180
			rays["R" .. i] = e("Frame", {
				BackgroundColor3 = Theme.Colors.Star,
				BorderSizePixel = 0,
				BackgroundTransparency = clock:map(function(t: number)
					local fade = span(t, props.Until - 0.15, 0.55)
					return 1 - span(t, at + 0.15, 0.6) * 0.24 * (1 - fade)
				end),
				Size = UDim2.fromOffset(width * (0.024 + (i % 2) * 0.016), width * 1.25),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Rotation = clock:map(function(t: number)
					return base + (t - at) * 6
				end),
				ZIndex = 1,
			}, {
				Fade = e("UIGradient", {
					Rotation = 90,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.3, 0.55),
						NumberSequenceKeypoint.new(0.5, 0.2),
						NumberSequenceKeypoint.new(0.7, 0.55),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
				Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			})
		end
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width * 1.6, height * 3),
		Position = UDim2.fromScale(0.5, 0.46),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 9,
	}, {
		Scale = e("UIScale", {
			Scale = clock:map(function(t: number)
				local push = if calm then 0 else (t - at) * 0.012
				return 1 + math.max(0, push) + ease(span(t, props.Until - 0.15, 0.55)) * 0.12
			end),
		}),
		-- Strahlenkranz und Schein hinter dem Wort
		Rays = not calm and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width * 1.3, width * 1.3),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 1,
		}, rays),
		Glow = GLOW ~= "" and e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = Theme.Colors.Star,
			ImageTransparency = clock:map(function(t: number)
				local hit = 1 - span(t, at + 0.1, 1.2)
				local fade = span(t, props.Until - 0.15, 0.55)
				return 1 - span(t, at, 0.3) * (0.45 + 0.4 * hit) * (1 - fade)
			end),
			Size = UDim2.fromOffset(width * 1.4, height * 2.4),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
		}),
		-- Druckwelle beim Einschlag
		Ring = e("Frame", {
			BackgroundTransparency = 1,
			Size = clock:map(function(t: number)
				local s = width * (0.3 + 1.1 * ease(span(t, at + 0.12, 0.8)))
				return UDim2.fromOffset(s, s * 0.42)
			end),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
		}, {
			Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Line = e("UIStroke", {
				Color = Theme.Colors.StarPale,
				Thickness = 5,
				Transparency = clock:map(function(t: number)
					local a = span(t, at + 0.12, 0.8)
					return if a <= 0 or a >= 1 then 1 else a
				end),
			}),
		}),
		Dust = e(
			Dust,
			{ Clock = clock, Start = at, Until = props.Until, Width = width, Height = height, Calm = calm }
		),
		Word = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, height),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 5,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, math.floor(size * 0.02)),
			}),
			Letters = e(React.Fragment, nil, letters),
		}),
		Sparks = e(
			Sparks,
			{ Clock = clock, Start = at + 0.12, Count = 22, Distance = width * 0.7, Calm = calm }
		),
		Sparks2 = e(Sparks, {
			Clock = clock,
			Start = at + (count - 1) * STAGGER + 0.1,
			Count = 14,
			Distance = width * 0.5,
			Calm = calm,
		}),
	})
end

return TitleSlam
