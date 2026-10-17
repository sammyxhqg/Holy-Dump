--!strict
-- Minimaler State-Container: get / set (Teil-Update) / Changed-Signal.
-- Wird für App-Zustand und Einstellungen genutzt und von React per Hook gelesen.

local Signal = require(script.Parent.Signal)

export type Store<S> = {
	get: (self: Store<S>) -> S,
	set: (self: Store<S>, partial: { [string]: any }) -> (),
	Changed: Signal.Signal<S, S>, -- (neu, alt)
}

local Store = {}

-- Platzhalter zum Löschen eines Feldes, da nil in Tabellen nicht übertragen wird:
-- store:set({ modal = Store.None })
Store.None = table.freeze({})

function Store.new<S>(initial: S): Store<S>
	local state = table.freeze(table.clone(initial :: any)) :: any
	local changed = Signal.new()

	local self = {}
	self.Changed = changed

	function self.get(_: any): S
		return state
	end

	function self.set(_: any, partial: { [string]: any })
		-- erst prüfen, dann kopieren: viele Aufrufe ändern nichts (jeden Frame gesetzt)
		local dirty = false
		for key, value in partial do
			if value == Store.None then
				value = nil
			end
			if state[key] ~= value then
				dirty = true
				break
			end
		end
		if not dirty then
			return
		end
		local nextState = table.clone(state)
		for key, value in partial do
			nextState[key] = if value == Store.None then nil else value
		end
		local previous = state
		state = table.freeze(nextState)
		changed:Fire(state, previous)
	end

	return self :: any
end

return Store
