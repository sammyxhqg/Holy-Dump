--!strict
-- Ebene für den Ladebildschirm beider Places: blendet ihn weich ein, sobald eine Reise
-- beginnt (AppStore.travel), und wieder aus, wenn sie endet – der Bildschirm bleibt
-- dafür noch kurz gerendert. Name "SF_Loading": der TravelController meldet genau
-- diese ScreenGui als Teleport-GUI an.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared

local LoadingScreen = require(script.Parent.LoadingScreen)
local ScaledScreen = require(Shared.UI.Components.ScaledScreen)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local e = React.createElement

-- so lange dauert das Ausblenden (LoadingScreen, Theme.Motion.Slide plus Reserve)
local OUT_TIME = 0.6

local function LoadingLayer()
	local travel = useApp.useAppState(function(state)
		return state.travel
	end)
	local last = React.useRef(travel)
	if travel then
		last.current = travel
	end
	local rendered = useMotion.useDelayedUnmount(travel ~= nil, OUT_TIME)
	local shown = last.current
	if not rendered or not shown then
		return nil
	end
	return e(ScaledScreen, {
		Name = "SF_Loading",
		DisplayOrder = 100,
		Insets = Enum.ScreenInsets.None,
	}, {
		Screen = e(LoadingScreen, {
			Destination = shown.Destination,
			LevelId = shown.LevelId,
			Visible = travel ~= nil,
		}),
	})
end

return LoadingLayer
