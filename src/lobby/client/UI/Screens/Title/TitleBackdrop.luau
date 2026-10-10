--!strict
-- Hintergrund-Schicht des Title Screens: dezente Vignette über dem
-- 3D-Kameraflug, damit Logo und Buttons ruhig lesbar bleiben.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local e = React.createElement

local function TitleBackdrop()
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, {
		Gradient = e("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(0.35, 0.9),
				NumberSequenceKeypoint.new(0.65, 0.88),
				NumberSequenceKeypoint.new(1, 0.4),
			}),
		}),
	})
end

return TitleBackdrop
