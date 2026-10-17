--!strict
-- Admin-Panel, Reiter "Events": Event-Typen aus Config.Events starten und stoppen (hier oder
-- auf allen Servern, mit Wunschdauer), Kapsel-Glück setzen, Server-Momente auslösen. Was
-- gerade in diesem Place läuft, kommt aus dem EventController.
-- Ganz oben die hervorgehobene Szene (Config.AdminTools.Featured, die Kürbisnacht): ein Knopf
-- startet sie mit Rückfrage auf allen Lobby-Servern, einer nur hier zum Testen, einer nimmt das
-- Kürbistor wieder weg. Dazu der Stand: läuft das Event, steht das Tor, läuft die Szene.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AdminTools = require(Shared.Config.AdminTools)
local Events = require(Shared.Config.Events)
local Moments = require(Shared.Config.Moments)
local Theme = require(Shared.Theme)

local AdminController = require(Shared.Client.Controllers.AdminController)
local EventController = require(Shared.Client.Controllers.EventController)
local Slider = require(Shared.UI.Components.Slider)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local Parts = require(script.Parent.Parts)

local e = React.createElement

-- Event-Typen in fester Reihenfolge; der Server-Moment hat unten seinen eigenen Abschnitt
local TYPES: { string } = {}
for id in Events.Types do
	if id ~= "Moment" then
		table.insert(TYPES, id)
	end
end
table.sort(TYPES)

-- Zähler, der jede Sekunde weiterläuft, solange active gilt (für Restzeiten)
local function useSeconds(active: boolean): number
	local tick, setTick = React.useState(0)
	React.useEffect(function()
		if not active then
			return
		end
		local alive = true
		task.spawn(function()
			while alive do
				task.wait(1)
				if alive then
					setTick(function(value: number)
						return value + 1
					end)
				end
			end
		end)
		return function()
			alive = false
		end
	end, { active })
	return tick
end

