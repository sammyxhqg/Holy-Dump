--!strict
-- Merkt im Spielstand, welche Cutscenes ein Spieler gesehen hat (auch
-- übersprungene zählen). Damit spielen sie nur beim ersten Mal von selbst und
-- stehen danach im Erinnerungen-Menü. Läuft in beiden Places.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constellations = require(Shared.Config.Constellations)
local Cutscenes = require(Shared.Config.Cutscenes)
local Net = require(Shared.Net)

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.Data.DataService)

-- Die Cutscenes, mit denen das Spiel beginnt (Config.Cutscenes): die Eröffnung und das
-- ältere Intro, das sie ersetzt
local INTROS = { Intro = true, Opening = true }

local CutsceneService = {}

function CutsceneService.hasSeen(player: Player, id: string): boolean
	local data = DataService.get(player)
	return data ~= nil and data.Cutscenes[id] == true
end

function CutsceneService.start()
	Net.on(Net.Events.CutsceneSeen, function(player, id)
		if type(id) ~= "string" then
			return
		end
		-- neben Cutscenes merkt sich der Spielstand hier auch gelernte Sternbilder
		-- ("Learn.<Form>"), damit ihre Anleitung nur beim ersten Mal erscheint
		local shape = string.match(id, "^Learn%.(%a+)$")
		if not Cutscenes.ById[id] and not (shape and Constellations.ById[shape]) then
			return
		end
		local data = DataService.get(player)
		if not data or data.Cutscenes[id] then
			return
		end
		DataService.update(player, function(current)
			current.Cutscenes[id] = true
		end)
		-- Einstiegs-Funnel: das Intro ist gesehen (oder übersprungen)
		if INTROS[id] then
			Analytics.funnel(player, "IntroSeen")
		end
	end)
end

return CutsceneService
