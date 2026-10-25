--!strict
-- Der Titel-Schlag des Teasers "NextWorld": oben klein "WELT 2" zwischen zwei Messinglinien,
-- darunter groß "DAS STERNENMEER" in der Logo-Schrift (wie TitleSlam: jeder Buchstabe einzeln,
-- gekippt, dunkle Extrusion und Kontur), aber im Verlauf von Gold zu Meeresblau. Die Buchstaben
-- knallen gestaffelt herein und wiegen sich danach wie auf Wellen; darunter glitzert eine
-- Wellenlinie aus Funken, dahinter ein Schein und eine Druckwelle, Funken springen. Zwei
-- Sekunden später ploppt "Bald" auf und pulsiert sacht. Zum Schluss wächst alles sanft und
-- verblasst. Läuft an der Szenenzeit (Clock), bei "Bewegung reduzieren" ruhig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local useApp = require(Shared.UI.Hooks.useApp)

local e = React.createElement

local TILTS = { -4, 3, -2, 4, -3, 2, -4, 3, -2, 4, -3, 3 }
local STAGGER = 0.055
local SOON_DELAY = 2.05 -- so lange nach dem Einschlag kommt "Bald"
local GLOW = Icons.Glow and Icons.Glow.Image or ""
local SPARK = (Icons.Sparkle and Icons.Sparkle.Image) or (Icons.Shine and Icons.Shine.Image) or ""
local STAR = Icons.Shine and Icons.Shine.Image or ""

local SEA = Color3.fromRGB(98, 214, 255)
local SEA_DEEP = Color3.fromRGB(40, 120, 200)
local NAVY = Color3.fromRGB(16, 30, 74)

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
	if char == " " then
		width = math.max(width, size * 0.32)
	end
	widthCache[key] = width
	return width
end

local function measure(word: string, size: number): number
	local gap = math.floor(size * 0.02)
	local width = 0
	for first, last in utf8.graphemes(word) do
		width += glyphWidth(string.sub(word, first, last), size) + gap
	end
	return width
end

-- Verlauf der Buchstaben: oben Sternengold, unten Meeresblau
local function seaGold(): any
	return e("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
			ColorSequenceKeypoint.new(0.24, Theme.Colors.StarPale),
			ColorSequenceKeypoint.new(0.42, Theme.Colors.Star),
			ColorSequenceKeypoint.new(0.6, SEA),
			ColorSequenceKeypoint.new(0.78, SEA_DEEP),
			ColorSequenceKeypoint.new(1, SEA_DEEP),
		}),
	})
end

