--!strict
-- Ende eines Matches:
--   EndSlam   Standbild: "Zeit!" knallt herein, danach das Ergebnis ("Sieg!", "Team Cyan
--             gewinnt!", "Unentschieden")
--   Podium    zuerst die MVP-Karte im Scheinwerferlicht (bester Spieler mit seiner Zeile),
--             dann der Sieger über dem Podest (Konfetti und Feuerwerk macht der Controller)
--   Results   Ergebnis: Titel, Rangbalken, der sich füllt (Aufstieg: läuft über die Grenze,
--             das neue Abzeichen springt herein; Abstieg entsprechend), Tabelle, Sternenstaub
--             zählt hoch, Sternenpass-Punkte, Tasten Nochmal / Modus wechseln / Lobby und
--             (falls es einen besten Moment gab) "Highlight ansehen" als Plakette oben rechts

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Arena)
local Ranks = require(Shared.Config.Ranks)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Badge = require(Shared.UI.Components.Badge)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local RankBadge = require(Shared.UI.Components.RankBadge)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useViewport = require(Shared.UI.Hooks.useViewport)

local ArenaController = require(script.Parent.Parent.ArenaController)
local Feel = require(script.Parent.Parent.Feel)
local ArenaUI = require(script.Parent.ArenaUI)
local Fx = require(script.Parent.Fx)
local TitleText = require(script.Parent.TitleText)

local e = React.createElement

local TEAM_COLORS = { Theme.Colors.Coral, Theme.Colors.Cyan }
local ROMAN = { "I", "II", "III" }

local Finale = {}

local function useCalm(): boolean
	return useApp.useSetting("ReduceMotion") == true
end

local function isTeam(state: ArenaController.State): boolean
	local def = Config.ModeById[state.mode]
	return def ~= nil and def.TeamSize > 0
end

local function standingText(t: (key: string) -> string, standing: { [string]: any }): string
	if not standing.Ranked then
		return t("arena.rank.unplaced")
	end
	local name = t("rank." .. standing.Rank)
	return if standing.Division > 0 then `{name} {ROMAN[standing.Division]}` else name
end

-- Zeile der Ergebnis-Tabelle bzw. MVP-Wert mit dem Text des Modus
local function detailText(mode: string, detail: { [string]: any }): string
	local key = `arena.{mode}.result`
	if ArenaUI.has(key) then
		return ArenaUI.text(key, detail)
	end
	local points = detail.Points
	return if points ~= nil then tostring(points) else ""
end

---------------------------------------------------------------------------
-- Standbild
---------------------------------------------------------------------------

function Finale.EndSlam(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local state = props.State
	local ending = state.ending
	if not ending then
		return nil
	end
	local team = isTeam(state)
	local first = if ending.TimeUp then t("arena.end.time") else nil
	local verdict: string
	local color: Color3? = nil
	if ending.Draw then
		verdict = t("arena.end.draw")
		color = Theme.Colors.Cream
	elseif ending.Won then
		verdict = t("arena.end.win")
	elseif team and ending.Team >= 1 then
		verdict = t("arena.end.team" .. ending.Team)
		color = TEAM_COLORS[ending.Team]
	else
		local member = ending.Winner and state.members[ending.Winner]
		verdict = string.format(t("arena.end.winner"), if member then member.Name else "?")
		color = Theme.Colors.StarPale
	end
	local second = if first then 0.75 else 0
	local big = TitleText.fit(first or verdict, if canvas.X < 700 then 92 else 128, canvas.X - 60)
	local small = TitleText.fit(verdict, if canvas.X < 700 then 56 else 72, canvas.X - 60)

	React.useEffect(function()
		if not first then
			return
		end
		local thread = task.delay(second, function()
			Feel.shake(0.3, 0.3)
			Feel.sound("Ar2Banner", "Sparkle")
		end)
		return function()
			task.cancel(thread)
		end
	end, {})

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		-- Vignette: der Rand wird dunkel, die Mitte bleibt (Standbild-Gefühl)
		Vignette = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BorderSizePixel = 0,
			BackgroundTransparency = clock:map(function(time: number)
				return 1 - 0.55 * Fx.span(time, 0, 0.25)
			end),
			Size = UDim2.new(1, 400, 1, 400),
			Position = UDim2.fromOffset(-200, -200),
		}, {
			Fade = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.4, 0.75),
					NumberSequenceKeypoint.new(0.6, 0.75),
					NumberSequenceKeypoint.new(1, 0),
				}),
			}),
		}),
		Rays = e(Fx.Rays, {
			Clock = clock,
			Color = color or Theme.Colors.Star,
			Size = big * 6,
			Count = 14,
			Calm = calm,
			Transparency = clock:map(function(time: number)
				return 1 - 0.45 * Fx.span(time, 0.1, 0.4)
			end),
		}),
		First = first and e(TitleText.Title, {
			Text = first,
			TextSize = big,
			Clock = clock,
			Start = 0,
			Stagger = 0.04,
			Calm = calm,
			Position = UDim2.fromScale(0.5, 0.36),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 10,
		}),
		Verdict = e(TitleText.Title, {
			Text = verdict,
			TextSize = if first then small else big,
			Clock = clock,
			Start = second,
			Stagger = 0.04,
			Color = color,
			Calm = calm,
			Position = UDim2.fromScale(0.5, if first then 0.36 + big / canvas.Y * 0.9 else 0.38),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 10,
		}),
		Sparks = e(Fx.Sparks, {
			Clock = clock,
			Start = second + 0.2,
			Count = Feel.budget(24),
			Distance = 340,
			Size = 32,
			Colors = if color then { color, Theme.Colors.StarWhite, Theme.Colors.Star } else nil,
			Calm = calm,
			ZIndex = 12,
		}),
	})
