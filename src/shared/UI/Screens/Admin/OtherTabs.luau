--!strict
-- Admin-Panel, die kleineren Reiter:
--   Message  Ansage an diesen oder alle Server (der Server filtert den Text)
--   Log      neueste Fehler aller Server und Bug-Meldungen der Spieler, zum Kopieren
--   Server   Version, Place, Alter und Belegung dieses Servers; Neustart der Lobby-Server

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local DevMessages = require(Shared.Config.DevMessages)
local Theme = require(Shared.Theme)
local Version = require(Shared.Config.Version)

local AdminController = require(Shared.Client.Controllers.AdminController)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local Parts = require(script.Parent.Parts)

local e = React.createElement

local OtherTabs = {}

local function useAdminState(): AdminController.State
	return useStore(AdminController.Store, function(current: AdminController.State)
		return current
	end)
end

---------------------------------------------------------------------------
-- Ansage
---------------------------------------------------------------------------

function OtherTabs.Message(_props: { Visible: boolean })
	local t = useApp.useLocale()
	local state = useAdminState()
	local text, setText = React.useState("")
	local scope, setScope = React.useState("Here")
	local length = utf8.len(text) or 0

	return e(Parts.Scroll, nil, {
		Section = e(Parts.Section, { Text = t("admin.message.title"), LayoutOrder = 1 }),
		Hint = e(Parts.Note, { Text = t("admin.message.hint"), LayoutOrder = 2 }),
		Box = e(Parts.Input, {
			Text = text,
			Placeholder = t("admin.message.placeholder"),
			Height = 96,
			MaxLength = DevMessages.MaxLength,
			LayoutOrder = 3,
			OnChange = setText,
		}),
		Count = e(Parts.Note, {
			Text = length .. " / " .. DevMessages.MaxLength,
			Color = if length >= DevMessages.MaxLength then Theme.Colors.Danger else Theme.Colors.CreamMuted,
			LayoutOrder = 4,
		}),
		Scope = e(Parts.Row, { Label = t("admin.scope"), LayoutOrder = 5 }, {
			Choice = e(Parts.Choice, {
				Value = scope,
				Options = {
					{ Value = "Here", Label = t("admin.scope.here") },
					{ Value = "All", Label = t("admin.scope.all") },
				},
				OnChange = setScope,
			}),
		}),
		Send = e(Parts.Row, { Label = t("admin.message.send.label"), LabelWidth = 0.7, LayoutOrder = 6 }, {
			Go = e(Parts.Button, {
				Text = t("admin.message.send"),
				Width = 150,
				Confirm = true,
				Disabled = state.busy ~= nil or string.match(text, "%S") == nil,
				OnActivated = function()
					AdminController.announce(text, if scope == "All" then "All" else "Here")
					setText("")
				end,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Fehler und Bug-Meldungen
---------------------------------------------------------------------------

local function errorText(entry: { [string]: any }): (string, string)
	local head = string.format(
		"%sx · %s · %s · v%s · %s",
		tostring(entry.Count or 1),
		tostring(entry.Source or "?"),
		tostring(entry.Place or "?"),
		tostring(entry.Version or "?"),
		Parts.stamp(tonumber(entry.Last) or 0)
	)
	if type(entry.Platform) == "string" then
		head ..= " · " .. entry.Platform
	end
	if type(entry.UserId) == "number" then
		head ..= " · UserId " .. entry.UserId
	end
	local body = tostring(entry.Message or "")
	if type(entry.Trace) == "string" and entry.Trace ~= "" then
		body ..= "\n" .. entry.Trace
	end
	return head, body
end

local function reportText(entry: { [string]: any }): (string, string)
	local head = string.format(
		"%s · %s · v%s · UserId %s",
		Parts.stamp(tonumber(entry.At) or 0),
		tostring(entry.Place or "?"),
		tostring(entry.Version or "?"),
		tostring(entry.UserId or "?")
	)
	if type(entry.Level) == "string" then
		head ..= " · " .. entry.Level
	end
	if type(entry.Platform) == "string" then
		head ..= " · " .. entry.Platform
	end
	return head, tostring(entry.Text or "")
end

function OtherTabs.Log(props: { Visible: boolean })
	local t = useApp.useLocale()
	local state = useAdminState()
	local kind, setKind = React.useState("Errors")
	local loaded = if kind == "Errors" then state.errorsLoaded else state.reportsLoaded

	-- beim ersten Öffnen eines Protokolls laden
	React.useEffect(function()
		if props.Visible and not loaded then
			AdminController.loadLog(if kind == "Errors" then "Errors" else "Reports")
		end
	end, { props.Visible, kind } :: { any })

	local entries = if kind == "Errors" then state.errors else state.reports
	local children: { [string]: any } = {}
	if not loaded then
		children.Empty = e(Parts.Note, { Text = t("admin.log.loading"), LayoutOrder = 1 })
	elseif #entries == 0 then
		children.Empty = e(Parts.Note, { Text = t("admin.log.empty"), LayoutOrder = 1 })
	end
	for index, entry in entries do
		local head, body
		if kind == "Errors" then
			head, body = errorText(entry)
		else
			head, body = reportText(entry)
		end
		-- Kopfzeile und Text in einem Feld: so kopiert man den ganzen Eintrag auf einmal
		children["Entry" .. index] = e(Parts.CopyBox, {
			Text = head .. "\n" .. body,
			Color = if kind == "Errors" and entry.Source == "Client"
				then Theme.Colors.StarPale
				else Theme.Colors.Cream,
			LayoutOrder = index,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Bar = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, Parts.ControlHeight),
		}, {
			Kinds = e(Parts.Choice, {
				Value = kind,
				Options = {
					{ Value = "Errors", Label = t("admin.log.errors") },
					{ Value = "Reports", Label = t("admin.log.reports") },
				},
				OnChange = setKind,
			}),
			Reload = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(170, Parts.ControlHeight),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}, {
				Button = e(Parts.Button, {
					Text = t("admin.log.reload"),
					Fill = true,
					Disabled = state.busy ~= nil,
					OnActivated = function()
						AdminController.loadLog(if kind == "Errors" then "Errors" else "Reports")
					end,
				}),
			}),
		}),
		List = e(Parts.Scroll, {
			Size = UDim2.new(1, 0, 1, -(Parts.ControlHeight + 8)),
			Position = UDim2.fromOffset(0, Parts.ControlHeight + 8),
		}, children),
	})
end

---------------------------------------------------------------------------
-- Server
---------------------------------------------------------------------------

function OtherTabs.Server(props: { Visible: boolean })
	local t = useApp.useLocale()
	local state = useAdminState()
	local count, setCount = React.useState(#Players:GetPlayers())
	local now, setNow = React.useState(workspace:GetServerTimeNow())

	React.useEffect(function()
		if not props.Visible then
			return
		end
		AdminController.sync()
		local alive = true
		task.spawn(function()
			while alive do
				setCount(#Players:GetPlayers())
				setNow(workspace:GetServerTimeNow())
				task.wait(1)
			end
		end)
		return function()
			alive = false
		end
	end, { props.Visible })

	local server = state.server
	local function line(key: string, value: string, order: number)
		return e(Parts.Row, { Label = t(key), LayoutOrder = order }, {
			Value = e(Parts.Note, { Text = value, Bold = true, Color = Theme.Colors.Cream }),
		})
	end
	local place = if server then server.Place else "?"
	if server and server.Reserved then
		place ..= " · " .. t("admin.server.reserved")
	end

	return e(Parts.Scroll, nil, {
		Section = e(Parts.Section, { Text = t("admin.server.title"), LayoutOrder = 1 }),
		Version = line("admin.server.version", `{Version.Number} ({Version.Name})`, 2),
		Place = line("admin.server.place", place, 3),
		Build = line("admin.server.build", if server then tostring(server.PlaceVersion) else "?", 4),
		Age = line(
			"admin.server.age",
			if server and server.StartedAt > 0 then Parts.span(now - server.StartedAt) else "?",
			5
		),
		Players = line("admin.server.players", `{count} / {Players.MaxPlayers}`, 6),
		Job = line("admin.server.job", if server and server.Job ~= "" then server.Job else "-", 7),

		Section_Restart = e(Parts.Section, { Text = t("admin.restart.title"), LayoutOrder = 20 }),
		Hint = e(Parts.Note, { Text = t("admin.restart.hint"), LayoutOrder = 21 }),
		Restart = e(Parts.Row, { Label = t("admin.restart.label"), LabelWidth = 0.6, LayoutOrder = 22 }, {
			Go = e(Parts.Button, {
				Text = t("admin.restart.go"),
				Width = 220,
				Confirm = true,
				Disabled = state.busy ~= nil,
				OnActivated = AdminController.restart,
			}),
		}),
	})
end

return OtherTabs
