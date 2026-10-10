--!strict
-- Komfort-Hooks für App-Zustand, Einstellungen und Übersetzungen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Gamepad = require(ReplicatedStorage.Shared.Client.Gamepad)
local Locale = require(ReplicatedStorage.Shared.Locale)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)
local useStore = require(script.Parent.useStore)

local useApp = {}

function useApp.useAppState<T>(selector: (AppStore.AppState) -> T): T
	return useStore(AppStore, selector)
end

function useApp.useSetting(id: string): any
	return useStore(SettingsStore.store, function(values)
		return values[id]
	end)
end

-- Gibt eine Übersetzungsfunktion für die aktuelle Sprache zurück.
function useApp.useLocale(): (key: string) -> string
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	return React.useCallback(function(key: string): string
		return Gamepad.format(Locale.get(language, key))
	end, { language })
end

return useApp