end

---------------------------------------------------------------------------
-- MVP-Karte und Sieger überm Podest
---------------------------------------------------------------------------

local function MvpCard(props: { State: ArenaController.State, Mvp: { [string]: any } })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local state = props.State
	local mvp = props.Mvp
	local color = if mvp.Team and mvp.Team >= 1 then TEAM_COLORS[mvp.Team] else Theme.Colors.Star
	local stat = if type(mvp.Stat) == "string" and ArenaUI.has(mvp.Stat)
		then ArenaUI.text(mvp.Stat, { value = mvp.Value })
		else ArenaUI.text("arena.mvp.points", { value = mvp.Value })
	local length = Config.Match.Mvp
	local out = clock:map(function(time: number)
		return Fx.ease(Fx.span(time, length - 0.35, 0.35), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)
	local member = state.members[mvp.Id]
	local userId = if member and member.UserId then member.UserId elseif not mvp.Bot then mvp.Id else nil
	-- (die Abdunklung liegt außerhalb der CanvasGroup: die schnitte sie am Bildschirmrand ab)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Dim = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BorderSizePixel = 0,
			BackgroundTransparency = clock:map(function(time: number)
				local leave = Fx.span(time, length - 0.35, 0.35)
				return 1 - 0.6 * Fx.span(time, 0, 0.3) * (1 - leave)
			end),
			Size = UDim2.new(1, 400, 1, 400),
			Position = UDim2.fromOffset(-200, -200),
		}),
		Content = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = out,
			Size = UDim2.fromScale(1, 1),
		}, {
			-- Scheinwerfer: heller Schein hinter der Karte
			Spot = e(Fx.Glow, {
				Color = Theme.Colors.StarPale,
				Size = clock:map(function(time: number)
					local a = Fx.ease(Fx.span(time, 0.1, 0.5))
					return UDim2.fromOffset(780 * a, 640 * a)
				end),
				Position = UDim2.fromScale(0.5, 0.5),
				Transparency = 0.5,
			}),
			Rays = e(Fx.Rays, {
				Clock = clock,
				Color = color,
				Size = 560,
				Count = 12,
				Calm = calm,
				Transparency = 0.6,
			}),
			Card = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				Size = UDim2.fromOffset(340, 300),
				Position = UDim2.fromScale(0.5, 0.52),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 5,
			}, {
				Scale = e("UIScale", {
					Scale = clock:map(function(time: number)
						return if calm then 1 else Fx.slam(Fx.span(time, 0.2, 0.5), 1.8)
					end),
				}),
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 26) }),
				Fill = Fx.blend(color:Lerp(Theme.Colors.NightDeep, 0.45), Theme.Colors.NightDeep),
				Rim = e("UIStroke", {
					Color = Theme.Colors.Star,
					Thickness = 4,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}),
				Shine = e(
					Fx.Shine,
					{ Clock = clock, Delay = 0.8, Period = 2.4, Calm = calm, Radius = 26, ZIndex = 9 }
				),
				Tag = e("Frame", {
					BackgroundColor3 = Color3.new(1, 1, 1),
					Size = UDim2.fromOffset(150, 44),
					Position = UDim2.new(0.5, 0, 0, -6),
					AnchorPoint = Vector2.new(0.5, 0.5),
					ZIndex = 8,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Fill = Fx.gold(),
					Rim = e("UIStroke", {
						Color = Theme.Colors.Outline,
						Thickness = 2.5,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Text = e(Label, {
						Text = t("arena.mvp.title"),
						Font = Theme.Fonts.Title,
						TextSize = Theme.TextSize.H3,
						TextColor3 = Theme.Colors.TextDark,
						Size = UDim2.fromScale(1, 1),
						ZIndex = 9,
					}),
				}),
				Picture = if userId
					then e(Avatar, {
						UserId = userId,
						Size = 120,
						Color = color,
						Position = UDim2.new(0.5, 0, 0, 92),
						AnchorPoint = Vector2.new(0.5, 0.5),
					})
					else e("Frame", {
						BackgroundColor3 = Theme.Colors.EnamelDeep,
						Size = UDim2.fromOffset(120, 120),
						Position = UDim2.new(0.5, 0, 0, 92),
						AnchorPoint = Vector2.new(0.5, 0.5),
						ZIndex = 6,
					}, {
						Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
						Rim = e("UIStroke", { Color = color, Thickness = 4 }),
						Star = e(Icon, {
							Name = "Star",
							Color = color,
							Tint = true,
							Size = UDim2.fromScale(0.6, 0.6),
							Position = UDim2.fromScale(0.5, 0.5),
							AnchorPoint = Vector2.new(0.5, 0.5),
							ZIndex = 7,
						}),
					}),
				Name = e(Label, {
					Text = mvp.Name or "?",
					Font = Theme.Fonts.Title,
					TextSize = Theme.TextSize.H2,
					TextColor3 = Theme.Colors.StarWhite,
					Stroke = Theme.Colors.Outline,
					StrokeThickness = 3,
					Size = UDim2.new(1, -20, 0, 40),
					Position = UDim2.new(0.5, 0, 0, 176),
					AnchorPoint = Vector2.new(0.5, 0),
					ZIndex = 6,
				}),
				Stat = e(Label, {
					Text = stat,
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					TextColor3 = Theme.Colors.StarPale,
					TextTransparency = clock:map(function(time: number)
						return 1 - Fx.span(time, 0.7, 0.3)
					end),
					Size = UDim2.new(1, -20, 0, 30),
					Position = UDim2.new(0.5, 0, 0, 222),
					AnchorPoint = Vector2.new(0.5, 0),
					ZIndex = 6,
				}),
				You = mvp.Id == state.you and e(Label, {
					Text = t("arena.mvp.you"),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny + 1,
					TextColor3 = Theme.Colors.Star,
					Size = UDim2.new(1, -20, 0, 22),
					Position = UDim2.new(0.5, 0, 0, 258),
					AnchorPoint = Vector2.new(0.5, 0),
					ZIndex = 6,
				}),
				Sparks = e(Fx.Sparks, {
					Clock = clock,
					Start = 0.5,
					Count = Feel.budget(20),
					Distance = 260,
					Size = 30,
					Colors = { color, Theme.Colors.Star, Theme.Colors.StarWhite },
					Calm = calm,
					ZIndex = 12,
				}),
			}),
		}),
	})
