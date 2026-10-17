--!strict
-- Absprache zwischen dem Beitritts-Ladebildschirm (ReplicatedFirst, Skript "Loading" aus
-- src/first – er übernimmt auch den mitgebrachten Teleport-Bildschirm) und dem Spielablauf.
-- Alles über Attribute am LocalPlayer, weil ReplicatedFirst vor diesem Modul läuft:
--
--   SF_Joining    true, solange der Ladebildschirm steht (der Title Screen wartet darauf,
--                 siehe UI/Hooks/useJoinDone)
--   SF_Preloaded  true, sobald das Vorladen fertig ist oder seine Frist abgelaufen ist
--   SF_Ready      vom Spielablauf gesetzt (markReady): der Spieler soll jetzt etwas sehen –
--                 der Ladebildschirm blendet aus, sobald auch das Vorladen fertig ist

local Players = game:GetService("Players")

local READY_ATTRIBUTE = "SF_Ready"
local JOINING_ATTRIBUTE = "SF_Joining"
local PRELOADED_ATTRIBUTE = "SF_Preloaded"

local ArrivalScreen = {}

ArrivalScreen.ReadyAttribute = READY_ATTRIBUTE
ArrivalScreen.JoiningAttribute = JOINING_ATTRIBUTE
ArrivalScreen.PreloadedAttribute = PRELOADED_ATTRIBUTE

-- Vom Spielablauf aufrufen, sobald der Spieler etwas sehen soll
function ArrivalScreen.markReady()
	Players.LocalPlayer:SetAttribute(READY_ATTRIBUTE, true)
end

-- Steht der Beitritts-Ladebildschirm noch?
function ArrivalScreen.isJoining(): boolean
	return Players.LocalPlayer:GetAttribute(JOINING_ATTRIBUTE) == true
end

-- Wartet (höchstens timeout Sekunden), bis das Vorladen beim Beitritt fertig ist. Kehrt
-- sofort zurück, wenn gar kein Ladebildschirm steht (z. B. nächstes Level im selben Server).
-- Das Level nutzt das, damit seine Zeit erst läuft, wenn alles geladen ist.
function ArrivalScreen.awaitPreload(timeout: number?)
	local player = Players.LocalPlayer
	local deadline = os.clock() + (timeout or 25)
	while
		player:GetAttribute(JOINING_ATTRIBUTE) == true
		and player:GetAttribute(PRELOADED_ATTRIBUTE) ~= true
		and os.clock() < deadline
	do
		task.wait(0.1)
	end
end

return ArrivalScreen
