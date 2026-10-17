--!strict
-- Anzeige des Nox-Raids in der Lobby (nur für Spieler, die bei der Sternwarte stehen):
--   oben in der Mitte   Nox' Leiste: Name, Phase, Segmente dieser Phase, Restzeit
--   unten in der Mitte  Sternenlinse (Ladung bis zum nächsten Strahl), getragene Funken,
--                       eigene Beitragsstufe – dort ist auch auf dem Handy Platz (links der
--                       Stick, rechts die Knöpfe, oben rechts das Lobby-HUD)
--   Phasenwechsel       der Phasenname kurz groß
--   Nox spricht         Dialogbox über der unteren Leiste (SkyDialogue)
--   Ende                Ergebnis-Karte mit Stufe, Zahlen und Belohnungen
-- Liest nur den Store des RaidControllers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Raid)
local Format = require(Shared.Util.Format)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local RewardChip = require(Shared.UI.Components.RewardChip)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local RaidController = require(script.Parent.Parent.Parent.Parent.Controllers.RaidController)
local SkyDialogue = require(script.Parent.Parent.Moment.SkyDialogue)

local e = React.createElement

local ANNOUNCE_TIME = 2.6
local TOP_WIDTH = 440
local TOP_HEIGHT = 72
local STRIP_WIDTH = 470
local STRIP_HEIGHT = 64

local TIER_COLORS: { [string]: Color3 } = {
	None = Theme.Colors.CreamMuted,
	Bronze = Color3.fromRGB(226, 148, 92),
	Silver = Color3.fromRGB(214, 222, 240),
	Gold = Theme.Colors.Star,
}

-- Serverzeit, ein paar Mal pro Sekunde neu (für die Restzeit)
local function useServerTime(active: boolean, shown: (now: number) -> any): number
	-- Neu gezeichnet wird nur, wenn sich das Angezeigte ändert (shown: Zeit -> was man sieht,
	-- z. B. die ganzen Sekunden) – sonst viermal pro Sekunde das ganze Element für dieselbe Zahl
	local _, setTick = React.useState(0)
	local now = workspace:GetServerTimeNow()
	local latest = React.useRef(shown)
	latest.current = shown
	local drawn = React.useRef(nil :: any)
	drawn.current = shown(now)
	React.useEffect(function()
		if not active then
			return
		end
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.25 then
				elapsed = 0
				if latest.current(workspace:GetServerTimeNow()) ~= drawn.current then
					setTick(function(value: number)
						return value + 1
					end)
				end
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { active })
	return now
end

local function Segment(props: { Filled: boolean, Width: number, Color: Color3, LayoutOrder: number })
	local fill = useMotion.useAnimatedValue(if props.Filled then 1 else 0, Theme.Motion.Pop)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		Size = UDim2.fromOffset(props.Width, 14),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", {
			Color = Theme.Colors.Brass,
			Thickness = 1.5,
			Transparency = if props.Filled then 0.1 else 0.6,
		}),
		Fill = e("Frame", {
			BackgroundColor3 = props.Color,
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

-- Ein getragener Lichtfunke (gefüllt oder leerer Platz)
local function Pip(props: { Filled: boolean, LayoutOrder: number })
	local pop = useMotion.useAnimatedValue(if props.Filled then 1 else 0, Theme.Motion.Pop)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		Size = UDim2.fromOffset(22, 22),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.5 }),
		Light = e("Frame", {
			BackgroundColor3 = Config.Colors.Light,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = pop:map(function(value: number)
				local size = math.clamp(value, 0, 1.2) * 16
				return UDim2.fromOffset(size, size)
			end),
			Visible = pop:map(function(value: number)
				return value > 0.05
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
	})
end

local function ResultCard(props: { Result: RaidController.Result })
	local t = useApp.useLocale()
	local result = props.Result
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local won = result.Outcome == "Won"

	local detail: string
	if result.Claimed then
		detail = t("raid.result.claimed")
	elseif result.Tier == "None" then
		detail = t("raid.result.none")
	else
		detail = string.format(t("raid.result.tier"), t("raid.tier." .. result.Tier))
	end

	local chips = {}
	for index, reward in result.Rewards do
		chips["Reward" .. index] = e(RewardChip, { Reward = reward, LayoutOrder = index })
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(540, 372),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 0.46, (1 - value) * 60)
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 6,
	}, {
		Scale = e("UIScale", {
			Scale = shown:map(function(value: number)
				return 0.85 + 0.15 * value
			end),
		}),
		Plaque = e(Plaque, { Ornament = true }),
		Title = e(Label, {
			Text = t(if won then "raid.result.won" else "raid.result.lost"),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = if won then Theme.Colors.Star else Theme.Colors.Brass,
			Size = UDim2.new(1, -40, 0, 46),
			Position = UDim2.fromOffset(20, 24),
		}),
		Sub = e(Label, {
			Text = t(if won then "raid.result.won.sub" else "raid.result.lost.sub"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Wrapped = true,
			Size = UDim2.new(1, -60, 0, 44),
			Position = UDim2.fromOffset(30, 72),
		}),
		Tier = e(Label, {
			Text = detail,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = TIER_COLORS[result.Tier] or Theme.Colors.Cream,
			Wrapped = true,
			Size = UDim2.new(1, -60, 0, 50),
			Position = UDim2.fromOffset(30, 122),
		}),
		Stats = e(Label, {
			Text = string.format(t("raid.result.stats"), result.Delivered, result.Dodged, result.Hits),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.TextMuted,
			Size = UDim2.new(1, -60, 0, 24),
			Position = UDim2.fromOffset(30, 176),
		}),
		Rewards = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -60, 0, 84),
			Position = UDim2.fromOffset(30, 208),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
				Wraps = true,
			}),
			Chips = e(React.Fragment, nil, chips),
		}),
		Ok = e(Button, {
			Text = t("raid.result.ok"),
			Variant = "Primary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(200, 52),
			Position = UDim2.new(0.5, 0, 1, -22),
			AnchorPoint = Vector2.new(0.5, 1),
			AutoSelect = true,
			OnActivated = RaidController.dismissResult,
		}),
	})
