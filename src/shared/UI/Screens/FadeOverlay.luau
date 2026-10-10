--!strict
-- Abblende über den ganzen Bildschirm (AppStore.fade), z. B. beim Wechsel
-- zwischen Sternwarte und Weltkarte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

local function FadeOverlay()
	local fade = useApp.useAppState(function(state)
		return state.fade
	end)
	local progress = useMotion.useAnimatedValue(if fade then 1 else 0, Theme.Motion.Smooth)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = progress:map(function(value: number)
			return 1 - value
		end),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 600, 1, 600),
		Position = UDim2.fromOffset(-300, -300),
		Visible = progress:map(function(value: number)
			return value > 0.001
		end),
		ZIndex = Theme.ZIndex.Transition,
	})
end

return FadeOverlay
