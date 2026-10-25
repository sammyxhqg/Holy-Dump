--!strict
-- Einstellungen, vollständig aus Config.SettingsSchema aufgebaut.
-- Änderungen greifen sofort (Controller hören auf den SettingsStore).
-- Entwickler (Config.Developers) sehen unten zusätzlich den Abschnitt
-- "Entwickler" mit Werkzeugen wie "Spielstand zurücksetzen", "Geschenke verteilen" und
-- "Nachricht an alle" (eigene Panels, Screens/DevGiftMenu und DevMessageMenu – sie ersetzen
-- die Einstellungen, solange sie offen sind).
-- Für alle: der Abschnitt "Namensschild" mit dem VIP-Namensstil (Screens/NameStyleMenu – ohne
-- VIP als Vorschau), der Abschnitt "Hilfe" mit "Bug melden" (Screens/BugReportDialog) und ganz unten
-- dezent die Versionsnummer (Config.Version). Admins (Attribut "SF_Admin") öffnen von hier
-- das Admin-Panel (Modal "Admin", Screens/AdminPanel).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local SettingsSchema = require(ReplicatedStorage.Shared.Config.SettingsSchema)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Version = require(ReplicatedStorage.Shared.Config.Version)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Shop = require(ReplicatedStorage.Shared.Config.Shop)

local AdminController = require(ReplicatedStorage.Shared.Client.Controllers.AdminController)
local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local BugReportDialog = require(script.Parent.BugReportDialog)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)
local DevController = require(ReplicatedStorage.Shared.Client.Controllers.DevController)
local DevGiftMenu = require(script.Parent.DevGiftMenu)
local DevMessageMenu = require(script.Parent.DevMessageMenu)
local FreecamController = require(ReplicatedStorage.Shared.Client.Controllers.FreecamController)
local MenuRows = require(ReplicatedStorage.Shared.UI.Components.MenuRows)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local NameStyleMenu = require(script.Parent.NameStyleMenu)
local Selector = require(ReplicatedStorage.Shared.UI.Components.Selector)
local Slider = require(ReplicatedStorage.Shared.UI.Components.Slider)
local Toggle = require(ReplicatedStorage.Shared.UI.Components.Toggle)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

local e = React.createElement

local SectionHeader = MenuRows.SectionHeader
local ConfirmRow = MenuRows.ConfirmRow
local ActionRow = MenuRows.ActionRow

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

	return e(MenuRows.ControlRow, { Label = t(props.Def.LabelKey), LayoutOrder = props.LayoutOrder }, {
		Widget = e(Control, { Def = props.Def, Value = value, T = t }),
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

-- Hat der lokale Spieler VIP? (Attribut kommt vom Server, evtl. etwas später)
local function useVip(): boolean
	local vip, setVip = React.useState(Players.LocalPlayer:GetAttribute(Shop.VipAttribute) == true)
	React.useEffect(function()
		local connection = Players.LocalPlayer:GetAttributeChangedSignal(Shop.VipAttribute):Connect(function()
			setVip(Players.LocalPlayer:GetAttribute(Shop.VipAttribute) == true)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return vip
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
	local admin = useStore(AdminController.Store, function(state: AdminController.State)
		return state.admin
	end)
	local vip = useVip()
	-- Ein Panel liegt anstelle der Einstellungen: "Bug" | "NameStyle" (alle), "Gifts" | "Message"
	-- (Entwickler)
	local panel, setPanel = React.useState(nil :: string?)
	React.useEffect(function()
		if not props.Visible then
			setPanel(nil)
		end
	end, { props.Visible })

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

	-- Namensschild: VIP-Namensstil (ohne VIP: ansehen)
	children.Header_NameStyle = e(SectionHeader, {
		Text = t("namestyle.settings.header"),
		First = false,
		LayoutOrder = order + 1,
	})
	children.Row_NameStyle = e(ActionRow, {
		Label = t("namestyle.settings.row"),
		ButtonText = if vip then t("namestyle.settings.button") else t("namestyle.settings.look"),
		LayoutOrder = order + 2,
		OnActivated = function()
			setPanel("NameStyle")
		end,
	})
	order += 2

	-- Hilfe: Bug melden (alle), Admin-Panel (nur Admins)
	children.Header_Help = e(SectionHeader, {
		Text = t("settings.category.help"),
		First = false,
		LayoutOrder = order + 1,
	})
	children.Row_Bug = e(ActionRow, {
		Label = t("bugreport.row"),
		ButtonText = t("bugreport.button"),
		LayoutOrder = order + 2,
		OnActivated = function()
			setPanel("Bug")
		end,
	})
	if admin then
		children.Row_Admin = e(ActionRow, {
			Label = t("admin.settings.row"),
			ButtonText = t("admin.settings.button"),
			LayoutOrder = order + 3,
			OnActivated = function()
				AppStore:set({ modal = "Admin" })
			end,
		})
	end
	order += 3
	-- Versionsnummer, dezent am Ende der Liste
	children.Version = e(Label, {
		Text = string.format(t("version.label"), Version.Number)
			.. (if Places.Environment == "Dev" then " · DEV" else ""),
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = Theme.Colors.CreamMuted,
		TextTransparency = 0.3,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 1000,
	})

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
		for index, action in
			{
				"GrantStardust",
				"GrantCapsules",
				"GrantCreatures",
				"GrantSplinters",
				"IslandSkip",
				"ResetRifts",
			}
		do
			children["Row_Dev" .. action] = e(ActionRow, {
				Label = t("settings.dev." .. action),
				ButtonText = t("settings.dev.grant.button"),
				LayoutOrder = order + 4 + index,
				OnActivated = function()
					DevController.grant(action)
				end,
			})
		end
		children.Row_DevGift = e(ActionRow, {
			Label = t("settings.dev.gift"),
			ButtonText = t("settings.dev.gift.button"),
			LayoutOrder = order + 12,
			OnActivated = function()
				setPanel("Gifts")
			end,
		})
		children.Row_DevMessage = e(ActionRow, {
			Label = t("settings.dev.message"),
			ButtonText = t("settings.dev.message.button"),
			LayoutOrder = order + 13,
			OnActivated = function()
				setPanel("Message")
			end,
		})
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

	local open = if developer or panel == "Bug" or panel == "NameStyle" then panel else nil
	local function back()
		setPanel(nil)
	end
	return e(React.Fragment, nil, {
		Settings = e(Modal, {
			Visible = props.Visible and open == nil,
			Title = t("settings.title"),
			Accent = Theme.Colors.Star,
			OnClose = props.OnClose,
		}, children),
		-- schließen führt zurück in die Einstellungen
		Bug = e(BugReportDialog, {
			Visible = props.Visible and open == "Bug",
			OnClose = back,
		}),
		NameStyle = e(NameStyleMenu, {
			Visible = props.Visible and open == "NameStyle",
			OnClose = back,
		}),
		Gifts = developer and e(DevGiftMenu, {
			Visible = props.Visible and open == "Gifts",
			OnClose = back,
		}),
		Message = developer and e(DevMessageMenu, {
			Visible = props.Visible and open == "Message",
			OnClose = back,
		}),
	})
end

return SettingsMenu
