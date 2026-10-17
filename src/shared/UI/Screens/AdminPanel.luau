--!strict
-- Admin-Panel: Werkzeug für das Team (Config.Admins und Entwickler). Im Stil der Sternwarte,
-- aber deutlich als Werkzeug markiert: roter Warnstreifen "ADMIN" unter dem Titel, rote
-- Reiter, dichte Zeilen. Reiter (jeweils ein Modul unter Screens/Admin):
--   Events    Events starten / stoppen, Kapsel-Glück, Server-Momente
--   Players   Spieler ansehen, geben / nehmen, Kick, Bann (auch per UserId für Abwesende)
--   Message   Ansage an diesen oder alle Server
--   Log       Fehler aller Server und Bug-Meldungen
--   Server    Version, Place, Alter, Belegung; Lobby-Server neu starten
-- Rechts neben den Reitern: "UI ausblenden" – saubere Ansicht für Aufnahmen
-- (CleanViewController, zurück mit Umschalt + H).
-- Unten steht die Antwort des Servers auf die letzte Aktion. Das Panel rendert nur, wenn der
-- Server den Spieler als Admin markiert hat (Attribut "SF_Admin"); jede Aktion prüft der
-- Server ohnehin selbst (AdminService) und schreibt sie ins AuditLog.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local AdminController = require(Shared.Client.Controllers.AdminController)
local CleanViewController = require(Shared.Client.Controllers.CleanViewController)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local EventsTab = require(script.Parent.Admin.EventsTab)
local OtherTabs = require(script.Parent.Admin.OtherTabs)
local Parts = require(script.Parent.Admin.Parts)
local PlayersTab = require(script.Parent.Admin.PlayersTab)

local e = React.createElement

local TABS = { "Events", "Players", "Message", "Log", "Server" }
local STRIPE = 26
local TAB_HEIGHT = Parts.ControlHeight
local STATUS = 28
local CLEAN_WIDTH = 230 -- Knopf "UI ausblenden"
local RESULT_TIME = 12 -- so lange bleibt die letzte Antwort stehen

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

-- Warnstreifen: dunkle Balken an beiden Enden (wie ein Absperrband), dazwischen der Hinweis
local function Stripe(props: { Text: string })
	local function hazard(side: number)
		local bars: { [string]: any } = {}
		for index = 1, 4 do
			bars["Bar" .. index] = e("Frame", {
				BackgroundColor3 = Theme.Colors.NightDeep,
				BorderSizePixel = 0,
				Size = UDim2.new(0, 8, 1, 0),
				Position = UDim2.fromOffset(index * 16 - 6, 0),
			})
		end
		return e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 76, 1, 0),
			Position = UDim2.fromScale(if side < 0 then 0 else 1, 0),
			AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 0),
		}, bars)
	end
	return e("Frame", {
		BackgroundColor3 = Parts.Accent,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, STRIPE),
	}, {
		Left = hazard(-1),
		Right = hazard(1),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.NightDeep,
			Size = UDim2.new(1, -170, 1, 0),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
	})
end

-- Antwort des Servers auf die letzte Aktion (verschwindet nach einer Weile)
local function Status()
	local t = useApp.useLocale()
	local state: AdminController.State = useStore(AdminController.Store, function(current)
		return current
	end)
	local result = state.result
	local _, setTick = React.useState(0)
	React.useEffect(function()
		if not result then
			return
		end
		local thread = task.delay(RESULT_TIME, setTick, os.clock())
		return function()
			task.cancel(thread)
		end
	end, { result })

	local text = ""
	local color = Theme.Colors.CreamMuted
	if state.busy then
		text = string.format(t("admin.status.busy"), t("admin.action." .. state.busy))
	elseif result and os.clock() - result.At < RESULT_TIME then
		text = t("admin.action." .. result.Action) .. ": " .. t(result.Message)
		if result.Detail then
			text ..= " (" .. result.Detail .. ")"
		end
		color = if result.Ok then Theme.Colors.Mint else Theme.Colors.Danger
	end
	return e(Label, {
		Text = text,
		Font = Theme.Fonts.BodyBold,
		TextSize = Theme.TextSize.Tiny + 1,
		TextColor3 = color,
		XAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, STATUS),
		Position = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0, 1),
	})
end

local function AdminPanel(props: Props)
	local t = useApp.useLocale()
	local admin = useStore(AdminController.Store, function(current: AdminController.State)
		return current.admin
	end)
	local tab, setTab = React.useState("Events")
	local visible = props.Visible and admin

	if not admin then
		return nil
	end

	local tabs: { Parts.Option } = {}
	for _, id in TABS do
		table.insert(tabs, { Value = id, Label = t("admin.tab." .. id) })
	end

	local body: any
	if tab == "Events" then
		body = e(EventsTab, { Visible = visible })
	elseif tab == "Players" then
		body = e(PlayersTab, { Visible = visible })
	elseif tab == "Message" then
		body = e(OtherTabs.Message, { Visible = visible })
	elseif tab == "Log" then
		body = e(OtherTabs.Log, { Visible = visible })
	else
		body = e(OtherTabs.Server, { Visible = visible })
	end

	local top = STRIPE + 8 + TAB_HEIGHT + 10
	return e(Modal, {
		Visible = visible,
		Title = t("admin.title"),
		Accent = Parts.Accent,
		Width = 1040,
		Height = 650,
		Scroll = false,
		Sticky = true,
		OnClose = props.OnClose,
	}, {
		Stripe = e(Stripe, { Text = t("admin.stripe") }),
		Tabs = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, TAB_HEIGHT),
			Position = UDim2.fromOffset(0, STRIPE + 8),
		}, {
			Choice = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -(CLEAN_WIDTH + 12), 1, 0),
			}, {
				Choice = e(Parts.Choice, { Value = tab, Options = tabs, OnChange = setTab }),
			}),
			CleanView = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(0, CLEAN_WIDTH, 1, 0),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}, {
				Button = e(Parts.Button, {
					Text = t("admin.cleanView"),
					Width = CLEAN_WIDTH,
					OnActivated = function()
						props.OnClose()
						-- erst wenn das Panel zu ist, sonst bliebe es im Bild stehen
						task.defer(CleanViewController.setActive, true)
					end,
				}),
			}),
		}),
		Body = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -(top + STATUS + 4)),
			Position = UDim2.fromOffset(0, top),
		}, {
			Content = body,
		}),
		Status = e(Status),
	})
end

return AdminPanel
