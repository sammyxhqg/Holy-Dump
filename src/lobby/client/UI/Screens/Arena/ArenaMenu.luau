--!strict
-- Arena-Menü am Arena-Tor: Modus wählen (vier Karten mit laufender Vorschau, ModePreviews)
-- und anstellen (gewertet oder ungewertet), eigener Rang je Modus, Belohnungen der Saison,
-- Ranglisten, Zeitjagd und private Runden. Dieses Modul hält die Reiter zusammen und zeigt "Spielen" und "Privat";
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
local AudioController = require(Shared.Client.Controllers.AudioController)
local Pressable = require(Shared.UI.Components.Pressable)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local ArenaController = require(script.Parent.Parent.Parent.Parent.Controllers.ArenaController)
local ArenaTabs = require(script.Parent.ArenaTabs)
local ModePreviews = require(script.Parent.ModePreviews)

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

-- Karte eines Modus: laufende Vorschau, Name, eigener Rang im Modus
local function ModeCard(props: {
	Mode: Config.ModeDef,
	Active: boolean,
	Info: { [string]: any }?,
	LayoutOrder: number,
	Clock: any,
	Calm: boolean,
	Queued: boolean,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local standing = props.Info and props.Info.Standing
	local accent = (Theme.Colors :: any)[props.Mode.Accent] or Theme.Colors.Brass
	local accent2 = (Theme.Colors :: any)[props.Mode.Accent2] or accent
	local hover, setHover = React.useState(false)
	local lift =
		useMotion.useAnimatedValue(if props.Active then 1 elseif hover then 0.5 else 0, Theme.Motion.Pop)
	local Preview = ModePreviews[props.Mode.Id]
	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(0.25, -9, 1, 0),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		[React.Event.Activated] = props.OnActivated,
		[React.Event.MouseEnter] = function()
			setHover(true)
		end,
		[React.Event.MouseLeave] = function()
			setHover(false)
		end,
		[React.Event.SelectionGained] = function()
			setHover(true)
		end,
		[React.Event.SelectionLost] = function()
			setHover(false)
		end,
	}, {
		Scale = e("UIScale", {
			Scale = lift:map(function(value: number)
				return 0.96 + 0.06 * value
			end),
		}),
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 18) }),
		Fill = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(
				(if props.Active then accent else Theme.Colors.EnamelLight):Lerp(
					Theme.Colors.EnamelDeep,
					0.55
				),
				Theme.Colors.EnamelDeep
			),
		}),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if props.Active then accent elseif hover then accent2 else Theme.Colors.Brass,
			Thickness = if props.Active then 3.5 else 1.5,
			Transparency = if props.Active or hover then 0 else 0.45,
		}),
		Pad = e("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}),
		Preview = Preview and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, ModePreviews.Size.Y),
		}, {
			Art = e(Preview, { Clock = props.Clock, Calm = props.Calm, Accent = accent }),
		}),
		Name = e(Label, {
			Text = t(props.Mode.NameKey),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 2,
			TextColor3 = if props.Active then Theme.Colors.StarWhite else Theme.Colors.Cream,
			Size = UDim2.new(1, 0, 0, 28),
			Position = UDim2.fromOffset(0, ModePreviews.Size.Y + 8),
		}),
		Kind = e(Label, {
			Text = t(if props.Mode.TeamSize > 0 then "arena.play.teams" else "arena.play.ffa"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = accent,
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.fromOffset(0, ModePreviews.Size.Y + 36),
		}),
		Badge = e(RankBadge, {
			Rank = if standing and standing.Ranked then standing.Rank else nil,
			Division = standing and standing.Division,
			Size = 30,
			Position = UDim2.new(0, 6, 1, -8),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Rank = e(Label, {
			Text = standingText(t, props.Info),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -46, 0, 34),
			Position = UDim2.new(0, 42, 1, -8),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Queued = props.Queued and e("Frame", {
			BackgroundColor3 = accent,
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(1, -4, 0, -4),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 4,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Spin = e(Icon, {
				Name = "Timer",
				Color = Theme.Colors.TextDark,
				Tint = true,
				Size = UDim2.fromScale(0.75, 0.75),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Rotation = props.Clock:map(function(time: number)
					return if props.Calm then 0 else time * 120
				end),
				ZIndex = 5,
			}),
		}),
	})
end

local function PlayTab(props: { State: ArenaController.State, Visible: boolean })
	local t = useApp.useLocale()
	local state = props.State
	local calm = useApp.useSetting("ReduceMotion") == true
	local clock = useMotion.useClock(props.Visible)
	local modeId, setMode = React.useState(Config.Modes[1].Id)
	local ranked, setRanked = React.useState(true)
	local mode = Config.ModeById[modeId] or Config.Modes[1]
	local info = state.modes[mode.Id]
	local standing = info and info.Standing
	local queue = state.queue
	local waited = useElapsed(queue and queue.Since)
	local now = workspace:GetServerTimeNow()
	local accent = (Theme.Colors :: any)[mode.Accent] or Theme.Colors.Brass
	local accent2 = (Theme.Colors :: any)[mode.Accent2] or accent

	local cards: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 12),
		}),
	}
	for index, def in Config.Modes do
		cards[def.Id] = e(ModeCard, {
			Mode = def,
			Active = def.Id == mode.Id,
			Info = state.modes[def.Id],
			LayoutOrder = index,
			Clock = clock,
			Calm = calm,
			Queued = queue ~= nil and queue.Mode == def.Id,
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
	local fill = useMotion.useAnimatedValue(progress, Theme.Motion.Slide)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Cards = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 244),
		}, cards),
		Detail = e(Common.Well, {
			Size = UDim2.new(1, 0, 1, -256),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
			Color = accent,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 20),
				PaddingRight = UDim.new(0, 20),
				PaddingTop = UDim.new(0, 12),
				PaddingBottom = UDim.new(0, 12),
			}),
			Name = e(Label, {
				Text = t(mode.NameKey),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H3,
				TextColor3 = accent,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.55, 0, 0, 32),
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
				Size = UDim2.new(0.55, 0, 0, 20),
				Position = UDim2.fromOffset(0, 32),
			}),
			Desc = e(Label, {
				Text = t(mode.DescKey),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				YAlignment = Enum.TextYAlignment.Top,
				Wrapped = true,
				Size = UDim2.new(0.55, -10, 1, -60),
				Position = UDim2.fromOffset(0, 58),
			}),
			Right = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(0.45, 1),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}, {
				Badge = e(RankBadge, {
					Rank = if standing and standing.Ranked then standing.Rank else nil,
					Division = standing and standing.Division,
					Size = 50,
				}),
				RankLine = e(Label, {
					Text = standingText(t, info) .. (if standing and standing.Ranked
						then "  ·  " .. string.format(t("arena.rank.points"), standing.Points)
						else ""),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.BrassLight,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -62, 0, 24),
					Position = UDim2.fromOffset(62, 4),
				}),
				-- Fortschritt bis zur nächsten Stufe
				Bar = e("Frame", {
					BackgroundColor3 = Theme.Colors.NightDeep,
					Size = UDim2.new(1, -62, 0, 12),
					Position = UDim2.fromOffset(62, 34),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Fill = e("Frame", {
						BackgroundColor3 = Color3.new(1, 1, 1),
						BorderSizePixel = 0,
						Size = fill:map(function(value: number)
							return UDim2.fromScale(math.clamp(value, 0.02, 1), 1)
						end),
					}, {
						Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
						Shade = e("UIGradient", { Color = ColorSequence.new(accent, accent2) }),
					}),
				}),
				Kind = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 40),
					Position = UDim2.fromOffset(0, 62),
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
						Width = 150,
						LayoutOrder = 1,
						OnActivated = function()
							setRanked(true)
						end,
					}),
					Casual = e(Common.Chip, {
						Text = t("arena.play.casual"),
						Active = not ranked,
						Color = accent,
						Width = 150,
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
							t(
								if waited >= queue.FillAfter
									then "arena.queue.bots"
									else "arena.queue.searching"
							),
							t("arena.mode." .. queue.Mode),
							Format.clock(waited)
						)
						else t(if ranked then "arena.play.rankedNote" else "arena.play.casualNote"),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = if blocked then Theme.Colors.Danger else Theme.Colors.CreamMuted,
					XAlignment = Enum.TextXAlignment.Left,
					YAlignment = Enum.TextYAlignment.Top,
					Wrapped = true,
					Size = UDim2.new(1, -210, 0, 56),
					Position = UDim2.fromScale(0, 1),
					AnchorPoint = Vector2.new(0, 1),
				}),
				Go = e(Button, {
					Text = t(if queue then "arena.queue.leave" else "arena.queue.join"),
					Icon = if queue then "Close" else "Arena",
					Variant = if queue then "Secondary" else "Primary",
					Size = UDim2.fromOffset(200, 56),
					Position = UDim2.fromScale(1, 1),
					AnchorPoint = Vector2.new(1, 1),
					Disabled = (blocked ~= nil and not queue) or state.found ~= nil,
					AutoSelect = true,
					OnActivated = function()
						if queue then
							ArenaController.leave()
						else
							ArenaController.join(mode.Id, ranked)
						end
					end,
				}),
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
			Color = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Coral,
			Width = 228,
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

	local function row(children: { [string]: any }, y: number, height: number?)
		return e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, height or 40),
			Position = UDim2.fromOffset(0, y),
		}, {
			-- (vier Modi: zwei Spalten)
			Layout = if height
				then e("UIGridLayout", {
					CellSize = UDim2.fromOffset(228, 38),
					CellPadding = UDim2.fromOffset(8, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				})
				else e("UIListLayout", {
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
			Modes = row(modes, 84, 84),
			Maps = row(maps, 176),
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
			}, 222),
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
		-- eigene Musik, solange das Menü offen ist (nur wenn nichts anderes übersteuert)
		if not props.Visible or AudioController.getMusicOverride() ~= nil then
			return
		end
		AudioController.setMusicOverride("MusicArenaMenu", 1.2)
		return function()
			if AudioController.getMusicOverride() == "MusicArenaMenu" then
				AudioController.setMusicOverride(nil, 1.2)
			end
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
		body = e(PlayTab, { State = state, Visible = props.Visible })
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
