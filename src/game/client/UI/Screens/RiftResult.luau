--!strict
-- Inhalt der Ergebnis-Plakette nach einem Himmelsriss (ResultScreen zeigt ihn anstelle der
-- Level-Zeilen): Stufe und Modifikatoren, Zeit, Belohnungen, Auszeichnungen und die Knöpfe
-- "Nochmal" (neuer Riss derselben Stufe, gleich hier) und "Zum Portal".
-- Alles, was hier steht, hat der Server berechnet (RiftService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Theme = require(Shared.Theme)

local Badge = require(Shared.UI.Components.Badge)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)

local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)
local RiftHUD = require(script.Parent.RiftHUD)

local e = React.createElement

local function Line(props: { Label: string, LayoutOrder: number, Height: number?, children: any })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, props.Height or 40),
		LayoutOrder = props.LayoutOrder,
	}, {
		Rule = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BackgroundTransparency = 0.85,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
		}),
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(0.4, 1),
		}),
		Value = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0.6, 1),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Content = e(React.Fragment, nil, props.children),
		}),
	})
end

-- Kleine Marke für eine Belohnung ("2 × Sternkapsel")
local function Chip(props: { Text: string, Color: Color3, LayoutOrder: number })
	return e(Badge, {
		Text = props.Text,
		Color = props.Color,
		TextSize = 14,
		LayoutOrder = props.LayoutOrder,
	})
end

export type Props = {
	State: { [string]: any }, -- Ergebnis vom Server (Feld Rift)
	Leading: boolean, -- darf über "Nochmal" entscheiden (allein oder Leiter)
	Coop: boolean,
}

local function RiftResult(props: Props)
	local t = useApp.useLocale()
	local state = props.State
	local rift = state.Rift
	local reward = rift.Reward or {}
	local valid = rift.Valid ~= false

	local marks: { [string]: any } = {}
	for index, id in rift.Modifiers or {} do
		marks[id] = e(RiftHUD.ModifierMark, { Id = id, Size = 30, LayoutOrder = index })
	end

	-- alles zusammen: unterwegs gesammelt, Koop- und Sternwesen-Bonus, Belohnung des Risses
	local stardust = (state.Stardust or 0)
		+ (state.Bonus or 0)
		+ (reward.Stardust or 0)
		+ (reward.Rain or 0)
		+ (reward.DailyStardust or 0)

	local rewards: { [string]: any } = {}
	local order = 0
	local capsules: { [string]: number } = {}
	for id, amount in reward.Capsules or {} do
		capsules[id] = (capsules[id] or 0) + amount
	end
	if reward.DailyCapsule then
		capsules[reward.DailyCapsule] = (capsules[reward.DailyCapsule] or 0) + 1
	end
	for id, amount in capsules do
		order += 1
		rewards["Capsule_" .. id] = e(Chip, {
			Text = `{amount} × {t("capsule." .. id .. ".name")}`,
			Color = Theme.Colors.Cyan,
			LayoutOrder = order,
		})
	end
	if (reward.Splinters or 0) > 0 then
		order += 1
		rewards.Splinters = e(Chip, {
			Text = `{reward.Splinters} × {t("rift.splinter")}`,
			Color = Theme.Colors.Violet,
			LayoutOrder = order,
		})
	end
	if reward.Creature then
		order += 1
		rewards.Creature = e(Chip, {
			Text = t("creature." .. reward.Creature .. ".name"),
			Color = Theme.Colors.Star,
			LayoutOrder = order,
		})
	end
	if order == 0 then
		rewards.None = e(Label, {
			Text = "–",
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.CreamMuted,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
		})
	end

	-- Auszeichnungen dieses Laufs
	local honours: { [string]: any } = {}
	local honourOrder = 0
	local function honour(key: string, text: string, color: Color3)
		honourOrder += 1
		honours[key] = e(Badge, { Text = text, Color = color, TextSize = 13, LayoutOrder = honourOrder })
	end
	if rift.UnlockedTier then
		honour("Unlocked", string.format(t("rift.result.unlocked"), rift.UnlockedTier), Theme.Colors.Star)
	end
	if reward.FirstClear then
		honour("First", t("rift.result.first"), Theme.Colors.Mint)
	end
	if reward.Flawless then
		honour("Flawless", t("rift.result.flawless"), Theme.Colors.Cyan)
	end
	if reward.Fast then
		honour("Fast", t("rift.result.fast"), Theme.Colors.Coral)
	end
	if reward.DailyStardust then
		honour("Daily", t("rift.result.daily"), Theme.Colors.Violet)
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -Theme.Spacing.XL * 2, 1, -Theme.Spacing.L * 2),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, Theme.Spacing.XS),
		}),
		Title = e(Label, {
			Text = t(if valid then "rift.result.title" else "rift.result.invalid.title"),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = Theme.Colors.Brass,
			Size = UDim2.new(1, 0, 0, 42),
			LayoutOrder = 1,
		}),
		Sub = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 32),
			LayoutOrder = 2,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Name = e(Label, {
				Text = (
					if rift.Daily then t("rift.daily") else string.format(t("rift.tier"), rift.Tier or 1)
				)
					.. " · "
					.. t("rift.theme." .. tostring(rift.Theme)),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.CreamMuted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 0,
			}),
			Marks = e(React.Fragment, nil, marks),
		}),
		Time = e(Line, { Label = t("result.time"), LayoutOrder = 3 }, {
			New = valid
				and state.NewBest
				and e(Badge, { Text = t("result.newBest"), TextSize = 13, LayoutOrder = 1 }),
			Value = e(Label, {
				Text = Format.time(state.Time),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			Best = valid and not state.NewBest and state.BestTime and e(Label, {
				Text = "(" .. t("result.best") .. " " .. Format.time(state.BestTime) .. ")",
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.CreamMuted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 3,
			}),
		}),
		Stardust = e(Line, { Label = t("result.stardust"), LayoutOrder = 4 }, {
			Icon = e(Icon, { Name = "Stardust", Size = UDim2.fromOffset(28, 28), LayoutOrder = 1 }),
			Value = e(Label, {
				Text = "+"
					.. tostring(if valid then stardust else (state.Stardust or 0) + (state.Bonus or 0)),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Star,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
		Rewards = valid
			and e(Line, { Label = t("rift.result.reward"), LayoutOrder = 5, Height = 44 }, rewards),
		Honours = if valid
			then e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 56),
				LayoutOrder = 6,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
					Wraps = true,
				}),
				Items = e(React.Fragment, nil, honours),
			})
			else e(Label, {
				Text = t("rift.result.invalid"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 100),
				LayoutOrder = 6,
			}),
		Buttons = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 70),
			LayoutOrder = 8,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Waiting = not props.Leading and e(Label, {
				Text = t("coop.result.waiting"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.fromOffset(210, 58),
				LayoutOrder = 1,
			}),
			Portal = e(Button, {
				Text = if props.Coop and not props.Leading
					then t("coop.result.leaveAlone")
					else t("rift.result.portal"),
				Icon = "Rift",
				Variant = "Secondary",
				Size = UDim2.fromOffset(190, 58),
				TextSize = Theme.TextSize.Small,
				LayoutOrder = 2,
				OnActivated = LevelController.toLobby,
			}),
			Again = props.Leading and e(Button, {
				Text = t("rift.result.again"),
				Icon = "Restart",
				Variant = "Primary",
				Size = UDim2.fromOffset(190, 58),
				TextSize = Theme.TextSize.Small,
				LayoutOrder = 3,
				AutoSelect = true,
				OnActivated = LevelController.again,
			}),
		}),
	})
end

return RiftResult