end

local function WinnerTitle(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local state = props.State
	local podium = state.podium
	if not podium then
		return nil
	end
	local first = podium.Top and podium.Top[1]
	local team = isTeam(state)
	local text = if podium.Draw
		then t("arena.end.draw")
		elseif team and first and first.Team >= 1 then t("arena.end.team" .. first.Team)
		elseif first then string.format(t("arena.end.winner"), first.Name)
		else t("arena.podium.title")
	local color = if not podium.Draw
			and team
			and first
			and first.Team >= 1
		then TEAM_COLORS[first.Team]
		else nil
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Title = e(TitleText.Title, {
			Text = text,
			TextSize = TitleText.fit(text, if canvas.X < 700 then 54 else 70, canvas.X - 60),
			Clock = clock,
			Color = color,
			Calm = calm,
			Position = UDim2.new(0.5, 0, 0, 80),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 10,
		}),
	})
end

function Finale.Podium(props: { State: ArenaController.State })
	local state = props.State
	local podium = state.podium
	local showMvp, setShowMvp = React.useState(podium ~= nil and podium.Mvp ~= nil)
	React.useEffect(function()
		if not showMvp then
			return
		end
		local thread = task.delay(Config.Match.Mvp, function()
			setShowMvp(false)
		end)
		return function()
			task.cancel(thread)
		end
	end, {})
	if not podium then
		return nil
	end
	if showMvp and podium.Mvp then
		return e(MvpCard, { State = state, Mvp = podium.Mvp })
	end
	return e(WinnerTitle, { State = state })
