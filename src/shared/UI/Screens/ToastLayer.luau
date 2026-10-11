--!strict
-- Kurze Hinweise (ToastController) als kleine Plakette oben in der Mitte.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local ToastController = require(Shared.Client.Controllers.ToastController)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local e = React.createElement

local SHOW_TIME = 3
local HEIGHT = 64

local function ToastLayer()
	local t = useApp.useLocale()
	local key, setKey = React.useState(nil :: string?)
	local name, setName = React.useState(nil :: string?)
	local visible, setVisible = React.useState(false)
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local thread: thread? = nil
		local connection = ToastController.Shown:Connect(function(newKey: string, newName: string?)
			if thread then
				task.cancel(thread)
			end
			setKey(newKey)
			setName(newName)
			setVisible(true)
			thread = task.delay(SHOW_TIME, function()
				setVisible(false)
				thread = task.delay(Theme.Motion.Slide.Time, function()
					thread = nil
					setKey(nil)
				end)
			end)
		end)
		return function()
			connection:Disconnect()
			if thread then
				task.cancel(thread)
			end
		end
	end, {})

	if not key then
		return nil
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(460, HEIGHT),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 0, Theme.Spacing.M + (value - 1) * (HEIGHT + 160))
		end),
		AnchorPoint = Vector2.new(0.5, 0),
		-- über den Menüs: Hinweise (z. B. Fehler beim Tauschen) müssen dort lesbar bleiben
		ZIndex = Theme.ZIndex.Modal + 10,
	}, {
		Plaque = e(Plaque, { Radius = 32 }),
		Text = e(Label, {
			Text = if name then (string.gsub(t(key), "{name}", name)) else t(key),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			Wrapped = true,
			Size = UDim2.new(1, -40, 1, 0),
			Position = UDim2.fromOffset(20, 0),
		}),
	})
end

return ToastLayer
