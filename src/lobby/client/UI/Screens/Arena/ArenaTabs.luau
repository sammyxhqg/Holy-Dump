--!strict
-- Reiter des Arena-Menüs: Saison (Fortschritt, Belohnungen, Kosmetik anlegen), Rangliste
-- (Galaxie-Top-100 je Modus) und Zeitjagd (Level wählen, Weltrangliste, gegen Geister laufen).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local BadgeCore = require(Shared.Gameplay.BadgeCore)
local Locale = require(Shared.Locale)
local Config = require(Shared.Config.Arena)
local Format = require(Shared.Util.Format)
local Levels = require(Shared.Config.Levels)
local Ranks = require(Shared.Config.Ranks)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Label = require(Shared.UI.Components.Label)
local RankBadge = require(Shared.UI.Components.RankBadge)
local useApp = require(Shared.UI.Hooks.useApp)

local ArenaController = require(script.Parent.Parent.Parent.Parent.Controllers.ArenaController)

local e = React.createElement

local ROW = 46

local function scroll(count: number, children: any, rowHeight: number?)
	return e("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -16, 1, -16),
		Position = UDim2.fromOffset(8, 8),
		CanvasSize = UDim2.fromOffset(0, count * ((rowHeight or ROW) + 6)),
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.Brass,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, {
		Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }),
		Rows = e(React.Fragment, nil, children),
	})
end

---------------------------------------------------------------------------
-- Saison
---------------------------------------------------------------------------

-- Was man an Kosmetik einer Art besitzt (samt "nichts")
local function owned(
	state: ArenaController.State,
	slot: string,
	t: (key: string) -> string
): { { Id: string, Name: string } }
	local list = { { Id = "", Name = t("arena.cosmetic.none") } }
	if slot == "Badge" then
		-- Abzeichen über dem Kopf (BadgeCore): auch der Arena-Rang und – falls gerade
		-- getragen – ein Erfolg (ausgesucht wird der im Logbuch)
		table.insert(list, { Id = BadgeCore.Rank, Name = t("badge.rank") })
		local current = state.selected.Badge or ""
		local achievement = BadgeCore.achievementOf(current)
		if achievement then
			table.insert(list, { Id = current, Name = t("achievement." .. achievement) })
		end
	end
	for _, cosmetic in Seasons.Cosmetics do
		if cosmetic.Kind == slot and state.unlocked[cosmetic.Id] then
			table.insert(list, { Id = cosmetic.Id, Name = t(cosmetic.NameKey) })
		end
	end
	if slot == "Title" then
		for id in state.titles do
			table.insert(list, { Id = id, Name = t("title.name." .. id) })
		end
	end
	return list
end

local function CosmeticRow(props: { State: ArenaController.State, Slot: string, LayoutOrder: number })
	local t = useApp.useLocale()
	local options = owned(props.State, props.Slot, t)
	local current = props.State.selected[props.Slot] or ""
	local index = 1
	for position, option in options do
		if option.Id == current then
			index = position
		end
	end
	local function step(delta: number)
		local nextIndex = (index - 1 + delta) % #options + 1
		ArenaController.select(props.Slot, options[nextIndex].Id)
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
		Name = e(Common.Text, {
			Text = t("arena.cosmetic." .. props.Slot),
			Color = Theme.Colors.CreamMuted,
			TextSize = Theme.TextSize.Tiny + 1,
			Left = true,
			Size = UDim2.fromOffset(92, 38),
			LayoutOrder = 1,
		}),
		Less = e(Common.Chip, {
			Text = "<",
			Active = false,
			Width = 36,
			LayoutOrder = 2,
			OnActivated = function()
				step(-1)
			end,
		}),
		Value = e(Label, {
			Text = options[index].Name,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if #options > 1 then Theme.Colors.Cream else Theme.Colors.TextMuted,
			Wrapped = true,
			Size = UDim2.fromOffset(150, 38),
			LayoutOrder = 3,
		}),
		More = e(Common.Chip, {
			Text = ">",
			Active = false,
			Width = 36,
			LayoutOrder = 4,
			OnActivated = function()
				step(1)
			end,
		}),
	})
end

