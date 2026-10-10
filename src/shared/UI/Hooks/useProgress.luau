--!strict
-- Hook auf den Fortschritt des Spielers (siehe Client/Stores/ProgressStore).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProgressStore = require(ReplicatedStorage.Shared.Client.Stores.ProgressStore)
local useStore = require(script.Parent.useStore)

local function useProgress(): ProgressStore.ProgressState
	return useStore(ProgressStore, function(state)
		return state
	end)
end

return useProgress