end

---------------------------------------------------------------------------
-- Ergebnis
---------------------------------------------------------------------------

-- Rangbalken: füllt sich vom alten zum neuen Stand; Aufstieg läuft über die Grenze, das neue
-- Abzeichen springt herein (Abstieg: läuft nach unten)
local function RankBar(props: { Rank: { [string]: any }, Weight: number, Start: number })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local rank = props.Rank
	local before, after = rank.Before, rank.After
	local promoted, demoted = rank.Promoted == true, rank.Demoted == true
	local placed = rank.Placed == true
	local swapped, setSwapped = React.useState(false)
	local start = props.Start
	local first = 0.8 -- Dauer der ersten Füllung
	local swapAt = start + first

	-- Wechsel des Abzeichens mit Ton, Funken, Ruck
	React.useEffect(function()
		if not (promoted or demoted or placed) then
			return
		end
		local thread = task.delay(if placed then start + 0.2 else swapAt, function()
			setSwapped(true)
			if demoted then
				Feel.sound("Ar2RankDown", "RankDown")
			else
				Feel.sound("Ar2RankUp", "RankUp")
				Feel.shake(0.3, 0.35)
				Feel.flash(Theme.Colors.Star, 0.3, 0.4)
			end
		end)
		return function()
			task.cancel(thread)
		end
	end, {})

	local shown = if swapped or not (promoted or demoted or placed) then after else before
	local def = shown.Ranked and Ranks.ById[shown.Rank]
	local color = if def then def.Color else Theme.Colors.CreamMuted
	local points = rank.Points or 0
	local fill = clock:map(function(time: number)
		if not after.Ranked then
			-- Platzierungsspiele: Fortschritt der Spiele (vom Server nicht mitgeschickt) – leer
			return 0
		end
		if calm then
			return after.Progress
		end
		if promoted then
			if time < swapAt then
				return before.Progress + (1 - before.Progress) * Fx.ease(Fx.span(time, start, first))
			end
			return after.Progress * Fx.ease(Fx.span(time, swapAt + 0.25, 0.6))
		elseif demoted then
			if time < swapAt then
				return before.Progress * (1 - Fx.ease(Fx.span(time, start, first)))
			end
			return 1 - (1 - after.Progress) * Fx.ease(Fx.span(time, swapAt + 0.25, 0.6))
		end
		local from = if before.Ranked then before.Progress else 0
		return from + (after.Progress - from) * Fx.ease(Fx.span(time, start, first))
	end)
	local delta = clock:map(function(time: number)
		local value = math.floor(points * Fx.ease(Fx.span(time, start, first + 0.4)) + 0.5)
		return (if points >= 0 then "+" else "") .. tostring(value)
	end)

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.2,
		Size = UDim2.new(1, 0, 0, 92),
		LayoutOrder = 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
		Rim = (promoted or placed) and swapped and e("UIStroke", {
			Color = color,
			Thickness = 3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Badge = e(RankBadge, {
			key = if swapped then "After" else "Before",
			Rank = if shown.Ranked then shown.Rank else nil,
			Division = shown.Division,
			Size = 64,
			Position = UDim2.new(0, 14, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Scale = if swapped and not calm
				then clock:map(function(time: number)
					local a = Fx.span(time, if placed then start + 0.2 else swapAt, 0.5)
					return Fx.slam(a, 1.9)
				end)
				else nil,
		}),
		Name = e(Label, {
			Text = if promoted and swapped
				then string.format(t("arena.result.promoted"), standingText(t, after))
				elseif placed and swapped then string.format(
					t("arena.result.placed"),
					standingText(t, after)
				)
				elseif demoted and swapped then string.format(
					t("arena.result.demoted"),
					standingText(t, after)
				)
				else standingText(t, shown),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 2,
			TextColor3 = color,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -210, 0, 28),
			Position = UDim2.fromOffset(92, 12),
		}),
		Bar = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			Size = UDim2.new(1, -210, 0, 16),
			Position = UDim2.fromOffset(92, 46),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 1.5 }),
			Fill = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				Size = fill:map(function(value: number)
					return UDim2.fromScale(math.clamp(value, 0, 1), 1)
				end),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Color = Fx.blend(color:Lerp(Color3.new(1, 1, 1), 0.35), color, 90),
				Shine = e(
					Fx.Shine,
					{ Clock = clock, Delay = start + first + 0.6, Period = 3, Calm = calm, Radius = 8 }
				),
			}),
		}),
		Note = e(Label, {
			Text = if not after.Ranked
				then t("arena.result.placement")
				elseif props.Weight < 1 then string.format(
					t("arena.result.weight"),
					math.floor(props.Weight * 100 + 0.5)
				)
				else string.format(t("arena.rank.points"), after.Points),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -210, 0, 18),
			Position = UDim2.fromOffset(92, 66),
		}),
		Delta = after.Ranked and before.Ranked and e(Label, {
			Text = delta,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = if points >= 0 then Theme.Colors.Mint else Theme.Colors.Danger,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 100, 1, 0),
			Position = UDim2.new(1, -16, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Sparks = (promoted or placed) and swapped and e(Fx.Sparks, {
			Clock = clock,
			Start = if placed then start + 0.25 else swapAt + 0.05,
			Count = Feel.budget(14),
			Distance = 110,
			Size = 22,
			Colors = { color, Theme.Colors.StarWhite },
			Calm = calm,
			ZIndex = 8,
		}),
	})
