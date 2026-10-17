--!strict
-- Oberfläche eines Arena-Matches (liegt über der Level-Oberfläche des Gameplay-Clients):
--   Hud    während der Runde: Uhr, Rangfolge bzw. Stand des Modus, Ereignis-Ticker, Hinweise
--   Menus  Vorstellung, Warteraum privater Runden, Countdown, Siegerehrung, Ergebnis mit
--          Rangänderung (Aufstieg als großer Moment) und Belohnungen
-- Alles Angezeigte kommt vom Server (ArenaService) über den ArenaController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Config = require(Shared.Config.Arena)
local Format = require(Shared.Util.Format)
local Ranks = require(Shared.Config.Ranks)
local Theme = require(Shared.Theme)

local Badge = require(Shared.UI.Components.Badge)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local RankBadge = require(Shared.UI.Components.RankBadge)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local ArenaController = require(script.Parent.Parent.ArenaController)

local e = React.createElement

local TEAM_COLORS = { Theme.Colors.Coral, Theme.Colors.Cyan }
local ROMAN = { "I", "II", "III" }

local function useArena(): ArenaController.State
	return useStore(ArenaController.Store, function(current)
		return current
	end)
end

-- Serverzeit, mehrmals pro Sekunde neu
local function useServerTime(interval: number): number
	local now, setNow = React.useState(workspace:GetServerTimeNow())
	React.useEffect(function()
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= interval then
				elapsed = 0
				setNow(workspace:GetServerTimeNow())
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return now
end

local function nameOf(state: ArenaController.State, id: number?): string
	local member = id and state.members[id]
	return if member then member.Name else "?"
end

local function colorOf(state: ArenaController.State, id: number): Color3
	local member = state.members[id]
	if member and member.Team >= 1 then
		return TEAM_COLORS[member.Team]
	end
	return if id == state.you then Theme.Colors.Star else Theme.Colors.Cream
end

local function standingText(t: (key: string) -> string, standing: { [string]: any }): string
	if not standing.Ranked then
		return t("arena.rank.unplaced")
	end
	local name = t("rank." .. standing.Rank)
	return if standing.Division > 0 then `{name} {ROMAN[standing.Division]}` else name
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------

local function Clock(props: { State: ArenaController.State })
	local now = useServerTime(0.2)
	local left = math.max(0, props.State.endAt - now)
	local urgent = left <= 20
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(170, 52),
		Position = UDim2.new(0.5, 0, 0, Theme.Spacing.M),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Plaque = e(Plaque, { Radius = 26 }),
		Icon = e(Icon, {
			Name = "Timer",
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(0, 18, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Time = e(Label, {
			Text = Format.clock(math.ceil(left)),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			TextColor3 = if urgent then Theme.Colors.Danger else Theme.Colors.Cream,
			Size = UDim2.new(1, -56, 1, 0),
			Position = UDim2.fromOffset(50, 0),
		}),
	})
end

-- Rennen: Rangfolge links
local function RaceBoard(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local order = state.live.Order or {}
	local rows: { [string]: any } = {}
	local ownPlace = 0
	for place, entry in order do
		if entry.Id == state.you then
			ownPlace = place
		end
		rows[tostring(entry.Id)] = e("Frame", {
			BackgroundColor3 = if entry.Id == state.you then Theme.Colors.Enamel else Theme.Colors.EnamelDeep,
			BackgroundTransparency = if entry.Id == state.you then 0.05 else 0.35,
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = place,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
			Place = e(Label, {
				Text = tostring(place),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = if place <= 3 then Theme.Colors.Star else Theme.Colors.CreamMuted,
				Size = UDim2.new(0, 30, 1, 0),
			}),
			Name = e(Label, {
				Text = nameOf(state, entry.Id),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = colorOf(state, entry.Id),
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -96, 1, 0),
				Position = UDim2.fromOffset(32, 0),
			}),
			Done = entry.T and e(Label, {
				Text = Format.time(entry.T),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.Mint,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 60, 1, 0),
				Position = UDim2.new(1, -6, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(230, 300),
		Position = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M + 60),
	}, {
		Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
		Head = e(Label, {
			Text = if ownPlace > 0
				then string.format(t("arena.hud.place"), ownPlace, #order)
				else t("arena.mode.Race"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Star,
			Stroke = Theme.Colors.Outline,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 32),
			LayoutOrder = 0,
		}),
		Rows = e(React.Fragment, nil, rows),
	})
end

-- Letzter Stern: wie viele noch stehen
local function SurvivorCount(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local alive = props.State.live.Alive or {}
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(250, 46),
		Position = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M + 60),
	}, {
		Plaque = e(Plaque, { Radius = 23 }),
		Text = e(Label, {
			Text = string.format(t("arena.hud.alive"), #alive),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Pink,
			Size = UDim2.fromScale(1, 1),
		}),
	})
end

-- Sternraub: Stand der beiden Teams als Sterne
local function HeistScore(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local score = state.live.Score or { 0, 0 }
	local goal = state.live.Goal or Config.Heist.Stars
	local own = state.members[state.you]
	local function side(team: number, order: number)
		local pips: { [string]: any } = {}
		for index = 1, goal do
			pips["S" .. index] = e(Icon, {
				Name = "Star",
				Color = TEAM_COLORS[team],
				Tint = true,
				Transparency = if index <= (score[team] or 0) then 0 else 0.75,
				Size = UDim2.fromOffset(26, 26),
				LayoutOrder = index,
			})
		end
		return e("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 40),
			LayoutOrder = order,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 2),
			}),
			Pips = e(React.Fragment, nil, pips),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 70),
		Position = UDim2.new(0.5, 0, 0, Theme.Spacing.M + 58),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Row = e("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40) }, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 26),
			}),
			A = side(1, 1),
			B = side(2, 2),
		}),
		Team = own and own.Team >= 1 and e(Label, {
			Text = t(if state.carrying then "arena.hud.carry" else "arena.hud.team" .. own.Team),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 2,
			TextColor3 = if state.carrying then Theme.Colors.Star else TEAM_COLORS[own.Team],
			Stroke = Theme.Colors.Outline,
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.fromOffset(0, 42),
		}),
	})
