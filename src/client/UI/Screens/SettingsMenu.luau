--!strict
-- Einstellungen, vollständig aus Config.SettingsSchema aufgebaut.
-- Änderungen greifen sofort (Controller hören auf den SettingsStore).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local SettingsSchema = require(ReplicatedStorage.Shared.Config.SettingsSchema)
local Theme = require(ReplicatedStorage.Shared.Theme)

local SettingsStore = require(script.Parent.Parent.Parent.Stores.SettingsStore)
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
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.55,
		Size = UDim2.new(1, 0, 0, Theme.Size.RowHeight),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, Theme.Spacing.L),
			PaddingRight = UDim.new(0, Theme.Spacing.M),
		}),
		Name = e(Label, {
			Text = t(props.Def.LabelKey),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Body,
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

local function SettingsMenu(props: { Visible: boolean, OnClose: () -> () })
	local t = useApp.useLocale()

	local children = {}
	local order = 0
	for _, category in SettingsSchema.Categories do
		order += 1
		children["Header_" .. category.Id] = e(Label, {
			Text = "★  " .. t(category.LabelKey),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Star,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 40),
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
