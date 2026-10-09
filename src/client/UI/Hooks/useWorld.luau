--!strict
-- Hooks für Daten aus der Welt: getaggte Instances und Spieler-Attribute.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local useWorld = {}

-- Alle Instances mit einem Tag (aktualisiert bei Streaming rein/raus).
function useWorld.useTagged(tag: string): { Instance }
	local list, setList = React.useState(function()
		return CollectionService:GetTagged(tag)
	end)
	React.useEffect(function()
		local function refresh()
			setList(CollectionService:GetTagged(tag))
		end
		refresh()
		local added = CollectionService:GetInstanceAddedSignal(tag):Connect(refresh)
		local removed = CollectionService:GetInstanceRemovedSignal(tag):Connect(refresh)
		return function()
			added:Disconnect()
			removed:Disconnect()
		end
	end, { tag })
	return list
end

-- Attribut des lokalen Spielers, z. B. "Stardust" (vom Server gesetzt).
function useWorld.usePlayerAttribute(name: string, default: any): any
	local player = Players.LocalPlayer
	local value, setValue = React.useState(function()
		local current = player:GetAttribute(name)
		return if current == nil then default else current
	end)
	React.useEffect(function()
		local connection = player:GetAttributeChangedSignal(name):Connect(function()
			local current = player:GetAttribute(name)
			setValue(if current == nil then default else current)
		end)
		return function()
			connection:Disconnect()
		end
	end, { name })
	return value
end

return useWorld
