--!strict
-- Arena-Menü am Arena-Tor: Modus wählen und anstellen (gewertet oder ungewertet), eigener
-- Rang und Saison-Fortschritt, Belohnungen der Saison, Ranglisten, Zeitjagd und private
-- Runden. Dieses Modul hält die Reiter zusammen und zeigt "Spielen" und "Privat";
-- die übrigen Reiter stehen in ArenaTabs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Arena)
local Format = require(Shared.Util.Format)
local Ranks = require(Shared.Config.Ranks)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local RankBadge = require(Shared.UI.Components.RankBadge)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local ArenaController = require(script.Parent.Parent.Parent.Parent.Controllers.ArenaController)
local ArenaTabs = require(script.Parent.ArenaTabs)

local e = React.createElement

local TABS = { "Play", "Season", "Board", "Trial", "Private" }
local ROMAN = { "I", "II", "III" }

-- Sekunden seit einem Zeitpunkt der Serverzeit, jede Sekunde neu
local function useElapsed(since: number?): number
	local value, setValue = React.useState(0)
	React.useEffect(function()
		if not since then
			return
		end
		local function update()
			setValue(math.max(0, math.floor(workspace:GetServerTimeNow() - since)))
		end
		update()
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.5 then
				elapsed = 0
				update()
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { since })
	return value
end

-- Text zum Rang: "Komet II" oder "Platzierungsspiele 2 / 5"
local function standingText(t: (key: string) -> string, info: { [string]: any }?): string
	local standing = info and info.Standing
	if not standing then
		return t("arena.rank.none")
	end
	if not standing.Ranked then
		return string.format(t("arena.rank.placement"), info.Placed or 0, info.Need or Ranks.Placement)
	end
	local name = t("rank." .. standing.Rank)
	return if standing.Division > 0 then `{name} {ROMAN[standing.Division]}` else name
end

local function ModeCard(props: {
	Mode: Config.ModeDef,
	Active: boolean,
	Info: { [string]: any }?,
	LayoutOrder: number,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local standing = props.Info and props.Info.Standing
	local accent = (Theme.Colors :: any)[props.Mode.Accent] or Theme.Colors.Brass
	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if props.Active then Theme.Colors.Enamel else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Active then 0 else 0.25,
		Size = UDim2.new(1, 0, 0, 92),
		LayoutOrder = props.LayoutOrder,
		[React.Event.Activated] = props.OnActivated,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = accent,
			Thickness = if props.Active then 3 else 1.5,
			Transparency = if props.Active then 0 else 0.5,
		}),
		Icon = e(Icon, {
			Name = props.Mode.Icon,
			Color = accent,
			Tint = true,
			Size = UDim2.fromOffset(46, 46),
			Position = UDim2.new(0, 16, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Name = e(Label, {
			Text = t(props.Mode.NameKey),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -150, 0, 30),
			Position = UDim2.fromOffset(76, 16),
		}),
		Rank = e(Label, {
			Text = standingText(t, props.Info),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -150, 0, 24),
			Position = UDim2.fromOffset(76, 48),
		}),
		Badge = e(RankBadge, {
			Rank = if standing and standing.Ranked then standing.Rank else nil,
			Division = standing and standing.Division,
			Size = 50,
			Position = UDim2.new(1, -14, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
		}),
	})
end

