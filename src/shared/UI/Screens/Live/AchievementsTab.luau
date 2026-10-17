--!strict
-- Reiter "Erfolge" des Logbuchs: links die Gruppen (mit Zähler, wo etwas abzuholen ist),
-- rechts die Erfolge der gewählten Gruppe mit Fortschritt und Belohnung. Abholbare stehen
-- oben, schon abgeholte unten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AchievementCore = require(Shared.Gameplay.AchievementCore)
local Achievements = require(Shared.Config.Achievements)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local useApp = require(Shared.UI.Hooks.useApp)

local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local ROW = 90
local GROUPS_WIDTH = 204

local function AchievementRow(props: {
	Def: Achievements.AchievementDef,
	Value: number,
	Reached: boolean,
	Claimed: boolean,
	Icon: string,
	Color: Color3,
	LayoutOrder: number,
	AutoSelect: boolean,
})
	local t = useApp.useLocale()
	local def = props.Def
	local ready = props.Reached and not props.Claimed
	local color, transparency = LiveParts.rowColors(ready, props.Claimed)
	local fade = if props.Claimed then 0.45 else 0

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
		Symbol = e(IconStage, {
			Name = if props.Reached then "Trophy" else props.Icon,
			Accent = props.Color,
			Lit = ready,
			Dim = not props.Reached or props.Claimed,
			Size = UDim2.fromOffset(54, 54),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		-- Spalten: Text (dehnt sich) | Belohnungen (untereinander) | Stand oder Knopf
		Name = e(Label, {
			Text = t("achievement." .. def.Id),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if props.Reached then props.Color else Theme.Colors.Cream,
			TextTransparency = fade,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -476, 0, 24),
			Position = UDim2.fromOffset(76, 8),
		}),
		Desc = e(Label, {
			Text = LiveController.achievementText(def, t),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			TextTransparency = fade,
			XAlignment = Enum.TextXAlignment.Left,
			YAlignment = Enum.TextYAlignment.Top,
			Wrapped = true,
			Size = UDim2.new(1, -476, 0, 36),
			Position = UDim2.fromOffset(76, 33),
		}),
		Bar = not props.Reached and e(LiveParts.Bar, {
			Value = props.Value,
			Goal = def.Goal,
			Color = props.Color,
			Size = UDim2.new(1, -476, 0, 8),
			Position = UDim2.fromOffset(76, 74),
		}),
		Rewards = e(LiveParts.RewardRow, {
			Rewards = AchievementCore.rewards(def),
			Vertical = true,
			Dim = props.Claimed,
			Align = Enum.HorizontalAlignment.Right,
			Size = UDim2.new(0, 256, 1, -8),
			Position = UDim2.new(1, -136, 0, 4),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Claim = ready and e(Button, {
			Text = t("live.claim"),
			Variant = "Primary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(118, 48),
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			AutoSelect = props.AutoSelect,
			Sound = "Open",
			OnActivated = function()
				LiveController.claimAchievement(def.Id)
			end,
		}),
		Status = not ready and e(Label, {
			Text = if props.Claimed
				then t("live.claimed")
				else `{math.min(math.floor(props.Value), def.Goal)} / {def.Goal}`,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if props.Claimed then Theme.Colors.Mint else Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(0, 118, 1, 0),
			Position = UDim2.new(1, -10, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

local function AchievementsTab(props: { State: LiveController.State })
	local t = useApp.useLocale()
	local state = props.State.achievements
	local group, setGroup = React.useState(Achievements.Groups[1].Id)

	-- je Gruppe: was es dort abzuholen gibt; insgesamt: wie viele erreicht sind
	local waiting: { [string]: number } = {}
	local reachedTotal = 0
	for _, def in Achievements.List do
		if state.Done[def.Id] ~= nil then
			reachedTotal += 1
			if not state.Claimed[def.Id] then
				waiting[def.Group] = (waiting[def.Group] or 0) + 1
			end
		end
	end

	local chips: { [string]: any } = {}
	local accent = Theme.Colors.Brass
	local icon = "Star"
	for index, def in Achievements.Groups do
		local color = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Brass
		if def.Id == group then
			accent = color
			icon = def.Icon
		end
		chips[def.Id] = e(LiveParts.Tab, {
			Text = t("achievement.group." .. def.Id),
			Icon = def.Icon,
			Active = def.Id == group,
			Count = waiting[def.Id] or 0,
			Color = color,
			Width = GROUPS_WIDTH - 12,
			LayoutOrder = index,
			OnActivated = function()
				setGroup(def.Id)
			end,
		})
	end

	-- Reihenfolge: abholbar, offen (wie in der Config), abgeholt
	local list: { { Def: Achievements.AchievementDef, Rank: number, Index: number } } = {}
	for index, def in Achievements.List do
		if def.Group == group then
			local reached = state.Done[def.Id] ~= nil
			local claimed = state.Claimed[def.Id] == true
			table.insert(list, {
				Def = def,
				Rank = if reached and not claimed then 1 elseif not reached then 2 else 3,
				Index = index,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return a.Index < b.Index
	end)

	local rows: { [string]: any } = {}
	for position, item in list do
		local def = item.Def
		rows[def.Id] = e(AchievementRow, {
			Def = def,
			Value = state.Progress[def.Id] or 0,
			Reached = state.Done[def.Id] ~= nil,
			Claimed = state.Claimed[def.Id] == true,
			Icon = icon,
			Color = accent,
			LayoutOrder = position,
			AutoSelect = position == 1 and item.Rank == 1,
		})
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Groups = e("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(0, GROUPS_WIDTH, 1, 0),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Theme.Colors.Brass,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Selectable = false,
		}, {
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }),
			-- Platz für die Zähler-Punkte, die über die Reiter hinausragen
			Padding = e("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2) }),
			Chips = e(React.Fragment, nil, chips),
		}),
		List = e(Common.Well, {
			Size = UDim2.new(1, -(GROUPS_WIDTH + 12), 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = accent,
		}, {
			Title = e(Label, {
				Text = t("achievement.group." .. group),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = accent,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.5, -14, 0, 30),
				Position = UDim2.fromOffset(14, 6),
			}),
			Total = e(Label, {
				Text = string.format(t("achievement.total"), reachedTotal, #Achievements.List),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.5, -14, 0, 30),
				Position = UDim2.new(1, -14, 0, 6),
				AnchorPoint = Vector2.new(1, 0),
			}),
			-- (eigener Schlüssel je Gruppe: die Liste beginnt wieder oben)
			["Rows" .. group] = e("ScrollingFrame", {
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
				Items = e(React.Fragment, nil, rows),
			}),
		}),
	})
end

return AchievementsTab
