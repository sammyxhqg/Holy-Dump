--!strict
-- Vorstellung eines Matches:
--   TitleCard  während die Kamera über die Map fliegt: Kinobalken, Strahlenkranz, der Name
--              des Modus knallt in Goldschrift herein, Untertitel und Map gleiten nach
--   Versus     danach: Teams als zwei Spalten (Koralle gegen Cyan, "VS" in der Mitte) bzw.
--              acht Plätze im Kreis (jeder für sich) – Bilder, Ränge und Sternwesen
--              springen nacheinander herein
--   Waiting    vor dem Start: Warten auf die anderen, private Runde mit Code und Start-Taste

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Arena)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local CreatureView = require(Shared.UI.Components.CreatureView)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local RankBadge = require(Shared.UI.Components.RankBadge)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useViewport = require(Shared.UI.Hooks.useViewport)

local ArenaController = require(script.Parent.Parent.ArenaController)
local Feel = require(script.Parent.Parent.Feel)
local Fx = require(script.Parent.Fx)
local TitleText = require(script.Parent.TitleText)

local e = React.createElement

local TEAM_COLORS = { Theme.Colors.Coral, Theme.Colors.Cyan }

local Intro = {}

local function accentOf(def: Config.ModeDef?): (Color3, Color3)
	local colors = Theme.Colors :: any
	if not def then
		return Theme.Colors.Star, Theme.Colors.StarWarm
	end
	return colors[def.Accent] or Theme.Colors.Star, colors[def.Accent2] or Theme.Colors.StarWarm
end

local function useCalm(): boolean
	return useApp.useSetting("ReduceMotion") == true
end

-- Kinobalken oben und unten
local function Bars(props: { Clock: any, Until: number })
	local function bar(top: boolean)
		return e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			BackgroundTransparency = 0.05,
			Size = props.Clock:map(function(t: number)
				local open = Fx.ease(Fx.span(t, 0, 0.45))
				local close = Fx.ease(
					Fx.span(t, props.Until - 0.4, 0.4),
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				)
				return UDim2.fromScale(1, 0.11 * open * (1 - close))
			end),
			Position = UDim2.fromScale(0, if top then 0 else 1),
			AnchorPoint = Vector2.new(0, if top then 0 else 1),
			ZIndex = 2,
		})
	end
	return e(React.Fragment, nil, { Top = bar(true), Bottom = bar(false) })
end

---------------------------------------------------------------------------
-- Titelkarte
---------------------------------------------------------------------------

