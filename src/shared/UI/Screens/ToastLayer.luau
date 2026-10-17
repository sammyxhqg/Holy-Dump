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
local MAX_QUEUE = 3 -- so viele Hinweise warten höchstens
local HEIGHT = 64

local function ToastLayer()
	local t = useApp.useLocale()
	local key, setKey = React.useState(nil :: string?)
	local name, setName = React.useState(nil :: string?)
	local visible, setVisible = React.useState(false)
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local thread: thread? = nil
		-- Hinweise nacheinander zeigen (ein neuer verdrängt den laufenden nicht mehr sofort)
		local queue: { { Key: string, Name: string? } } = {}
		local function showNext()
			local entry = table.remove(queue, 1)
			if not entry then
				thread = nil
				return
			end
			setKey(entry.Key)
			setName(entry.Name)
			setVisible(true)
			thread = task.delay(SHOW_TIME, function()
				setVisible(false)
				thread = task.delay(Theme.Motion.Slide.Time, function()
					thread = nil
					setKey(nil)
					showNext()
				end)
			end)
		end
		local stop = ToastController.listen(function(newKey: string, newName: string?)
			-- (gleicher Hinweis schon in der Schlange: nicht doppelt)
			for _, entry in queue do
				if entry.Key == newKey and entry.Name == newName then
					return
				end
			end
			if #queue >= MAX_QUEUE then
				table.remove(queue, 1)
			end
			table.insert(queue, { Key = newKey, Name = newName })
			if not thread then
				showNext()
			end
		end)
		return function()
			stop()
			if thread then
				task.cancel(thread)
			end
		end
	end, {})

	if not key then
		return nil
	end
	local text = t(key)
	local filler = name
	if filler then
		-- (Ersetzung als Funktion: ein "%" im Namen wäre sonst ein Muster)
		text = string.gsub(text, "{name}", function()
			return filler
		end)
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
			Text = text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			Wrapped = true,
			Size = UDim2.new(1, -40, 1, 0),
			Position = UDim2.fromOffset(20, 0),
		}),
	})
end

return ToastLayer
