--!strict
-- Ergebnis-Screen nach dem Ziel: kurze Feier (Banner + Sterne), danach eine
-- Plakette mit Zeit, Bestzeit, Sternenstaub, Kometenscherben und Lumis Botschaft.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Levels = require(Shared.Config.Levels)
local Theme = require(Shared.Theme)

local AudioController = require(Shared.Client.Controllers.AudioController)
local Badge = require(Shared.UI.Components.Badge)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)
local PartyController = require(Shared.Client.Controllers.PartyController)
local RiftResult = require(script.Parent.RiftResult)
local TrialResult = require(script.Parent.TrialResult)
local TeamResults = require(script.Parent.TeamResults)

local e = React.createElement

local CELEBRATION = 1.6 -- Sekunden Feier, bevor die Plakette erscheint
local SHARD_IDS = { "A", "B", "C" }

local function Row(props: { Label: string, LayoutOrder: number, children: any })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = props.LayoutOrder,
	}, {
		Line = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BackgroundTransparency = 0.85,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(0.45, 1),
		}),
		Value = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0.55, 1),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Content = e(React.Fragment, nil, props.children),
		}),
	})
end

local function Celebration(props: { Title: string })
	local clock = useMotion.useClock()
	local stars = {}
	for i = 1, 14 do
		local angle = (i / 14) * math.pi * 2
		stars["S" .. i] = e(Icon, {
			Name = "Shine",
			Size = clock:map(function(t: number)
				local s = math.clamp(t * 3 - i * 0.04, 0, 1) * (60 + (i % 3) * 20) * math.max(0, 1 - t / 2)
				return UDim2.fromOffset(s, s)
			end),
			Position = clock:map(function(t: number)
				local r = 60 + t * 260
				return UDim2.new(0.5, math.cos(angle) * r, 0.4, math.sin(angle) * r * 0.6)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		})
	end
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Stars = e(React.Fragment, nil, stars),
		Depth = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Title,
			FontFace = Theme.Fonts.Logo,
			TextSize = 84,
			TextColor3 = Theme.Colors.StarShadow,
			Size = UDim2.new(1, 0, 0, 100),
			Position = clock:map(function(t: number)
				local drop = math.max(0, 1 - t * 3)
				return UDim2.new(0.5, 0, 0.4, 6 - drop * 200)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			TextTransparency = clock:map(function(t: number)
				return math.clamp(1 - t * 4, 0, 1)
			end),
		}, {
			Outline = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 4 }),
		}),
		Banner = e("TextLabel", {
			BackgroundTransparency = 1,
			ZIndex = 2,
			Text = props.Title,
			FontFace = Theme.Fonts.Logo,
			TextSize = 84,
			TextColor3 = Theme.Colors.Star,
			Size = UDim2.new(1, 0, 0, 100),
			Position = clock:map(function(t: number)
				local drop = math.max(0, 1 - t * 3)
				return UDim2.new(0.5, 0, 0.4, -drop * 200)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			TextTransparency = clock:map(function(t: number)
				return math.clamp(1 - t * 4, 0, 1)
			end),
		}, {
			Outline = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 4 }),
		}),
	})
end

