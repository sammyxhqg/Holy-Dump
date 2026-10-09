--!strict
-- Einstellungen, vollständig aus Config.SettingsSchema aufgebaut.
-- Änderungen greifen sofort (Controller hören auf den SettingsStore).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local SettingsSchema = require(ReplicatedStorage.Shared.Config.SettingsSchema)
local Theme = require(ReplicatedStorage.Shared.Theme)

local SettingsStore = require(script.Parent.Parent.Parent.Stores.SettingsStore)
local Icon = require(script.Parent.Parent.Components.Icon)
local Label = require(script.Parent.Parent.Components.Label)
local Modal = require(script.Parent.Parent.Components.Modal)
local Selector = require(script.Parent.Parent.Components.Selector)
local Slider = require(script.Parent.Parent.Components.Slider)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local useApp = require(script.Parent.Parent.Hooks.useApp)

local e = React.createElement

local function Control(props: { Def: SettingsSchema.SettingDef, Value: any, T: (string) -> string })
	local def = props.Def
	local function change(value: any)
		SettingsStore.set(def.Id, value)
	end

	if def.Kind == "Slider" then
		return e(Slider, {
			Value = props.Value,
			Min = def.Min :: number,
			Max = def.Max :: number,
			Step = def.Step or 0.1,
			Format = def.Format,
			OnChange = change,
		})
	elseif def.Kind == "Toggle" then
		return e(Toggle, {
			Value = props.Value == true,
			OnLabel = props.T("settings.on"),
			OffLabel = props.T("settings.off"),
			OnChange = change,
		})
	end

	local options = {}
	for _, choice in def.Choices or {} do
		table.insert(options, { Value = choice.Value, Label = props.T(choice.LabelKey) })
	end
	return e(Selector, {
		Value = props.Value,
		Options = options,
		OnChange = change,
	})
end

local function Row(props: { Def: SettingsSchema.SettingDef, LayoutOrder: number })
	local t = useApp.useLocale()
	local value = useApp.useSetting(props.Def.Id)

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
			Text = t(props.Def.LabelKey),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(0.42, 0, 1, 0),
		}),
		Control = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0.58, 0, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
			Widget = e(Control, { Def = props.Def, Value = value, T = t }),
		}),
	})
end

-- Abschnitts-Überschrift: kleiner Stern, Titel in Messing, auslaufende Linie
local function SectionHeader(props: { Text: string, First: boolean, LayoutOrder: number })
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

local function SettingsMenu(props: { Visible: boolean, OnClose: () -> () })
	local t = useApp.useLocale()

	local children = {}
	local order = 0
	for _, category in SettingsSchema.Categories do
		order += 1
		children["Header_" .. category.Id] = e(SectionHeader, {
			Text = t(category.LabelKey),
			First = order == 1,
			LayoutOrder = order,
		})
		for _, def in SettingsSchema.List do
			if def.Category == category.Id then
				order += 1
				children["Row_" .. def.Id] = e(Row, { Def = def, LayoutOrder = order })
			end
		end
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("settings.title"),
		Accent = Theme.Colors.Star,
		OnClose = props.OnClose,
	}, children)
end

return SettingsMenu