-- Ausblenden am Schluss (0..1)
local function fadeOut(t: number, till: number): number
	return span(t, till - 0.15, 0.6)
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
	-- (Roblox zeichnet Text höchstens 100 groß: darüber wird der Buchstabe hochskaliert)
	local glyph = math.min(size, 100)
	local grow = size / glyph
	local depth = math.max(3, math.floor(size * 0.08)) / grow
	local outline = math.max(2, size * 0.045) / grow
	local tilt = TILTS[(i - 1) % #TILTS + 1]
	local width = glyphWidth(props.Char, size)
	local start = props.Start

	local transparency = props.Clock:map(function(t: number)
		return math.max(1 - math.clamp(span(t, start, 0.38) * 3, 0, 1), fadeOut(t, props.Until))
	end)
	local scale = props.Clock:map(function(t: number)
		if props.Calm then
			return grow
		end
		return slam(span(t, start, 0.4), 2.4) * grow
	end)
	local position = props.Clock:map(function(t: number)
		if props.Calm then
			return UDim2.fromScale(0.5, 0.5)
		end
		-- nach dem Einschlag wiegen sich die Buchstaben wie auf Wellen (eine laufende Welle)
		local settle = span(t, props.Settled - 0.2, 0.8)
		local wave = math.sin(t * 2.3 - i * 0.48) * size * 0.04 * settle
		local hit = span(t, start + 0.08, 0.25)
		local bump = math.sin(hit * math.pi) * size * 0.07
		return UDim2.new(0.5, 0, 0.5, wave + bump)
	end)
	local rotation = props.Clock:map(function(t: number)
		if props.Calm then
			return tilt
		end
		local spin = (1 - ease(span(t, start, 0.4))) * (if i % 2 == 0 then 24 else -24)
		local settle = span(t, props.Settled - 0.2, 0.8)
		local rock = math.cos(t * 2.3 - i * 0.48) * 3 * settle
		return tilt + spin + rock
	end)

	local function layer(color: Color3, offset: number, z: number, stroke: boolean, gradient: any?)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Char,
			FontFace = Theme.Fonts.Logo,
			TextSize = glyph,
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
			Size = UDim2.fromOffset(width / grow, glyph),
			Position = position,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = rotation,
			ZIndex = 5,
		}, {
			Scale = e("UIScale", { Scale = scale }),
			Back = layer(Theme.Colors.Outline, depth, 5, true, nil),
			Depth = layer(NAVY, depth, 6, false, nil),
			Face = layer(Color3.new(1, 1, 1), 0, 7, true, seaGold()),
			-- Glanz: ein helles Band zieht wie Mondlicht über die Buchstaben
			Gleam = not props.Calm and e("TextLabel", {
				BackgroundTransparency = 1,
				Text = props.Char,
				FontFace = Theme.Fonts.Logo,
				TextSize = glyph,
				TextColor3 = Theme.Colors.StarWhite,
				TextTransparency = transparency,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 8,
			}, {
				Band = e("UIGradient", {
					Rotation = 20,
					Offset = props.Clock:map(function(t: number)
						local since = t - props.Settled - i * 0.045
						local value = if since < 0 then 0 else span(since % 2.8, 0, 0.5)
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

-- Funken springen aus der Mitte (einmal beim Einschlag), Gold und Meeresblau
local function Sparks(props: { Clock: any, Start: number, Count: number, Distance: number, Calm: boolean })
	if props.Calm or SPARK == "" then
		return nil
	end
	local random = Random.new(19)
	local colors = { Theme.Colors.StarPale, SEA, Theme.Colors.Star, Theme.Colors.StarWhite }
	local children: { [string]: any } = {}
	for index = 1, props.Count do
		local angle = (index / props.Count) * math.pi * 2 + random:NextNumber(-0.25, 0.25)
		local reach = props.Distance * random:NextNumber(0.5, 1.15)
		local life = random:NextNumber(0.8, 1.4)
		local size = random:NextNumber(14, 32)
		local spin = random:NextNumber(-260, 260)
		local dx, dy = math.cos(angle) * reach, math.sin(angle) * reach * 0.5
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
				return UDim2.new(0.5, dx * eased, 0.5, dy * eased + value * value * 36)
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

-- Glitzernde Wellenlinie unter dem Wort: Funken auf einer laufenden Welle, ein heller Kamm
-- wandert von links nach rechts
local function WaveGlitter(props: { Clock: any, Start: number, Until: number, Width: number, Calm: boolean })
	if SPARK == "" then
		return nil
	end
	local count = if props.Calm then 14 else 30
	local children: { [string]: any } = {}
	for index = 1, count do
		local u = (index - 1) / (count - 1)
		local x = (u - 0.5) * props.Width
		local size = 10 + (index % 3) * 5
		children["G" .. index] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = if index % 4 == 0 then STAR else SPARK,
			ImageColor3 = if index % 2 == 0 then SEA else Theme.Colors.StarPale,
			ImageTransparency = props.Clock:map(function(t: number)
				-- wächst von der Mitte nach außen
				local grow = span(t, props.Start + math.abs(u - 0.5) * 0.9, 0.5)
				local crest = (math.sin((u * 7 - (t - props.Start) * 1.6) * math.pi) + 1) / 2
				local twinkle = 0.5 + 0.5 * math.sin(t * 5.3 + index * 1.7)
				local visible = grow
					* (0.25 + 0.55 * crest ^ 3 + 0.2 * twinkle)
					* (1 - fadeOut(t, props.Until))
				return 1 - visible
			end),
			Size = props.Clock:map(function(t: number)
				local crest = (math.sin((u * 7 - (t - props.Start) * 1.6) * math.pi) + 1) / 2
				local s = size * (0.6 + 0.6 * crest ^ 2)
				return UDim2.fromOffset(s, s)
			end),
			Position = props.Clock:map(function(t: number)
				local wave = if props.Calm then 0 else math.sin(u * math.pi * 4 - t * 2.2) * 9
				return UDim2.new(0.5, x, 0.5, wave)
			end),
			Rotation = props.Clock:map(function(t: number)
				return (t * 70 + index * 40) % 360
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 6,
		})
	end
	return e(React.Fragment, nil, children)
end

-- "WELT 2" zwischen zwei Messinglinien mit Sternen an den Enden
local function Header(props: { Text: string, Clock: any, At: number, Until: number, Size: number })
	local size = props.Size
	local textWidth =
		TextService:GetTextSize(props.Text, size, Enum.Font.FredokaOne, Vector2.new(10000, 10000)).X
	local alpha = props.Clock:map(function(t: number)
		return span(t, props.At - 0.05, 0.35) * (1 - fadeOut(t, props.Until))
	end)
	local function line(side: number): any
		return e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BorderSizePixel = 0,
			BackgroundTransparency = alpha:map(function(value: number)
				return 1 - value * 0.9
			end),
			Size = props.Clock:map(function(t: number)
				local grow = ease(span(t, props.At + 0.15, 0.7))
				return UDim2.fromOffset(size * 3.2 * grow, 3)
			end),
			Position = UDim2.new(0.5, side * (textWidth / 2 + size * 0.5), 0.5, 0),
			AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5),
			ZIndex = 6,
		}, {
			Fade = e("UIGradient", {
				Transparency = NumberSequence.new(if side < 0 then 1 else 0, if side < 0 then 0 else 1),
			}),
			Star = STAR ~= "" and e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = STAR,
				ImageColor3 = Theme.Colors.StarPale,
				ImageTransparency = alpha:map(function(value: number)
					return 1 - value
				end),
				Size = UDim2.fromOffset(size * 0.7, size * 0.7),
				Position = UDim2.fromScale(if side < 0 then 0 else 1, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Rotation = props.Clock:map(function(t: number)
					return t * 40 * side
				end),
				ZIndex = 7,
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, size * 1.3),
		Position = props.Clock:map(function(t: number)
			local drop = 1 - ease(span(t, props.At - 0.05, 0.5))
			return UDim2.fromOffset(0, -drop * 18)
		end),
		ZIndex = 6,
	}, {
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Text,
			FontFace = Theme.Fonts.Display,
			TextSize = size,
			TextColor3 = Theme.Colors.StarPale,
			TextTransparency = alpha:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 7,
		}, {
			Outline = e("UIStroke", {
				Color = Theme.Colors.Outline,
				Thickness = math.max(2, size * 0.09),
				LineJoinMode = Enum.LineJoinMode.Round,
				Transparency = alpha:map(function(value: number)
					return 1 - value
				end),
			}),
		}),
		Left = line(-1),
		Right = line(1),
	})
