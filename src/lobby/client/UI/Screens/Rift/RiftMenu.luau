--!strict
-- Menü am Himmelsriss-Portal. Drei Reiter:
--   Stufen       – links die zehn Stufen (frei / verschlossen, Bestzeit), rechts der Riss,
--                  der auf der gewählten Stufe gerade wartet: Thema, Modifikatoren (immer VOR
--                  dem Start sichtbar), Belohnungen, Riss-Wächter
--   Tages-Riss   – der Riss des Tages (für alle gleich), Zeit bis zum Wechsel, eigene Bestzeit
--   Bestenliste  – beste Zeiten des Tages, Solo und Party getrennt
-- Was ein Riss enthält, rechnet Gameplay.RiftCore aus seiner Kennung – wie der Server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local RiftCore = require(Shared.Gameplay.RiftCore)
local Rifts = require(Shared.Config.Rifts)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local ModifierMark = require(Shared.UI.Components.ModifierMark)
local EventController = require(Shared.Client.Controllers.EventController)
local PartyController = require(Shared.Client.Controllers.PartyController)
local Pressable = require(Shared.UI.Components.Pressable)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local RiftController = require(script.Parent.Parent.Parent.Parent.Controllers.RiftController)

local e = React.createElement

local LIST_WIDTH = 250
local ROW = 46

local function percent(chance: number): string
	return tostring(math.floor(chance * 100 + 0.5)) .. " %"
end

-- Zeile einer Stufe in der Liste links
local function TierRow(props: {
	Tier: number,
	Unlocked: boolean,
	Selected: boolean,
	Best: number?,
	Cleared: number,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, AutoSelect = props.Selected })
	local guardian = Rifts.Tiers[props.Tier].Guardian ~= nil
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if props.Selected then Theme.Colors.Violet else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Selected then 0.1 elseif press.hovered then 0.05 else 0.3,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = props.Tier,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	local text = if props.Selected then Theme.Colors.TextDark else Theme.Colors.Cream
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected then Theme.Colors.Cream else Theme.Colors.Violet,
			Thickness = if press.selected then 3 else 1.5,
			Transparency = if props.Selected or press.selected then 0 else 0.55,
		}),
		Name = e(Label, {
			Text = string.format(t("rift.tier"), props.Tier),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = text,
			TextTransparency = if props.Unlocked then 0 else 0.5,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(0.5, 1),
			Position = UDim2.fromOffset(14, 0),
		}),
		Guardian = guardian and e(Icon, {
			Name = "Crown",
			Color = if props.Selected then Theme.Colors.TextDark else Theme.Colors.Star,
			Tint = true,
			Size = UDim2.fromOffset(20, 20),
			Position = UDim2.new(0, 104, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		State = if props.Unlocked
			then e(Label, {
				Text = if props.Best
					then Format.time(props.Best)
					elseif props.Cleared > 0 then "× " .. tostring(props.Cleared)
					else "",
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = text,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.5, -14, 1, 0),
				Position = UDim2.fromScale(0.5, 0),
			})
			else e(Icon, {
				Name = "Lock",
				Color = Theme.Colors.CreamMuted,
				Tint = true,
				Size = UDim2.fromOffset(20, 20),
				Position = UDim2.new(1, -14, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
			}),
	})
end

-- Ein Modifikator mit Namen und Erklärung
local function ModifierLine(props: { Id: string, LayoutOrder: number })
	local t = useApp.useLocale()
	local def = Rifts.ModifierById[props.Id]
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 52),
		LayoutOrder = props.LayoutOrder,
	}, {
		Mark = e(ModifierMark, {
			Id = props.Id,
			Size = 40,
			Position = UDim2.fromScale(0, 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Name = e(Label, {
			Text = t(def.NameKey) .. (if def.Bonus > 0 then `  (+{percent(def.Bonus)})` else ""),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -52, 0, 22),
			Position = UDim2.fromOffset(52, 4),
		}),
		Desc = e(Label, {
			Text = t(def.DescKey),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			YAlignment = Enum.TextYAlignment.Top,
			Wrapped = true,
			Size = UDim2.new(1, -52, 0, 26),
			Position = UDim2.fromOffset(52, 26),
		}),
	})
end

-- Kleine Kennzahl ("Kapsel 35 %")
local function Fact(props: { Label: string, Value: string, Color: Color3?, LayoutOrder: number })
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.3,
		Size = UDim2.new(0.25, -6, 1, 0),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
		Value = e(Label, {
			Text = props.Value,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = props.Color or Theme.Colors.Star,
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.fromOffset(0, 6),
		}),
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.new(1, 0, 0, 16),
			Position = UDim2.fromOffset(0, 32),
		}),
	})
