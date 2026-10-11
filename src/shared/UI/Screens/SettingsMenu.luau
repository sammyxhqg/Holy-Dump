--!strict
-- Einstellungen, vollständig aus Config.SettingsSchema aufgebaut.
-- Änderungen greifen sofort (Controller hören auf den SettingsStore).
-- Entwickler (Config.Developers) sehen unten zusätzlich den Abschnitt
-- "Entwickler" mit Werkzeugen wie "Spielstand zurücksetzen".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local SettingsSchema = require(ReplicatedStorage.Shared.Config.SettingsSchema)
local Theme = require(ReplicatedStorage.Shared.Theme)

local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local DevController = require(ReplicatedStorage.Shared.Client.Controllers.DevController)
local FreecamController = require(ReplicatedStorage.Shared.Client.Controllers.FreecamController)
local Icon = require(ReplicatedStorage.Shared.UI.Components.Icon)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local Selector = require(ReplicatedStorage.Shared.UI.Components.Selector)
local Slider = require(ReplicatedStorage.Shared.UI.Components.Slider)
local Toggle = require(ReplicatedStorage.Shared.UI.Components.Toggle)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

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

-- Zeile mit einem Knopf, der erst beim zweiten Drücken auslöst (Sicherheitsfrage)
local function ConfirmRow(props: {
	Label: string,
	ButtonText: string,
	ConfirmText: string,
	LayoutOrder: number,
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
local function ActionRow(
	props: { Label: string, ButtonText: string, LayoutOrder: number, OnActivated: () -> () }
)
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

-- Ist der lokale Spieler Entwickler? (Attribut kommt vom Server, evtl. etwas später)
local function useDeveloper(): boolean
	local developer, setDeveloper = React.useState(DevController.isDeveloper())
	React.useEffect(function()
		setDeveloper(DevController.isDeveloper())
		local connection = Players.LocalPlayer:GetAttributeChangedSignal("SF_Dev"):Connect(function()
			setDeveloper(DevController.isDeveloper())
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return developer
end

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
	-- Entwickler: alle Menüs schließen und zurück ins Spiel (danach startet die freie Kamera)
	OnDismiss: (() -> ())?,
}

local function SettingsMenu(props: Props)
	local t = useApp.useLocale()
	local developer = useDeveloper()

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

	if developer then
		children.Header_Dev = e(SectionHeader, {
			Text = t("settings.category.dev"),
			First = false,
			LayoutOrder = order + 1,
		})
		children.Row_DevReset = e(ConfirmRow, {
			Label = t("settings.dev.reset"),
			ButtonText = t("settings.dev.reset.button"),
			ConfirmText = t("settings.dev.reset.confirm"),
			LayoutOrder = order + 2,
			OnConfirmed = DevController.resetData,
		})
		children.Row_DevRestart = e(ConfirmRow, {
			Label = t("settings.dev.restart"),
			ButtonText = t("settings.dev.restart.button"),
			ConfirmText = t("settings.dev.reset.confirm"),
			LayoutOrder = order + 3,
			OnConfirmed = DevController.restartLobbies,
		})
		-- Testmaterial für die Sammlung
		for index, action in { "GrantStardust", "GrantCapsules", "GrantCreatures" } do
			children["Row_Dev" .. action] = e(ActionRow, {
				Label = t("settings.dev." .. action),
				ButtonText = t("settings.dev.grant.button"),
				LayoutOrder = order + 4 + index,
				OnActivated = function()
					DevController.grant(action)
				end,
			})
		end
		local dismiss = props.OnDismiss
		if dismiss then
			children.Row_DevFreecam = e(ActionRow, {
				Label = t("settings.dev.freecam"),
				ButtonText = t("settings.dev.freecam.button"),
				LayoutOrder = order + 4,
				OnActivated = function()
					dismiss()
					-- erst wenn das Menü zu ist: die freie Kamera startet nur ohne offenes Menü
					task.defer(FreecamController.setActive, true)
				end,
			})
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