function Intro.TitleCard(props: { State: ArenaController.State, Length: number })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local state = props.State
	local def = Config.ModeById[state.mode]
	local accent, accent2 = accentOf(def)
	local name = t("arena.mode." .. state.mode)
	local size = TitleText.fit(name, if canvas.X < 700 then 76 else 104, canvas.X - 60)
	local length = props.Length
	local slamAt = 0.35
	local out = clock:map(function(time: number)
		return Fx.ease(Fx.span(time, length - 0.45, 0.45), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)

	-- Einschlag: kleiner Ruck und Funken, sobald die letzten Buchstaben sitzen
	React.useEffect(function()
		local thread = task.delay(slamAt + 0.25, function()
			Feel.shake(0.3, 0.35)
			Feel.sound("Ar2Banner", "Sparkle")
		end)
		return function()
			task.cancel(thread)
		end
	end, {})

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Bars = e(Bars, { Clock = clock, Until = length }),
		-- (bildschirmgroß: eine CanvasGroup schneidet ab, was über sie hinausragt)
		Card = e("CanvasGroup", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			GroupTransparency = out,
			ZIndex = 5,
		}, {
			Scale = e("UIScale", {
				Scale = out:map(function(value: number)
					return 1 + value * 0.25
				end),
			}),
			Anchor = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, 0),
				Position = UDim2.fromScale(0.5, 0.42),
				ZIndex = 5,
			}, {
				Glow = e(Fx.Glow, {
					Color = accent,
					Size = UDim2.fromOffset(size * 9, size * 4.2),
					Transparency = clock:map(function(time: number)
						return 1 - 0.55 * Fx.ease(Fx.span(time, slamAt, 0.5))
					end),
					ZIndex = 1,
				}),
				Rays = e(Fx.Rays, {
					Clock = clock,
					Color = accent2:Lerp(Theme.Colors.StarWhite, 0.4),
					Size = size * 5,
					Count = 16,
					Calm = calm,
					Transparency = clock:map(function(time: number)
						return 1 - 0.55 * Fx.ease(Fx.span(time, slamAt + 0.1, 0.6))
					end),
					ZIndex = 1,
				}),
				Medallion = e("Frame", {
					BackgroundColor3 = Theme.Colors.NightDeep,
					Size = UDim2.fromOffset(size * 1.2, size * 1.2),
					Position = UDim2.new(0.5, 0, 0.5, -size * 1.05),
					AnchorPoint = Vector2.new(0.5, 0.5),
					ZIndex = 3,
				}, {
					Scale = e("UIScale", {
						Scale = clock:map(function(time: number)
							return if calm then 1 else Fx.pop(Fx.span(time, 0.05, 0.45))
						end),
					}),
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Rim = e("UIStroke", { Color = accent, Thickness = 4 }),
					Fill = Fx.blend(accent:Lerp(Theme.Colors.NightDeep, 0.35), Theme.Colors.NightDeep),
					Emblem = e(Icon, {
						Name = if def then def.Icon else "Arena",
						Color = accent:Lerp(Theme.Colors.StarWhite, 0.5),
						Tint = true,
						Art = true,
						Size = UDim2.fromScale(0.68, 0.68),
						Position = UDim2.fromScale(0.5, 0.5),
						AnchorPoint = Vector2.new(0.5, 0.5),
						ZIndex = 4,
					}),
				}),
				Title = e(TitleText.Title, {
					Text = name,
					TextSize = size,
					Clock = clock,
					Start = slamAt - 0.25,
					Calm = calm,
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
					ZIndex = 10,
				}),
				Sparks = e(Fx.Sparks, {
					Clock = clock,
					Start = slamAt + 0.2,
					Count = Feel.budget(18),
					Distance = size * 2.6,
					Size = size * 0.3,
					Colors = { accent, accent2, Theme.Colors.StarPale },
					Calm = calm,
					ZIndex = 12,
				}),
				Tag = e("Frame", {
					BackgroundColor3 = Color3.new(1, 1, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromOffset(0, 40),
					Position = clock:map(function(time: number)
						local a = Fx.ease(Fx.span(time, slamAt + 0.55, 0.45))
						return UDim2.new(0.5, 0, 0.5, size * 0.72 + (1 - a) * 30)
					end),
					AnchorPoint = Vector2.new(0.5, 0),
					BackgroundTransparency = clock:map(function(time: number)
						return 1 - Fx.span(time, slamAt + 0.55, 0.3)
					end),
					ZIndex = 8,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Fill = Fx.blend(accent, accent2, 0),
					Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22) }),
					Text = e(Label, {
						Text = t(if def then def.TagKey else "arena.title"),
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.Small,
						TextColor3 = Theme.Colors.TextDark,
						TextTransparency = clock:map(function(time: number)
							return 1 - Fx.span(time, slamAt + 0.6, 0.3)
						end),
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						ZIndex = 9,
					}),
				}),
				Map = e(Label, {
					Text = t("arena.map." .. state.map) .. "  ·  " .. t(
						if state.private
							then "arena.intro.private"
							elseif state.ranked then "arena.play.ranked"
							else "arena.play.casual"
					),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.Cream,
					Stroke = Theme.Colors.Outline,
					StrokeThickness = 2,
					TextTransparency = clock:map(function(time: number)
						return 1 - Fx.span(time, slamAt + 0.85, 0.35)
					end),
					Size = UDim2.fromOffset(900, 28),
					Position = UDim2.new(0.5, 0, 0.5, size * 0.72 + 54),
					AnchorPoint = Vector2.new(0.5, 0),
					ZIndex = 8,
				}),
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Versus
---------------------------------------------------------------------------

local function rankParts(rank: string?): (string?, number?)
	if type(rank) ~= "string" then
		return nil, nil
	end
	local id, division = string.match(rank, "^(%w+):(%d+)$")
	return id, tonumber(division)
end

