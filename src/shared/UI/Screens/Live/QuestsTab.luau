--!strict
-- Reiter "Aufgaben" des Logbuchs: links die drei täglichen, rechts die fünf wöchentlichen
-- Aufgaben als Karten – mit leuchtendem Fortschrittsbalken, Belohnung oben rechts und, sobald
-- fertig, goldenem Rand und Abholen-Knopf. Beim Abholen fällt ein Haken-Stempel auf die
-- Karte, Funken fliegen und die Belohnung steigt auf. Wer das Abholen vergisst, bekommt die
-- Belohnung beim Wechsel trotzdem (der Server schreibt sie gut).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local LiveCore = require(Shared.Gameplay.LiveCore)
local Quests = require(Shared.Config.Quests)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local useApp = require(Shared.UI.Hooks.useApp)

local LiveFx = require(script.Parent.LiveFx)
local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local DAY = 86400
local DISC = 46

-- Feier einer Abholung: welche Aufgabe (Kind:Id bzw. "Bonus"), Nummer und Belohnungen
type Celebration = { Key: string, Id: number, Rewards: { RewardCore.Reward } }

local function QuestRow(props: {
	Kind: string,
	Entry: LiveCore.QuestEntry,
	Def: Quests.QuestDef,
	Color: Color3,
	Height: number,
	Celebrate: Celebration?,
	LayoutOrder: number,
	AutoSelect: boolean,
})
	local t = useApp.useLocale()
	local entry, def = props.Entry, props.Def
	local claimed = entry.Claimed == true
	local ready = not claimed and entry.Progress >= def.Goal
	local party = props.Celebrate
	local pop = LiveFx.usePop(if party then party.Id else nil, 0.05)
	local height = props.Height

	return e(LiveParts.Card, {
		State = if ready then "Ready" elseif claimed then "Done" else "Open",
		Accent = props.Color,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = props.LayoutOrder,
		ZIndex = if party then 3 else 1,
		Scale = pop,
	}, {
		Disc = e(IconStage, {
			Name = if ready then "Gift" else "Quest",
			Accent = if ready then Theme.Colors.Star else props.Color,
			Shape = "Round",
			Lit = ready,
			Dim = claimed,
			Size = UDim2.fromOffset(DISC, DISC),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Stamp = claimed and e(LiveParts.Stamp, {
			Key = if party then party.Id else nil,
			Size = 26,
			Position = UDim2.new(0, 10 + DISC - 4, 0.5, DISC / 2 - 6),
			ZIndex = 4,
		}),
		Text = e(Label, {
			Text = LiveController.questText(def, t),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.Cream,
			TextTransparency = if claimed then 0.45 else 0,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -(DISC + 30), 0, height - 48),
			Position = UDim2.fromOffset(DISC + 20, 6),
		}),
		-- untere Zeile: Fortschritt, Knopf oder "Abgeholt" – rechts daneben die Belohnung
		Bottom = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(DISC + 30), 0, 38),
			Position = UDim2.new(0, DISC + 20, 1, -6),
			AnchorPoint = Vector2.new(0, 1),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 10),
			}),
			Rewards = e(LiveParts.RewardRow, {
				Rewards = def.Rewards,
				Compact = true,
				Dim = claimed,
				Auto = true,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			Main = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 1,
			}, {
				Flex = e("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }),
				Bar = not ready and not claimed and e(LiveParts.Bar, {
					Value = entry.Progress,
					Goal = def.Goal,
					Color = props.Color,
					Size = UDim2.new(1, -60, 0, 12),
					Position = UDim2.fromScale(0, 0.5),
					AnchorPoint = Vector2.new(0, 0.5),
				}),
				Count = not ready and not claimed and e(Label, {
					Text = `{math.min(entry.Progress, def.Goal)} / {def.Goal}`,
					Font = Theme.Fonts.Heavy,
					TextSize = Theme.TextSize.Tiny + 1,
					TextColor3 = props.Color:Lerp(Theme.Colors.Cream, 0.5),
					XAlignment = Enum.TextXAlignment.Right,
					Size = UDim2.new(0, 54, 1, 0),
					Position = UDim2.fromScale(1, 0),
					AnchorPoint = Vector2.new(1, 0),
				}),
				Claim = ready and e(LiveParts.ClaimButton, {
					Text = t("live.claim"),
					TextSize = Theme.TextSize.Small + 2,
					Size = UDim2.new(1, 0, 0, 40),
					Position = UDim2.fromScale(0, 0.5),
					AnchorPoint = Vector2.new(0, 0.5),
					AutoSelect = props.AutoSelect,
					OnActivated = function()
						LiveController.claimQuest(props.Kind, def.Id)
					end,
				}),
				Done = claimed and e(Label, {
					Text = t("live.claimed"),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny + 1,
					TextColor3 = Theme.Colors.Mint,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.fromScale(1, 1),
				}),
			}),
		}),
		["Burst" .. (if party then party.Id else 0)] = party and e(
			LiveFx.Burst,
			{ Count = 14, Distance = 140, Ring = 180, Seed = props.LayoutOrder, ZIndex = 8 }
		),
		["Float" .. (if party then party.Id else 0)] = party
			and e(LiveFx.Float, { Rewards = party.Rewards, Rise = 36, ZIndex = 9 }),
	})