end

local TICKER_LIFE = 10 -- Sekunden, die eine Meldung im Ticker steht

local function TickerLines(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local lines: { [string]: any } = {}
	local clock = os.clock()
	for index, entry in state.ticker do
		local key = "arena.event." .. entry.Kind
		local text = t(key)
		-- (alte Meldungen verschwinden nach einer Weile von selbst)
		if text ~= key and clock - entry.At < TICKER_LIFE then
			-- (Ersetzung als Funktion: ein "%" im Namen wäre sonst ein Muster)
			local a = nameOf(state, entry.A)
			local b = if entry.B and state.members[entry.B]
				then nameOf(state, entry.B)
				else tostring(entry.B or "")
			text = string.gsub(text, "{a}", function()
				return a
			end)
			text = string.gsub(text, "{b}", function()
				return b
			end)
			lines[tostring(entry.Id)] = e(Label, {
				Text = text,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.Cream,
				Stroke = Theme.Colors.Outline,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(1, 0, 0, 22),
				LayoutOrder = index,
			})
		end
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(360, 120),
		Position = UDim2.new(1, -Theme.Spacing.M, 0, Theme.Spacing.M + 120),
		AnchorPoint = Vector2.new(1, 0),
	}, {
		Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
		Lines = e(React.Fragment, nil, lines),
	})
end