-- Ein Platz im Versus-Screen: Bild, Name, Rang, Sternwesen
local function Card(
	props: {
		Member: ArenaController.Member,
		You: boolean,
		Color: Color3,
		Clock: any,
		Start: number,
		From: Vector2, -- Richtung, aus der die Karte hereinfliegt
		Width: number,
		Calm: boolean,
		Viewports: boolean,
		LayoutOrder: number?,
		Position: UDim2?,
		AnchorPoint: Vector2?,
	}
)
	local t = useApp.useLocale()
	local member = props.Member
	local width = props.Width
	local height = 74
	local rank, division = rankParts(member.Rank)
	local a = props.Clock:map(function(time: number)
		return Fx.span(time, props.Start, 0.45)
	end)
	local creatureAt = props.Start + 0.35
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		LayoutOrder = props.LayoutOrder,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
	}, {
		Body = e("CanvasGroup", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.15,
			GroupTransparency = a:map(function(value: number)
				return 1 - math.clamp(value * 2, 0, 1)
			end),
			Size = UDim2.fromScale(1, 1),
			Position = a:map(function(value: number)
				local eased = if props.Calm then 1 else Fx.pop(value)
				return UDim2.fromOffset(props.From.X * (1 - eased) * 120, props.From.Y * (1 - eased) * 60)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
			Fill = Fx.blend(props.Color:Lerp(Theme.Colors.NightDeep, 0.55), Theme.Colors.NightDeep, 0),
			Rim = e("UIStroke", {
				Color = if props.You then Theme.Colors.Star else props.Color,
				Thickness = if props.You then 3 else 2,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Picture = if member.UserId
				then e(Avatar, {
					UserId = member.UserId,
					Size = 56,
					Color = props.Color,
					Position = UDim2.new(0, 9, 0.5, 0),
					AnchorPoint = Vector2.new(0, 0.5),
				})
				else e("Frame", {
					BackgroundColor3 = Theme.Colors.EnamelDeep,
					Size = UDim2.fromOffset(56, 56),
					Position = UDim2.new(0, 9, 0.5, 0),
					AnchorPoint = Vector2.new(0, 0.5),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Rim = e("UIStroke", { Color = props.Color, Thickness = 2.5 }),
					Star = e(Icon, {
						Name = "Star",
						Color = props.Color,
						Tint = true,
						Size = UDim2.fromScale(0.62, 0.62),
						Position = UDim2.fromScale(0.5, 0.5),
						AnchorPoint = Vector2.new(0.5, 0.5),
					}),
				}),
			Name = e(Label, {
				Text = member.Name,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = if props.You then Theme.Colors.Star else Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -136, 0, 26),
				Position = UDim2.fromOffset(74, 12),
			}),
			Sub = e(Label, {
				Text = if props.You
					then t("arena.versus.you")
					elseif member.Bot then t("arena.versus.bot")
					else t(if rank then "rank." .. rank else "arena.rank.unplaced"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = if props.You then Theme.Colors.StarPale else Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -136, 0, 20),
				Position = UDim2.fromOffset(74, 40),
			}),
			Rank = not member.Bot and e(RankBadge, {
				Rank = rank,
				Division = division,
				Size = 34,
				Position = UDim2.new(1, -12, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
			}),
		}),
		-- Sternwesen springt neben der Karte herein (nur, wo die Grafik es trägt)
		Creature = props.Viewports and member.Creature and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(48, 48),
			Position = UDim2.new(1, -46, 0, -14),
			ZIndex = 4,
		}, {
			Scale = e("UIScale", {
				Scale = props.Clock:map(function(time: number)
					return if props.Calm then 1 else Fx.pop(Fx.span(time, creatureAt, 0.4))
				end),
			}),
			View = e(CreatureView, {
				Kind = member.Creature,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 4,
			}),
		}),
	})
end

local function sortedMembers(state: ArenaController.State): { ArenaController.Member }
	local list = {}
	for _, member in state.members do
		if not member.Left then
			table.insert(list, member)
		end
	end
	table.sort(list, function(a, b)
		if a.Team ~= b.Team then
			return a.Team < b.Team
		end
		return a.Slot < b.Slot
	end)
	return list
end