end

-- Wochenbonus: letzte Karte der Wochenliste, mit einem Punkt je abgeholter Aufgabe
local function BonusRow(props: { Done: boolean, Claimed: number, Total: number, Celebrate: Celebration? })
	local t = useApp.useLocale()
	local party = props.Celebrate
	local pips: { [string]: any } = {}
	for index = 1, props.Total do
		local lit = props.Done or index <= props.Claimed
		pips["P" .. index] = e("Frame", {
			BackgroundColor3 = if lit then Theme.Colors.Star else Theme.Colors.NightDeep,
			Size = UDim2.fromOffset(14, 14),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = if lit then Theme.Colors.StarPale else Theme.Colors.Violet,
				Thickness = 1.5,
				Transparency = if lit then 0 else 0.4,
			}),
		})
	end
	return e(LiveParts.Card, {
		State = if props.Done then "Done" else "Open",
		Accent = Theme.Colors.Star,
		Size = UDim2.new(1, 0, 0, 58),
		LayoutOrder = 100,
		ZIndex = if party then 3 else 1,
	}, {
		Symbol = e(Icon, {
			Name = "CapsuleBox",
			Size = UDim2.fromOffset(42, 42),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Stamp = props.Done and e(LiveParts.Stamp, {
			Key = if party then party.Id else nil,
			Size = 22,
			Position = UDim2.new(0, 48, 0.5, 12),
			ZIndex = 4,
		}),
		Text = e(Label, {
			Text = if props.Done
				then t("live.quests.bonusDone")
				else string.format(t("live.quests.bonus"), props.Claimed, props.Total),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if props.Done then Theme.Colors.Mint else Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -(64 + 150), 0, 26),
			Position = UDim2.fromOffset(62, 5),
		}),
		Pips = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(64 + 150), 0, 18),
			Position = UDim2.fromOffset(62, 33),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Items = e(React.Fragment, nil, pips),
		}),
		Rewards = e(LiveParts.RewardRow, {
			Rewards = Quests.WeeklyBonus,
			Compact = true,
			Dim = props.Done,
			Align = Enum.HorizontalAlignment.Right,
			Size = UDim2.new(0, 140, 1, 0),
			Position = UDim2.new(1, -10, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
		["Burst" .. (if party then party.Id else 0)] = party
			and e(LiveFx.Burst, { Count = 16, Distance = 150, Ring = 200, Seed = 3, ZIndex = 8 }),
		["Float" .. (if party then party.Id else 0)] = party
			and e(LiveFx.Float, { Rewards = party.Rewards, Rise = 36, ZIndex = 9 }),
	})
end

local function Column(props: {
	Kind: string,
	Title: string,
	Icon: string,
	Reset: string,
	Entries: { LiveCore.QuestEntry },
	Color: Color3,
	RowHeight: number,
	Celebrate: Celebration?,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	AutoSelect: boolean,
	Footer: any?,
})
	local t = useApp.useLocale()
	local rows: { [string]: any } = {}
	local shown = 0
	local selected = false
	local party = props.Celebrate
	for index, entry in props.Entries do
		local def = Quests.ById[entry.Id]
		if def then
			shown += 1
			local ready = not entry.Claimed and entry.Progress >= def.Goal
			rows[entry.Id] = e(QuestRow, {
				Kind = props.Kind,
				Entry = entry,
				Def = def,
				Color = props.Color,
				Height = props.RowHeight,
				Celebrate = if party and party.Key == props.Kind .. ":" .. entry.Id then party else nil,
				LayoutOrder = index,
				-- Gamepad: die erste abholbare Aufgabe ist gleich ausgewählt
				AutoSelect = props.AutoSelect and ready and not selected,
			})
			selected = selected or ready
		end
	end

	return e(Common.Well, {
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		Color = props.Color,
	}, {
		Header = e(LiveParts.Header, {
			Icon = props.Icon,
			Title = props.Title,
			Color = props.Color,
			Note = props.Reset,
			NoteIcon = "Timer",
			Size = UDim2.new(1, -24, 0, 40),
			Position = UDim2.fromOffset(12, 4),
		}),
		Empty = shown == 0 and e(Common.Text, {
			Text = t("live.quests.empty"),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -40, 1, -56),
			Position = UDim2.fromOffset(20, 50),
		}),
		List = shown > 0
			and e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -12, 1, -54),
				Position = UDim2.fromOffset(8, 48),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Selectable = false,
			}, {
				Layout = e(
					"UIListLayout",
					{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }
				),
				-- (Rand, damit der leuchtende Rand und das Hüpfen nicht abgeschnitten werden)
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, 3),
					PaddingRight = UDim.new(0, 8),
					PaddingTop = UDim.new(0, 4),
					PaddingBottom = UDim.new(0, 6),
				}),
				Rows = e(React.Fragment, nil, rows),
				Footer = props.Footer,
			}),
	})
