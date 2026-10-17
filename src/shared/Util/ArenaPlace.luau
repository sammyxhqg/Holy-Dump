--!strict
-- Läuft dieser Server (oder Client) als Arena? Die Arena ist ein eigener Place mit der Laufzeit
-- des Gameplay-Places plus den Arena-Modulen (src/arena). Damit ein Place, in dem die Module
-- nur zum Testen liegen, nicht versehentlich als Arena läuft, entscheidet nicht der Ordner,
-- sondern der Place: die Place-ID (live und im Studio, wenn der Arena-Place offen ist) – im
-- Studio zusätzlich der Schalter Config.Places.StudioArena.Enabled (Arena im Gameplay-Place testen).

local RunService = game:GetService("RunService")

local Places = require(script.Parent.Parent.Config.Places)

local ArenaPlace = {}

function ArenaPlace.active(): boolean
	local isArenaPlace = Places.Arena ~= 0 and game.PlaceId == Places.Arena
	if RunService:IsStudio() then
		return isArenaPlace or Places.StudioArena.Enabled
	end
	return isArenaPlace
end

return ArenaPlace
