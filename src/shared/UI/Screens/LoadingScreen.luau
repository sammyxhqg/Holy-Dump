--!strict
-- Ladebildschirm für Reisen zwischen Lobby und Leveln (Sternwarten-Stil):
-- Nachthimmel mit funkelnden Sternen, Levelname in Messing, eine Zeile von
-- Lumi und ein Tipp. Wird als Teleport-GUI weitergereicht – alles Wichtige
-- muss daher auch als Standbild funktionieren. Wurzel ist eine CanvasGroup
-- ("Root"), damit der Ziel-Place ihn als Ganzes ausblenden kann. Dort tauscht der
-- Beitritts-Ladebildschirm (src/first/JoinScreen) das Kind "Spinner" gegen seine
-- lebendige Fortschrittsleiste unten in der Mitte – Name und Platz unten frei lassen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Config.Levels)
local Theme = require(Shared.Theme)

local Badge = require(Shared.UI.Components.Badge)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useViewport = require(Shared.UI.Hooks.useViewport)

local e = React.createElement

local LUMI_LINES = { "loading.lumi1", "loading.lumi2", "loading.lumi3", "loading.lumi4" }
local LOBBY_TIPS = { "tip.jump", "tip.longjump", "tip.stomp", "tip.constellation", "tip.shield", "tip.arrow" }

export type Props = {
	Destination: "Level" | "Lobby",
	LevelId: string?,
	Visible: boolean?, -- false: blendet aus (LoadingLayer hält ihn so lange gerendert)
}

-- Feste, "zufällige" Sternpositionen (gleich bei jedem Rendern)
local STARS = {}
do
	local random = Random.new(17)
	for i = 1, 26 do
		STARS[i] = {
			x = random:NextNumber(0.03, 0.97),
			y = random:NextNumber(0.03, 0.7),
			size = random:NextNumber(10, 26),
			phase = random:NextNumber(0, math.pi * 2),
		}
	end
end

local function Sky()
	local clock = useMotion.useClock()
	local stars = {}
	for i, star in STARS do
		stars["S" .. i] = e(Icon, {
			Name = "Shine",
			Size = UDim2.fromOffset(star.size, star.size),
			Position = UDim2.fromScale(star.x, star.y),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Transparency = clock:map(function(t: number)
				return 0.25 + 0.5 * (0.5 + 0.5 * math.sin(t * 1.6 + star.phase))
			end),
		})
	end
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 600, 1, 600),
		Position = UDim2.fromOffset(-300, -300),
		ZIndex = 0,
	}, {
		Gradient = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Theme.Colors.NightDeep),
				ColorSequenceKeypoint.new(0.55, Theme.Colors.EnamelDeep),
				ColorSequenceKeypoint.new(1, Theme.Colors.Enamel),
			}),
		}),
		-- weiches Leuchten hinter dem Titel
		Glow = e(Icon, {
			Name = "Glow",
			Color = Theme.Colors.Violet,
			Tint = true,
			Transparency = 0.82,
			Size = UDim2.fromOffset(900, 520),
			Position = UDim2.new(0.5, 0, 0.42, 48), -- Rahmen ist 600 größer und um 300 versetzt
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
		Stars = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -600, 1, -600),
			Position = UDim2.fromOffset(300, 300),
		}, stars),
	})
end

local function Spinner(props: { Text: string })
	local clock = useMotion.useClock()
	return e("Frame", {
		BackgroundTransparency = 1,
		ZIndex = 2,
		Size = UDim2.fromOffset(260, 44),
		Position = UDim2.new(1, -Theme.Spacing.XL, 1, -Theme.Spacing.XL),
		AnchorPoint = Vector2.new(1, 1),
	}, {
		Star = e(Icon, {
			Name = "Shine",
			Size = UDim2.fromOffset(36, 36),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
			Rotation = clock:map(function(t: number)
				return t * 120
			end),
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(1, -48, 1, 0),
		}),
	})
end

-- Titel wie das Logo: Messing mit dunkler Extrusion
local function Title(props: { Text: string, LayoutOrder: number })
	local function layer(color: Color3, offset: number, z: number)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Text,
			FontFace = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1 + 8,
			TextColor3 = color,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromOffset(0, offset),
			ZIndex = z,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 64),
		LayoutOrder = props.LayoutOrder,
	}, {
		Depth = layer(Theme.Colors.BrassDark, 4, 1),
		Face = layer(Theme.Colors.Brass, 0, 2),
	})
end

