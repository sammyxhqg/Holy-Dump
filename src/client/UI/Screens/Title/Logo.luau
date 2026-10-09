--!strict
-- Animiertes STARFALL-Logo: Buchstaben fallen gestaffelt herein, wippen
-- danach sanft, ein Glanz läuft darüber und Funken blitzen rundherum auf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Parent.Parent.Components.Icon)
local useMotion = require(script.Parent.Parent.Parent.Hooks.useMotion)

local e = React.createElement

local WORD = "STARFALL"
local DROP_STAGGER = 0.07
local DROP_TIME = 0.6
local SHINE_PERIOD = 4.5

-- Positionen der Funken relativ zum Logo (Scale) + Größe + Phase
local SPARKLES = {
	{ 0.02, 0.1, 34, 0.0 },
	{ 0.97, 0.05, 42, 1.3 },
	{ 0.88, 0.95, 28, 2.1 },
	{ 0.12, 0.9, 24, 0.7 },
	{ 0.5, -0.12, 30, 2.8 },
	{ 0.66, 1.05, 22, 1.8 },
	{ 0.32, -0.08, 20, 3.4 },
	{ 1.04, 0.55, 26, 0.4 },
}

export type Props = {
	TextSize: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	ReduceMotion: boolean?,
}

local function ease(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)
end

-- Feste Buchstabenbreite (AutomaticSize würde mit den animierten Kindern wachsen)
local function letterWidth(char: string, textSize: number): number
	return TextService:GetTextSize(char, textSize, Enum.Font.LuckiestGuy, Vector2.new(10000, 10000)).X
end

local function Letter(props: {
	Char: string,
	Index: number,
	Clock: any,
	TextSize: number,
	Calm: boolean,
})
	local i = props.Index
	local depth = math.floor(props.TextSize * 0.07)

	local intro = props.Clock:map(function(t: number)
		return math.clamp((t - i * DROP_STAGGER) / DROP_TIME, 0, 1)
	end)
	local offset = props.Clock:map(function(t: number)
		local a = math.clamp((t - i * DROP_STAGGER) / DROP_TIME, 0, 1)
		local drop = (1 - ease(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)) * -props.TextSize
		local bob = if props.Calm then 0 else math.sin(t * 2.1 + i * 0.6) * props.TextSize * 0.04
		return UDim2.fromOffset(0, drop + bob)
	end)
	local rotation = props.Clock:map(function(t: number)
		return if props.Calm then 0 else math.sin(t * 1.5 + i * 0.8) * 3
	end)
	local transparency = intro:map(function(a: number)
		return 1 - a
	end)
	-- Glanzband, das von links nach rechts über alle Buchstaben läuft
	local shineOffset = props.Clock:map(function(t: number)
		local cycle = (t % SHINE_PERIOD) / SHINE_PERIOD
		local sweep = cycle * 3.2 - 1.6 - (i - 1) * 0.18
		return Vector2.new(sweep, 0)
	end)

	local function glyph(_layer: string, color: Color3, stroke: Color3, extra: { [string]: any }?)
		local children: { [string]: any } = {
			Stroke = e("UIStroke", {
				Color = stroke,
				Thickness = math.max(3, props.TextSize * 0.055),
				LineJoinMode = Enum.LineJoinMode.Round,
				Transparency = transparency,
			}),
		}
		if extra then
			for key, value in extra do
				children[key] = value
			end
		end
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Char,
			FontFace = Theme.Fonts.Logo,
			TextSize = props.TextSize,
			TextColor3 = color,
			TextTransparency = transparency,
			Size = UDim2.fromScale(1, 1),
		}, children)
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(letterWidth(props.Char, props.TextSize), props.TextSize),
		LayoutOrder = i,
	}, {
		Mover = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Position = offset,
			Rotation = rotation,
		}, {
			Depth = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Position = UDim2.fromOffset(0, depth),
			}, {
				Glyph = glyph(
					"Depth",
					Theme.Colors.StarWarm:Lerp(Theme.Colors.Outline, 0.55),
					Theme.Colors.Outline
				),
			}),
			Face = glyph("Face", Color3.new(1, 1, 1), Theme.Colors.Outline, {
				Gradient = e("UIGradient", { Color = Theme.Gradients.Gold, Rotation = 90 }),
			}),
			Shine = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = props.Char,
				FontFace = Theme.Fonts.Logo,
				TextSize = props.TextSize,
				TextColor3 = Color3.new(1, 1, 1),
				Size = UDim2.fromScale(1, 1),
			}, {
				Gradient = e("UIGradient", {
					Rotation = 20,
					Offset = shineOffset,
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.42, 1),
						NumberSequenceKeypoint.new(0.5, 0.15),
						NumberSequenceKeypoint.new(0.58, 1),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
		}),
	})
end

local function Sparkle(props: { Spec: { number }, Clock: any, Calm: boolean })
	local x, y, size, phase = props.Spec[1], props.Spec[2], props.Spec[3], props.Spec[4]
	local pulse = props.Clock:map(function(t: number)
		local wave = math.sin(t * 1.7 + phase * 2)
		return math.max(0, wave) ^ 2
	end)
	return e(Icon, {
		Name = "Sparkle",
		Color = Theme.Colors.StarPale,
		Size = pulse:map(function(p: number)
			return UDim2.fromOffset(size * p, size * p)
		end),
		Transparency = pulse:map(function(p: number)
			return 1 - p
		end),
		Rotation = props.Clock:map(function(t: number)
			return if props.Calm then 0 else (t * 40 + phase * 60) % 360
		end),
		Position = UDim2.fromScale(x, y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 3,
	})
end

local function Logo(props: Props)
	local clock = useMotion.useClock()
	local textSize = props.TextSize or Theme.TextSize.Logo
	local calm = props.ReduceMotion == true

	local letters = {}
	for index = 1, #WORD do
		letters["L" .. index] = e(Letter, {
			Char = string.sub(WORD, index, index),
			Index = index,
			Clock = clock,
			TextSize = textSize,
			Calm = calm,
		})
	end

	local sparkles = {}
	for index, spec in SPARKLES do
		sparkles["S" .. index] = e(Sparkle, { Spec = spec, Clock = clock, Calm = calm })
	end

	-- Feste Außengröße, damit Glow und Funken sich daran ausrichten können
	local width = React.useMemo(function()
		local total = 0
		for index = 1, #WORD do
			total += letterWidth(string.sub(WORD, index, index), textSize) + math.floor(textSize * 0.02)
		end
		return total
	end, { textSize })

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, textSize),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
	}, {
		Glow = e(Icon, {
			Name = "Glow",
			Color = Theme.Colors.Star,
			Tint = true,
			Size = UDim2.fromScale(1.5, 2.6),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Transparency = clock:map(function(t: number)
				local intro = math.clamp(t - 0.6, 0, 1)
				return 1 - intro * (0.45 + math.sin(t * 1.3) * 0.12)
			end),
			ZIndex = 0,
		}),
		Letters = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, math.floor(textSize * 0.02)),
			}),
			Items = e(React.Fragment, nil, letters),
		}),
		Sparkles = e(React.Fragment, nil, sparkles),
	})
end

return Logo