local function SeasonTab(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local season = state.season

	-- höchster Rang dieser Saison über alle Modi
	local bestPoints, bestRanked = 0, false
	for _, info in state.modes do
		local standing = info.Standing
		if standing and standing.Ranked then
			bestRanked = true
			bestPoints = math.max(bestPoints, info.Peak or 0, standing.Points or 0)
		end
	end
	local reached = 0
	if bestRanked then
		local steps = bestPoints // Ranks.DivisionPoints
		local index = 0
		for position, rank in Ranks.List do
			if rank.Divisions == 0 or steps < index + rank.Divisions then
				reached = position
				break
			end
			index += rank.Divisions
		end
	end

	local rows: { [string]: any } = {}
	for position, entry in (season and season.Rewards) or {} do
		local rank = Ranks.ById[entry.Rank]
		local names = {}
		for _, item in entry.Items do
			local cosmetic = Seasons.CosmeticById[item.Id]
			table.insert(names, (if item.Owned then "[x] " else "") .. t(cosmetic.NameKey))
		end
		local got = position <= reached
		rows[entry.Rank] = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			BackgroundTransparency = if got then 0.1 else 0.5,
			Size = UDim2.new(1, 0, 0, 66),
			LayoutOrder = position,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
			Rim = got and e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = rank.Color,
				Thickness = 2,
			}),
			Badge = e(RankBadge, {
				Rank = entry.Rank,
				Division = 0,
				Season = season and season.Number,
				Size = 46,
				Position = UDim2.new(0, 12, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			Name = e(Label, {
				Text = t(rank.NameKey),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = rank.Color,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(150, 26),
				Position = UDim2.fromOffset(70, 8),
			}),
			State = e(Label, {
				Text = t(if got then "arena.season.reached" else "arena.season.open"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = if got then Theme.Colors.Mint else Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(150, 20),
				Position = UDim2.fromOffset(70, 36),
			}),
			Items = e(Label, {
				Text = table.concat(names, "  ·  "),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, -240, 1, -8),
				Position = UDim2.fromOffset(228, 4),
			}),
		})
	end

	local cosmetics: { [string]: any } = {}
	for index, slot in Seasons.Slots do
		cosmetics[slot] = e(CosmeticRow, { State = state, Slot = slot, LayoutOrder = index })
	end

	local days = if season
		then math.ceil(math.max(0, season.Left - (workspace:GetServerTimeNow() - state.seasonAt)) / 86400)
		else 0
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Head = e(Label, {
			Text = if season
				then string.format(
					t(
						if season.Active
							then Locale.countKey("arena.season.head", days)
							else "arena.season.over"
					),
					season.Number,
					days
				)
				else t("arena.season.none"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 30),
		}),
		Sub = e(Common.Text, {
			Text = t("arena.season.sub"),
			Color = Theme.Colors.CreamMuted,
			TextSize = Theme.TextSize.Tiny + 1,
			Left = true,
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromOffset(0, 30),
		}),
		Rewards = e(Common.Well, {
			Size = UDim2.new(0.6, -8, 1, -62),
			Position = UDim2.fromOffset(0, 62),
			Color = Theme.Colors.Brass,
		}, { List = scroll(5, rows, 66) }),
		Wear = e(Common.Well, {
			Size = UDim2.new(0.4, -8, 1, -62),
			Position = UDim2.new(1, 0, 0, 62),
			AnchorPoint = Vector2.new(1, 0),
			Color = Theme.Colors.Pink,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 14),
				PaddingRight = UDim.new(0, 14),
				PaddingTop = UDim.new(0, 12),
			}),
			-- (acht Arten seit Phase 8 – Spur und Pip kamen dazu: eng gesetzt, damit alle passen)
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
			Title = e(Common.Text, {
				Text = t("arena.cosmetic.title"),
				Font = Theme.Fonts.Display,
				Color = Theme.Colors.Pink,
				Left = true,
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = 0,
			}),
			Rows = e(React.Fragment, nil, cosmetics),
		}),
	})
end

---------------------------------------------------------------------------
-- Ranglisten
---------------------------------------------------------------------------

