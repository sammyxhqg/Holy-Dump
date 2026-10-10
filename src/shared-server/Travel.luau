--!strict
-- Teleports zwischen Lobby und Gameplay-Place.
--  * speichert und gibt das Profil vor dem Teleport frei
--  * reserviert pro Level-Start einen eigenen Server (Koop in Phase 4 kann
--    hier mehrere Spieler gemeinsam übergeben)
--  * lädt das Profil erneut, falls der Teleport fehlschlägt

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Places = require(ReplicatedStorage:WaitForChild("Shared").Config.Places)

local DataService = require(script.Parent.Data.DataService)

local RETRIES = 3

export type TeleportData = {
	LevelId: string?, -- Ziel-Level im Gameplay-Place
	ReturnFrom: string?, -- Rückkehr aus diesem Level: Lobby startet auf der Weltkarte
	Completed: boolean?, -- Level wurde in diesem Besuch abgeschlossen
}

local Travel = {}

local function teleport(
	players: { Player },
	placeId: number,
	data: TeleportData,
	reserve: boolean
): (boolean, string?)
	if RunService:IsStudio() then
		return false, "Teleports funktionieren im Studio-Playtest nicht"
	end

	for _, player in players do
		player:SetAttribute("Teleporting", true)
		DataService.release(player)
	end

	local options = Instance.new("TeleportOptions")
	options.ShouldReserveServer = reserve
	options:SetTeleportData(data)

	local lastError: string? = nil
	for attempt = 1, RETRIES do
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(placeId, players, options)
		end)
		if ok then
			return true, nil
		end
		lastError = tostring(err)
		task.wait(attempt)
	end

	-- Fehlgeschlagen: Spieler bleiben hier, Profile wieder laden
	for _, player in players do
		player:SetAttribute("Teleporting", nil)
		DataService.reload(player)
	end
	return false, lastError
end

function Travel.toLevel(player: Player, levelId: string): (boolean, string?)
	return teleport({ player }, Places.Game, { LevelId = levelId }, true)
end

function Travel.toLobby(player: Player, fromLevel: string?, completed: boolean?): (boolean, string?)
	return teleport(
		{ player },
		Places.Lobby,
		{ ReturnFrom = fromLevel, Completed = completed == true },
		false
	)
end

-- Liest die Teleport-Daten eines ankommenden Spielers (nur aus unseren Places).
function Travel.arrivalData(player: Player): TeleportData?
	local join = player:GetJoinData()
	local source = join.SourcePlaceId
	if source ~= Places.Lobby and source ~= Places.Game then
		return nil
	end
	local data = join.TeleportData
	if type(data) ~= "table" then
		return nil
	end
	return {
		LevelId = if type(data.LevelId) == "string" then data.LevelId else nil,
		ReturnFrom = if type(data.ReturnFrom) == "string" then data.ReturnFrom else nil,
		Completed = data.Completed == true,
	}
end

-- Teleport-Fehler, die Roblox nachträglich meldet, ebenfalls abfangen.
function Travel.start()
	TeleportService.TeleportInitFailed:Connect(function(player, result, message)
		warn(`[Travel] Teleport für {player.Name} fehlgeschlagen: {result} {message}`)
		player:SetAttribute("Teleporting", nil)
		DataService.reload(player)
	end)
end

return Travel