local function ResultScreen()
	local t = useApp.useLocale()
	local state = useStore(LevelController.Store, function(s)
		return s.result
	end)
	local showPanel, setShowPanel = React.useState(false)
	local canvas = useViewport.useCanvasSize()
	local progress = useMotion.useAnimatedValue(if showPanel then 1 else 0, Theme.Motion.Pop)

	React.useEffect(function()
		if not state then
			setShowPanel(false)
			return
		end
		AudioController.play("Fanfare")
		local thread = task.delay(CELEBRATION, function()
			setShowPanel(true)
		end)
		return function()
			task.cancel(thread)
		end
	end, { state })

	if not state then
		return nil
	end

	local width = math.min(560, canvas.X - Theme.Spacing.L * 2)
	local height = math.min(450, canvas.Y - Theme.Spacing.L * 2)
	-- Koop: daneben steht die Team-Plakette; beides zusammen passt sich der Breite an
	local coop = state.Coop == true
	local teamWidth = 430
	local gap = Theme.Spacing.M
	local fit = if coop then math.min(1, (canvas.X - Theme.Spacing.L * 2) / (560 + teamWidth + gap)) else 1
	local shift = if coop then -(teamWidth + gap) / 2 * fit else 0
	local leading = not coop or PartyController.isLeader()

	-- so viele Scherben hat das Level (der Boss z. B. nur eine)
	local def = Levels.ById[state.LevelId]
	-- Zeichen und Namen der Welt (Laternental: Irrlichter, Grusellas Tagebuch)
	local world = Levels.worldOf(state.LevelId)
	local shardTotal = math.clamp(state.ShardsTotal or #SHARD_IDS, 0, #SHARD_IDS)
	local hasMessage = not def or def.HasMessage
	local shardIcons = {}
	for index, id in SHARD_IDS do
		if index > shardTotal then
			break
		end
		local found = state.Shards and state.Shards[id]
		shardIcons[id] = e(Icon, {
			Name = world.ShardIcon,
			Color = if found then world.ShardColor else Theme.Colors.CreamMuted,
			Tint = true,
			Transparency = if found then 0 else 0.65,
			Size = UDim2.fromOffset(30, 30),
			LayoutOrder = index,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Celebration = not showPanel and e(Celebration, {
			Title = t(
				if state.Trial
					then "trial.result.title"
					elseif state.Rift then "rift.result.title"
					else "result.title"
			),
		}),
		Backdrop = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = progress:map(function(v: number)
				return 1 - v * 0.5
			end),
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
		}),
		Panel = showPanel and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, height),
			Position = progress:map(function(v: number)
				return UDim2.new(0.5, shift, 0.5, (1 - v) * 60)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Scale = e("UIScale", {
				Scale = progress:map(function(v: number)
					return (0.9 + v * 0.1) * fit
				end),
			}),
			Plaque = e(Plaque, { Ornament = true }),
			-- Himmelsriss: eigene Zeilen (Belohnungen, Auszeichnungen, "Nochmal")
			-- Zeitjagd: Zeit, Bestzeit, Weltrangliste
			Content = state.Trial and e(TrialResult, { State = state }) or state.Rift and e(
				RiftResult,
				{ State = state, Leading = leading, Coop = coop }
			) or e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -Theme.Spacing.XL * 2, 1, -Theme.Spacing.L * 2),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, Theme.Spacing.XS),
				}),
				Title = e(Label, {
					Text = t("result.title"),
					Font = Theme.Fonts.Title,
					TextSize = Theme.TextSize.H2,
					TextColor3 = Theme.Colors.Brass,
					Size = UDim2.new(1, 0, 0, 42),
					LayoutOrder = 1,
				}),
				Level = e(Label, {
					Text = t("level." .. tostring(state.LevelId) .. ".name"),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					TextColor3 = Theme.Colors.CreamMuted,
					Size = UDim2.new(1, 0, 0, 28),
					LayoutOrder = 2,
				}),
				Time = e(Row, { Label = t("result.time"), LayoutOrder = 3 }, {
					New = state.NewBest
						and e(Badge, { Text = t("result.newBest"), TextSize = 13, LayoutOrder = 1 }),
					Value = e(Label, {
						Text = Format.time(state.Time),
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.H3,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				}),
				Best = e(Row, { Label = t("result.best"), LayoutOrder = 4 }, {
					Value = e(Label, {
						Text = Format.time(state.BestTime or state.Time),
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.Body,
						TextColor3 = Theme.Colors.CreamMuted,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
					}),
				}),
				Stardust = e(Row, { Label = t("result.stardust"), LayoutOrder = 5 }, {
					Icon = e(Icon, { Name = "Stardust", Size = UDim2.fromOffset(28, 28), LayoutOrder = 1 }),
					Value = e(Label, {
						Text = if (state.Bonus or 0) > 0
							then string.format(t("coop.result.bonus"), state.Stardust, state.Bonus)
							else "+" .. tostring(state.Stardust),
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.H3,
						TextColor3 = Theme.Colors.Star,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				}),
				Shards = e(Row, { Label = t(world.ShardsKey), LayoutOrder = 6 }, shardIcons),
				Message = e(Label, {
					Text = if not hasMessage
						then ""
						elseif state.Message and state.MessageKey then "“" .. t(state.MessageKey) .. "”"
						else t(world.MessageMissingKey),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Small,
					TextColor3 = if state.Message then Theme.Colors.StarPale else Theme.Colors.CreamMuted,
					Wrapped = true,
					Size = UDim2.new(1, 0, 0, 62),
					LayoutOrder = 7,
				}),
				Buttons = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 70),
					LayoutOrder = 8,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, Theme.Spacing.S),
					}),
					Waiting = not leading and e(Label, {
						Text = t("coop.result.waiting"),
						Font = Theme.Fonts.BodyBold,
						TextSize = Theme.TextSize.Tiny,
						TextColor3 = Theme.Colors.CreamMuted,
						Wrapped = true,
						Size = UDim2.fromOffset(210, 58),
						LayoutOrder = 1,
					}),
					Retry = leading and e(Button, {
						Text = t("result.retry"),
						Icon = "Restart",
						Variant = "Secondary",
						Size = UDim2.fromOffset(160, 58),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 1,
						OnActivated = LevelController.restart,
					}),
					-- Zurück zur Weltkarte: dort öffnet sich der Weg zum nächsten Level
					Map = e(Button, {
						Text = if coop and not leading
							then t("coop.result.leaveAlone")
							else t("result.lobby"),
						Icon = "Map",
						Variant = "Primary",
						Size = UDim2.fromOffset(200, 58),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 2,
						AutoSelect = true,
						OnActivated = LevelController.toLobby,
					}),
				}),
			}),
		}),
		Team = showPanel and coop and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(teamWidth, height),
			Position = progress:map(function(v: number)
				return UDim2.new(0.5, (width + gap) / 2 * fit, 0.5, (1 - v) * 90)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Scale = e("UIScale", {
				Scale = progress:map(function(v: number)
					return (0.9 + v * 0.1) * fit
				end),
			}),
			Panel = e(TeamResults, { Result = state, Width = teamWidth, Height = height }),
		}),
	})
end

return ResultScreen
