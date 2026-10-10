--!strict
-- Gemeinsames Ergebnis (Koop): eine Plakette neben dem Ergebnis mit allen Spielern,
-- ihren Beiträgen und kleinen Auszeichnungen (meister Sternenstaub, meiste
-- Rettungen ...). Die Zeilen ploppen nacheinander auf.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Party = require(Shared.Config.Party)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local e = React.createElement

local ROW = 84
local AWARD_COLORS: { [string]: Color3 } = {
	Stardust = Theme.Colors.Star,
	Rescuer = Theme.Colors.Mint,
	Shards = Theme.Colors.Cyan,
	FriendStars = Theme.Colors.Pink,
	Bubbles = Theme.Colors.Violet,
	Flawless = Theme.Colors.BrassLight,
}

local function Award(props: { Id: string, LayoutOrder: number })
	local t = useApp.useLocale()
	return e("Frame", {
		BackgroundColor3 = AWARD_COLORS[props.Id] or Theme.Colors.Brass,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 9),
			PaddingRight = UDim.new(0, 9),
		}),
		Text = e(Label, {
			Text = t("coop.award." .. props.Id),
			Font = Theme.Fonts.BodyBold,
			TextSize = 13,
			TextColor3 = Theme.Colors.TextDark,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		}),
	})
end

local function Stat(props: { Icon: string, Color: Color3, Text: string, LayoutOrder: number })
	return e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
		Icon = e(Icon, {
			Name = props.Icon,
			Color = props.Color,
			Tint = true,
			Size = UDim2.fromOffset(18, 18),
			LayoutOrder = 1,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}),
	})
end

local function MemberRow(props: { Member: any, Index: number })
	local t = useApp.useLocale()
	local member = props.Member
	local color = Party.colorOf(member.Slot)
	-- nacheinander aufploppen
	local ready, setReady = React.useState(false)
	React.useEffect(function()
		local thread = task.delay(0.25 + props.Index * 0.22, function()
			setReady(true)
		end)
		return function()
			pcall(task.cancel, thread)
		end
	end, {})
	local pop = useMotion.useAnimatedValue(if ready then 1 else 0, Theme.Motion.Pop)

	local stardust = if (member.Bonus or 0) > 0
		then `{member.Stardust} +{member.Bonus}`
		else tostring(member.Stardust)
	local awards: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 5),
		}),
	}
	for index, id in member.Awards or {} do
		if index <= 3 then
			awards["Award" .. id] = e(Award, { Id = id, LayoutOrder = index })
		end
	end

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.35,
		Size = UDim2.new(1, 0, 0, ROW - 8),
		LayoutOrder = props.Index,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", { Color = color.Color, Thickness = 1.5, Transparency = 0.45 }),
		Scale = e("UIScale", { Scale = pop }),
		Avatar = e(Avatar, {
			UserId = member.UserId,
			Size = 52,
			Color = color.Color,
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Name = e(Label, {
			Text = if member.UserId == Players.LocalPlayer.UserId
				then member.Name .. " " .. t("coop.result.you")
				else member.Name,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = color.Pale,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -84, 0, 22),
			Position = UDim2.fromOffset(74, 6),
		}),
		Stats = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -84, 0, 22),
			Position = UDim2.fromOffset(74, 28),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 12),
			}),
			Stardust = e(
				Stat,
				{ Icon = "Stardust", Color = Theme.Colors.Star, Text = stardust, LayoutOrder = 1 }
			),
			Rescues = e(Stat, {
				Icon = "Shine",
				Color = Theme.Colors.Mint,
				Text = string.format(t("coop.result.rescues"), member.Rescues or 0),
				LayoutOrder = 2,
			}),
			Bubbles = e(Stat, {
				Icon = "Glow",
				Color = Theme.Colors.Violet,
				Text = string.format(t("coop.result.bubbles"), member.Deaths or 0),
				LayoutOrder = 3,
			}),
		}),
		Awards = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -84, 0, 22),
			Position = UDim2.fromOffset(74, 50),
		}, awards),
	})
end

local function TeamResults(props: { Result: { [string]: any }, Width: number, Height: number })
	local t = useApp.useLocale()
	local result = props.Result
	local rows: { [string]: any } = {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 8),
		}),
	}
	for index, member in result.Players or {} do
		rows["Member" .. tostring(member.UserId)] = e(MemberRow, { Member = member, Index = index })
	end
	local friendTotal = result.FriendStarsTotal or 0
	local friendFound = 0
	for _ in result.FriendStars or {} do
		friendFound += 1
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Width, props.Height),
	}, {
		Plaque = e(Plaque, { Ornament = true }),
		Title = e(Label, {
			Text = t("coop.result.title"),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Brass,
			Size = UDim2.new(1, 0, 0, 32),
			Position = UDim2.fromOffset(0, 18),
		}),
		Sub = e(Label, {
			Text = if friendTotal > 0
				then string.format(
					t("coop.result.friendStars"),
					math.min(friendFound, friendTotal),
					friendTotal
				)
				else t("coop.result.sub"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = if friendTotal > 0 then Theme.Colors.Pink else Theme.Colors.CreamMuted,
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.fromOffset(0, 52),
		}),
		Rows = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -Theme.Spacing.L * 2, 1, -96),
			Position = UDim2.fromOffset(Theme.Spacing.L, 82),
		}, rows),
	})
end

return TeamResults