local function PlayTab(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local state = props.State
	local modeId, setMode = React.useState(Config.Modes[1].Id)
	local ranked, setRanked = React.useState(true)
	local mode = Config.ModeById[modeId]
	local info = state.modes[modeId]
	local standing = info and info.Standing
	local queue = state.queue
	local waited = useElapsed(queue and queue.Since)
	local now = workspace:GetServerTimeNow()
	local accent = (Theme.Colors :: any)[mode.Accent] or Theme.Colors.Brass

	local cards: { [string]: any } = {}
	for index, def in Config.Modes do
		cards[def.Id] = e(ModeCard, {
			Mode = def,
			Active = def.Id == modeId,
			Info = state.modes[def.Id],
			LayoutOrder = index,
			OnActivated = function()
				setMode(def.Id)
			end,
		})
	end

	-- Warum gerade nicht gewertet gespielt werden kann
	local blocked: string? = nil
	if not state.open then
		blocked = t("arena.error.closed")
	elseif ranked and not state.ranked then
		blocked = if state.rankedReason == "Leaver"
			then string.format(t("arena.play.leaver"), Format.clock(math.max(0, state.leaverUntil - now)))
			else t("arena.error.season")
	end

	local progress = if standing and standing.Ranked then standing.Progress else 0
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		List = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 330, 1, 0),
		}, {
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10) }),
			Cards = e(React.Fragment, nil, cards),
			Stats = e(Common.Text, {
				Text = string.format(
					t("arena.play.stats"),
					state.stats.Matches or 0,
					state.stats.Wins or 0,
					state.stats.Takedowns or 0
				),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 44),
				LayoutOrder = 10,
			}),
		}),
		Detail = e(Common.Well, {
			Size = UDim2.new(1, -346, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = accent,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 22),
				PaddingRight = UDim.new(0, 22),
				PaddingTop = UDim.new(0, 16),
				PaddingBottom = UDim.new(0, 16),
			}),
			Name = e(Label, {
				Text = t(mode.NameKey),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -110, 0, 36),
			}),
			Info = e(Label, {
				Text = string.format(
					t("arena.play.info"),
					mode.Players,
					math.floor(mode.Time / 60),
					#mode.Maps
				),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -110, 0, 22),
				Position = UDim2.fromOffset(0, 38),
			}),
			Badge = e(RankBadge, {
				Rank = if standing and standing.Ranked then standing.Rank else nil,
				Division = standing and standing.Division,
				Size = 84,
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
			Desc = e(Label, {
				Text = t(mode.DescKey),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				YAlignment = Enum.TextYAlignment.Top,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 96),
				Position = UDim2.fromOffset(0, 104),
			}),
			RankLine = e(Label, {
				Text = standingText(t, info) .. (if standing and standing.Ranked
					then "  ·  " .. string.format(t("arena.rank.points"), standing.Points)
					else ""),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, 26),
				Position = UDim2.fromOffset(0, 206),
			}),
			-- Fortschritt bis zur nächsten Stufe
			Bar = e("Frame", {
				BackgroundColor3 = Theme.Colors.NightDeep,
				Size = UDim2.new(1, 0, 0, 14),
				Position = UDim2.fromOffset(0, 238),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Fill = e("Frame", {
					BackgroundColor3 = accent,
					BorderSizePixel = 0,
					Size = UDim2.fromScale(math.clamp(progress, 0.02, 1), 1),
				}, { Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }) }),
			}),
			Kind = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 40),
				Position = UDim2.fromOffset(0, 270),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 8),
				}),
				Ranked = e(Common.Chip, {
					Text = t("arena.play.ranked"),
					Active = ranked,
					Color = accent,
					Width = 170,
					LayoutOrder = 1,
					OnActivated = function()
						setRanked(true)
					end,
				}),
				Casual = e(Common.Chip, {
					Text = t("arena.play.casual"),
					Active = not ranked,
					Color = accent,
					Width = 170,
					LayoutOrder = 2,
					OnActivated = function()
						setRanked(false)
					end,
				}),
			}),
			Note = e(Label, {
				Text = if blocked
					then blocked
					elseif queue then string.format(
						t(if waited >= queue.FillAfter then "arena.queue.bots" else "arena.queue.searching"),
						t("arena.mode." .. queue.Mode),
						Format.clock(waited)
					)
					else t(if ranked then "arena.play.rankedNote" else "arena.play.casualNote"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = if blocked then Theme.Colors.Danger else Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, -250, 0, 62),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
			}),
			Go = e(Button, {
				Text = t(if queue then "arena.queue.leave" else "arena.queue.join"),
				Icon = if queue then "Close" else "Arena",
				Variant = if queue then "Secondary" else "Primary",
				Size = UDim2.fromOffset(236, 62),
				Position = UDim2.fromScale(1, 1),
				AnchorPoint = Vector2.new(1, 1),
				Disabled = (blocked ~= nil and not queue) or state.found ~= nil,
				AutoSelect = true,
				OnActivated = function()
					if queue then
						ArenaController.leave()
					else
						ArenaController.join(modeId, ranked)
					end
				end,
			}),
		}),
	})
end

