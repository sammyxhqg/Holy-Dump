--!strict
-- Credits aus Config.Credits.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Credits = require(ReplicatedStorage.Shared.Config.Credits)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

local function CreditsMenu(props: { Visible: boolean, OnClose: () -> () })
	local t = useApp.useLocale()

	local children = {
		Logo = e(Label, {
			Text = "STARFALL",
			Font = Theme.Fonts.Logo,
			TextSize = Theme.TextSize.H1,
			TextColor3 = Theme.Colors.Star,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 2,
			Size = UDim2.new(1, 0, 0, 64),
			LayoutOrder = 0,
		}),
	}

	for index, entry in Credits do
		local names = table.clone(entry.Names or {})
		for _, key in entry.NameKeys or {} do
			table.insert(names, t(key))
		end
		children["Entry" .. index] = e("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = index,
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, Theme.Spacing.XS),
			}),
			Role = e(Label, {
				Text = string.upper(t(entry.RoleKey)),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 30),
				YAlignment = Enum.TextYAlignment.Bottom,
				LayoutOrder = 1,
			}),
			Names = e(Label, {
				Text = table.concat(names, "\n"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Cream,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.fromScale(1, 0),
				LayoutOrder = 2,
			}),
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("credits.title"),
		Accent = Theme.Colors.Brass,
		Width = 520,
		OnClose = props.OnClose,
	}, children)
end

return CreditsMenu