function Intro.Versus(props: { State: ArenaController.State, Length: number })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local state = props.State
	local def = Config.ModeById[state.mode]
	local accent, accent2 = accentOf(def)
	local team = def ~= nil and def.TeamSize > 0
	local members = sortedMembers(state)
	local compact = canvas.X < 760
	local viewports = Feel.quality() ~= "Low"
	local out = clock:map(function(time: number)
		return Fx.ease(
			Fx.span(time, props.Length - 0.35, 0.35),
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
	end)

	React.useEffect(function()
		local thread = task.delay(0.55, function()
			Feel.shake(0.35, 0.35)
		end)
		return function()
			task.cancel(thread)
		end
	end, {})

	local cards: { [string]: any } = {}
	local width = if compact then math.min(250, (canvas.X - 120) / 2) else 300
	if team then
		local columns = { {}, {} }
		for _, member in members do
			if member.Team >= 1 then
				table.insert(columns[member.Team], member)
			end
		end
		for side = 1, 2 do
			local list: { [string]: any } = {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 10),
					HorizontalAlignment = if side == 1
						then Enum.HorizontalAlignment.Right
						else Enum.HorizontalAlignment.Left,
					VerticalAlignment = Enum.VerticalAlignment.Center,
				}),
			}
			for index, member in columns[side] do
				list[tostring(member.Id)] = e(Card, {
					Member = member,
					You = member.Id == state.you,
					Color = TEAM_COLORS[side],
					Clock = clock,
					Start = 0.15 + index * 0.12,
					From = Vector2.new(if side == 1 then -1 else 1, 0),
					Width = width,
					Calm = calm,
					Viewports = viewports,
					LayoutOrder = index,
				})
			end
			cards["Side" .. side] = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(0.5, -60, 1, -150),
				Position = UDim2.new(if side == 1 then 0 else 0.5, if side == 1 then 0 else 60, 0, 70),
			}, list)
			cards["Head" .. side] = e(Label, {
				Text = t("arena.hud.team" .. side),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H2,
				TextColor3 = TEAM_COLORS[side],
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 3,
				TextTransparency = clock:map(function(time: number)
					return 1 - Fx.span(time, 0.1, 0.3)
				end),
				Size = UDim2.new(0.5, -60, 0, 40),
				Position = UDim2.new(if side == 1 then 0 else 0.5, if side == 1 then 0 else 60, 0, 22),
				XAlignment = if side == 1 then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
			})
		end
	else
		-- jeder für sich: acht Plätze im Kreis (auf schmalen Schirmen zwei Spalten)
		local count = #members
		for index, member in members do
			local angle = (index - 1) / math.max(1, count) * math.pi * 2 - math.pi / 2
			local rx = if compact then canvas.X * 0.3 else math.min(canvas.X * 0.33, 430)
			local ry = math.min(canvas.Y * 0.3, 210)
			local x, y = math.cos(angle) * rx, math.sin(angle) * ry
			cards[tostring(member.Id)] = e(Card, {
				Member = member,
				You = member.Id == state.you,
				Color = if member.Id == state.you then Theme.Colors.Star else accent,
				Clock = clock,
				Start = 0.15 + index * 0.09,
				From = Vector2.new(math.cos(angle), math.sin(angle)),
				Width = if compact then 210 else 250,
				Calm = calm,
				Viewports = viewports,
				Position = UDim2.new(0.5, x, 0.5, y + 10),
				AnchorPoint = Vector2.new(0.5, 0.5),
			})
		end
	end

	-- (der Hintergrund liegt außerhalb der CanvasGroup: die schnitte ihn am Bildschirmrand ab)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		-- dunkler Verlauf, in den Teamfarben schräg geteilt
		Backdrop = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			BackgroundTransparency = clock:map(function(time: number)
				local leave = Fx.span(time, props.Length - 0.35, 0.35)
				return 1 - 0.78 * Fx.span(time, 0, 0.3) * (1 - leave)
			end),
			Size = UDim2.new(1, 400, 1, 400),
			Position = UDim2.fromOffset(-200, -200),
		}, {
			Fill = if team
				then e("UIGradient", {
					Rotation = 15,
					Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, TEAM_COLORS[1]:Lerp(Theme.Colors.NightDeep, 0.65)),
						ColorSequenceKeypoint.new(0.495, TEAM_COLORS[1]:Lerp(Theme.Colors.NightDeep, 0.8)),
						ColorSequenceKeypoint.new(0.505, TEAM_COLORS[2]:Lerp(Theme.Colors.NightDeep, 0.8)),
						ColorSequenceKeypoint.new(1, TEAM_COLORS[2]:Lerp(Theme.Colors.NightDeep, 0.65)),
					}),
				})
				else e("UIGradient", {
					Rotation = 90,
					Color = ColorSequence.new(
						accent:Lerp(Theme.Colors.NightDeep, 0.75),
						Theme.Colors.NightDeep
					),
				}),
		}),
		Content = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = out,
			Size = UDim2.fromScale(1, 1),
		}, {
			-- Blitz-Schräge in der Mitte (Team-Modi)
			Slash = team and e("Frame", {
				BackgroundColor3 = Theme.Colors.StarWhite,
				BorderSizePixel = 0,
				Size = clock:map(function(time: number)
					return UDim2.new(0, 6, 1.4 * Fx.ease(Fx.span(time, 0.3, 0.3)), 0)
				end),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Rotation = 15,
				BackgroundTransparency = 0.2,
				ZIndex = 2,
			}),
			Cards = e(
				"Frame",
				{ BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3 },
				cards
			),
			Vs = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(200, 120),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 6,
			}, {
				Glow = e(Fx.Glow, {
					Color = if team then Theme.Colors.StarWhite else accent,
					Size = UDim2.fromOffset(320, 220),
					Transparency = 0.45,
				}),
				Title = e(TitleText.Title, {
					Text = t("arena.versus.vs"),
					TextSize = if compact then 64 else 88,
					Clock = clock,
					Start = 0.45,
					Calm = calm,
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
					ZIndex = 8,
				}),
				Sparks = e(Fx.Sparks, {
					Clock = clock,
					Start = 0.6,
					Count = Feel.budget(14),
					Distance = 170,
					Colors = { accent, accent2, Theme.Colors.StarPale },
					Calm = calm,
					ZIndex = 9,
				}),
			}),
			Map = e(Label, {
				Text = t("arena.mode." .. state.mode) .. "  ·  " .. t("arena.map." .. state.map),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.StarPale,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 2,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.new(0.5, 0, 1, -24),
				AnchorPoint = Vector2.new(0.5, 1),
				ZIndex = 6,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Warten (und private Runde)
---------------------------------------------------------------------------

function Intro.Waiting(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local clock = useMotion.useClock()
	local calm = useCalm()
	local host = state.private and state.host == state.you
	local def = Config.ModeById[state.mode]
	local accent = accentOf(def)
	local names: { [string]: any } = {}
	for index, member in sortedMembers(state) do
		names[tostring(member.Id)] = e(Label, {
			Text = member.Name,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if member.Team >= 1 then TEAM_COLORS[member.Team] else Theme.Colors.Cream,
			Size = UDim2.fromOffset(200, 28),
			LayoutOrder = index,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(660, if state.private then 330 else 250),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 0.32, (1 - value) * 50)
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, {
		Fit = e("UIScale", { Scale = 0.95 }),
		Plaque = e(Plaque, { Ornament = true }),
		Title = e(Label, {
			Text = t("arena.mode." .. state.mode),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = accent,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.new(1, 0, 0, 44),
			Position = UDim2.fromOffset(0, 18),
		}),
		Sub = e(Label, {
			Text = t("arena.map." .. state.map) .. (if state.private and state.code
				then "  ·  " .. string.format(t("arena.intro.code"), state.code)
				else ""),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.fromOffset(0, 66),
		}),
		Roster = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -40, 0, 100),
			Position = UDim2.new(0.5, 0, 0, 100),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Grid = e("UIGridLayout", {
				CellSize = UDim2.fromOffset(200, 28),
				CellPadding = UDim2.fromOffset(8, 4),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Names = e(React.Fragment, nil, names),
		}),
		Wait = e(Label, {
			Text = t(
				if state.private
					then (if host then "arena.intro.host" else "arena.intro.guest")
					else "arena.intro.waiting"
			),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			TextTransparency = clock:map(function(time: number)
				return if calm then 0 else 0.25 + 0.25 * math.sin(time * 3)
			end),
			Size = UDim2.new(1, 0, 0, 24),
			Position = UDim2.new(0, 0, 1, if host then -92 else -40),
		}),
		Start = host and e(Button, {
			Text = t("arena.intro.start"),
			Variant = "Primary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(220, 52),
			Position = UDim2.new(0.5, 0, 1, -18),
			AnchorPoint = Vector2.new(0.5, 1),
			AutoSelect = true,
			OnActivated = ArenaController.startPrivate,
		}),
	})
end

return Intro
