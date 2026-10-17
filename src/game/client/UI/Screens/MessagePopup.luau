--!strict
-- Lumis Botschaft: gleitet oben ein, sobald die versteckte Lichtspur gefunden ist,
-- und bleibt ein paar Sekunden stehen. Im Laternental ist es eine Seite aus Grusellas
-- Tagebuch (Überschrift und Zeichen aus Config.Levels.Worlds).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Config.Levels)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)

local e = React.createElement

local MESSAGE_TIME = 7

type Entry = { Title: string?, Text: string, Big: boolean, Icon: string? }

local function messageKeyFor(levelId: string?): string?
	local def = levelId and Levels.ById[levelId]
	if def and def.MessageKey then
		return def.MessageKey
	end
	return if levelId then "level." .. levelId .. ".message" else nil
end

local function MessagePopup()
	local t = useApp.useLocale()
	local entry, setEntry = React.useState(nil :: Entry?)
	local visible, setVisible = React.useState(false)
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local hideThread: thread? = nil
		local function show(newEntry: Entry, duration: number)
			if hideThread then
				task.cancel(hideThread)
			end
			setEntry(newEntry)
			setVisible(true)
			hideThread = task.delay(duration, function()
				setVisible(false)
				-- nach dem Herausgleiten ganz entfernen
				hideThread = task.delay(Theme.Motion.Slide.Time, function()
					hideThread = nil
					setEntry(nil)
				end)
			end)
		end
		local found = LevelController.MessageFound:Connect(function(levelId: string?)
			local key = messageKeyFor(levelId)
			local world = Levels.worldOf(levelId)
			show({
				Title = t(world.MessageTitleKey),
				Text = if key then t(key) else "",
				Big = true,
				Icon = world.MessageIcon,
			}, MESSAGE_TIME)
		end)
		return function()
			found:Disconnect()
			if hideThread then
				task.cancel(hideThread)
			end
		end
	end, { t })

	if not entry then
		return nil
	end

	local width = if entry.Big then 560 else 440
	local height = if entry.Big then 150 else 64

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 0, Theme.Spacing.M + (value - 1) * (height + 160))
		end),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = Theme.ZIndex.Toast,
	}, {
		Plaque = e(Plaque, { Ornament = entry.Big, Radius = if entry.Big then nil else 32 }),
		Star = entry.Big and e(Icon, {
			Name = entry.Icon or "Shine",
			Size = UDim2.fromOffset(54, 54),
			Position = UDim2.fromOffset(Theme.Spacing.L + 4, Theme.Spacing.L),
		}),
		Title = entry.Title and e(Label, {
			Text = entry.Title,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Brass,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -110, 0, 34),
			Position = UDim2.fromOffset(92, Theme.Spacing.M + 2),
		}),
		Text = e(Label, {
			Text = entry.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if entry.Big then Theme.Colors.StarPale else Theme.Colors.Cream,
			XAlignment = if entry.Big then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			Wrapped = true,
			Size = if entry.Big then UDim2.new(1, -116, 1, -62) else UDim2.new(1, -40, 1, 0),
			Position = if entry.Big then UDim2.fromOffset(92, 52) else UDim2.fromOffset(20, 0),
		}),
	})
end

return MessagePopup
