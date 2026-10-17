--!strict
-- Admin-Panel, Reiter "Spieler": die Werkzeuge zu einem gewählten Spieler – Geben, Nehmen,
-- Kick, Bann, Entbannen. Jedes liefert Zeilen für die Liste rechts (Order = erste
-- LayoutOrder). Alles, was etwas wegnimmt oder jemanden entfernt, löst erst beim zweiten
-- Drücken aus; geprüft wird auf dem Server (AdminService, Config.AdminTools).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AdminTools = require(Shared.Config.AdminTools)
local Capsules = require(Shared.Config.Capsules)
local Creatures = require(Shared.Config.Creatures)
local Events = require(Shared.Config.Events)
local Seasons = require(Shared.Config.Seasons)

local AdminController = require(Shared.Client.Controllers.AdminController)
local Selector = require(Shared.UI.Components.Selector)
local useApp = require(Shared.UI.Hooks.useApp)

local Parts = require(script.Parent.Parts)

local e = React.createElement

type Translate = (key: string) -> string

local PlayerTools = {}

-- Der gewählte Wert, falls es ihn in der Liste (noch) gibt – sonst der erste
local function pick(options: { Selector.Option }, value: string): string
	for _, option in options do
		if option.Value == value then
			return value
		end
	end
	return if options[1] then options[1].Value else ""
end

local function sorted(keys: { string }): { string }
	table.sort(keys)
	return keys
end

-- Angezeigter Name einer Sache (Kapsel, Währung, Sternwesen-Art, Kosmetik)
local function nameOf(t: Translate, kind: string, id: string): string
	if kind == "Capsule" then
		return t("capsule." .. id .. ".name")
	elseif kind == "Creature" then
		return t("creature." .. id .. ".name")
	elseif kind == "Currency" then
		local def = Events.Currencies[id]
		return if def then t(def.NameKey) else id
	elseif kind == "Cosmetic" then
		local def = Seasons.CosmeticById[id]
		return if def then t(def.NameKey) else id
	end
	return id
end

-- Alles, was es von einer Art gibt (zum Geben)
local function catalog(t: Translate, kind: string): { Selector.Option }
	local options: { Selector.Option } = {}
	if kind == "Capsule" then
		for _, def in Capsules.List do
			table.insert(options, { Value = def.Id, Label = nameOf(t, kind, def.Id) })
		end
	elseif kind == "Creature" then
		for _, def in Creatures.List do
			table.insert(options, { Value = def.Id, Label = nameOf(t, kind, def.Id) })
		end
	elseif kind == "Currency" then
		local ids = {}
		for id in Events.Currencies do
			table.insert(ids, id)
		end
		for _, id in sorted(ids) do
			table.insert(options, { Value = id, Label = nameOf(t, kind, id) })
		end
	elseif kind == "Cosmetic" then
		local ids = {}
		for id in Seasons.CosmeticById do
			table.insert(ids, id)
		end
		for _, id in sorted(ids) do
			table.insert(options, { Value = id, Label = nameOf(t, kind, id) })
		end
	end
	return options
end

local function kindOptions(t: Translate, kinds: { string }): { Selector.Option }
	local options: { Selector.Option } = {}
	for _, kind in kinds do
		table.insert(options, { Value = kind, Label = t("admin.kind." .. kind) })
	end
	return options
end

---------------------------------------------------------------------------
-- Geben
---------------------------------------------------------------------------

