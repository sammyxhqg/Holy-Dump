--!strict
-- Boss-Leiste oben in der Mitte: Name, aktuelle Phase und die Treffer, die der Boss
-- (Umbra, Kürbert … – BossController.Store.bossId) in dieser Phase noch aushält (als Laternen-Segmente). Ist die Laterne offen, glüht
-- die Leiste golden. Beim Phasenwechsel erscheint der Phasenname kurz groß.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Boss = require(Shared.Config.Boss)
local Theme = require(Shared.Theme)

local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local BossController = require(script.Parent.Parent.Parent.Controllers.BossController)

local e = React.createElement

local ANNOUNCE_TIME = 2.6

local function Segment(props: { Filled: boolean, Open: boolean, LayoutOrder: number })
	local fill = useMotion.useAnimatedValue(if props.Filled then 1 else 0, Theme.Motion.Pop)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		Size = UDim2.fromOffset(74, 18),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", {
			Color = if props.Open then Theme.Colors.BrassLight else Theme.Colors.Brass,
			Thickness = 1.5,
			Transparency = if props.Filled then 0.1 else 0.6,
		}),
		Fill = e("Frame", {
			BackgroundColor3 = if props.Open then Theme.Colors.Star else Theme.Colors.Violet,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 3, 0.5, 0),
			Size = fill:map(function(value: number)
				return UDim2.new(math.clamp(value, 0, 1), -6, 1, -6)
			end),
			Visible = fill:map(function(value: number)
				return value > 0.02
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
	})
end

local function BossBar()
	local t = useApp.useLocale()
	local state = useStore(BossController.Store, function(value: BossController.BossState)
		return value
	end)
	local shown = useMotion.useAnimatedValue(if state.active then 1 else 0, Theme.Motion.Slide)
	local Config = Boss.get(state.bossId)

	-- Phasenname groß einblenden, sobald announce hochzählt
	local announcing, setAnnouncing = React.useState(false)
	React.useEffect(function()
		if state.announce == 0 then
			return
		end
		setAnnouncing(true)
		local alive = true
		task.delay(ANNOUNCE_TIME, function()
			if alive then
				setAnnouncing(false)
			end
		end)
		return function()
			alive = false
		end
	end, { state.announce })
	local banner = useMotion.useAnimatedValue(if announcing then 1 else 0, Theme.Motion.Slide)

	local phase = Config.Phases[state.phase]
	local segments = {}
	for index = 1, state.maxHits do
		segments["Hit" .. index] = e(Segment, {
			Filled = index <= state.hits,
			Open = state.vulnerable,
			LayoutOrder = index,
		})
	end

	return e(React.Fragment, nil, {
		Bar = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0, Theme.Spacing.M - (1 - value) * 60)
			end),
			Size = UDim2.fromOffset(520, 96),
			GroupTransparency = shown:map(function(value: number)
				return 1 - value
			end),
			Visible = shown:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Plate = e("Frame", {
				BackgroundColor3 = Theme.Colors.Panel,
				BackgroundTransparency = 0.15,
				Size = UDim2.fromScale(1, 1),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 22) }),
				Rim = e("UIStroke", {
					Color = if state.vulnerable then Theme.Colors.Star else Theme.Colors.Brass,
					Thickness = if state.vulnerable then 2.5 else 1.5,
					Transparency = if state.vulnerable then 0 else 0.4,
				}),
				Name = e(Label, {
					Text = t(Config.NameKey),
					Font = Theme.Fonts.Title,
					TextSize = 34,
					TextColor3 = Theme.Colors.BrassLight,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.fromOffset(0, 8),
				}),
				Phase = e(Label, {
					Text = if state.vulnerable
						then t(Config.WeakKey or "boss.weak")
						elseif phase then t(phase.NameKey)
						else "",
					Font = Theme.Fonts.BodyBold,
					TextSize = 16,
					TextColor3 = if state.vulnerable then Theme.Colors.Star else Theme.Colors.TextMuted,
					Size = UDim2.new(1, 0, 0, 18),
					Position = UDim2.fromOffset(0, 42),
				}),
				Hits = e("Frame", {
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -10),
					Size = UDim2.new(1, -40, 0, 18),
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						Padding = UDim.new(0, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Segments = e(React.Fragment, nil, segments),
				}),
			}),
		}),

		Announce = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = banner:map(function(value: number)
				return UDim2.new(0.5, 0, 0.3, (1 - value) * 30)
			end),
			Size = UDim2.fromOffset(900, 150),
			GroupTransparency = banner:map(function(value: number)
				return 1 - value
			end),
			Visible = banner:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Title = e(Label, {
				Text = if phase then t(phase.NameKey) else t(Config.NameKey),
				Font = Theme.Fonts.Title,
				TextSize = 72,
				TextColor3 = Theme.Colors.BrassLight,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 4,
				Size = UDim2.new(1, 0, 0, 84),
			}),
			Line = e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 90),
				Size = UDim2.fromOffset(360, 3),
			}),
			Subtitle = e(Label, {
				Text = t(Config.NameKey) .. " – " .. t(Config.TitleKey),
				Font = Theme.Fonts.Display,
				TextSize = 26,
				TextColor3 = Theme.Colors.Cream,
				Soft = true,
				Size = UDim2.new(1, 0, 0, 34),
				Position = UDim2.fromOffset(0, 100),
			}),
		}),
	})
end

return BossBar
