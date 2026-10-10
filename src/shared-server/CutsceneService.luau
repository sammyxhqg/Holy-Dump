--!strict
-- Merkt im Spielstand, welche Cutscenes ein Spieler gesehen hat (auch
-- übersprungene zählen). Damit spielen sie nur beim ersten Mal von selbst und
-- stehen danach im Erinnerungen-Menü. Läuft in beiden Places.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cutscenes = require(Shared.Config.Cutscenes)
local Net = require(Shared.Net)

local DataService = require(script.Parent.Data.DataService)

local CutsceneService = {}

function CutsceneService.hasSeen(player: Player, id: string): boolean
	local data = DataService.get(player)
	return data ~= nil and data.Cutscenes[id] == true
end

function CutsceneService.start()
	Net.event(Net.Events.CutsceneSeen).OnServerEvent:Connect(function(player, id)
		if type(id) ~= "string" or not Cutscenes.ById[id] then
			return
		end
		local data = DataService.get(player)
		if not data or data.Cutscenes[id] then
			return
		end
		DataService.update(player, function(current)
			current.Cutscenes[id] = true
		end)
	end)
end

return CutsceneService
