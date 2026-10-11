--!strict
-- Einblendungen der Sammlung, in beiden Places:
--   Gained   – "Neues Sternwesen!" mit 3D-Vorschau (Käfig befreit, Belohnung)
--   Announce – Ansage für alle auf dem Server, wenn jemand etwas Legendäres oder eine
--              Supernova findet
-- Beide stören das Spiel nicht: keine Eingabe, nach ein paar Sekunden wieder weg.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Common = require(script.Parent.Common)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local CreatureView = require(ReplicatedStorage.Shared.UI.Components.CreatureView)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Plaque = require(ReplicatedStorage.Shared.UI.Components.Plaque)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

local GAINED_TIME = 4.5
local ANNOUNCE_TIME = 5

type Gained = { Kind: string, Nova: boolean }
type Announcement = CreatureController.Announcement

-- Zeigt die Einträge einer Warteschlange nacheinander, jeden "seconds" lang
local function useQueue<T>(seconds: number): (T?, boolean, (item: T) -> ())
	local queue = React.useRef({} :: { T })
	local current, setCurrent = React.useState(nil :: T?)
	local visible, setVisible = React.useState(false)
	local busy = React.useRef(false)

	local advance: () -> ()
	advance = function()
		local nextItem = table.remove(queue.current, 1)
		if nextItem == nil then
			busy.current = false
			setCurrent(nil)
			return
		end
		busy.current = true
		setCurrent(nextItem)
		setVisible(true)
		task.delay(seconds, function()
			setVisible(false)
			task.delay(Theme.Motion.Slide.Time, advance)
		end)
	end

	local push = React.useCallback(function(item: T)
		table.insert(queue.current, item)
		if not busy.current then
			advance()
		end
	end, {})

	return current, visible, push
end

local function GainedCard()
	local t = useApp.useLocale()
	local current: Gained?, visible, push = useQueue(GAINED_TIME)
	-- auf dem Titelbild bleibt das Logo frei
	local title = useApp.useAppState(function(state)
		return state.phase == "Title" or state.phase == "Transition"
	end)
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local connection = CreatureController.Gained:Connect(
			function(_uuid: string, kind: string, nova: boolean)
				if Creatures.ById[kind] then
					AudioController.play(if nova then "RevealNova" else "RevealRare")
					push({ Kind = kind, Nova = nova })
				end
			end
		)
		return function()
			connection:Disconnect()
		end
	end, {})

	if not current or title then
		return nil
	end
	local def = Creatures.ById[current.Kind]
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(430, 116),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 0, 84 + (value - 1) * 260)
		end),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = Theme.ZIndex.Toast,
	}, {
		Plaque = e(Plaque, { Radius = 30 }),
		View = e(CreatureView, {
			Kind = current.Kind,
			Nova = current.Nova,
			Spin = true,
			Size = UDim2.fromOffset(108, 108),
			Position = UDim2.fromOffset(8, 4),
		}),
		Title = e(Label, {
			Text = t("creature.gained"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -136, 0, 20),
			Position = UDim2.fromOffset(122, 16),
		}),
		Name = e(Label, {
			Text = t("creature." .. current.Kind .. ".name")
				.. (if current.Nova then "  ·  " .. t("rarity.nova") else ""),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Common.rarityColor(current.Kind),
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -136, 0, 32),
			Position = UDim2.fromOffset(122, 36),
		}),
		Hint = e(Label, {
			Text = if def then t("rarity." .. def.Rarity) .. "  ·  " .. t("creature.gained.hint") else "",
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -136, 0, 34),
			Position = UDim2.fromOffset(122, 68),
		}),
	})
end

local function AnnounceBanner()
	local t = useApp.useLocale()
	local current: Announcement?, visible, push = useQueue(ANNOUNCE_TIME)
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local connection = CreatureController.Announced:Connect(function(announcement: Announcement)
			if type(announcement.Kind) == "string" and Creatures.ById[announcement.Kind] then
				push(announcement)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	if not current then
		return nil
	end
	local def = Creatures.ById[current.Kind]
	local color = if current.Nova then Color3.fromRGB(255, 236, 160) else Common.rarityColor(current.Kind)
	local what = t("creature." .. current.Kind .. ".name")
		.. " ("
		.. (if current.Nova then t("rarity.nova") else t("rarity." .. def.Rarity))
		.. ")"
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(560, 46),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -24 + (1 - value) * 120)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = Theme.ZIndex.Toast,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 23) }),
		Rim = e("UIStroke", { Color = color, Thickness = 2 }),
		View = e(CreatureView, {
			Kind = current.Kind,
			Nova = current.Nova,
			Size = UDim2.fromOffset(44, 44),
			Position = UDim2.fromOffset(6, 1),
		}),
		Text = e(Label, {
			Text = string.format(t("creature.announce"), tostring(current.Name), what),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 2,
			TextColor3 = color,
			Size = UDim2.new(1, -70, 1, 0),
			Position = UDim2.fromOffset(56, 0),
		}),
	})
end

return {
	GainedCard = GainedCard,
	AnnounceBanner = AnnounceBanner,
}
