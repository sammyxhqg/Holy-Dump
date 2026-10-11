--!strict
-- Zeilen für Listen-Menüs (Einstellungen, Entwickler-Werkzeuge): Abschnitts-Überschrift,
-- Zeile mit Bedienelement rechts, Zeile mit Knopf (sofort oder mit Sicherheitsfrage).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Button = require(script.Parent.Button)
local Icon = require(script.Parent.Icon)
local Label = require(script.Parent.Label)

local e = React.createElement

local MenuRows = {}

-- Abschnitts-Überschrift: kleiner Stern, Titel in Messing, auslaufende Linie
function MenuRows.SectionHeader(props: { Text: string, First: boolean, LayoutOrder: number })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if props.First then 26 else 44),
		LayoutOrder = props.LayoutOrder,
	}, {
		Row = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Star = e(Icon, { Name = "Star", Size = UDim2.fromOffset(16, 16), LayoutOrder = 1 }),
			Text = e(Label, {
				Text = string.upper(props.Text),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Brass,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			Line = e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				BackgroundTransparency = 0.6,
				BorderSizePixel = 0,
				Size = UDim2.new(0.6, 0, 0, 1),
				LayoutOrder = 3,
			}),
		}),
	})
end

-- Zeile: Beschriftung links, das Bedienelement (children) rechtsbündig
function MenuRows.ControlRow(props: { Label: string, LayoutOrder: number, children: any? })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.RowHeight),
		LayoutOrder = props.LayoutOrder,
	}, {
		Line = e("Frame", {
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
			Wrapped = true,
			Size = UDim2.fromScale(0.42, 1),
		}),
		Control = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0.58, 1),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
			Widget = e(React.Fragment, nil, props.children),
		}),
	})
end

-- Zeile mit einem Knopf, der erst beim zweiten Drücken auslöst (Sicherheitsfrage)
function MenuRows.ConfirmRow(props: {
	Label: string,
	ButtonText: string,
	ConfirmText: string,
	LayoutOrder: number,
	Disabled: boolean?,
	OnConfirmed: () -> (),
})
	local armed, setArmed = React.useState(false)
	-- nach ein paar Sekunden ohne zweites Drücken wieder entschärfen
	React.useEffect(function()
		if not armed then
			return
		end
		local thread = task.delay(4, setArmed, false)
		return function()
			task.cancel(thread)
		end
	end, { armed })

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.RowHeight),
		LayoutOrder = props.LayoutOrder,
	}, {
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.fromScale(0.5, 1),
		}),
		Button = e(Button, {
			Text = if armed then props.ConfirmText else props.ButtonText,
			Variant = if armed then "Primary" else "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(250, 54),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
			Disabled = props.Disabled,
			OnActivated = function()
				if armed then
					setArmed(false)
					props.OnConfirmed()
				else
					setArmed(true)
				end
			end,
		}),
	})
end

-- Zeile mit einem Knopf, der sofort auslöst
function MenuRows.ActionRow(props: {
	Label: string,
	ButtonText: string,
	LayoutOrder: number,
	OnActivated: () -> (),
})
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.RowHeight),
		LayoutOrder = props.LayoutOrder,
	}, {
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.fromScale(0.5, 1),
		}),
		Button = e(Button, {
			Text = props.ButtonText,
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(250, 54),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
			OnActivated = props.OnActivated,
		}),
	})
end

return MenuRows