local function BoardRows(props: {
	Board: ArenaController.Board?,
	Loading: boolean,
	Value: (value: number) -> string,
	Empty: string,
	OnGhost: ((userId: number) -> ())?,
})
	local t = useApp.useLocale()
	local board = props.Board
	if not board or props.Loading then
		return e(Common.Text, {
			Text = t("rift.menu.loading"),
			Color = Theme.Colors.CreamMuted,
			Size = UDim2.fromScale(1, 1),
		})
	end
	if #board.Entries == 0 then
		return e(Common.Text, {
			Text = t(props.Empty),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -40, 1, 0),
			Position = UDim2.fromOffset(20, 0),
		})
	end
	local rows: { [string]: any } = {}
	for rank, entry in board.Entries do
		local own = board.OwnRank == rank
		rows[tostring(entry.UserId)] = e("Frame", {
			BackgroundColor3 = if own then Theme.Colors.Enamel else Theme.Colors.EnamelDeep,
			BackgroundTransparency = if own then 0 else 0.4,
			Size = UDim2.new(1, 0, 0, ROW),
			LayoutOrder = rank,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
			Place = e(Label, {
				Text = tostring(rank),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = if rank <= 3 then Theme.Colors.Star else Theme.Colors.CreamMuted,
				Size = UDim2.new(0, 44, 1, 0),
			}),
			Avatar = e(Avatar, {
				UserId = entry.UserId,
				Size = 34,
				Position = UDim2.new(0, 48, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			Name = e(Label, {
				Text = entry.Name,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -330, 1, 0),
				Position = UDim2.fromOffset(92, 0),
			}),
			Value = e(Label, {
				Text = props.Value(entry.Value),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 110, 1, 0),
				Position = UDim2.new(1, if props.OnGhost then -128 else -14, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
			Ghost = props.OnGhost and e(Button, {
				Text = t("arena.trial.ghost"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.fromOffset(112, 36),
				Position = UDim2.new(1, -8, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				OnActivated = function()
					(props.OnGhost :: any)(entry.UserId)
				end,
			}),
		})
	end
	return scroll(#board.Entries, rows)
end

local function BoardTab(props: { State: ArenaController.State, Visible: boolean })
	local t = useApp.useLocale()
	local mode, setMode = React.useState(Ranks.Modes[1])
	local board = props.State.board

	React.useEffect(function()
		if props.Visible then
			ArenaController.requestBoard("Top", mode)
		end
	end, { props.Visible, mode } :: { any })

	local chips: { [string]: any } = {}
	for index, id in Ranks.Modes do
		chips[id] = e(Common.Chip, {
			Text = t("arena.mode." .. id),
			Active = id == mode,
			Color = Theme.Colors.Violet,
			Width = 156,
			LayoutOrder = index,
			OnActivated = function()
				setMode(id)
			end,
		})
	end
	local fitting = board ~= nil and board.Kind == "Top" and board.Key == mode
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Modes = e("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40) }, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Chips = e(React.Fragment, nil, chips),
			Note = e(Common.Text, {
				Text = t("arena.board.note"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Left = true,
				Wrapped = true,
				Size = UDim2.fromOffset(230, 40),
				LayoutOrder = 10,
			}),
		}),
		List = e(Common.Well, {
			Size = UDim2.new(1, 0, 1, -50),
			Position = UDim2.fromOffset(0, 50),
			Color = Theme.Colors.Violet,
		}, {
			Rows = e(BoardRows, {
				Board = if fitting then board else nil,
				Loading = props.State.boardLoading or not fitting,
				Value = function(value: number)
					return string.format(t("arena.rank.points"), value)
				end,
				Empty = "arena.board.empty",
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Zeitjagd
---------------------------------------------------------------------------

local function TrialTab(props: { State: ArenaController.State, Visible: boolean })
	local t = useApp.useLocale()
	local levels = React.useMemo(function()
		local list = {}
		for _, def in Levels.List do
			if def.Kind == "Level" and not Levels.isEventWorld(def.World) then
				table.insert(list, def)
			end
		end
		return list
	end, {})
	local levelId, setLevel = React.useState(if levels[1] then levels[1].Id else "")
	local board = props.State.board
	local busy = props.State.queue ~= nil or props.State.found ~= nil

	React.useEffect(function()
		if props.Visible and levelId ~= "" then
			ArenaController.requestBoard("Trial", levelId)
		end
	end, { props.Visible, levelId } :: { any })

	local rows: { [string]: any } = {}
	for index, def in levels do
		local best = props.State.trials[def.Id]
		local active = def.Id == levelId
		rows[def.Id] = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = if active then Theme.Colors.Enamel else Theme.Colors.EnamelDeep,
			BackgroundTransparency = if active then 0 else 0.4,
			Size = UDim2.new(1, 0, 0, ROW),
			LayoutOrder = index,
			[React.Event.Activated] = function()
				setLevel(def.Id)
			end,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
			Rim = active and e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = Theme.Colors.Cyan,
				Thickness = 2,
			}),
			Name = e(Label, {
				Text = def.Id .. "  " .. t(def.NameKey),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -110, 1, 0),
				Position = UDim2.fromOffset(14, 0),
			}),
			Best = e(Label, {
				Text = if best then Format.time(best) else "–",
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = if best then Theme.Colors.Star else Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 90, 1, 0),
				Position = UDim2.new(1, -12, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		})
	end

	local fitting = board ~= nil and board.Kind == "Trial" and board.Key == levelId
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Levels = e(Common.Well, { Size = UDim2.new(0, 330, 1, 0), Color = Theme.Colors.Cyan }, {
			List = scroll(#levels, rows),
		}),
		Right = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -346, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Hint = e(Common.Text, {
				Text = t("arena.trial.hint"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, -350, 0, 56),
			}),
			Go = e(Button, {
				Text = t("arena.trial.start"),
				Icon = "Timer",
				Variant = "Primary",
				Size = UDim2.fromOffset(336, 56),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
				Disabled = busy or levelId == "",
				OnActivated = function()
					ArenaController.startTrial(levelId, nil)
				end,
			}),
			Board = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, -66),
				Position = UDim2.fromOffset(0, 66),
				Color = Theme.Colors.Cyan,
			}, {
				Rows = e(BoardRows, {
					Board = if fitting then board else nil,
					Loading = props.State.boardLoading or not fitting,
					Value = function(value: number)
						return Format.time(value / 1000)
					end,
					Empty = "arena.trial.empty",
					OnGhost = if busy
						then nil
						else function(userId: number)
							ArenaController.startTrial(levelId, userId)
						end,
				}),
			}),
		}),
	})
end

-- (Config wird für spätere Reiter gebraucht: Anzahl der Geister-Plätze steht im Hinweistext)
local _ = Config

return {
	Season = SeasonTab,
	Board = BoardTab,
	Trial = TrialTab,
}