local function LoadingScreen(props: Props)
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	-- Einblenden nach dem Mount, Ausblenden über Visible = false
	local mounted = useMotion.useMounted()
	local shown =
		useMotion.useAnimatedValue(if props.Visible ~= false and mounted then 1 else 0, Theme.Motion.Slide)

	local def = props.LevelId and Levels.ById[props.LevelId]
	-- Zeile und Tipp einmal pro Ladebildschirm auswürfeln
	local picks = React.useMemo(function()
		local tips = if def then def.TipKeys else LOBBY_TIPS
		return {
			lumi = LUMI_LINES[math.random(1, #LUMI_LINES)],
			tip = tips[math.random(1, #tips)],
		}
	end, { props.LevelId } :: { any })

	local isLevel = props.Destination == "Level"
	-- Sonderläufe haben keinen Eintrag in Config.Levels: Arena-Match, Zeitjagd, Himmelsriss
	local special: string? = nil
	local id = props.LevelId
	if isLevel and not def and id then
		local mode, map = string.match(id, "^arena:(%w+):([%w_]+)$")
		if mode and map then
			special = t("arena.mode." .. mode) .. " · " .. t("arena.map." .. map)
		elseif string.sub(id, 1, 6) == "trial:" then
			special = t("arena.trial") .. " · " .. t("level." .. string.sub(id, 7) .. ".name")
		elseif string.sub(id, 1, 5) == "rift:" then
			special = t("area.rift.name")
		end
	end
	local title = if isLevel and def then t(def.NameKey) else (special or t("loading.lobby"))
	local width = math.min(680, canvas.X - Theme.Spacing.L * 2)

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		GroupTransparency = shown:map(function(value: number)
			return 1 - math.clamp(value, 0, 1)
		end),
	}, {
		-- der Himmel "atmet" beim Kommen und Gehen leicht (auch der Ziel-Place nutzt Zoom
		-- zum Ausblenden, siehe Client/ArrivalScreen)
		Zoom = e("UIScale", {
			Scale = shown:map(function(value: number)
				return 1.07 - 0.07 * value
			end),
		}),
		Sky = e(Sky),

		Center = e("Frame", {
			BackgroundTransparency = 1,
			ZIndex = 2,
			Size = UDim2.fromOffset(width, 260),
			-- Titel gleitet von unten an seinen Platz
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0.42, (1 - value) * 46)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Chip = if isLevel and def
				then e("Frame", {
					BackgroundTransparency = 1,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, 30),
					LayoutOrder = 1,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, Theme.Spacing.S),
					}),
					Id = e(Badge, { Text = def.Id, TextSize = 16, LayoutOrder = 1 }),
					World = e(Label, {
						Text = t("levels.world" .. tostring(def.World)),
						Font = Theme.Fonts.BodyBold,
						TextSize = Theme.TextSize.Small,
						TextColor3 = Theme.Colors.CreamMuted,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				})
				else e(Icon, {
					Name = "Home",
					Color = Theme.Colors.Brass,
					Tint = true,
					Size = UDim2.fromOffset(34, 34),
					LayoutOrder = 1,
				}),
			Title = e(Title, { Text = title, LayoutOrder = 2 }),
			Flourish = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(220, 14),
				LayoutOrder = 3,
			}, {
				Left = e("Frame", {
					BackgroundColor3 = Theme.Colors.Brass,
					BackgroundTransparency = 0.3,
					BorderSizePixel = 0,
					Size = UDim2.new(0.5, -14, 0, 2),
					Position = UDim2.fromScale(0, 0.5),
					AnchorPoint = Vector2.new(0, 0.5),
				}),
				Star = e(Icon, {
					Name = "Star",
					Color = Theme.Colors.Star,
					Tint = true,
					Size = UDim2.fromOffset(14, 14),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
				Right = e("Frame", {
					BackgroundColor3 = Theme.Colors.Brass,
					BackgroundTransparency = 0.3,
					BorderSizePixel = 0,
					Size = UDim2.new(0.5, -14, 0, 2),
					Position = UDim2.fromScale(1, 0.5),
					AnchorPoint = Vector2.new(1, 0.5),
				}),
			}),
			Lumi = e(Label, {
				Text = t(picks.lumi),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.StarPale,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 56),
				LayoutOrder = 4,
			}),
		}),

		Tip = e("Frame", {
			BackgroundTransparency = 1,
			ZIndex = 2,
			Size = UDim2.fromOffset(math.min(560, canvas.X - Theme.Spacing.L * 2), 76),
			Position = UDim2.new(0.5, 0, 1, -(Theme.Spacing.XL + 56)),
			AnchorPoint = Vector2.new(0.5, 1),
		}, {
			Plaque = e(Plaque, { Radius = Theme.Radius.L }),
			Icon = e(Icon, {
				Name = "Star",
				Color = Theme.Colors.Star,
				Tint = true,
				Size = UDim2.fromOffset(30, 30),
				Position = UDim2.new(0, Theme.Spacing.L, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			Heading = e(Label, {
				Text = t("loading.tip"),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Brass,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -90, 0, 22),
				Position = UDim2.fromOffset(Theme.Spacing.L + 44, 12),
			}),
			Text = e(Label, {
				Text = t(picks.tip),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, -(Theme.Spacing.L + 44 + Theme.Spacing.L), 0, 34),
				Position = UDim2.fromOffset(Theme.Spacing.L + 44, 34),
			}),
		}),

		Spinner = e(Spinner, { Text = t("loading.title") }),
	})
end

return LoadingScreen
