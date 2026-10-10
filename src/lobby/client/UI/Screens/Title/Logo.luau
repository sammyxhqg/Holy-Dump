--!strict
-- STARFALL-Logo: solide Goldbuchstaben mit dunkler "Extrusion", fallen
-- gestaffelt herein und wiegen sich danach sanft. Als einziger Akzent
-- funkelt ein leuchtender Stern an der Ecke.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

local WORD = "STARFALL"
local DROP_STAGGER = 0.06
local DROP_TIME = 0.55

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
	local depth = math.floor(props.TextSize * 0.075)
	local outline = math.max(2, props.TextSize * 0.035)

	local intro = props.Clock:map(function(t: number)
		return math.clamp((t - i * DROP_STAGGER) / DROP_TIME, 0, 1)
	end)
	local offset = props.Clock:map(function(t: number)
		local a = math.clamp((t - i * DROP_STAGGER) / DROP_TIME, 0, 1)
		local drop = (1 - ease(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)) * -props.TextSize * 0.8
		local sway = if props.Calm then 0 else math.sin(t * 1.6 + i * 0.55) * props.TextSize * 0.025
		return UDim2.fromOffset(0, drop + sway)
	end)
	local transparency = intro:map(function(a: number)
		return 1 - a
	end)

	local function glyph(color: Color3, position: UDim2, zIndex: number)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			ZIndex = zIndex,
			Text = props.Char,
			FontFace = Theme.Fonts.Logo,
			TextSize = props.TextSize,
			TextColor3 = color,
			TextTransparency = transparency,
			Size = UDim2.fromScale(1, 1),
			Position = position,
		}, {
			Outline = e("UIStroke", {
				Color = Theme.Colors.Outline,
				Thickness = outline,
				LineJoinMode = Enum.LineJoinMode.Round,
				Transparency = transparency,
			}),
		})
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
		}, {
			-- Feste Reihenfolge: Extrusion hinten, Buchstabe vorne
			Depth = glyph(Theme.Colors.StarShadow, UDim2.fromOffset(0, depth), 1),
			Face = glyph(Theme.Colors.Star, UDim2.new(), 2),
		}),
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

	local width = React.useMemo(function()
		local total = 0
		for index = 1, #WORD do
			total += letterWidth(string.sub(WORD, index, index), textSize) + math.floor(textSize * 0.02)
		end
		return total
	end, { textSize })

	local shine = Icons.Shine and Icons.Shine.Image
	local starSize = textSize * 0.9

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, textSize),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
	}, {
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
		-- Ein einzelner, langsam funkelnder Stern als Akzent
		Shine = shine
			and e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = shine,
				Size = clock:map(function(t: number)
					local appear = ease((t - 0.9) / 0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
					local pulse = if calm then 1 else 0.88 + math.sin(t * 2.2) * 0.12
					local s = starSize * appear * pulse
					return UDim2.fromOffset(s, s)
				end),
				Rotation = clock:map(function(t: number)
					return if calm then 0 else math.sin(t * 0.8) * 12
				end),
				Position = UDim2.fromScale(0.985, 0.1),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 3,
			}),
	})
end

return Logo
