--!strict
-- Liest einen Store-Wert und rendert neu, sobald sich der ausgewählte Teil ändert.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local function useStore<S, T>(store: any, selector: (state: S) -> T): T
	local value, setValue = React.useState(function()
		return selector(store:get())
	end)

	React.useEffect(function()
		-- Falls sich der Store zwischen Render und Effekt geändert hat
		setValue(selector(store:get()))
		local connection = store.Changed:Connect(function(state)
			setValue(selector(state))
		end)
		return function()
			connection:Disconnect()
		end
	end, { store })

	return value
end

return useStore