end

-- Sternenstaub zählt hoch (mit leisem Ticken)
local function DustCounter(props: { Value: number, Start: number, LayoutOrder: number })
	local clock = useMotion.useClock()
	local value = props.Value
	React.useEffect(function()
		if value <= 0 then
			return
		end
		local threads = {}
		for step = 1, 8 do
			table.insert(
				threads,
				task.delay(props.Start + step * 0.11, function()
					Feel.sound("Ar2Tick", "Click", 1 + step * 0.04)
				end)
			)
		end
		return function()
			for _, thread in threads do
				task.cancel(thread)
			end
		end
	end, {})
	return e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Icon = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(30, 30),
			LayoutOrder = 1,
		}, {
			Pop = e("UIScale", {
				Scale = clock:map(function(time: number)
					local a = Fx.span(time, props.Start + 0.9, 0.3)
					return 1 + 0.3 * math.sin(a * math.pi)
				end),
			}),
			Image = e(Icon, { Name = "Stardust", Size = UDim2.fromScale(1, 1) }),
		}),
		Value = e(Label, {
			Text = clock:map(function(time: number)
				return "+"
					.. tostring(
						math.floor(
							value * Fx.ease(Fx.span(time, props.Start, 0.9), Enum.EasingStyle.Quad) + 0.5
						)
					)
			end),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Star,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	})
end

local function Chip(props: { Text: string, Color: Color3, Icon: string?, LayoutOrder: number })
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.15,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Rim = e(
			"UIStroke",
			{ Color = props.Color, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
		),
		Pad = e("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Icon = props.Icon and e(Icon, {
			Name = props.Icon,
			Color = props.Color,
			Tint = true,
			Size = UDim2.fromOffset(20, 20),
			LayoutOrder = 1,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = props.Color,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	})
