--!strict
-- Teleports zwischen Lobby und Gameplay-Place.
--  * speichert und gibt das Profil vor dem Teleport frei
--  * reserviert pro Level-Start einen eigenen Server; eine Party reist gemeinsam
--    in denselben reservierten Server und gemeinsam zurück in ihre Lobby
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
	PartyId: string?, -- die Gruppe reist als Party (Zustand liegt im PartyStore)
	Update: boolean?, -- Zwischenhalt im Wartezimmer, weil die Lobby nach einem Update neu startet
	Requeue: string?, -- Rückkehr aus der Arena mit "Nochmal": "<Modus>:<R|U>" – gleich wieder anstellen
	Ghost: number?, -- Zeitjagd: gegen den Geist dieses Spielers (UserId) antreten
}

-- Wohin genau: neuer reservierter Server, ein bestimmter reservierter Server
-- (Zugangscode) oder ein bestimmter öffentlicher Server (JobId)
type Target = { Reserve: boolean?, Code: string?, Job: string? }

local Travel = {}

-- Schickt der Server eine Gruppe von sich aus los (Party, Lobby-Update), sagt er den
-- Clients vorher Bescheid und wartet so lange: sie blenden ihren Ladebildschirm ein und
-- melden ihn als Teleport-Bild an (TravelController, gut eine halbe Sekunde). Ohne
-- diese Frist käme der Teleport zu früh und Roblox zeigte seinen Standard-Bildschirm.
Travel.PrepareTime = 1.5

-- Profile aller Reisenden gleichzeitig speichern und freigeben
local function releaseAll(players: { Player })
	local pending = #players
	for _, player in players do
		player:SetAttribute("Teleporting", true)
		task.spawn(function()
			DataService.release(player)
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait(0.05)
	end
end

local function attempt(
	players: { Player },
	placeId: number,
	data: TeleportData,
	target: Target,
	tries: number
): (boolean, string?)
	local options = Instance.new("TeleportOptions")
	if target.Code then
		options.ReservedServerAccessCode = target.Code
	elseif target.Job then
		options.ServerInstanceId = target.Job
	else
		options.ShouldReserveServer = target.Reserve == true
	end
	options:SetTeleportData(data)
	local lastError: string? = nil
	for try = 1, tries do
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(placeId, players, options)
		end)
		if ok then
			return true, nil
		end
		lastError = tostring(err)
		task.wait(try)
	end
	return false, lastError
end

local function teleport(
	players: { Player },
	placeId: number,
	data: TeleportData,
	target: Target,
	fallback: Target?
): (boolean, string?)
	if RunService:IsStudio() then
		return false, "Teleports funktionieren im Studio-Playtest nicht"
	end
	local present = {}
	for _, player in players do
		if player.Parent then
			table.insert(present, player)
		end
	end
	if #present == 0 then
		return false, "Niemand mehr da"
	end
	releaseAll(present)

	local ok, lastError = attempt(present, placeId, data, target, if fallback then 1 else RETRIES)
	if not ok and fallback then
		-- z. B. der alte Lobby-Server ist voll oder schon geschlossen
		ok, lastError = attempt(present, placeId, data, fallback, RETRIES)
	end
	if ok then
		return true, nil
	end

	-- Fehlgeschlagen: Spieler bleiben hier, Profile wieder laden
	for _, player in present do
		player:SetAttribute("Teleporting", nil)
		DataService.reload(player)
	end
	return false, lastError
end

function Travel.toLevel(player: Player, levelId: string): (boolean, string?)
	return teleport({ player }, Places.Game, { LevelId = levelId }, { Reserve = true })
end

function Travel.toLobby(player: Player, fromLevel: string?, completed: boolean?): (boolean, string?)
	return teleport({ player }, Places.Lobby, { ReturnFrom = fromLevel, Completed = completed == true }, {})
end

-- Reserviert einen Level-Server für eine Party. Der Zugangscode wird gebraucht,
-- damit Mitglieder nach einem Verbindungsabbruch wieder dazukommen können.
function Travel.reserveLevel(): string?
	if RunService:IsStudio() then
		return nil
	end
	local ok, code = pcall(function()
		return TeleportService:ReserveServer(Places.Game)
	end)
	return if ok and type(code) == "string" then code else nil
end

