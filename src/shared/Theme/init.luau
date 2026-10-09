--!strict
-- Theme: einziger Einstiegspunkt für Farben, Fonts, Abstände und Animationen.

local Colors = require(script.Colors)
local Typography = require(script.Typography)
local Motion = require(script.Motion)
local Layout = require(script.Layout)

local function sequence(...: Color3): ColorSequence
	local colors = { ... }
	local keypoints = {}
	for index, color in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keypoints)
end

local Gradients = table.freeze({
	Gold = sequence(Colors.StarPale, Colors.Star, Colors.StarWarm),
	Night = sequence(Colors.NightSoft, Colors.Night),
	Panel = sequence(Colors.NightLift, Colors.Night),
	Primary = sequence(Colors.StarPale, Colors.Star, Colors.StarWarm),
	Secondary = sequence(Colors.NightLift, Colors.NightSoft),
	Pink = sequence(Colors.Pink, Colors.Violet),
	Cyan = sequence(Colors.Cyan, Colors.Violet),
})

local Theme = {
	Colors = Colors,
	Gradients = Gradients,
	Fonts = Typography.Fonts,
	TextSize = Typography.Sizes,
	Motion = Motion,
	Spacing = Layout.Spacing,
	Radius = Layout.Radius,
	Stroke = Layout.Stroke,
	Size = Layout.Size,
	ZIndex = Layout.ZIndex,
	Scale = table.freeze({
		ReferenceHeight = Layout.ReferenceHeight,
		Min = Layout.MinScale,
		Max = Layout.MaxScale,
	}),
	sequence = sequence,
}

export type MotionToken = Motion.MotionToken

return table.freeze(Theme)
