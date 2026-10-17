--!strict
-- Anzeige im Kampf gegen einen Riss-Wächter: sein Name, die nötigen Treffer als Sterne und
-- – wenn er erschöpft am Boden liegt – der Hinweis, jetzt die Sterne zu verbinden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Guardians = require(Shared.Config.RiftGuardians)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local RiftGuardianController = require(script.Parent.Parent.Parent.Controllers.RiftGuardianController)

local e = React.createElement

local function GuardianBar()
	local t = useApp.useLocale()
	local state: RiftGuardianController.State = useStore(RiftGuardianController.Store, function(s)
		return s
	end)
	local visible = state.active and not state.defeated
	local shown = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)
	local def = state.guardian and Guardians.ById[state.guardian]
	-- (ohne Wächter in diesem Level keine Uhr: die Leiste wird gar nicht gezeichnet)
	local clock = useMotion.useClock(def ~= nil)
	if not def then
		return nil
	end

	local pips: { [string]: any } = {}
	for index = 1, state.total do
		local done = index <= state.hits
		pips["P" .. index] = e(Icon, {
			Name = "Star",
			Color = if done then Theme.Colors.CreamMuted else def.Accent,
			Tint = true,
			Transparency = if done then 0.6 else 0,
			Size = UDim2.fromOffset(26, 26),
			LayoutOrder = index,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(420, 96),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 0, Theme.Spacing.M + (value - 1) * 180)
		end),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Plaque = e(Plaque, { Radius = 24 }),
		Name = e(Label, {
			Text = string.upper(t(def.NameKey)),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Brass,
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.fromOffset(0, 8),
		}),
		Title = e(Label, {
			Text = if state.open then t("rift.guardian.open") else t(def.TitleKey),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 2,
			TextColor3 = if state.open then Theme.Colors.Star else Theme.Colors.CreamMuted,
			TextTransparency = if state.open
				then clock:map(function(time: number)
					return 0.15 + 0.3 * (0.5 + 0.5 * math.sin(time * 6))
				end)
				else 0,
			Size = UDim2.new(1, 0, 0, 20),
			Position = UDim2.fromOffset(0, 38),
		}),
		Pips = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 28),
			Position = UDim2.fromOffset(0, 60),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Items = e(React.Fragment, nil, pips),
		}),
	})
end

return GuardianBar