-- Arena: reserviert einen Match-Server. Liefert Zugangscode und die Kennung des Servers
-- (game.PrivateServerId dort) – unter ihr legt die Lobby die Match-Daten ab.
function Travel.reserveArena(): (string?, string?)
	if RunService:IsStudio() or Places.Arena == 0 then
		return nil, nil
	end
	local ok, code, serverId = pcall(function()
		return TeleportService:ReserveServer(Places.Arena)
	end)
	if ok and type(code) == "string" and type(serverId) == "string" then
		return code, serverId
	end
	return nil, nil
end

-- Arena: Spieler dieses Servers gemeinsam in den Match-Server
function Travel.toArena(players: { Player }, levelId: string, code: string): (boolean, string?)
	return teleport(players, Places.Arena, { LevelId = levelId }, { Code = code })
end

-- Arena: zurück in die Lobby vor das Arena-Tor (requeue: gleich wieder anstellen)
function Travel.fromArena(players: { Player }, levelId: string, requeue: string?): (boolean, string?)
	return teleport(players, Places.Lobby, { ReturnFrom = levelId, Requeue = requeue }, {})
end

-- Zeitjagd: ein Story-Level im Ranked-Modus, optional gegen den Geist eines Spielers
function Travel.toTrial(player: Player, levelId: string, ghost: number?): (boolean, string?)
	return teleport({ player }, Places.Game, { LevelId = levelId, Ghost = ghost }, { Reserve = true })
end

-- Die ganze Party gemeinsam in ihren reservierten Level-Server
function Travel.partyToLevel(
	players: { Player },
	levelId: string,
	partyId: string,
	code: string
): (boolean, string?)
	return teleport(players, Places.Game, { LevelId = levelId, PartyId = partyId }, { Code = code })
end

-- Die ganze Party gemeinsam zurück: möglichst in den alten Lobby-Server (JobId),
-- sonst zusammen in einen neuen
function Travel.partyToLobby(
	players: { Player },
	fromLevel: string?,
	completed: boolean?,
	partyId: string,
	lobbyJob: string?
): (boolean, string?)
	local data = { ReturnFrom = fromLevel, Completed = completed == true, PartyId = partyId }
	if lobbyJob and lobbyJob ~= "" then
		return teleport(players, Places.Lobby, data, { Job = lobbyJob }, {})
	end
	return teleport(players, Places.Lobby, data, {})
end

-- Einzelner Spieler zurück zu seiner Party (nach Verbindungsabbruch)
function Travel.rejoin(
	player: Player,
	partyId: string,
	where: string,
	code: string?,
	job: string?,
	levelId: string?
): (boolean, string?)
	if where == "Level" and code then
		return teleport({ player }, Places.Game, { LevelId = levelId, PartyId = partyId }, { Code = code })
	elseif job and job ~= "" then
		return teleport({ player }, Places.Lobby, { PartyId = partyId, ReturnFrom = levelId }, { Job = job })
	end
	return false, "Party nicht erreichbar"
end

-- Lobby-Update: reserviert das Wartezimmer (ein reservierter Server der Lobby, der
-- immer mit der neuesten Version startet)
function Travel.reserveLobby(): string?
	if RunService:IsStudio() then
		return nil
	end
	local ok, code = pcall(function()
		return TeleportService:ReserveServer(Places.Lobby)
	end)
	return if ok and type(code) == "string" then code else nil
end

-- Lobby-Update: alle gemeinsam ins Wartezimmer ...
function Travel.toUpdateRoom(players: { Player }, code: string): (boolean, string?)
	return teleport(players, Places.Lobby, { Update = true }, { Code = code })
end

-- ... und von dort zurück in die öffentliche Lobby (jetzt auf neuen Servern)
function Travel.fromUpdateRoom(players: { Player }): (boolean, string?)
	return teleport(players, Places.Lobby, {}, {})
end

-- Liest die Teleport-Daten eines ankommenden Spielers (nur aus unseren Places).
function Travel.arrivalData(player: Player): TeleportData?
	local join = player:GetJoinData()
	local source = join.SourcePlaceId
	if source ~= Places.Lobby and source ~= Places.Game and (Places.Arena == 0 or source ~= Places.Arena) then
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
		PartyId = if type(data.PartyId) == "string" then data.PartyId else nil,
		Update = data.Update == true,
		Requeue = if type(data.Requeue) == "string" then data.Requeue else nil,
		Ghost = if type(data.Ghost) == "number" then data.Ghost else nil,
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