end

-- "Bald": ploppt als kleine Plakette auf und pulsiert sacht
local function Soon(
	props: { Text: string, Clock: any, At: number, Until: number, Size: number, Calm: boolean }
)
	local size = props.Size
	local alpha = props.Clock:map(function(t: number)
		return span(t, props.At, 0.25) * (1 - fadeOut(t, props.Until))
	end)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = alpha:map(function(value: number)
			return 1 - value * 0.78
		end),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size * 1.7),
		Position = UDim2.fromScale(0.5, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = 6,
	}, {
		Round = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", {
			Color = Theme.Colors.Brass,
			Thickness = 2.5,
			Transparency = alpha:map(function(value: number)
				return 1 - value
			end),
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, size * 1.1),
			PaddingRight = UDim.new(0, size * 1.1),
		}),
		Scale = e("UIScale", {
			Scale = props.Clock:map(function(t: number)
				if props.Calm then
					return 1
				end
				local pop = slam(span(t, props.At, 0.45), 0.4)
				local pulse = 1 + 0.035 * math.sin((t - props.At) * 3.2) * span(t, props.At + 0.5, 0.6)
				return pop * pulse
			end),
		}),
		Text = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Text,
			FontFace = Theme.Fonts.Display,
			TextSize = size,
			TextColor3 = Theme.Colors.Cream,
			TextTransparency = alpha:map(function(value: number)
				return 1 - value
			end),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			ZIndex = 7,
		}, {
			Outline = e("UIStroke", {
				Color = Theme.Colors.Outline,
				Thickness = 2,
				Transparency = alpha:map(function(value: number)
					return 1 - value * 0.8
				end),
			}),
		}),
	})