end

local function QuestsTab(props: { State: LiveController.State, Height: number })
	local t = useApp.useLocale()
	local quests = props.State.quests
	local now = math.max(props.State.at, workspace:GetServerTimeNow())

	-- gerade abgeholt: diese Karte feiert (Kind:Id bzw. "Bonus")
	local party, setParty = React.useState(nil :: Celebration?)
	local counter = React.useRef(0)
	React.useEffect(function()
		local connection = LiveController.Claimed:Connect(function(what: string, payload: { [string]: any })
			local key: string? = nil
			if what == "Quest" and type(payload.Kind) == "string" and type(payload.Id) == "string" then
				key = payload.Kind .. ":" .. payload.Id
			elseif what == "Bonus" then
				key = "Bonus"
			end
			if key then
				counter.current += 1
				setParty({
					Key = key,
					Id = counter.current,
					Rewards = if type(payload.Rewards) == "table" then payload.Rewards else {},
				})
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	-- Zeit bis zum Wechsel (UTC): Mitternacht bzw. der nächste Montag
	local dayLeft = (LiveCore.dayKey(now) + 1) * DAY - now
	local weekLeft = ((LiveCore.weekKey(now) + 1) * 7 - 3) * DAY - now

	local claimedWeekly = 0
	for _, entry in quests.Weekly do
		if entry.Claimed then
			claimedWeekly += 1
		end
	end
	local anyDailyReady = false
	for _, entry in quests.Daily do
		local def = Quests.ById[entry.Id]
		if def and not entry.Claimed and entry.Progress >= def.Goal then
			anyDailyReady = true
		end
	end
	local rowHeight = if props.Height < 400 then 88 else 96

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Daily = e(Column, {
			Kind = "Daily",
			Title = t("live.quests.daily"),
			Icon = "Calendar",
			Reset = LiveParts.resetText(t, dayLeft),
			Entries = quests.Daily,
			Color = Theme.Colors.Cyan,
			RowHeight = rowHeight,
			Celebrate = party,
			Size = UDim2.new(0.5, -6, 1, 0),
			AutoSelect = true,
		}),
		Weekly = e(Column, {
			Kind = "Weekly",
			Title = t("live.quests.weekly"),
			Icon = "Quest",
			Reset = LiveParts.resetText(t, weekLeft),
			Entries = quests.Weekly,
			Color = Theme.Colors.Violet,
			RowHeight = rowHeight,
			Celebrate = party,
			Size = UDim2.new(0.5, -6, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			AutoSelect = not anyDailyReady,
			Footer = #quests.Weekly > 0 and e(BonusRow, {
				Done = quests.Bonus,
				Claimed = claimedWeekly,
				Total = #quests.Weekly,
				Celebrate = if party and party.Key == "Bonus" then party else nil,
			}),
		}),
	})
end

return QuestsTab