end

local function Row(props: {
	Entry: { [string]: any },
	Index: number,
	Own: boolean,
	Mode: string,
	Clock: any,
	Calm: boolean,
})
	local t = useApp.useLocale()
	local entry = props.Entry
	local start = 0.5 + props.Index * 0.06
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = props.Index,
	}, {
		Body = e("CanvasGroup", {
			BackgroundColor3 = if props.Own then Theme.Colors.Enamel else Theme.Colors.EnamelDeep,
			BackgroundTransparency = if props.Own then 0.05 else 0.4,
			GroupTransparency = props.Clock:map(function(time: number)
				return 1 - Fx.span(time, start, 0.25)
			end),
			Size = UDim2.fromScale(1, 1),
			Position = props.Clock:map(function(time: number)
				local a = if props.Calm then 1 else Fx.ease(Fx.span(time, start, 0.35))
				return UDim2.fromOffset((1 - a) * 40, 0)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
			Rim = props.Own and e("UIStroke", {
				Color = Theme.Colors.Star,
				Thickness = 2,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Place = e(Label, {
				Text = tostring(entry.Place),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = if entry.Place == 1 then Theme.Colors.Star else Theme.Colors.CreamMuted,
				Size = UDim2.new(0, 34, 1, 0),
			}),
			Name = e(Label, {
				Text = entry.Name .. (if entry.Left then "  (" .. t("arena.result.left") .. ")" else ""),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = if entry.Team >= 1 then TEAM_COLORS[entry.Team] else Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.5, -40, 1, 0),
				Position = UDim2.fromOffset(38, 0),
			}),
			Detail = e(Label, {
				Text = detailText(props.Mode, entry.Detail or {}),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.5, -14, 1, 0),
				Position = UDim2.new(1, -10, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		}),
	})
end

function Finale.Results(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local calm = useCalm()
	local canvas = useViewport.useCanvasSize()
	local state = props.State
	local result = state.result
	if not result then
		return nil
	end
	local team = isTeam(state)
	local spectator = result.Spectator == true
	local headline = if spectator
		then t(if result.LeftMatch then "arena.result.leftTitle" else "arena.result.spectator")
		elseif team then t(
			if result.Draw
				then "arena.end.draw"
				elseif result.Won then "arena.end.win"
				else "arena.result.loss"
		)
		elseif result.Place == 1 then t("arena.end.win")
		else string.format(t("arena.result.place"), result.Place, result.Count)
	local headColor = if result.Won
		then nil
		elseif result.Draw then Theme.Colors.Cream
		else Theme.Colors.Violet:Lerp(Theme.Colors.Cream, 0.4)
	local width = math.min(660, canvas.X - 24)
	local rows: { [string]: any } = {}
	for index, entry in result.Standings or {} do
		if index > 8 then
			break
		end
		rows[tostring(entry.Id)] = e(Row, {
			Entry = entry,
			Index = index,
			Own = entry.Id == state.you,
			Mode = state.mode,
			Clock = clock,
			Calm = calm,
		})
	end
	local shown = clock:map(function(time: number)
		return if calm then 1 else Fx.ease(Fx.span(time, 0, 0.45))
	end)
	local dustAt = 1.6
	-- Höhe nach Inhalt: mit Rangbalken etwas höher
	local height = if result.Rank then 624 else 572
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Backdrop = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = shown:map(function(value: number)
				return 1 - value * 0.5
			end),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
		}),
		Panel = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(width, height),
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0.5, (1 - value) * 70)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			-- (kleine Bildschirme: das ganze Panel schrumpft auf die Höhe)
			Fit = e("UIScale", { Scale = math.min(0.96, (canvas.Y - 16) / height) }),
			Plaque = e(Plaque, { Ornament = true }),
			-- das Highlight noch einmal ansehen (spielt lokal ab, das Ergebnis blendet sich aus)
			Watch = ArenaController.canWatch() and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(222, 54),
				Position = UDim2.new(1, -20, 0, -8),
				AnchorPoint = Vector2.new(1, 0.5),
				ZIndex = 20,
			}, {
				Pop = e("UIScale", {
					Scale = clock:map(function(time: number)
						local a = Fx.span(time, 1.1, 0.45)
						if calm then
							return 1
						end
						return if a <= 0 then 0.001 else Fx.pop(a)
					end),
				}),
				Button = e(Button, {
					Text = t("arena.replay.watch"),
					Icon = "Next",
					Variant = "Primary",
					Size = UDim2.fromScale(1, 1),
					TextSize = Theme.TextSize.Tiny + 2,
					OnActivated = ArenaController.watchHighlight,
				}),
			}),
			Content = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -48, 1, -40),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 8),
				}),
				Title = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 62),
					LayoutOrder = 1,
				}, {
					Text = e(TitleText.Title, {
						Text = headline,
						TextSize = TitleText.fit(headline, 54, width - 70),
						Clock = clock,
						Start = 0.1,
						Color = headColor,
						Calm = calm,
						Position = UDim2.fromScale(0.5, 0.5),
						AnchorPoint = Vector2.new(0.5, 0.5),
						ZIndex = 10,
					}),
				}),
				Sub = e(Label, {
					Text = t("arena.mode." .. state.mode) .. "  ·  " .. t("arena.map." .. state.map),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.CreamMuted,
					Size = UDim2.new(1, 0, 0, 22),
					LayoutOrder = 2,
				}),
				Rank = if result.Rank
					then e(RankBar, { Rank = result.Rank, Weight = result.Weight or 1, Start = 0.7 })
					else e(Label, {
						Text = t(
							if spectator
								then (if result.LeftMatch
									then "arena.result.leftNote"
									else "arena.result.spectatorNote")
								elseif result.Invalid then "arena.result.invalid"
								elseif result.Private then "arena.result.private"
								else "arena.result.casual"
						),
						Font = Theme.Fonts.BodyBold,
						TextSize = Theme.TextSize.Tiny + 1,
						TextColor3 = if result.Invalid then Theme.Colors.Danger else Theme.Colors.CreamMuted,
						Wrapped = true,
						Size = UDim2.new(1, 0, 0, 40),
						LayoutOrder = 3,
					}),
				Table = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 8 * 33),
					LayoutOrder = 4,
				}, {
					Layout = e(
						"UIListLayout",
						{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }
					),
					Rows = e(React.Fragment, nil, rows),
				}),
				Rewards = not spectator and e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 38),
					LayoutOrder = 5,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, Theme.Spacing.M),
					}),
					Dust = e(DustCounter, { Value = result.Stardust or 0, Start = dustAt, LayoutOrder = 1 }),
					Pass = (result.Pass or 0) > 0 and e(Chip, {
						Text = string.format(t("arena.result.pass"), result.Pass),
						Color = Theme.Colors.Violet,
						Icon = "Star",
						LayoutOrder = 2,
					}),
					Capsule = result.Capsule and e(Badge, {
						Text = t("capsule." .. result.Capsule .. ".name"),
						TextSize = 13,
						LayoutOrder = 3,
					}),
					Reduced = result.Reduced and e(Label, {
						Text = t("arena.result.reduced"),
						Font = Theme.Fonts.BodyBold,
						TextSize = Theme.TextSize.Tiny,
						TextColor3 = Theme.Colors.CreamMuted,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 4,
					}),
				}),
				Buttons = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 62),
					LayoutOrder = 6,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, Theme.Spacing.S),
					}),
					Lobby = e(Button, {
						Text = t("arena.result.lobby"),
						Icon = "Home",
						Variant = "Secondary",
						Size = UDim2.fromOffset(176, 54),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 1,
						OnActivated = ArenaController.toLobby,
					}),
					Change = not result.Private and e(Button, {
						Text = t("arena.result.change"),
						Icon = "Arena",
						Variant = "Secondary",
						Size = UDim2.fromOffset(196, 54),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 2,
						OnActivated = ArenaController.changeMode,
					}),
					Again = not result.Private and e(Button, {
						Text = t("arena.result.again"),
						Icon = "Restart",
						Variant = "Primary",
						Size = UDim2.fromOffset(196, 54),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 3,
						AutoSelect = true,
						OnActivated = ArenaController.requeue,
					}),
				}),
			}),
		}),
	})
end

return Finale