local function PrivateTab(props: { State: ArenaController.State })
	local t = useApp.useLocale()
	local modeId, setMode = React.useState(Config.Modes[1].Id)
	local mode = Config.ModeById[modeId]
	local mapId, setMap = React.useState(mode.Maps[1])
	local bots, setBots = React.useState(0)
	local code, setCode = React.useState("")
	local map = if table.find(mode.Maps, mapId) then mapId else mode.Maps[1]
	local busy = props.State.queue ~= nil or props.State.found ~= nil

	local modes: { [string]: any } = {}
	for index, def in Config.Modes do
		modes[def.Id] = e(Common.Chip, {
			Text = t(def.NameKey),
			Active = def.Id == modeId,
			Color = Theme.Colors.Coral,
			LayoutOrder = index,
			OnActivated = function()
				setMode(def.Id)
				setMap(def.Maps[1])
			end,
		})
	end
	local maps: { [string]: any } = {}
	for index, id in mode.Maps do
		maps[id] = e(Common.Chip, {
			Text = t("arena.map." .. id),
			Active = id == map,
			Color = Theme.Colors.Cyan,
			LayoutOrder = index,
			OnActivated = function()
				setMap(id)
			end,
		})
	end

	local function row(children: { [string]: any }, y: number)
		return e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
			Position = UDim2.fromOffset(0, y),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Items = e(React.Fragment, nil, children),
		})
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Create = e(Common.Well, { Size = UDim2.new(0.58, -8, 1, 0), Color = Theme.Colors.Coral }, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 20),
				PaddingRight = UDim.new(0, 20),
				PaddingTop = UDim.new(0, 16),
				PaddingBottom = UDim.new(0, 16),
			}),
			Title = e(Common.Text, {
				Text = t("arena.private.create"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				Color = Theme.Colors.Coral,
				Left = true,
				Size = UDim2.new(1, 0, 0, 30),
			}),
			Hint = e(Common.Text, {
				Text = t("arena.private.hint"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 44),
				Position = UDim2.fromOffset(0, 34),
			}),
			Modes = row(modes, 90),
			Maps = row(maps, 140),
			Bots = row({
				Label = e(Common.Text, {
					Text = string.format(t("arena.private.bots"), bots),
					Left = true,
					Size = UDim2.fromOffset(190, 36),
					LayoutOrder = 1,
				}),
				Less = e(Common.Chip, {
					Text = "–",
					Active = false,
					Width = 48,
					LayoutOrder = 2,
					OnActivated = function()
						setBots(math.max(0, bots - 1))
					end,
				}),
				More = e(Common.Chip, {
					Text = "+",
					Active = false,
					Width = 48,
					LayoutOrder = 3,
					OnActivated = function()
						setBots(math.min(mode.Players - 1, bots + 1))
					end,
				}),
			}, 190),
			Go = e(Button, {
				Text = t("arena.private.start"),
				Icon = "Arena",
				Variant = "Primary",
				Size = UDim2.fromOffset(260, 60),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
				Disabled = busy or not props.State.open,
				OnActivated = function()
					ArenaController.createPrivate(modeId, map, bots)
				end,
			}),
		}),
		Join = e(Common.Well, {
			Size = UDim2.new(0.42, -8, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = Theme.Colors.Cyan,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 20),
				PaddingRight = UDim.new(0, 20),
				PaddingTop = UDim.new(0, 16),
				PaddingBottom = UDim.new(0, 16),
			}),
			Title = e(Common.Text, {
				Text = t("arena.private.join"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				Color = Theme.Colors.Cyan,
				Left = true,
				Size = UDim2.new(1, 0, 0, 30),
			}),
			Hint = e(Common.Text, {
				Text = t("arena.private.joinHint"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 44),
				Position = UDim2.fromOffset(0, 34),
			}),
			Box = e("TextBox", {
				Text = code,
				PlaceholderText = t("arena.private.code"),
				PlaceholderColor3 = Theme.Colors.TextMuted,
				ClearTextOnFocus = false,
				BackgroundColor3 = Theme.Colors.NightDeep,
				TextColor3 = Theme.Colors.Cream,
				FontFace = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				Size = UDim2.new(1, 0, 0, 62),
				Position = UDim2.fromOffset(0, 96),
				[React.Change.Text] = function(box: TextBox)
					local clean = string.upper(string.gsub(box.Text, "[^%w]", ""))
					clean = string.sub(clean, 1, Config.Private.CodeLength)
					if clean ~= box.Text then
						box.Text = clean
					end
					setCode(clean)
				end,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
				Rim = e("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = Theme.Colors.Cyan,
					Thickness = 2,
				}),
			}),
			Go = e(Button, {
				Text = t("arena.private.enter"),
				Variant = "Primary",
				Size = UDim2.fromOffset(220, 60),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
				Disabled = busy or #code ~= Config.Private.CodeLength,
				OnActivated = function()
					ArenaController.joinPrivate(code)
				end,
			}),
		}),
	})
end

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function ArenaMenu(props: Props)
	local t = useApp.useLocale()
	local state: ArenaController.State = useStore(ArenaController.Store, function(current)
		return current
	end)
	local tab, setTab = React.useState("Play")

	React.useEffect(function()
		if props.Visible then
			ArenaController.refresh()
		end
	end, { props.Visible })

	local chips: { [string]: any } = {}
	for index, id in TABS do
		chips[id] = e(Common.Chip, {
			Text = t("arena.tab." .. id),
			Active = tab == id,
			Color = Theme.Colors.Coral,
			Width = 160,
			LayoutOrder = index,
			OnActivated = function()
				setTab(id)
			end,
		})
	end

	local body: any
	if not state.loaded then
		body = e(Common.Text, {
			Text = t("rift.menu.loading"),
			Color = Theme.Colors.CreamMuted,
			Size = UDim2.fromScale(1, 1),
		})
	elseif tab == "Play" then
		body = e(PlayTab, { State = state })
	elseif tab == "Season" then
		body = e(ArenaTabs.Season, { State = state })
	elseif tab == "Board" then
		body = e(ArenaTabs.Board, { State = state, Visible = props.Visible })
	elseif tab == "Trial" then
		body = e(ArenaTabs.Trial, { State = state, Visible = props.Visible })
	else
		body = e(PrivateTab, { State = state })
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("area.arena.name"),
		Accent = Theme.Colors.Coral,
		Width = 940,
		Height = 620,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Tabs = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Chips = e(React.Fragment, nil, chips),
		}),
		Body = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -52),
			Position = UDim2.fromOffset(0, 52),
		}, {
			Content = body,
		}),
	})
end

return ArenaMenu