end

local function NextWorldTitle(props: Props)
	local t = useApp.useLocale()
	local clock = props.Clock
	local calm = props.Calm
	local word = t("nextworld.title.name")
	local size = math.max(40, math.floor(math.min(150, 150 * props.Width / math.max(measure(word, 150), 1))))
	local width = measure(word, size)
	local height = size * 1.15
	local at = props.At
	local count = utf8.len(word) or #word
	local settled = at + count * STAGGER + 0.35
	local headerSize = math.max(18, math.floor(size * 0.36))
	local soonSize = math.max(18, math.floor(size * 0.3))

	local letters: { [string]: any } = {}
	local index = 0
	for first, last in utf8.graphemes(word) do
		index += 1
		letters["L" .. index] = e(Letter, {
			Char = string.sub(word, first, last),
			Index = index,
			Size = size,
			Clock = clock,
			Start = at + 0.25 + (index - 1) * STAGGER,
			Settled = settled + 0.25,
			Until = props.Until,
			Calm = calm,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width * 1.5, height * 3),
		Position = UDim2.fromScale(0.5, 0.44),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 9,
	}, {
		Scale = e("UIScale", {
			Scale = clock:map(function(now: number)
				local push = if calm then 0 else (now - at) * 0.01
				return 1 + math.max(0, push) + ease(fadeOut(now, props.Until)) * 0.12
			end),
		}),
		-- Schein hinter dem Wort: erst hell (Einschlag), dann ruhig meeresblau
		Glow = GLOW ~= "" and e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = clock:map(function(now: number)
				return Theme.Colors.Star:Lerp(SEA, span(now, at + 0.4, 1.6))
			end),
			ImageTransparency = clock:map(function(now: number)
				local hit = 1 - span(now, at + 0.3, 1.2)
				return 1 - span(now, at + 0.2, 0.3) * (0.5 + 0.35 * hit) * (1 - fadeOut(now, props.Until))
			end),
			Size = UDim2.fromOffset(width * 1.45, height * 2.6),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
		}),
		-- Druckwelle beim Einschlag (flach wie ein Ring auf dem Wasser)
		Ring = e("Frame", {
			BackgroundTransparency = 1,
			Size = clock:map(function(now: number)
				local s = width * (0.3 + 1.15 * ease(span(now, at + 0.3, 0.9)))
				return UDim2.fromOffset(s, s * 0.3)
			end),
			Position = UDim2.new(0.5, 0, 0.5, height * 0.4),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
		}, {
			Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Line = e("UIStroke", {
				Color = SEA,
				Thickness = 4,
				Transparency = clock:map(function(now: number)
					local a = span(now, at + 0.3, 0.9)
					return if a <= 0 or a >= 1 then 1 else a
				end),
			}),
		}),
		Inner = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, height + headerSize * 1.3),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 5,
		}, {
			Header = e(Header, {
				Text = t("nextworld.title.world"),
				Clock = clock,
				At = at,
				Until = props.Until,
				Size = headerSize,
			}),
			Word = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(width, height),
				Position = UDim2.fromScale(0.5, 1),
				AnchorPoint = Vector2.new(0.5, 1),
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
			Glitter = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(width, 30),
				Position = UDim2.new(0.5, 0, 1, size * 0.18),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 6,
			}, {
				Wave = e(WaveGlitter, {
					Clock = clock,
					Start = at + 0.6,
					Until = props.Until,
					Width = width * 1.05,
					Calm = calm,
				}),
			}),
			Soon = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 0),
				Position = UDim2.new(0, 0, 1, size * 0.5),
				ZIndex = 6,
			}, {
				Plate = e(Soon, {
					Text = t("nextworld.title.soon"),
					Clock = clock,
					At = at + SOON_DELAY,
					Until = props.Until,
					Size = soonSize,
					Calm = calm,
				}),
			}),
			Sparks = e(Sparks, {
				Clock = clock,
				Start = at + 0.32,
				Count = 24,
				Distance = width * 0.7,
				Calm = calm,
			}),
			Sparks2 = e(Sparks, {
				Clock = clock,
				Start = at + 0.25 + (count - 1) * STAGGER + 0.1,
				Count = 14,
				Distance = width * 0.5,
				Calm = calm,
			}),
		}),
	})
end

return NextWorldTitle