end

local function RaidHud()
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	local state: RaidController.State = useStore(RaidController.Store, function(current)
		return current
	end)
	local nearbyArea = useApp.useAppState(function(app)
		return app.nearbyArea
	end)
	local visible = state.active and state.near
	local shown = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)
	-- an einem Bereich (Portal, Markt) gehört der Platz unten dem Bereichs-Hinweis
	local strip =
		useMotion.useAnimatedValue(if visible and nearbyArea == nil then 1 else 0, Theme.Motion.Slide)
	local now = useServerTime(visible, function(time: number)
		return math.floor(state.endsAt - time)
	end)

	-- Phasenname groß einblenden, sobald announce hochzählt
	local announcing, setAnnouncing = React.useState(false)
	React.useEffect(function()
		if state.announce == 0 or not visible then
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
	local banner = useMotion.useAnimatedValue(if announcing and visible then 1 else 0, Theme.Motion.Slide)

	local phase = Config.Phases[state.phase] or Config.Phases[1]
	local fighting = state.stage == "Fight"
	local status: string
	if state.stage == "Intro" then
		status = t("raid.hud.intro")
	elseif state.stage == "Break" then
		status = t("raid.hud.break")
	elseif state.stage == "Won" then
		status = t("raid.hud.won")
	elseif state.stage == "Lost" then
		status = t("raid.hud.lost")
	else
		status = t(phase.NameKey)
	end

	local topWidth = math.min(TOP_WIDTH, canvas.X - 2 * 310)
	local count = math.max(1, state.maxSegments)
	local gap = 8
	local segmentWidth = math.floor((topWidth - 36 - (count - 1) * gap) / count)
	local segments = {}
	for index = 1, state.maxSegments do
		segments["Segment" .. index] = e(Segment, {
			Filled = index <= state.segments,
			Width = segmentWidth,
			Color = phase.Color,
			LayoutOrder = index,
		})
	end

	local pips = {}
	for index = 1, Config.Sparks.Carry do
		pips["Pip" .. index] = e(Pip, { Filled = index <= state.carry, LayoutOrder = index })
	end

	local fill = math.clamp(state.charge / math.max(1, state.need), 0, 1)
	local stripWidth = math.min(STRIP_WIDTH, canvas.X - 2 * 300)
	local barWidth = stripWidth - 282

	return e(React.Fragment, nil, {
		Top = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = shown:map(function(value: number)
				-- (links der Mitte: rechts oben sitzen die Menü-Knöpfe der Lobby)
				return UDim2.new(0.36, 0, 0, Theme.Spacing.M - (1 - value) * 110)
			end),
			Size = UDim2.fromOffset(topWidth, TOP_HEIGHT),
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
				Size = UDim2.new(1, -4, 1, -4),
				Position = UDim2.fromOffset(2, 2),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 20) }),
				Rim = e("UIStroke", { Color = phase.Color, Thickness = 1.5, Transparency = 0.3 }),
				Symbol = e(Icon, {
					Name = "Moon",
					Color = phase.Color,
					Size = UDim2.fromOffset(30, 30),
					Position = UDim2.fromOffset(14, 8),
				}),
				Name = e(Label, {
					Text = t(Config.NameKey),
					Font = Theme.Fonts.Title,
					TextSize = 28,
					TextColor3 = Theme.Colors.BrassLight,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.fromOffset(84, 32),
					Position = UDim2.fromOffset(52, 7),
				}),
				Status = e("TextLabel", {
					BackgroundTransparency = 1,
					Text = status,
					FontFace = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = Theme.Colors.TextMuted,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Size = UDim2.new(1, -(140 + 108), 0, 32),
					Position = UDim2.fromOffset(140, 7),
				}),
				Timer = e(Icon, {
					Name = "Timer",
					Size = UDim2.fromOffset(20, 20),
					Position = UDim2.new(1, -96, 0, 13),
				}),
				Time = e(Label, {
					Text = Format.clock(state.endsAt - now),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small + 2,
					TextColor3 = Theme.Colors.Cream,
					XAlignment = Enum.TextXAlignment.Right,
					Size = UDim2.fromOffset(60, 32),
					Position = UDim2.new(1, -14, 0, 7),
					AnchorPoint = Vector2.new(1, 0),
				}),
				Segments = e("Frame", {
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -10),
					Size = UDim2.new(1, -32, 0, 14),
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						Padding = UDim.new(0, gap),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					List = e(React.Fragment, nil, segments),
				}),
			}),
		}),

		Strip = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = strip:map(function(value: number)
				return UDim2.new(0.5, 0, 1, -Theme.Spacing.L + (1 - value) * 110)
			end),
			Size = UDim2.fromOffset(stripWidth, STRIP_HEIGHT),
			GroupTransparency = strip:map(function(value: number)
				return 1 - value
			end),
			Visible = strip:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Plate = e("Frame", {
				BackgroundColor3 = Theme.Colors.Panel,
				BackgroundTransparency = 0.15,
				Size = UDim2.new(1, -4, 1, -4),
				Position = UDim2.fromOffset(2, 2),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 20) }),
				Rim = e("UIStroke", {
					Color = if fill >= 1 then Theme.Colors.Star else Theme.Colors.Brass,
					Thickness = 1.5,
					Transparency = 0.35,
				}),
				-- Sternenlinse: Ladung bis zum nächsten Strahl
				Lens = e(Icon, {
					Name = "Star",
					Size = UDim2.fromOffset(30, 30),
					Position = UDim2.new(0, 14, 0.5, 0),
					AnchorPoint = Vector2.new(0, 0.5),
				}),
				LensName = e("TextLabel", {
					BackgroundTransparency = 1,
					Text = t("raid.hud.lens"),
					FontFace = Theme.Fonts.BodyBold,
					TextSize = 13,
					TextColor3 = Theme.Colors.TextMuted,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Size = UDim2.fromOffset(barWidth + 64, 16),
					Position = UDim2.fromOffset(54, 8),
				}),
				Bar = e("Frame", {
					BackgroundColor3 = Theme.Colors.EnamelDeep,
					Size = UDim2.fromOffset(barWidth, 16),
					Position = UDim2.fromOffset(54, 30),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
					Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.4 }),
					Fill = e("Frame", {
						BackgroundColor3 = Config.Colors.Light,
						BorderSizePixel = 0,
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.new(0, 3, 0.5, 0),
						Size = UDim2.new(fill, -6, 1, -6),
						Visible = fill > 0.02,
					}, {
						Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
					}),
				}),
				Count = e(Label, {
					Text = if fighting or state.stage == "Break"
						then string.format("%d / %d", math.min(state.charge, state.need), state.need)
						else "",
					Font = Theme.Fonts.Heavy,
					TextSize = Theme.TextSize.Tiny + 1,
					TextColor3 = Theme.Colors.Cream,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.fromOffset(64, 20),
					Position = UDim2.fromOffset(54 + barWidth + 8, 28),
				}),
				-- getragene Lichtfunken
				Sparks = e("Frame", {
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -14, 0, 8),
					Size = UDim2.fromOffset(134, 22),
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Right,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 6),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Symbol = e(Icon, {
						Name = "Sparkle",
						Size = UDim2.fromOffset(22, 22),
						LayoutOrder = 0,
					}),
					List = e(React.Fragment, nil, pips),
				}),
				-- eigene Beitragsstufe
				Tier = e("TextLabel", {
					BackgroundTransparency = 1,
					Text = t("raid.tier." .. state.tier),
					FontFace = Theme.Fonts.Heavy,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = TIER_COLORS[state.tier] or Theme.Colors.CreamMuted,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextTruncate = Enum.TextTruncate.AtEnd,
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.new(1, -14, 1, -8),
					Size = UDim2.fromOffset(134, 18),
				}),
			}),
		}),

		Announce = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = banner:map(function(value: number)
				return UDim2.new(0.5, 0, 0.3, (1 - value) * 30)
			end),
			Size = UDim2.fromOffset(math.min(900, canvas.X - Theme.Spacing.L * 2), 140),
			GroupTransparency = banner:map(function(value: number)
				return 1 - value
			end),
			Visible = banner:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Title = e(Label, {
				Text = t(phase.NameKey),
				Font = Theme.Fonts.Title,
				TextSize = 64,
				TextColor3 = Theme.Colors.BrassLight,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 4,
				Size = UDim2.new(1, 0, 0, 80),
			}),
			Line = e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 86),
				Size = UDim2.fromOffset(340, 3),
			}),
			Subtitle = e(Label, {
				Text = t("raid.hud.title"),
				Font = Theme.Fonts.Display,
				TextSize = 24,
				TextColor3 = Theme.Colors.Cream,
				Soft = true,
				Size = UDim2.new(1, 0, 0, 32),
				Position = UDim2.fromOffset(0, 96),
			}),
		}),

		Dialogue = visible and e(SkyDialogue, {
			Line = state.line,
			Bottom = Theme.Spacing.L + STRIP_HEIGHT + Theme.Spacing.S,
		}),

		Result = state.result and e(ResultCard, { Result = state.result }),
	})
end

return RaidHud
