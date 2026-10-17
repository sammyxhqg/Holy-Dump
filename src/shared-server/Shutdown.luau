--!strict
-- Geordnetes Herunterfahren eines Servers. Läuft in allen Places (nicht im Studio).
--
-- Wenn Roblox einen Server schließt (game:BindToClose, höchstens 30 Sekunden):
--   1. Alle sehen einen Hinweis (Remote AdminState, { Type = "Shutdown" }; der
--      AdminController zeigt ihn an).
--   2. Alle Spielstände werden gespeichert und freigegeben (DataService.releaseAll wartet,
--      bis jeder letzte Stand geschrieben ist). ProfileStore speichert beim Herunterfahren
--      zwar selbst, kennt aber weder die Wächter vor der Freigabe (laufender Tausch) noch
--      die Reise danach.
--   3. Schließt der Server wegen eines Updates oder weil der Entwickler ihn herunterfährt
--      (CloseReason DeveloperUpdate / DeveloperShutdown), fliegt niemand einfach raus:
--        * Level und Arena: alle reisen gemeinsam zurück in die Lobby. Eine Party wird vorher
--          an die Lobby übergeben (PartyService.beginTransit) und bleibt zusammen.
--        * Lobby: alle reisen ins Wartezimmer (reservierter Lobby-Server, läuft immer mit
--          der neuesten Version) und von dort zurück in die öffentliche Lobby – derselbe Weg
--          wie beim automatischen Neustart (lobby UpdateService), der unverändert bleibt.
--      Der Client zeigt dabei den normalen Ladebildschirm, im Ziel die normale Ankunft.
-- Bei jedem anderen Grund (Roblox-Wartung, Server leer ...) wird nur gespeichert.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)

local DataService = require(script.Parent.Data.DataService)
local PartyService = require(script.Parent.Party.PartyService)
local Travel = require(script.Parent.Travel)

local NOTICE_TIME = 2.5 -- so lange steht der Hinweis mindestens, bevor der Ladebildschirm kommt
local SAVE_TIMEOUT = 12 -- so lange wird höchstens auf das Schreiben der Spielstände gewartet
local PARTY_TIMEOUT = 4 -- ... und auf das Übergeben der Partys
local DEADLINE = 27 -- Sekunden nach Beginn ist Schluss (Roblox gibt 30)

-- Bei diesen Gründen (Enum.CloseReason) reisen die Spieler weiter
local MOVE: { [string]: boolean } = {
	DeveloperShutdown = true,
	DeveloperUpdate = true,
}

local Shutdown = {}

local closing = false

-- Läuft das Herunterfahren schon? (andere Services können dann z. B. nichts Neues beginnen)
function Shutdown.isClosing(): boolean
	return closing
end

local function tell(payload: { [string]: any })
	pcall(function()
		Net.event(Net.Events.AdminState):FireAllClients(payload)
	end)
end

-- Level, Riss oder Match dieses Servers: die Lobby stellt die Spieler danach an die passende
-- Stelle (Weltkarte, Riss-Portal, Arena-Tor)
local function levelId(): string?
	local level = workspace:FindFirstChild("Level")
	local id = level and level:GetAttribute("LevelId")
	return if type(id) == "string" then id else nil
end

-- Gespeicherte Partys dieses Servers an die Lobby übergeben (wartet, höchstens PARTY_TIMEOUT)
local function handOver(players: { Player }, returnFrom: string?): { PartyService.Party }
	local stored: { PartyService.Party } = {}
	for _, player in players do
		local party = PartyService.partyOf(player)
		if party and PartyService.isStored(party) and not table.find(stored, party) then
			table.insert(stored, party)
		end
	end
	local pending = #stored
	for _, party in stored do
		task.spawn(function()
			pcall(PartyService.beginTransit, party, "Lobby", nil, returnFrom)
			pending -= 1
		end)
	end
	local deadline = os.clock() + PARTY_TIMEOUT
	while pending > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
	return stored
end

-- Level oder Arena: alle gemeinsam in die Lobby
local function toLobby(players: { Player }): boolean
	local returnFrom = levelId()
	local stored = handOver(players, returnFrom)
	if #stored == 1 and #PartyService.playersOf(stored[1]) == #players then
		-- eine Party: reist mit ihrer Kennung, der Lobby-Server übernimmt sie. Bewusst nicht
		-- in ihren alten Lobby-Server – der fährt bei einem Update ebenfalls herunter.
		return (Travel.partyToLobby(players, returnFrom, false, stored[1].Id, nil))
	elseif returnFrom then
		return (Travel.fromArena(players, returnFrom, nil))
	end
	return (Travel.fromUpdateRoom(players))
end

-- Lobby: alle ins Wartezimmer (von dort geht es von selbst zurück in die öffentliche Lobby)
local function toWaitingRoom(players: { Player }): boolean
	PartyService.releaseAll()
	local code = Travel.reserveLobby()
	if code then
		return (Travel.toUpdateRoom(players, code))
	end
	return (Travel.fromUpdateRoom(players))
end

local function onClose(reason: any)
	if RunService:IsStudio() or closing then
		return
	end
	closing = true
	if #Players:GetPlayers() == 0 then
		return
	end
	local started = os.clock()
	local name = if typeof(reason) == "EnumItem" then reason.Name else "Unknown"
	local move = MOVE[name] == true
	print(`[Shutdown] Server schließt ({name}), {#Players:GetPlayers()} Spieler, Weiterreise: {move}`)

	tell({ Type = "Shutdown", Stage = "Notice", Reason = if move then "Update" else "Close" })
	local saved = DataService.releaseAll(SAVE_TIMEOUT)
	if not saved then
		warn("[Shutdown] Nicht alle Spielstände wurden rechtzeitig bestätigt")
	end
	if not move then
		return
	end

	-- der Hinweis soll lesbar gewesen sein, bevor der Ladebildschirm ihn verdeckt
	local left = NOTICE_TIME - (os.clock() - started)
	if left > 0 then
		task.wait(left)
	end
	tell({ Type = "Shutdown", Stage = "Go" })
	task.wait(Travel.PrepareTime) -- Ladebildschirm der Clients steht (TravelController)

	local players = Players:GetPlayers()
	if #players == 0 then
		return
	end
	local ok, sent = pcall(if game.PlaceId == Places.Lobby then toWaitingRoom else toLobby, players)
	if not ok or not sent then
		warn(`[Shutdown] Weiterreise fehlgeschlagen: {if ok then "Teleport abgelehnt" else tostring(sent)}`)
		tell({ Type = "Shutdown", Stage = "Failed" })
		return
	end
	-- warten, bis alle abgereist sind (der Server schließt, sobald diese Funktion endet)
	while #Players:GetPlayers() > 0 and os.clock() - started < DEADLINE do
		task.wait(0.25)
	end
end

-- Möglichst früh starten (vor DataService.start): so läuft dieser Ablauf beim Schließen vor
-- dem von ProfileStore, und die Wächter vor der Freigabe kommen noch zum Zug.
function Shutdown.start()
	game:BindToClose(onClose)
end

return Shutdown
