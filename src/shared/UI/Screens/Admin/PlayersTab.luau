--!strict
-- Admin-Panel, Reiter "Spieler": links die Spieler dieses Servers und die Suche nach einer
-- UserId (auch für Spieler, die nicht online sind), rechts die Übersicht des gewählten
-- Spielstands (kompakt, vom Server zusammengefasst) und die Werkzeuge dazu (PlayerTools).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local AdminController = require(Shared.Client.Controllers.AdminController)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local Parts = require(script.Parent.Parts)
local PlayerTools = require(script.Parent.PlayerTools)

local e = React.createElement

local LIST_WIDTH = 270
local ROMAN = { "I", "II", "III" }

type Entry = { UserId: number, Name: string }
type Translate = (key: string) -> string

-- Spieler auf diesem Server (auch man selbst), nach Namen sortiert
local function usePlayers(): { Entry }
	local list, setList = React.useState({} :: { Entry })
	React.useEffect(function()
		local function refresh()
			local entries: { Entry } = {}
			for _, player in Players:GetPlayers() do
				table.insert(entries, { UserId = player.UserId, Name = player.Name })
			end
			table.sort(entries, function(a, b)
				return string.lower(a.Name) < string.lower(b.Name)
			end)
			setList(entries)
		end
		refresh()
		local added = Players.PlayerAdded:Connect(refresh)
		-- beim Entfernen steht der Spieler noch in der Liste: einen Moment später nachsehen
		local removing = Players.PlayerRemoving:Connect(function()
			task.defer(refresh)
		end)
		return function()
			added:Disconnect()
			removing:Disconnect()
		end
	end, {})
	return list
end

local function joined(map: unknown, name: (id: string) -> string): string
	local parts = {}
	if type(map) == "table" then
		local ids = {}
		for id in map :: { [any]: any } do
			table.insert(ids, tostring(id))
		end
		table.sort(ids)
		for _, id in ids do
			table.insert(parts, name(id) .. " " .. Parts.number(tonumber((map :: any)[id]) or 0))
		end
	end
	return if #parts > 0 then table.concat(parts, ", ") else "-"
end

