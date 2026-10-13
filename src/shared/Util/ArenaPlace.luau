--!strict
-- Läuft dieser Server (oder Client) als Arena? Die Arena ist ein eigener Place mit der Laufzeit
-- des Gameplay-Places plus den Arena-Modulen (src/arena). Damit ein Place, in dem die Module
-- nur zum Testen liegen, nicht versehentlich als Arena läuft, entscheidet nicht der Ordner,
-- sondern der Place: live die Place-ID, im Studio der Schalter Config.Places.StudioArena.Enabled.

local RunService = game:GetService("RunService")

local Places = require(script.Parent.Parent.Config.Places)

local ArenaPlace = {}

function ArenaPlace.active(): boolean
	if RunService:IsStudio() then
		return Places.StudioArena.Enabled
	end
	return Places.Arena ~= 0 and game.PlaceId == Places.Arena
end

return ArenaPlace
