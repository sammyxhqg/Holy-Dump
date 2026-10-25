--!strict
-- Goldschrift im Stil des STARFALL-Logos (Titelkarten, "Sieg!", "Zeit!"): jeder Buchstabe
-- einzeln, leicht gekippt und versetzt, goldener Verlauf, dunkle Extrusion und Kontur. Die
-- Buchstaben knallen gestaffelt herein (groß -> mit Überschwingen auf ihre Größe) und wiegen
-- sich danach sanft. Ein Glanz streicht über das ganze Wort.
--
--   e(TitleText.Title, { Text = "Sieg!", TextSize = TitleText.fit("Sieg!", 96, 600), Clock = clock })
-- Color statt Gold: einfarbig mit hellerer Oberkante (z. B. Teamfarbe).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Fx = require(script.Parent.Fx)

local e = React.createElement

-- wie das Logo: Drehung und Höhenversatz je Buchstabe
local TILTS = { -5, 3, -3, 4, -4, 3, -3, 5 }
local LIFTS = { 0, -0.05, 0.02, -0.04, 0.03, -0.03, 0.02, -0.05 }

export type Props = {
	Text: string,
	TextSize: number,
	Clock: any, -- Uhr-Bindung (Sekunden)
	Start: number?, -- erster Buchstabe ab dann
	Stagger: number?, -- Abstand zwischen zwei Buchstaben
	Color: Color3?, -- statt Gold
	Calm: boolean?, -- Bewegung reduzieren: weich einblenden, kein Wiegen
	Shine: boolean?, -- Glanz darüber (Standard an)
	Position: UDim2?,
	AnchorPoint: Vector2?,
	ZIndex: number?,
	LayoutOrder: number?,
}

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

local function lighter(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

local function Letter(props: {
	Char: string,
	Index: number,
	Size: number,
	Clock: any,
	Start: number,
	Color: Color3?,
	Calm: boolean,
	Shine: boolean,
	Settled: number,
	Z: number,
})
	local i = props.Index
	local size = props.Size
	local depth = math.max(2, math.floor(size * 0.075))
	local outline = math.max(2, size * 0.045)
	local tilt = TILTS[(i - 1) % #TILTS + 1]
	local lift = LIFTS[(i - 1) % #LIFTS + 1] * size
	local width = glyphWidth(props.Char, size)

	local a = props.Clock:map(function(t: number)
		return Fx.span(t, props.Start, 0.42)
	end)
	local transparency = a:map(function(value: number)
		return 1 - math.clamp(value * 3, 0, 1)
	end)
	local scale = props.Clock:map(function(t: number)
		local value = Fx.span(t, props.Start, 0.42)
		if props.Calm then
			return 1
		end
		return Fx.slam(value, 2.4)
	end)
	local position = props.Clock:map(function(t: number)
		local sway = if props.Calm then 0 else math.sin(t * 1.7 + i * 0.6) * size * 0.022
		return UDim2.new(0.5, 0, 0.5, lift + sway)
	end)
	local rotation = props.Clock:map(function(t: number)
		local value = Fx.span(t, props.Start, 0.42)
		local spin = if props.Calm then 0 else (1 - Fx.ease(value)) * (if i % 2 == 0 then 18 else -18)
		return tilt + spin
	end)

	local function layer(
		name: string,
		color: Color3,
		offset: number,
		z: number,
		stroke: boolean,
		gradient: any?
	)
		local _ = name -- (Name kommt über den Schlüssel)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Char,
			FontFace = Theme.Fonts.Logo,
			TextSize = size,
			TextColor3 = color,
			TextTransparency = transparency,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromOffset(0, offset),
			ZIndex = props.Z + z,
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

	local color = props.Color
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, size),
		LayoutOrder = i,
		ZIndex = props.Z,
	}, {
		Mover = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Position = position,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = rotation,
			ZIndex = props.Z,
		}, {
			Scale = e("UIScale", { Scale = scale }),
			-- hinten die Kontur samt Extrusion, darüber die Tiefe, vorn das Gesicht
			Back = layer("Back", Theme.Colors.Outline, depth, 0, true, nil),
			Depth = layer(
				"Depth",
				if color then color:Lerp(Color3.new(0, 0, 0), 0.45) else Theme.Colors.StarShadow,
				depth,
				1,
				false,
				nil
			),
			Face = layer(
				"Face",
				Color3.new(1, 1, 1),
				0,
				2,
				true,
				if color then Fx.blend(lighter(color, 0.55), color) else Fx.gold()
			),
			-- Glanz: ein helles Band zieht als Welle über die Buchstaben (nur auf der Glyphe)
			Gleam = props.Shine and e("TextLabel", {
				BackgroundTransparency = 1,
				Text = props.Char,
				FontFace = Theme.Fonts.Logo,
				TextSize = size,
				TextColor3 = Theme.Colors.StarWhite,
				TextTransparency = transparency,
				Size = UDim2.fromScale(1, 1),
				ZIndex = props.Z + 3,
			}, {
				Band = e("UIGradient", {
					Rotation = 20,
					Offset = props.Clock:map(function(t: number)
						local since = t - props.Settled - i * 0.045
						local value = if since < 0 then 0 else Fx.span(since % 3.4, 0, 0.4)
						return Vector2.new(-1 + 2 * value, 0)
					end),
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

local function TitleText(props: Props)
	local size = props.TextSize
	local start = props.Start or 0
	local stagger = props.Stagger or 0.055
	local z = props.ZIndex or 10
	local calm = props.Calm == true

	local letters: { [string]: any } = {}
	local width = 0
	local index = 0
	local gap = math.floor(size * 0.02)
	-- (Ende der Einschläge: danach zieht der Glanz alle paar Sekunden über das Wort)
	local count = 0
	for _ in utf8.graphemes(props.Text) do
		count += 1
	end
	local settled = start + count * stagger + 0.35
	for first, last in utf8.graphemes(props.Text) do
		local char = string.sub(props.Text, first, last)
		index += 1
		if char == " " then
			letters["L" .. index] = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(size * 0.3, size),
				LayoutOrder = index,
			})
			width += size * 0.3 + gap
		else
			letters["L" .. index] = e(Letter, {
				Char = char,
				Index = index,
				Size = size,
				Clock = props.Clock,
				Start = start + (index - 1) * stagger,
				Color = props.Color,
				Calm = calm,
				Shine = props.Shine ~= false and not calm,
				Settled = settled,
				Z = z,
			})
			width += glyphWidth(char, size) + gap
		end
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, size * 1.15),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = z,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, gap),
		}),
		Letters = e(React.Fragment, nil, letters),
	})
end

-- Breite eines Worts bei dieser Größe (zum Einpassen auf schmale Bildschirme)
local function measure(text: string, size: number): number
	local gap = math.floor(size * 0.02)
	local width = 0
	for first, last in utf8.graphemes(text) do
		local char = string.sub(text, first, last)
		width += (if char == " " then size * 0.3 else glyphWidth(char, size)) + gap
	end
	return width
end

-- Schriftgröße, mit der text in width passt (höchstens size)
local function fit(text: string, size: number, width: number): number
	local full = measure(text, size)
	if full <= width then
		return size
	end
	return math.max(12, math.floor(size * width / full))
end

return {
	Title = TitleText,
	measure = measure,
	fit = fit,
}
