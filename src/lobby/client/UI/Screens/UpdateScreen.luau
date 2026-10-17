--!strict
-- Hinweis, wenn die Lobby nach einem Update neu startet: abgedunkelter Hintergrund,
-- Plakette mit drehendem Stern, Erklärung und Countdown bis zur automatischen
-- Weiterleitung. Gesteuert vom UpdateController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local UpdateController = require(script.Parent.Parent.Parent.Controllers.UpdateController)

local e = React.createElement

local WIDTH = 620
local HEIGHT = 250

local function UpdateScreen()
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local state = useStore(UpdateController.Store, function(value: UpdateController.UpdateState)
		return value
	end)
	local stage = state.stage
	local visible = stage == "Restart" or stage == "Go" or stage == "Return" or stage == "Failed"
	local shown = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)
	local render = useMotion.useDelayedUnmount(visible, Theme.Motion.Slide.Time)
	local last = React.useRef(stage)
	if stage then
		last.current = stage
	end
	if not render then
		return nil
	end
	local current = last.current
	local body = if current == "Return"
		then t("update.return")
		elseif current == "Failed" then t("update.failed")
		else t("update.restart")

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		-- schluckt Klicks: während des Neustarts wird nichts mehr bedient
		Backdrop = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Selectable = false,
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = shown:map(function(value: number)
				return 1 - value * 0.6
			end),
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
		}),
		Panel = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = shown:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0.5, (1 - value) * 40)
			end),
		}, {
			Plaque = e(Plaque, { Ornament = true }),
			Star = e(Icon, {
				Name = "Star",
				Size = UDim2.fromOffset(64, 64),
				Position = UDim2.new(0.5, 0, 0, 22),
				AnchorPoint = Vector2.new(0.5, 0),
				Rotation = clock:map(function(time: number)
					return (time * 70) % 360
				end),
			}),
			Title = e(Label, {
				Text = t("update.title"),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H1,
				TextColor3 = Theme.Colors.Brass,
				Stroke = Theme.Colors.BrassDark,
				StrokeThickness = 2,
				Size = UDim2.new(1, 0, 0, 48),
				Position = UDim2.fromOffset(0, 90),
			}),
			Body = e(Label, {
				Text = body,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Cream,
				Wrapped = true,
				Size = UDim2.new(1, -60, 0, 52),
				Position = UDim2.fromOffset(30, 142),
			}),
			Countdown = e(Label, {
				Text = clock:map(function()
					if current == "Restart" then
						local left = math.max(0, math.ceil(state.at - workspace:GetServerTimeNow()))
						return if left > 0
							then string.format(t(Locale.countKey("update.countdown", left)), left)
							else t("update.go")
					elseif current == "Go" then
						return t("update.go")
					end
					return ""
				end),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.StarPale,
				Size = UDim2.new(1, -60, 0, 26),
				Position = UDim2.fromOffset(30, 200),
			}),
		}),
	})
end

return UpdateScreen
