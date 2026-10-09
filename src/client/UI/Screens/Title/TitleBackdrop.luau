--!strict
-- Hintergrund-Schicht des Title Screens: weiche Vignette und funkelnde Sterne
-- über dem 3D-Kameraflug. Blendet beim Wechsel in die Lobby aus.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local GraphicsPresets = require(ReplicatedStorage.Shared.Config.GraphicsPresets)
local Theme = require(ReplicatedStorage.Shared.Theme)

local TwinkleStars = require(script.Parent.Parent.Parent.Components.TwinkleStars)
local useApp = require(script.Parent.Parent.Parent.Hooks.useApp)

local e = React.createElement

local function TitleBackdrop()
	local quality = useApp.useAppState(function(state)
		return state.quality
	end)
	local preset = GraphicsPresets[quality] or GraphicsPresets.High

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Vignette = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
		}, {
			Gradient = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.35),
					NumberSequenceKeypoint.new(0.3, 0.85),
					NumberSequenceKeypoint.new(0.6, 0.9),
					NumberSequenceKeypoint.new(1, 0.25),
				}),
			}),
		}),
		Stars = e(TwinkleStars, {
			Count = preset.UiStarCount,
			Area = UDim2.fromScale(1, 0.5),
		}),
	})
end

return TitleBackdrop