local function EventsTab(props: { Visible: boolean })
	local t = useApp.useLocale()
	local state: EventController.State = useStore(EventController.Store, function(current)
		return current
	end)
	local busy = useStore(AdminController.Store, function(current: AdminController.State)
		return current.busy ~= nil
	end)
	useSeconds(props.Visible)

	local scope, setScope = React.useState("Here")
	local durationKey, setDurationKey = React.useState("0")
	local luck, setLuck = React.useState(2)
	local moment, setMoment = React.useState("")

	local everywhere = scope == "All"
	local where: AdminController.Scope = if everywhere then "All" else "Here"
	-- "0" = die Dauer, die beim Event steht
	local duration: number? = if durationKey == "0" then nil else tonumber(durationKey)
	local now = EventController.now()

	local durations: { Parts.Option } = { { Value = "0", Label = t("admin.events.duration.default") } }
	for _, seconds in AdminTools.Durations do
		table.insert(durations, { Value = tostring(seconds), Label = Parts.span(seconds) })
	end

	-- Die hervorgehobene Szene (Kürbisnacht): Stand aus dem Ordner SF_World (nur in der Lobby)
	local featured = AdminTools.Featured
	local world = ReplicatedStorage:FindFirstChild(Moments.Folder)
	local eventOn = false
	for _, event in state.active do
		if event.Type == featured.Event and event.EndsAt > now then
			eventOn = true
		end
	end
	local function yesNo(value: boolean): string
		return t(if value then "admin.featured.yes" else "admin.featured.no")
	end
	local status = if world
		then string.format(
			t("admin.featured.status"),
			yesNo(eventOn),
			yesNo(world:GetAttribute("Flag_" .. featured.Flag) == true),
			yesNo(world:GetAttribute("HollowOpen") == true),
			yesNo(world:GetAttribute("Moment") == featured.Moment)
		)
		else t("admin.featured.lobbyOnly")

	local children: { [string]: any } = {
		Section_Featured = e(Parts.Section, { Text = t("admin.featured.title"), LayoutOrder = -10 }),
		Row_FeaturedAll = e(
			Parts.Row,
			{ Label = t("admin.featured.all"), LabelWidth = 0.4, LayoutOrder = -9 },
			{
				Start = e(Parts.Button, {
					Text = t("admin.featured.start"),
					Width = 330,
					Confirm = true,
					ConfirmText = t("admin.featured.confirm"),
					Disabled = busy or world == nil,
					LayoutOrder = 1,
					OnActivated = function()
						AdminController.moment(featured.Moment, "All")
					end,
				}),
			}
		),
		Row_FeaturedHere = e(
			Parts.Row,
			{ Label = t("admin.featured.here"), LabelWidth = 0.4, LayoutOrder = -8 },
			{
				Test = e(Parts.Button, {
					Text = t("admin.featured.test"),
					Width = 160,
					Disabled = busy or world == nil,
					LayoutOrder = 1,
					OnActivated = function()
						AdminController.moment(featured.Moment, "Here")
					end,
				}),
				ResetHere = e(Parts.Button, {
					Text = t("admin.featured.resetHere"),
					Width = 160,
					Confirm = true,
					Disabled = busy or world == nil,
					LayoutOrder = 2,
					OnActivated = function()
						AdminController.moment(featured.Moment, "Here", true)
					end,
				}),
			}
		),
		Row_FeaturedReset = e(
			Parts.Row,
			{ Label = t("admin.featured.reset"), LabelWidth = 0.4, LayoutOrder = -7 },
			{
				Reset = e(Parts.Button, {
					Text = t("admin.featured.resetAll"),
					Width = 220,
					Confirm = true,
					Danger = true,
					Disabled = busy or world == nil,
					LayoutOrder = 1,
					OnActivated = function()
						AdminController.moment(featured.Moment, "All", true)
					end,
				}),
			}
		),
		Note_FeaturedStatus = e(Parts.Note, { Text = status, Bold = true, LayoutOrder = -6 }),
		Note_Featured = e(Parts.Note, {
			Text = t(if eventOn then "admin.featured.hint" else "admin.featured.eventOff"),
			Color = if eventOn then Theme.Colors.CreamMuted else Parts.Accent,
			LayoutOrder = -5,
		}),
		Section_Options = e(Parts.Section, { Text = t("admin.events.options"), LayoutOrder = 1 }),
		Row_Scope = e(Parts.Row, { Label = t("admin.scope"), LayoutOrder = 2 }, {
			Choice = e(Parts.Choice, {
				Value = scope,
				Options = {
					{ Value = "Here", Label = t("admin.scope.here") },
					{ Value = "All", Label = t("admin.scope.all") },
				},
				OnChange = setScope,
			}),
		}),
		Row_Duration = e(Parts.Row, { Label = t("admin.events.duration"), LayoutOrder = 3 }, {
			Choice = e(Parts.Choice, { Value = durationKey, Options = durations, OnChange = setDurationKey }),
		}),
		Section_List = e(Parts.Section, { Text = t("admin.events.list"), LayoutOrder = 10 }),
	}

	for index, id in TYPES do
		local def = Events.Types[id]
		local running: EventController.ActiveEvent? = nil
		for _, event in state.active do
			if event.Type == id and event.EndsAt > now then
				running = event
			end
		end
		local label = t(def.NameKey) .. " (" .. table.concat(def.Places, ", ") .. ")"
		if running then
			label ..= " · " .. string.format(t("admin.events.running"), Parts.span(running.EndsAt - now))
		end
		children["Row_" .. id] = e(Parts.Row, { Label = label, LabelWidth = 0.6, LayoutOrder = 10 + index }, {
			Start = e(Parts.Button, {
				Text = t("admin.events.start"),
				Width = 110,
				Confirm = everywhere,
				Disabled = busy,
				LayoutOrder = 1,
				OnActivated = function()
					if id == "NovaRain" then
						AdminController.novaRain(where, duration)
					else
						AdminController.event("Start", id, where, duration)
					end
				end,
			}),
			Stop = e(Parts.Button, {
				Text = t("admin.events.stop"),
				Width = 110,
				Confirm = true,
				Disabled = busy,
				LayoutOrder = 2,
				OnActivated = function()
					AdminController.event("Stop", id, where, nil)
				end,
			}),
		})
	end

	-- Kapsel-Glück
	local limits = AdminTools.Luck
	local current = state.modifiers.CapsuleLuck or 1
	children.Section_Luck = e(Parts.Section, { Text = t("admin.luck.title"), LayoutOrder = 100 })
	children.Row_Luck = e(Parts.Row, {
		Label = string.format(t("admin.luck.current"), string.format("%.1f", current)),
		LayoutOrder = 101,
	}, {
		Slider = e(Slider, {
			Value = luck,
			Min = limits.Min,
			Max = limits.Max,
			Step = limits.Step,
			Format = "Multiplier",
			LayoutOrder = 1,
			OnChange = function(value: number)
				local snapped = math.floor(value / limits.Step + 0.5) * limits.Step
				setLuck(math.clamp(snapped, limits.Min, limits.Max))
			end,
		}),
		Set = e(Parts.Button, {
			Text = t("admin.luck.set"),
			Width = 110,
			Confirm = everywhere,
			Disabled = busy,
			LayoutOrder = 2,
			OnActivated = function()
				AdminController.luck(luck, duration, where)
			end,
		}),
		Reset = e(Parts.Button, {
			Text = t("admin.luck.reset"),
			Width = 130,
			Confirm = true,
			Disabled = busy,
			LayoutOrder = 3,
			OnActivated = function()
				AdminController.luck(1, nil, where)
			end,
		}),
	})
	children.Note_Luck = e(Parts.Note, { Text = t("admin.luck.hint"), LayoutOrder = 102 })

	-- Server-Momente
	local known: { Parts.Option } = {}
	for _, id in AdminTools.Moments do
		table.insert(known, { Value = id, Label = id })
	end
	children.Section_Moment = e(Parts.Section, { Text = t("admin.moment.title"), LayoutOrder = 200 })
	children.Row_Moment = e(Parts.Row, { Label = t("admin.moment.id"), LayoutOrder = 201 }, {
		Known = #known > 0
			and e(Parts.Choice, { Value = moment, Options = known, LayoutOrder = 1, OnChange = setMoment }),
		Box = e(Parts.Input, {
			Text = moment,
			Placeholder = t("admin.moment.placeholder"),
			Width = 220,
			MaxLength = 40,
			Strip = "[^%w_]",
			LayoutOrder = 2,
			OnChange = setMoment,
		}),
		Go = e(Parts.Button, {
			Text = t("admin.moment.go"),
			Width = 130,
			Confirm = everywhere,
			Disabled = busy or moment == "",
			LayoutOrder = 3,
			OnActivated = function()
				AdminController.moment(moment, where)
			end,
		}),
	})
	children.Note_Moment = e(Parts.Note, {
		Text = t("admin.moment.hint"),
		Color = Theme.Colors.CreamMuted,
		LayoutOrder = 202,
	})

	return e(Parts.Scroll, nil, children)
end

return EventsTab
