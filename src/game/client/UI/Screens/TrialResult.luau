--!strict
-- Inhalt der Ergebnis-Plakette nach einer Zeitjagd (ResultScreen zeigt ihn anstelle der
-- Level-Zeilen): Zeit, Bestzeit, Platz in der Weltrangliste und die Knöpfe "Nochmal" und
-- "Zur Arena". Alles, was hier steht, hat der Server gemessen (TrialService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Theme = require(Shared.Theme)

local Badge = require(Shared.UI.Components.Badge)
local Button = require(Shared.UI.Components.Button)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)

local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)

local e = React.createElement

local function Line(props: { Label: string, LayoutOrder: number, children: any })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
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
			Size = UDim2.fromScale(0.45, 1),
		}),
		Value = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0.55, 1),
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

local function TrialResult(props: { State: { [string]: any } })
	local t = useApp.useLocale()
	local state = props.State
	local valid = state.Valid ~= false
	local level = tostring(state.TrialLevel or "")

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
			Text = t(if valid then "trial.result.title" else "trial.result.invalid.title"),
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = Theme.Colors.Brass,
			Size = UDim2.new(1, 0, 0, 42),
			LayoutOrder = 1,
		}),
		Sub = e(Label, {
			Text = level .. " · " .. t("level." .. level .. ".name"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = 2,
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
		}),
		Best = valid and e(Line, { Label = t("result.best"), LayoutOrder = 4 }, {
			Value = e(Label, {
				Text = Format.time(state.BestTime or state.Time),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Star,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 1,
			}),
		}),
		Rank = valid and e(Line, { Label = t("trial.result.rank"), LayoutOrder = 5 }, {
			Value = e(Label, {
				Text = if state.TrialRank
					then string.format(t("trial.result.place"), state.TrialRank)
					else t("trial.result.unranked"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = if state.TrialRank then Theme.Colors.Cyan else Theme.Colors.CreamMuted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 1,
			}),
		}),
		Note = e(Label, {
			Text = t(
				if not valid
					then "trial.result.invalid"
					elseif state.NewBest then "trial.result.ghost"
					else "trial.result.hint"
			),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, 0, 0, 56),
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
			Lobby = e(Button, {
				Text = t("trial.result.back"),
				Icon = "Arena",
				Variant = "Secondary",
				Size = UDim2.fromOffset(190, 58),
				TextSize = Theme.TextSize.Small,
				LayoutOrder = 1,
				OnActivated = LevelController.toLobby,
			}),
			Again = e(Button, {
				Text = t("rift.result.again"),
				Icon = "Restart",
				Variant = "Primary",
				Size = UDim2.fromOffset(190, 58),
				TextSize = Theme.TextSize.Small,
				LayoutOrder = 2,
				AutoSelect = true,
				OnActivated = LevelController.again,
			}),
		}),
	})
end

return TrialResult