local function Hud()
	local t = useApp.useLocale()
	local state = useArena()
	if not state.active or state.phase ~= "Playing" then
		return nil
	end
	local now = workspace:GetServerTimeNow()
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Clock = e(Clock, { State = state }),
		Race = state.mode == "Race" and e(RaceBoard, { State = state }),
		LastStar = state.mode == "LastStar" and e(SurvivorCount, { State = state }),
		Heist = state.mode == "Heist" and e(HeistScore, { State = state }),
		Ticker = e(TickerLines, { State = state }),
		Note = (state.out or state.afk or state.boostUntil > now) and e(Label, {
			Text = if state.afk
				then string.format(t("arena.hud.afk"), state.afk)
				elseif state.out then t("arena.hud.out")
				else t("arena.hud.boost"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = if state.afk then Theme.Colors.Danger else Theme.Colors.Star,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.new(1, 0, 0, 34),
			Position = UDim2.fromScale(0.5, 0.22),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
	})
end

---------------------------------------------------------------------------
-- Vorstellung, Countdown, Siegerehrung
---------------------------------------------------------------------------

local function Roster(props: { State: ArenaController.State })
	local state = props.State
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
	local names: { [string]: any } = {}
	for index, member in list do
		names[tostring(member.Id)] = e(Label, {
			Text = member.Name,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = colorOf(state, member.Id),
			Size = UDim2.fromOffset(200, 28),
			LayoutOrder = index,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40, 0, 130),
		Position = UDim2.new(0.5, 0, 0, 108),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Grid = e("UIGridLayout", {
			CellSize = UDim2.fromOffset(200, 28),
			CellPadding = UDim2.fromOffset(8, 4),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Names = e(React.Fragment, nil, names),
	})
end

local function IntroCard(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local waiting = state.phase == "Waiting"
	-- (erst nach dem Einhängen auf 1: sonst stünde der Wert gleich am Ziel und nichts gleitet)
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local host = state.private and state.host == state.you
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(700, if waiting and state.private then 330 else 260),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 0.3, (1 - value) * 50)
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, {
		Plaque = e(Plaque, { Ornament = true }),
		Title = e(Label, {
			Text = t("arena.mode." .. state.mode),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = Theme.Colors.Brass,
			Size = UDim2.new(1, 0, 0, 44),
			Position = UDim2.fromOffset(0, 20),
		}),
		Sub = e(Label, {
			Text = t("arena.map." .. state.map) .. "  ·  " .. t(
				if state.private
					then "arena.intro.private"
					elseif state.ranked then "arena.play.ranked"
					else "arena.play.casual"
			) .. (if waiting
					and state.private
					and state.code
				then "  ·  " .. string.format(t("arena.intro.code"), state.code)
				else ""),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.fromOffset(0, 68),
		}),
		Roster = e(Roster, { State = state }),
		Wait = waiting and e(Label, {
			Text = t(
				if state.private
					then (if host then "arena.intro.host" else "arena.intro.guest")
					else "arena.intro.waiting"
			),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.new(1, 0, 0, 24),
			Position = UDim2.new(0, 0, 1, if host then -92 else -40),
		}),
		Start = waiting and host and e(Button, {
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

local function Countdown(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local now = useServerTime(0.05)
	local left = props.State.goAt - now
	local text: string? = nil
	if left > 0 and left <= Config.Match.Countdown then
		text = tostring(math.ceil(left))
	elseif left <= 0 and left > -1 then
		text = t("arena.go")
	end
	if not text then
		return nil
	end
	local beat = if left > 0 then left - math.floor(left) else 1 + left
	-- (TextSize endet bei 100: der Puls läuft über eine Skalierung)
	return e(Label, {
		Text = text,
		Font = Theme.Fonts.Title,
		TextSize = 100,
		TextColor3 = if left > 0 then Theme.Colors.Star else Theme.Colors.Mint,
		Stroke = Theme.Colors.Outline,
		StrokeThickness = 5,
		Size = UDim2.fromOffset(500, 220),
		Position = UDim2.fromScale(0.5, 0.36),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, {
		Pulse = e("UIScale", { Scale = 1.2 + 0.5 * beat }),
	})
end

local function PodiumCard(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local podium = props.State.podium
	if not podium then
		return nil
	end
	local first = podium.Top[1]
	-- Team-Modus: das Siegerteam statt eines Namens; bei Gleichstand kein Sieger
	local team = props.State.mode == "Heist"
	local title = if podium.Draw
		then t("arena.result.draw")
		else t(if podium.Photo then "arena.podium.photo" else "arena.podium.title")
	local name = if podium.Draw or not first
		then nil
		elseif team and first.Team >= 1 then t("arena.hud.team" .. first.Team)
		else first.Name
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 150),
		Position = UDim2.fromScale(0.5, 0.1),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Title = e(Label, {
			Text = title,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1,
			TextColor3 = Theme.Colors.Brass,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 4,
			Size = UDim2.new(1, 0, 0, 60),
		}),
		Name = name and e(Label, {
			Text = name,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H2,
			TextColor3 = if first.Team >= 1 then TEAM_COLORS[first.Team] else Theme.Colors.Star,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.new(1, 0, 0, 44),
			Position = UDim2.fromOffset(0, 66),
		}),
	})
end

---------------------------------------------------------------------------
-- Ergebnis
---------------------------------------------------------------------------

local function detailText(t: (key: string) -> string, mode: string, detail: { [string]: any }): string
	if mode == "Race" then
		return if detail.Time then Format.time(detail.Time) else t("arena.result.dnf")
	elseif mode == "LastStar" then
		return string.format(t(Locale.countKey("arena.result.takedowns", detail.Hits or 0)), detail.Hits or 0)
	end
	return string.format(t("arena.result.heist"), detail.Stars or 0, detail.Hits or 0)
end

local function RankChange(props: { Rank: { [string]: any }, Weight: number })
	local t = useApp.useLocale()
	local rank = props.Rank
	local before, after = rank.Before, rank.After
	local big = rank.Promoted or rank.Placed
	-- Aufstieg: das neue Abzeichen springt groß herein
	local mounted = useMotion.useMounted()
	local pop = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local points = rank.Points or 0
	local def = after.Ranked and Ranks.ById[after.Rank]
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.25,
		Size = UDim2.new(1, 0, 0, 96),
		LayoutOrder = 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
		Rim = big and e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if def then def.Color else Theme.Colors.Star,
			Thickness = 3,
		}),
		Badge = e(RankBadge, {
			Rank = if after.Ranked then after.Rank else nil,
			Division = after.Division,
			Size = 70,
			Position = UDim2.new(0, 16, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Scale = if big
				then pop:map(function(value: number)
					return 0.4 + 0.6 * value + math.sin(value * math.pi) * 0.35
				end)
				else nil,
		}),
		Name = e(Label, {
			Text = if rank.Promoted
				then string.format(t("arena.result.promoted"), standingText(t, after))
				elseif rank.Placed then string.format(t("arena.result.placed"), standingText(t, after))
				elseif rank.Demoted then string.format(t("arena.result.demoted"), standingText(t, after))
				else standingText(t, after),
			Font = Theme.Fonts.Display,
			TextSize = if big then Theme.TextSize.Body else Theme.TextSize.Small,
			TextColor3 = if def then def.Color else Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -230, 0, 30),
			Position = UDim2.fromOffset(104, 16),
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
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -230, 0, 22),
			Position = UDim2.fromOffset(104, 50),
		}),
		Delta = after.Ranked and before.Ranked and e(Label, {
			Text = (if points >= 0 then "+" else "") .. tostring(points),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = if points >= 0 then Theme.Colors.Mint else Theme.Colors.Danger,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 110, 1, 0),
			Position = UDim2.new(1, -18, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

local function ResultCard(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local result = state.result
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if result and mounted then 1 else 0, Theme.Motion.Slide)
	if not result then
		return nil
	end
	local team = state.mode == "Heist"
	local spectator = result.Spectator == true
	local headline = if spectator
		then t(if result.LeftMatch then "arena.result.leftTitle" else "arena.result.spectator")
		elseif team then t(
			if result.Draw
				then "arena.result.draw"
				elseif result.Won then "arena.result.win"
				else "arena.result.loss"
		)
		else string.format(t("arena.result.place"), result.Place, result.Count)

	local rows: { [string]: any } = {}
	for index, entry in result.Standings or {} do
		if index > 8 then
			break
		end
		local own = entry.Id == state.you
		rows[tostring(entry.Id)] = e("Frame", {
			BackgroundColor3 = if own then Theme.Colors.Enamel else Theme.Colors.EnamelDeep,
			BackgroundTransparency = if own then 0.05 else 0.45,
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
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
				Size = UDim2.new(1, -220, 1, 0),
				Position = UDim2.fromOffset(38, 0),
			}),
			Detail = e(Label, {
				Text = detailText(t, state.mode, entry.Detail or {}),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 170, 1, 0),
				Position = UDim2.new(1, -10, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		})
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Backdrop = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = shown:map(function(value: number)
				return 1 - value * 0.45
			end),
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
		}),
		Panel = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(640, 640),
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0.5, (1 - value) * 60)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Fit = e("UIScale", { Scale = 0.96 }),
			Plaque = e(Plaque, { Ornament = true }),
			Content = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -56, 1, -44),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, 8),
				}),
				Title = e(Label, {
					Text = headline,
					Font = Theme.Fonts.Title,
					TextSize = Theme.TextSize.H2,
					TextColor3 = if result.Won then Theme.Colors.Star else Theme.Colors.Brass,
					Size = UDim2.new(1, 0, 0, 44),
					LayoutOrder = 1,
				}),
				Sub = e(Label, {
					Text = t("arena.mode." .. state.mode) .. "  ·  " .. t("arena.map." .. state.map),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.CreamMuted,
					Size = UDim2.new(1, 0, 0, 24),
					LayoutOrder = 2,
				}),
				Rank = if result.Rank
					then e(RankChange, { Rank = result.Rank, Weight = result.Weight or 1 })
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
						Size = UDim2.new(1, 0, 0, 44),
						LayoutOrder = 3,
					}),
				Table = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 8 * 34),
					LayoutOrder = 4,
				}, {
					Layout = e(
						"UIListLayout",
						{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }
					),
					Rows = e(React.Fragment, nil, rows),
				}),
				Rewards = not spectator and e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 36),
					LayoutOrder = 5,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, Theme.Spacing.S),
					}),
					Icon = e(Icon, { Name = "Stardust", Size = UDim2.fromOffset(28, 28), LayoutOrder = 1 }),
					Dust = e(Label, {
						Text = "+" .. tostring(result.Stardust or 0),
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.Body,
						TextColor3 = Theme.Colors.Star,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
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
					Size = UDim2.new(1, 0, 0, 64),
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
						Size = UDim2.fromOffset(210, 56),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 1,
						OnActivated = ArenaController.toLobby,
					}),
					Again = not result.Private and e(Button, {
						Text = t("rift.result.again"),
						Icon = "Restart",
						Variant = "Primary",
						Size = UDim2.fromOffset(210, 56),
						TextSize = Theme.TextSize.Small,
						LayoutOrder = 2,
						AutoSelect = true,
						OnActivated = function()
							ArenaController.requeue()
						end,
					}),
				}),
			}),
		}),
	})
end

local function Menus()
	local state = useArena()
	if not state.active then
		return nil
	end
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Intro = (state.phase == "Waiting" or state.phase == "Intro") and e(IntroCard, { State = state }),
		-- (nach dem "Los!" nicht mehr eingehängt: sonst zählte es die ganze Runde mit)
		Count = (
			state.phase == "Countdown"
			or (state.phase == "Playing" and workspace:GetServerTimeNow() - state.goAt < 1.5)
		) and e(Countdown, { State = state }),
		Podium = state.phase == "Podium" and e(PodiumCard, { State = state }),
		Result = state.phase == "Results" and e(ResultCard, { State = state }),
	})
end

return {
	Hud = Hud,
	Menus = Menus,
}