end

-- Rechte Seite: der Riss hinter einer Kennung
local function Details(props: {
	Id: string?,
	Locked: boolean,
	Daily: boolean,
	Best: number?,
	Footer: string?,
	OnStart: () -> (),
})
	local t = useApp.useLocale()
	-- Meteorschauer: mehr Sternenstaub – die Anzeige rechnet mit demselben Faktor wie der Server
	local stardustFactor = useStore(EventController.Store, function(value)
		return math.max(0, value.modifiers.RiftStardust or 1)
	end)
	-- (Serverzeit: Saison-Themen hängen am Datum, die Uhr des Geräts kann falsch gehen)
	local plan = props.Id and RiftCore.plan(props.Id, workspace:GetServerTimeNow())
	if not plan then
		return e(Common.Text, {
			Text = t(if props.Locked then "rift.menu.locked" else "rift.menu.loading"),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -40, 1, 0),
			Position = UDim2.fromOffset(20, 0),
		})
	end
	local tier = Rifts.Tiers[plan.Tier]
	local guardian = plan.Guardian

	local lines: { [string]: any } = {}
	for index, id in plan.Modifiers do
		lines[id] = e(ModifierLine, { Id = id, LayoutOrder = index })
	end
	if #plan.Modifiers == 0 then
		lines.None = e(Common.Text, {
			Text = t("rift.menu.noModifiers"),
			Color = Theme.Colors.CreamMuted,
			Left = true,
			Size = UDim2.new(1, 0, 0, 30),
		})
	end

	local coop = PartyController.isCoop()
	local leading = not coop or PartyController.isLeader()

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 18),
			PaddingRight = UDim.new(0, 18),
			PaddingTop = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 12),
		}),
		Title = e(Label, {
			Text = (if props.Daily then t("rift.daily") else string.format(t("rift.tier"), plan.Tier))
				.. " · "
				.. t("rift.theme." .. plan.Theme),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 32),
		}),
		Sub = e(Label, {
			Text = if guardian
				then string.format(t("rift.menu.guardian"), t("rift.guardian." .. guardian))
				else string.format(t(Locale.countKey("rift.menu.pieces", #plan.Chunks)), #plan.Chunks),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if guardian then Theme.Colors.Coral else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromOffset(0, 34),
		}),
		Modifiers = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 170),
			Position = UDim2.fromOffset(0, 66),
		}, {
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
			Lines = e(React.Fragment, nil, lines),
		}),
		Facts = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 56),
			Position = UDim2.new(0, 0, 1, -146),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Stardust = e(Fact, {
				Label = t("result.stardust"),
				Value = "+"
					.. tostring(
						math.floor(
							(if props.Daily then Rifts.Daily.Stardust else tier.Stardust) * stardustFactor
								+ 0.5
						)
					),
				LayoutOrder = 1,
			}),
			Capsule = e(Fact, {
				Label = t("rift.menu.capsule"),
				Value = if props.Daily or guardian then "1 ×" else percent(tier.CapsuleChance),
				Color = Theme.Colors.Cyan,
				LayoutOrder = 2,
			}),
			Splinter = e(Fact, {
				Label = t("rift.splinter"),
				Value = if props.Daily
					then "–"
					elseif guardian then tostring(Rifts.GuardianSplinters) .. " ×"
					else percent(tier.SplinterChance),
				Color = Theme.Colors.Violet,
				LayoutOrder = 3,
			}),
			Best = e(Fact, {
				Label = t("result.best"),
				Value = if props.Best then Format.time(props.Best) else "–",
				Color = Theme.Colors.Cream,
				LayoutOrder = 4,
			}),
		}),
		Footer = e(Label, {
			Text = props.Footer or "",
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -250, 0, 58),
			Position = UDim2.new(0, 0, 1, -64),
		}),
		Start = e(Button, {
			Text = t(if coop and not leading then "rift.menu.leaderOnly" else "rift.menu.start"),
			Icon = "Rift",
			Variant = "Primary",
			Size = UDim2.fromOffset(236, 62),
			TextSize = Theme.TextSize.Small,
			Position = UDim2.fromScale(1, 1),
			AnchorPoint = Vector2.new(1, 1),
			Disabled = props.Locked or not leading,
			OnActivated = props.OnStart,
		}),
	})
