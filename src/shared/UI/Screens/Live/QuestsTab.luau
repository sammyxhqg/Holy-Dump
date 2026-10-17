--!strict
-- Reiter "Aufgaben" des Logbuchs: links die drei täglichen, rechts die fünf wöchentlichen
-- Aufgaben mit Fortschritt und Belohnung. Fertige Aufgaben holt man hier ab; wer das vergisst,
-- bekommt die Belohnung beim Wechsel trotzdem (der Server schreibt sie gut).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local LiveCore = require(Shared.Gameplay.LiveCore)
local Quests = require(Shared.Config.Quests)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local useApp = require(Shared.UI.Hooks.useApp)

local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local ROW = 84
local DAY = 86400

local function QuestRow(props: {
	Kind: string,
	Entry: LiveCore.QuestEntry,
	Def: Quests.QuestDef,
	Color: Color3,
	LayoutOrder: number,
	AutoSelect: boolean,
})
	local t = useApp.useLocale()
	local entry, def = props.Entry, props.Def
	local claimed = entry.Claimed == true
	local ready = not claimed and entry.Progress >= def.Goal
	local color, transparency = LiveParts.rowColors(ready, claimed)

	return e("Frame", {
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Rim = ready and e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = props.Color,
			Thickness = 2,
		}),
		Text = e(Label, {
			Text = LiveController.questText(def, t),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.Cream,
			TextTransparency = if claimed then 0.45 else 0,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -24, 0, 36),
			Position = UDim2.fromOffset(12, 4),
		}),
		-- untere Zeile: links Fortschritt bzw. Knopf, rechts die Belohnung
		Left = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -230, 0, 40),
			Position = UDim2.fromOffset(12, 41),
		}, {
			Bar = not ready and not claimed and e(LiveParts.Bar, {
				Value = entry.Progress,
				Goal = def.Goal,
				Color = props.Color,
				Size = UDim2.new(1, -78, 0, 10),
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			Count = not ready and not claimed and e(Label, {
				Text = `{math.min(entry.Progress, def.Goal)} / {def.Goal}`,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 72, 1, 0),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
			Claim = ready and e(Button, {
				Text = t("live.claim"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(150, 40),
				AutoSelect = props.AutoSelect,
				Sound = "Open",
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
		Rewards = e(LiveParts.RewardRow, {
			Rewards = def.Rewards,
			Compact = true,
			Dim = claimed,
			Align = Enum.HorizontalAlignment.Right,
			Size = UDim2.fromOffset(206, 40),
			Position = UDim2.new(1, -10, 0, 41),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

local function Column(props: {
	Kind: string,
	Title: string,
	Reset: string,
	Entries: { LiveCore.QuestEntry },
	Color: Color3,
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
		Symbol = e(Icon, {
			Name = "Quest",
			Size = UDim2.fromOffset(36, 36),
			Position = UDim2.fromOffset(8, 3),
		}),
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = props.Color,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(0.5, -48, 0, 30),
			Position = UDim2.fromOffset(48, 6),
		}),
		Reset = e(Label, {
			Text = props.Reset,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0.5, -14, 0, 30),
			Position = UDim2.new(1, -14, 0, 6),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Empty = shown == 0 and e(Common.Text, {
			Text = t("live.quests.empty"),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -40, 1, -50),
			Position = UDim2.fromOffset(20, 44),
		}),
		List = shown > 0
			and e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -16, 1, -48),
				Position = UDim2.fromOffset(8, 40),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Selectable = false,
			}, {
				Layout = e(
					"UIListLayout",
					{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }
				),
				Padding = e("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2) }),
				Rows = e(React.Fragment, nil, rows),
				Footer = props.Footer,
			}),
	})
end

local function QuestsTab(props: { State: LiveController.State })
	local t = useApp.useLocale()
	local quests = props.State.quests
	local now = math.max(props.State.at, workspace:GetServerTimeNow())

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

	-- Wochenbonus: letzte Zeile der Wochenliste
	local bonus = e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = if quests.Bonus then 0.6 else 0.25,
		Size = UDim2.new(1, 0, 0, 46),
		LayoutOrder = 100,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Text = e(Label, {
			Text = if quests.Bonus
				then t("live.quests.bonusDone")
				else string.format(t("live.quests.bonus"), claimedWeekly, #quests.Weekly),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if quests.Bonus then Theme.Colors.Mint else Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -232, 1, 0),
			Position = UDim2.fromOffset(12, 0),
		}),
		Rewards = e(LiveParts.RewardRow, {
			Rewards = Quests.WeeklyBonus,
			Dim = quests.Bonus,
			Align = Enum.HorizontalAlignment.Right,
			Size = UDim2.new(0, 210, 1, 0),
			Position = UDim2.new(1, -8, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Daily = e(Column, {
			Kind = "Daily",
			Title = t("live.quests.daily"),
			Reset = LiveParts.resetText(t, dayLeft),
			Entries = quests.Daily,
			Color = Theme.Colors.Cyan,
			Size = UDim2.new(0.5, -6, 1, 0),
			AutoSelect = true,
		}),
		Weekly = e(Column, {
			Kind = "Weekly",
			Title = t("live.quests.weekly"),
			Reset = LiveParts.resetText(t, weekLeft),
			Entries = quests.Weekly,
			Color = Theme.Colors.Violet,
			Size = UDim2.new(0.5, -6, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			AutoSelect = not anyDailyReady,
			Footer = #quests.Weekly > 0 and bonus,
		}),
	})
end

return QuestsTab