function PlayerTools.Give(props: { UserId: number, Name: string, Order: number })
	local t = useApp.useLocale()
	local busy = AdminController.Store:get().busy ~= nil
	local kind, setKind = React.useState("Stardust")
	local item, setItem = React.useState("")
	local amount, setAmount = React.useState("")
	local nova, setNova = React.useState(false)

	local items = catalog(t, kind)
	local chosen = pick(items, item)
	local limits = (AdminTools.Give :: any)[kind]
	local amounts: { Parts.Option } = {}
	for _, value in limits.Amounts do
		table.insert(amounts, { Value = tostring(value), Label = Parts.number(value) })
	end
	local count = tonumber(pick(amounts, amount)) or 1
	local what = if #items > 0 then nameOf(t, kind, chosen) else t("admin.kind." .. kind)
	local order = props.Order

	return e(React.Fragment, nil, {
		Give_Section = e(Parts.Section, { Text = t("admin.give.title"), LayoutOrder = order }),
		Give_Kind = e(Parts.Row, { Label = t("admin.tool.kind"), LayoutOrder = order + 1 }, {
			Selector = e(Selector, {
				Value = kind,
				Options = kindOptions(t, AdminTools.GiveKinds),
				OnChange = setKind,
			}),
		}),
		Give_Item = #items > 0 and e(Parts.Row, { Label = t("admin.tool.item"), LayoutOrder = order + 2 }, {
			Nova = kind == "Creature" and e(Parts.Button, {
				Text = t("rarity.nova"),
				Active = nova,
				LayoutOrder = 1,
				OnActivated = function()
					setNova(not nova)
				end,
			}),
			Selector = e(Selector, { Value = chosen, Options = items, LayoutOrder = 2, OnChange = setItem }),
		}),
		Give_Amount = #amounts > 1
			and e(Parts.Row, { Label = t("admin.tool.amount"), LayoutOrder = order + 3 }, {
				Choice = e(
					Parts.Choice,
					{ Value = tostring(count), Options = amounts, OnChange = setAmount }
				),
			}),
		Give_Go = e(Parts.Row, {
			Label = string.format(t("admin.give.label"), `{Parts.number(count)} × {what}`, props.Name),
			LabelWidth = 0.7,
			LayoutOrder = order + 4,
		}, {
			Go = e(Parts.Button, {
				Text = t("admin.give.go"),
				Width = 150,
				Confirm = true,
				Disabled = busy,
				OnActivated = function()
					AdminController.give(props.UserId, {
						Kind = kind,
						Id = if #items > 0 then chosen else nil,
						Amount = count,
						Nova = kind == "Creature" and nova,
					})
				end,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Nehmen
---------------------------------------------------------------------------

-- Was der Spieler von einer Art besitzt (aus der Übersicht des Servers)
local function owned(t: Translate, kind: string, summary: { [string]: any }): { Selector.Option }
	local options: { Selector.Option } = {}
	if kind == "Capsule" or kind == "Currency" then
		local held = if kind == "Capsule" then summary.Capsules else summary.Currency
		local ids = {}
		if type(held) == "table" then
			for id in held do
				table.insert(ids, tostring(id))
			end
		end
		for _, id in sorted(ids) do
			table.insert(options, {
				Value = id,
				Label = nameOf(t, kind, id) .. " (" .. Parts.number(tonumber(held[id]) or 0) .. ")",
			})
		end
	elseif kind == "Creature" then
		local list = summary.CreatureList
		if type(list) == "table" then
			for _, creature in list do
				if type(creature) == "table" and type(creature.Uuid) == "string" then
					local label = nameOf(t, kind, tostring(creature.Kind)) .. " " .. tostring(creature.Level)
					if creature.Nova == true then
						label ..= " " .. t("rarity.nova")
					end
					-- das Ende der Id unterscheidet zwei gleiche Sternwesen
					label ..= " #" .. string.sub(creature.Uuid, -4)
					table.insert(options, { Value = creature.Uuid, Label = label })
				end
			end
		end
	elseif kind == "Cosmetic" then
		local list = summary.CosmeticList
		if type(list) == "table" then
			for _, id in list do
				if type(id) == "string" then
					table.insert(options, { Value = id, Label = nameOf(t, kind, id) })
				end
			end
		end
	end
	return options
end

function PlayerTools.Take(props: { UserId: number, Name: string, Summary: { [string]: any }, Order: number })
	local t = useApp.useLocale()
	local busy = AdminController.Store:get().busy ~= nil
	local kind, setKind = React.useState("Stardust")
	local item, setItem = React.useState("")
	local amount, setAmount = React.useState("")

	local items = owned(t, kind, props.Summary)
	local chosen = pick(items, item)
	local counted = kind == "Stardust" or kind == "Capsule" or kind == "Currency"
	local needsItem = kind ~= "Stardust"
	local count = tonumber(amount)
	local ready = (not needsItem or #items > 0) and (not counted or (count ~= nil and count >= 1))
	local order = props.Order

	local what = if needsItem and #items > 0 then nameOf(t, kind, chosen) else t("admin.kind." .. kind)
	if kind == "Creature" and #items > 0 then
		-- bei Sternwesen zählt das eine gewählte: so, wie es in der Auswahl steht
		for _, option in items do
			if option.Value == chosen then
				what = option.Label
			end
		end
	end

	return e(React.Fragment, nil, {
		Take_Section = e(Parts.Section, { Text = t("admin.take.title"), LayoutOrder = order }),
		Take_Kind = e(Parts.Row, { Label = t("admin.tool.kind"), LayoutOrder = order + 1 }, {
			Selector = e(Selector, {
				Value = kind,
				Options = kindOptions(t, AdminTools.TakeKinds),
				OnChange = setKind,
			}),
		}),
		Take_Item = needsItem and e(Parts.Row, { Label = t("admin.tool.item"), LayoutOrder = order + 2 }, {
			Selector = #items > 0 and e(Selector, { Value = chosen, Options = items, OnChange = setItem }),
			None = #items == 0 and e(Parts.Button, {
				Text = t("admin.take.nothing"),
				Disabled = true,
				OnActivated = function() end,
			}),
		}),
		Take_Amount = counted
			and e(Parts.Row, { Label = t("admin.tool.amount"), LayoutOrder = order + 3 }, {
				Box = e(Parts.Input, {
					Text = amount,
					Placeholder = "0",
					Width = 250,
					MaxLength = 9,
					Strip = "%D",
					OnChange = setAmount,
				}),
			}),
		Take_Go = e(Parts.Row, {
			Label = string.format(
				t("admin.take.label"),
				(if counted then Parts.number(count or 0) .. " × " else "") .. what,
				props.Name
			),
			LabelWidth = 0.7,
			LayoutOrder = order + 4,
		}, {
			Go = e(Parts.Button, {
				Text = t("admin.take.go"),
				Width = 150,
				Confirm = true,
				Disabled = busy or not ready,
				OnActivated = function()
					AdminController.take(
						props.UserId,
						kind,
						if needsItem then chosen else nil,
						if counted then count else nil
					)
				end,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Kick, Bann, Entbannen
---------------------------------------------------------------------------

function PlayerTools.Moderate(props: {
	UserId: number,
	Name: string,
	Online: boolean,
	Protected: boolean,
	Order: number,
})
	local t = useApp.useLocale()
	local busy = AdminController.Store:get().busy ~= nil
	local reason, setReason = React.useState(AdminTools.Reasons[1])
	local note, setNote = React.useState("")
	local duration, setDuration = React.useState(tostring(AdminTools.BanDurations[1]))
	local order = props.Order

	if props.Protected then
		return e(React.Fragment, nil, {
			Mod_Section = e(Parts.Section, { Text = t("admin.moderate.title"), LayoutOrder = order }),
			Mod_Protected = e(Parts.Note, { Text = t("admin.result.protected"), LayoutOrder = order + 1 }),
		})
	end

	local reasons: { Selector.Option } = {}
	for _, id in AdminTools.Reasons do
		table.insert(reasons, { Value = id, Label = t("admin.reason." .. id) })
	end
	local durations: { Selector.Option } = {}
	for _, seconds in AdminTools.BanDurations do
		table.insert(durations, { Value = tostring(seconds), Label = t("admin.ban.duration." .. seconds) })
	end
	local extra = if string.match(note, "%S") then note else nil

	return e(React.Fragment, nil, {
		Mod_Section = e(Parts.Section, { Text = t("admin.moderate.title"), LayoutOrder = order }),
		Mod_Reason = e(Parts.Row, { Label = t("admin.moderate.reason"), LayoutOrder = order + 1 }, {
			Selector = e(Selector, { Value = reason, Options = reasons, OnChange = setReason }),
		}),
		Mod_Note = e(Parts.Row, { Label = t("admin.moderate.note"), LayoutOrder = order + 2 }, {
			Box = e(Parts.Input, {
				Text = note,
				Placeholder = t("admin.moderate.note.placeholder"),
				MaxLength = AdminTools.NoteLength,
				OnChange = setNote,
			}),
		}),
		Mod_Kick = props.Online and e(Parts.Row, {
			Label = string.format(t("admin.kick.label"), props.Name),
			LabelWidth = 0.7,
			LayoutOrder = order + 3,
		}, {
			Go = e(Parts.Button, {
				Text = t("admin.kick.go"),
				Width = 150,
				Confirm = true,
				Disabled = busy,
				OnActivated = function()
					AdminController.kick(props.UserId, reason, extra)
				end,
			}),
		}),
		Mod_Ban = e(Parts.Row, {
			Label = string.format(t("admin.ban.label"), props.Name),
			LabelWidth = 0.4,
			LayoutOrder = order + 4,
		}, {
			Duration = e(Selector, {
				Value = duration,
				Options = durations,
				LayoutOrder = 1,
				OnChange = setDuration,
			}),
			Go = e(Parts.Button, {
				Text = t("admin.ban.go"),
				Width = 150,
				Confirm = true,
				Disabled = busy,
				LayoutOrder = 2,
				OnActivated = function()
					AdminController.ban(
						props.UserId,
						tonumber(duration) or AdminTools.BanDurations[1],
						reason,
						extra
					)
				end,
			}),
		}),
		Mod_Unban = e(Parts.Row, {
			Label = string.format(t("admin.unban.label"), props.Name),
			LabelWidth = 0.7,
			LayoutOrder = order + 5,
		}, {
			Go = e(Parts.Button, {
				Text = t("admin.unban.go"),
				Width = 150,
				Confirm = true,
				Disabled = busy,
				OnActivated = function()
					AdminController.unban(props.UserId)
				end,
			}),
		}),
	})
end

return PlayerTools