end

-- Countdown bis zum nächsten Tages-Riss ("12:34:56")
local function useCountdown(target: number?): string
	local text, setText = React.useState("")
	React.useEffect(function()
		if not target then
			return
		end
		local alive = true
		task.spawn(function()
			while alive do
				local left = math.max(0, math.floor(target - workspace:GetServerTimeNow()))
				setText(string.format("%02d:%02d:%02d", left // 3600, left % 3600 // 60, left % 60))
				task.wait(1)
			end
		end)
		return function()
			alive = false
		end
	end, { target })
	return text
end

local function BoardRow(props: { Entry: RiftController.BoardEntry, Own: boolean })
	local entry = props.Entry
	local medal = if entry.Rank == 1
		then Theme.Colors.Star
		elseif entry.Rank <= 3 then Theme.Colors.BrassLight
		else Theme.Colors.CreamMuted
	local avatars: { [string]: any } = {}
	for index, userId in entry.UserIds do
		avatars["A" .. index] = e(Avatar, {
			UserId = userId,
			Size = 32,
			Color = medal,
			Position = UDim2.new(0, 58 + (index - 1) * 22, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		})
	end
	local left = 58 + #entry.UserIds * 22 + 22
	return e("Frame", {
		BackgroundColor3 = if props.Own then Theme.Colors.Violet else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Own then 0.55 else 0.4,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = entry.Rank,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
		Rank = e(Label, {
			Text = tostring(entry.Rank) .. ".",
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = medal,
			Size = UDim2.fromOffset(46, 44),
			Position = UDim2.fromOffset(6, 0),
		}),
		Avatars = e(React.Fragment, nil, avatars),
		Names = e(Label, {
			Text = table.concat(entry.Names, ", "),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -(left + 120), 1, 0),
			Position = UDim2.fromOffset(left, 0),
		}),
		Time = e(Label, {
			Text = Format.time(entry.Time),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 110, 1, 0),
			Position = UDim2.new(1, -14, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function RiftMenu(props: Props)
	local t = useApp.useLocale()
	local state: RiftController.State = useStore(RiftController.Store, function(s)
		return s
	end)
	local tab, setTab = React.useState("Tiers")
	local selected, setSelected = React.useState(nil :: number?)
	local boardMode, setBoardMode = React.useState("Solo")
	-- (nur solange das Menü offen ist: es bleibt eingehängt und würde sonst jede Sekunde neu
	-- gerendert, auch geschlossen)
	local countdown = useCountdown(if props.Visible then state.daily and state.daily.NextAt else nil)

	-- beim Öffnen: Stand holen, die höchste freie Stufe wählen
	React.useEffect(function()
		if props.Visible then
			RiftController.refresh()
			setSelected(nil)
		end
	end, { props.Visible })
	React.useEffect(function()
		if props.Visible and tab == "Board" then
			RiftController.requestBoard(boardMode)
		end
	end, { props.Visible, tab, boardMode } :: { any })

	local tier = math.clamp(selected or state.unlocked, 1, Rifts.MaxTier)
	local userId = game:GetService("Players").LocalPlayer.UserId

	local body: any
	if not state.loaded then
		body = e(Common.Text, {
			Text = t("rift.menu.loading"),
			Color = Theme.Colors.CreamMuted,
			Size = UDim2.fromScale(1, 1),
		})
	elseif not state.open then
		body = e(Common.Text, {
			Text = t("rift.error.story"),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -80, 1, 0),
			Position = UDim2.fromOffset(40, 0),
		})
	elseif tab == "Tiers" then
		local rows: { [string]: any } = {}
		for index = 1, Rifts.MaxTier do
			local key = tostring(index)
			rows[key] = e(TierRow, {
				Tier = index,
				Unlocked = index <= state.unlocked,
				Selected = index == tier,
				Best = state.best[key],
				Cleared = state.cleared[key] or 0,
				OnActivated = function()
					setSelected(index)
				end,
			})
		end
		local key = tostring(tier)
		body = e(React.Fragment, nil, {
			List = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(0, LIST_WIDTH, 1, 0),
				CanvasSize = UDim2.fromOffset(0, Rifts.MaxTier * (ROW + 6)),
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollingDirection = Enum.ScrollingDirection.Y,
			}, {
				Padding = e("UIPadding", { PaddingRight = UDim.new(0, 8) }),
				Layout = e(
					"UIListLayout",
					{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }
				),
				Rows = e(React.Fragment, nil, rows),
			}),
			Detail = e(Common.Well, {
				Size = UDim2.new(1, -(LIST_WIDTH + 12), 1, 0),
				Position = UDim2.fromOffset(LIST_WIDTH + 12, 0),
				Color = Theme.Colors.Violet,
			}, {
				View = e(Details, {
					Id = state.offers[key],
					Locked = tier > state.unlocked,
					Daily = false,
					Best = state.best[key],
					Footer = if (state.cleared[key] or 0) > 0
						then string.format(
							t(Locale.countKey("rift.menu.cleared", state.cleared[key])),
							state.cleared[key]
						)
						else t("rift.menu.first"),
					OnStart = function()
						RiftController.play(tier)
					end,
				}),
			}),
		})
	elseif tab == "Daily" then
		local daily = state.daily
		body = e(Common.Well, { Size = UDim2.fromScale(1, 1), Color = Theme.Colors.Star }, {
			View = e(Details, {
				Id = daily and daily.Id,
				Locked = false,
				Daily = true,
				Best = daily and daily.Time,
				Footer = string.format(t("rift.menu.dailyFooter"), countdown)
					.. (if daily and daily.Played then "\n" .. t("rift.menu.dailyDone") else ""),
				OnStart = RiftController.playDaily,
			}),
		})
	else
		local board = state.board
		local rows: { [string]: any } = {}
		local count = 0
		if board and board.Mode == boardMode then
			for _, entry in board.Entries do
				count += 1
				rows["R" .. entry.Rank] = e(BoardRow, {
					Entry = entry,
					Own = table.find(entry.UserIds, userId) ~= nil,
				})
			end
		end
		body = e(React.Fragment, nil, {
			Modes = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 38),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
				}),
				Solo = e(Common.Chip, {
					Text = t("rift.board.solo"),
					Active = boardMode == "Solo",
					Color = Theme.Colors.Star,
					LayoutOrder = 1,
					OnActivated = function()
						setBoardMode("Solo")
					end,
				}),
				Party = e(Common.Chip, {
					Text = t("rift.board.party"),
					Active = boardMode == "Party",
					Color = Theme.Colors.Star,
					LayoutOrder = 2,
					OnActivated = function()
						setBoardMode("Party")
					end,
				}),
				Hint = e(Label, {
					Text = string.format(t("rift.menu.dailyFooter"), countdown),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny + 1,
					TextColor3 = Theme.Colors.CreamMuted,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 3,
				}),
			}),
			List = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, -46),
				Position = UDim2.fromOffset(0, 46),
				Color = Theme.Colors.Star,
			}, {
				Empty = count == 0 and e(Common.Text, {
					Text = t(if state.boardLoading then "rift.menu.loading" else "rift.board.empty"),
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Size = UDim2.new(1, -40, 1, 0),
					Position = UDim2.fromOffset(20, 0),
				}),
				Scroll = count > 0 and e("ScrollingFrame", {
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Size = UDim2.new(1, -16, 1, -16),
					Position = UDim2.fromOffset(8, 8),
					CanvasSize = UDim2.fromOffset(0, count * 50),
					ScrollBarThickness = 4,
					ScrollBarImageColor3 = Theme.Colors.Brass,
					ScrollingDirection = Enum.ScrollingDirection.Y,
				}, {
					Layout = e(
						"UIListLayout",
						{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }
					),
					Rows = e(React.Fragment, nil, rows),
				}),
			}),
		})
	end

	local function tabChip(id: string, order: number)
		return e(Common.Chip, {
			Text = t("rift.tab." .. id),
			Active = tab == id,
			Color = Theme.Colors.Violet,
			Width = 170,
			LayoutOrder = order,
			OnActivated = function()
				setTab(id)
			end,
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("area.rift.name"),
		Accent = Theme.Colors.Violet,
		Width = 900,
		Height = 600,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Tabs = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 8),
			}),
			Tiers = tabChip("Tiers", 1),
			Daily = tabChip("Daily", 2),
			Board = tabChip("Board", 3),
			Splinters = e(Label, {
				Text = string.format(t("rift.menu.splinters"), state.splinters),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 2,
				TextColor3 = Theme.Colors.Violet,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 38),
				LayoutOrder = 4,
			}),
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

return RiftMenu
