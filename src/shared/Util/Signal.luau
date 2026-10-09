--!strict
-- Kleines, synchrones Signal ohne Instances.

export type Connection = { Disconnect: (self: Connection) -> () }

export type Signal<T...> = {
	Connect: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local listeners: { [number]: (T...) -> () } = {}
	local nextId = 0

	local self = {}

	function self.Connect(_: any, callback: (T...) -> ()): Connection
		nextId += 1
		local id = nextId
		listeners[id] = callback
		local connection = {}
		function connection.Disconnect(_: any)
			listeners[id] = nil
		end
		return connection :: any
	end

	function self.Fire(_: any, ...: T...)
		-- Kopie, damit Disconnect während Fire sicher ist
		local snapshot = table.clone(listeners)
		for _, callback in snapshot do
			task.spawn(callback, ...)
		end
	end

	function self.DisconnectAll(_: any)
		table.clear(listeners)
	end

	return self :: any
end

return Signal