-- Die Übersicht als Zeilen Text (lässt sich markieren und kopieren)
local function summaryText(t: Translate, summary: { [string]: any }): string
	local function n(key: string): number
		return tonumber(summary[key]) or 0
	end
	local lines = {
		string.format(
			t("admin.inspect.main"),
			Parts.number(n("Stardust")),
			n("LevelsDone"),
			n("LevelsTotal"),
			Parts.span(n("PlayTime"))
		),
		string.format(t("admin.inspect.collection"), n("Creatures"), n("Slots"), n("Titles"), n("Cosmetics")),
		string.format(
			t("admin.inspect.capsules"),
			joined(summary.Capsules, function(id)
				return t("capsule." .. id .. ".name")
			end)
		),
		string.format(t("admin.inspect.rifts"), n("RiftTier"), n("RiftRuns"), n("Splinters")),
	}

	local ranks = {}
	if type(summary.Ranks) == "table" then
		local modes = {}
		for mode in summary.Ranks do
			table.insert(modes, tostring(mode))
		end
		table.sort(modes)
		for _, mode in modes do
			local standing = summary.Ranks[mode]
			local text = "-"
			if type(standing) == "table" and standing.Ranked == true then
				text = t("rank." .. tostring(standing.Rank))
				local division = tonumber(standing.Division) or 0
				if ROMAN[division] then
					text ..= " " .. ROMAN[division]
				end
				text ..= " (" .. Parts.number(tonumber(standing.Points) or 0) .. ")"
			end
			table.insert(ranks, mode .. " " .. text)
		end
	end
	table.insert(
		lines,
		string.format(t("admin.inspect.arena"), if #ranks > 0 then table.concat(ranks, ", ") else "-")
	)

	local pass = string.format(
		t("admin.inspect.pass"),
		n("PassSeason"),
		if summary.PassTier ~= nil then tostring(summary.PassTier) else "?",
		Parts.number(n("PassPoints"))
	)
	if summary.PassPremium == true then
		pass ..= " · " .. t("admin.inspect.premium")
	end
	table.insert(lines, pass)
	table.insert(
		lines,
		string.format(t("admin.inspect.shop"), n("Purchases"), Parts.number(n("Robux")), n("Streak"))
	)
	table.insert(
		lines,
		string.format(
			t("admin.inspect.currency"),
			joined(summary.Currency, function(id)
				return id
			end)
		)
	)
	local codes = {}
	if type(summary.Codes) == "table" then
		for _, code in summary.Codes do
			table.insert(codes, tostring(code))
		end
	end
	table.insert(
		lines,
		string.format(t("admin.inspect.codes"), if #codes > 0 then table.concat(codes, ", ") else "-")
	)
	table.insert(lines, string.format(t("admin.inspect.save"), n("Save")))
	return table.concat(lines, "\n")
end

local function PlayersTab(_props: { Visible: boolean })
	local t = useApp.useLocale()
	local players = usePlayers()
	local state: AdminController.State = useStore(AdminController.Store, function(current)
		return current
	end)
	local lookup, setLookup = React.useState("")
	local inspect = state.inspect
	local busy = state.busy ~= nil
	local lookupId = tonumber(lookup)

	local list: { [string]: any } = {
		Section = e(Parts.Section, { Text = t("admin.players.here"), LayoutOrder = 1 }),
	}
	for index, entry in players do
		list["P" .. entry.UserId] = e(Parts.Button, {
			Text = entry.Name,
			Fill = true,
			Left = true,
			Active = inspect ~= nil and inspect.UserId == entry.UserId,
			LayoutOrder = 1 + index,
			OnActivated = function()
				AdminController.inspect(entry.UserId)
			end,
		})
	end
	list.Section_Lookup = e(Parts.Section, { Text = t("admin.players.lookup"), LayoutOrder = 500 })
	list.Lookup = e(Parts.Input, {
		Text = lookup,
		Placeholder = t("admin.players.userid"),
		MaxLength = 16,
		Strip = "%D",
		LayoutOrder = 501,
		OnChange = setLookup,
	})
	list.Load = e(Parts.Button, {
		Text = t("admin.players.load"),
		Fill = true,
		Disabled = busy or lookupId == nil or lookupId < 1,
		LayoutOrder = 502,
		OnActivated = function()
			if lookupId then
				AdminController.inspect(lookupId)
			end
		end,
	})

	local detail: { [string]: any }
	if not inspect then
		detail = {
			Hint = e(Parts.Note, { Text = t("admin.players.pick"), LayoutOrder = 1 }),
		}
	else
		local name = inspect.Name or ("#" .. inspect.UserId)
		local head = `{name} · UserId {inspect.UserId} · `
			.. t(if inspect.Online then "admin.players.online" else "admin.players.offline")
		detail = {
			Head = e(Parts.Note, {
				Text = head,
				Bold = true,
				Color = Theme.Colors.Cream,
				LayoutOrder = 1,
			}),
			Summary = e(Parts.CopyBox, {
				Text = if inspect.Summary then summaryText(t, inspect.Summary) else t("admin.inspect.none"),
				LayoutOrder = 2,
			}),
			Give = inspect.Online and inspect.Summary and e(PlayerTools.Give, {
				UserId = inspect.UserId,
				Name = name,
				Order = 100,
			}),
			Take = inspect.Online and inspect.Summary and e(PlayerTools.Take, {
				UserId = inspect.UserId,
				Name = name,
				Summary = inspect.Summary,
				Order = 200,
			}),
			Moderate = e(PlayerTools.Moderate, {
				UserId = inspect.UserId,
				Name = name,
				Online = inspect.Online,
				Protected = inspect.Protected or inspect.UserId == Players.LocalPlayer.UserId,
				Order = 300,
			}),
		}
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		List = e(Parts.Scroll, { Size = UDim2.new(0, LIST_WIDTH, 1, 0) }, list),
		Divider = e("Frame", {
			BackgroundColor3 = Parts.Accent,
			BackgroundTransparency = 0.7,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 1, 1, 0),
			Position = UDim2.fromOffset(LIST_WIDTH + 8, 0),
		}),
		Detail = e(Parts.Scroll, {
			Size = UDim2.new(1, -(LIST_WIDTH + 18), 1, 0),
			Position = UDim2.fromOffset(LIST_WIDTH + 18, 0),
		}, detail),
	})
end

return PlayersTab
