--!strict
-- Hinweis-Karte für die Sternbilder mit Freunden (unten in der Mitte):
--   * ein Mitspieler ist nah: wie man sich verbindet (je nach Eingabegerät)
--   * Taste gehalten: "Verbinde ..." (pulsiert)
--   * im Leuchtseil / Schutzdreieck: was die Form kann
--   * im Drachen: die eigene Rolle, wie man sie spielt, und wie lange er noch fliegt

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local FriendController = require(script.Parent.Parent.Parent.Controllers.FriendController)
local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)

local e = React.createElement

local WIDTH = 540
local ACCENTS: { [string]: Color3 } = {
	Tether = Theme.Colors.Mint,
	Guard = Theme.Colors.Cyan,
	Dragon = Theme.Colors.Star,
}

local function FriendCard()
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local friend = useStore(FriendController.Store, function(state: FriendController.FriendState)
		return state
	end)
	local bubbled = useStore(LevelController.Store, function(state)
		return state.bubble
	end)

	-- was gerade zu sagen ist
	local title: string? = nil
	local text = ""
	local accent = Theme.Colors.Mint
	local shape = friend.shape
	if bubbled then
		title = nil
	elseif shape == "Dragon" then
		local role = friend.role or "Steer"
		title = t("coop.dragon.role." .. role)
		text = t("coop.dragon.how." .. role)
		accent = ACCENTS.Dragon
	elseif shape then
		title = t("coop.shape." .. shape)
		text = t("coop.shape." .. shape .. ".hint")
		accent = ACCENTS[shape] or accent
	elseif friend.linking then
		title = t("coop.link.holding")
		text = t("coop.link.holdingHint")
	elseif friend.nearby then
		title = t("coop.link.title")
		text = t("coop.link.how." .. input)
	end

	local last = React.useRef({ title = "", text = "", accent = accent })
	if title then
		last.current = { title = title, text = text, accent = accent }
	end
	local shown = useMotion.useAnimatedValue(if title then 1 else 0, Theme.Motion.Slide)
	local view = last.current
	local timed = shape == "Dragon" and friend.duration > 0

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH, 84),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL - 128 + (1 - value) * 300)
		end),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
	}, {
		Plaque = e(Plaque, { Radius = Theme.Radius.L }),
		Icon = e(Icon, {
			Name = "Link",
			Color = view.accent,
			Tint = true,
			Size = UDim2.fromOffset(40, 40),
			Position = UDim2.new(0, 20, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			-- pulsiert, solange die Taste gehalten wird
			Scale = e("UIScale", {
				Scale = clock:map(function(time: number)
					return if friend.linking and not shape then 1 + math.sin(time * 9) * 0.12 else 1
				end),
			}),
		}),
		Title = e(Label, {
			Text = view.title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = view.accent,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -96, 0, 26),
			Position = UDim2.fromOffset(76, 13),
		}),
		Text = e(Label, {
			Text = view.text,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -96, 0, 22),
			Position = UDim2.fromOffset(76, 42),
		}),
		-- Zeitbalken des Drachen
		Timer = timed and e("Frame", {
			BackgroundColor3 = view.accent,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 24, 1, -8),
			AnchorPoint = Vector2.new(0, 1),
			Size = clock:map(function()
				local left = 1 - (workspace:GetServerTimeNow() - friend.started) / friend.duration
				left = math.clamp(left, 0, 1)
				return UDim2.new(left, -48 * left, 0, 4)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
	})
end

return FriendCard
