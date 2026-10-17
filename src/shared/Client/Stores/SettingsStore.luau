--!strict
-- Lokale Einstellungen auf Basis von Config.SettingsSchema.
-- Speichern läuft über einen austauschbaren Adapter: Phase 1 nutzt den
-- Speicher-Adapter, Phase 2 kann z. B. einen DataStore-Adapter per Remote setzen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SettingsSchema = require(Shared.Config.SettingsSchema)
local Store = require(Shared.Util.Store)

export type Values = { [string]: any }

export type PersistAdapter = {
	load: () -> Values?,
	save: (values: Values) -> (),
}

local SAVE_DEBOUNCE = 1.5

local MemoryAdapter: PersistAdapter = {
	load = function()
		return nil
	end,
	save = function(_values) end,
}

-- Bringt einen Wert in den gültigen Bereich des Schemas.
local function sanitize(id: string, value: any): any
	local def = SettingsSchema.ById[id]
	if not def then
		return nil
	end
	if def.Kind == "Slider" then
		if type(value) ~= "number" then
			return def.Default
		end
		local min, max, step = def.Min :: number, def.Max :: number, def.Step or 0
		local clamped = math.clamp(value, min, max)
		if step > 0 then
			clamped = min + math.round((clamped - min) / step) * step
		end
		return math.clamp(clamped, min, max)
	elseif def.Kind == "Toggle" then
		return if type(value) == "boolean" then value else def.Default
	end
	for _, choice in def.Choices or {} do
		if choice.Value == value then
			return value
		end
	end
	return def.Default
end

local function defaults(): Values
	local values = {}
	for _, def in SettingsSchema.List do
		values[def.Id] = def.Default
	end
	return values
end

local store = Store.new(defaults())
local adapter: PersistAdapter = MemoryAdapter
local saveToken = 0
-- Einstellungen, die in dieser Sitzung über set verstellt wurden (für SettingsSync: kommt der
-- gespeicherte Stand erst später an, gewinnen nur diese – nicht die ganze Auswahl)
local changedIds: { [string]: boolean } = {}

local SettingsStore = {}

SettingsStore.Changed = store.Changed

function SettingsStore.get(id: string): any
	return store:get()[id]
end

function SettingsStore.getAll(): Values
	return store:get()
end

function SettingsStore.set(id: string, value: any)
	local clean = sanitize(id, value)
	if clean == nil then
		warn(`[Settings] Unbekannte Einstellung: {id}`)
		return
	end
	store:set({ [id] = clean })
	changedIds[id] = true

	-- Gebündelt speichern, damit Slider-Ziehen nicht jeden Frame speichert
	saveToken += 1
	local token = saveToken
	task.delay(SAVE_DEBOUNCE, function()
		if token == saveToken then
			adapter.save(store:get())
		end
	end)
end

function SettingsStore.reset()
	store:set(defaults())
end

-- Kennungen der Einstellungen, die in dieser Sitzung verstellt wurden
function SettingsStore.changedIds(): { [string]: boolean }
	return table.clone(changedIds)
end

-- Wechselt den Speicher-Adapter und übernimmt gespeicherte Werte.
function SettingsStore.useAdapter(newAdapter: PersistAdapter)
	adapter = newAdapter
	local loaded = newAdapter.load()
	if loaded then
		local merged = {}
		for id, value in loaded do
			local clean = sanitize(id, value)
			if clean ~= nil then
				merged[id] = clean
			end
		end
		store:set(merged)
	end
end

SettingsStore.store = store

return SettingsStore
