--!strict
-- Neustart der Lobby-Server nach einem Update. Läuft NUR im Lobby-Place: laufende
-- Level-Server (Gameplay-Place) werden nie angefasst, dort spielt man zu Ende.
-- Config.Updates.Automatic = false (Standard): nur auf Knopfdruck (Admin-Panel "Lobby-Server
-- neu starten") – eine neue Version allein löst nichts aus. Mit true zusätzlich von selbst
-- (Schritt 1 unten, Signale 1 und 2).
--
-- Ablauf, wenn eine neue Version der Lobby veröffentlicht wurde:
--   1. Dieser (alte) Server merkt es – über das Änderungsdatum oder die Fassungsnummer
--      des Place (alle paar Sekunden abgefragt; Roblox aktualisiert beides mit
--      etwas Verzögerung), oder weil ein neuerer Server seine Versionsnummer meldet.
--      Sofort geht es über das Entwickler-Werkzeug "Lobby-Server neu starten"
--      (DevService, MessagingService) – das erreicht alle Lobby-Server in Sekunden.
--   2. Alle sehen den Hinweis "Starfall hat ein Update bekommen" mit Countdown.
--   3. Danach reisen alle gemeinsam in ein Wartezimmer: einen reservierten Server der
--      Lobby. Reservierte Server starten immer mit der neuesten Version – so landet
--      niemand wieder auf einem alten Server.
--   4. Das Wartezimmer (dieser Service, erkennt sich am reservierten Server) schickt
--      alle nach wenigen Sekunden zurück in die öffentliche Lobby. Der alte Server ist
--      inzwischen leer und wird von Roblox geschlossen.
-- Wer während des Neustarts noch auf den alten Server kommt, wird sofort mitgeschickt.
-- Partys bleiben zusammen: sie werden vorher freigegeben und im neuen Server übernommen.

local InsertService = game:GetService("InsertService")
local MarketplaceService = game:GetService("MarketplaceService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Updates)
local Net = require(Shared.Net)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local PartyService = require(SharedServer.Party.PartyService)
local Travel = require(SharedServer.Travel)

local UpdateService = {}

local restarting = false
local roomCode: string? = nil -- Zugangscode des Wartezimmers

local function send(player: Player?, payload: { [string]: any })
	local event = Net.event(Net.Events.ServerUpdate)
	if player then
		event:FireClient(player, payload)
	else
		event:FireAllClients(payload)
	end
end

-- Änderungsdatum des Place (ändert sich mit jeder veröffentlichten Version)
local function publishedAt(): string?
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(game.PlaceId, Enum.InfoType.Asset)
	end)
	if ok and type(info) == "table" and type(info.Updated) == "string" then
		return info.Updated
	end
	return nil
end

-- Nummer der neuesten gespeicherten Fassung des Place (zweite Quelle neben dem
-- Änderungsdatum: je nachdem, welche Roblox schneller aktualisiert, gewinnt)
local versionSource = true

local function latestVersionId(): number?
	if not versionSource then
		return nil
	end
	local ok, id = pcall(function()
		return InsertService:GetLatestAssetVersionAsync(game.PlaceId)
	end)
	if ok and type(id) == "number" then
		return id
	end
	-- für diesen Place nicht verfügbar: nicht weiter versuchen
	versionSource = false
	return nil
end

-- Alle (oder einen Nachzügler) ins Wartezimmer schicken
local function depart(players: { Player }): boolean
	local code = roomCode or Travel.reserveLobby()
	if not code then
		return false
	end
	roomCode = code
	return (Travel.toUpdateRoom(players, code))
end

local function restart(why: string)
	if restarting then
		return
	end
	restarting = true
	print(`[UpdateService] Neustart beginnt ({why}), {#Players:GetPlayers()} Spieler`)
	while true do
		local at = workspace:GetServerTimeNow() + Config.Countdown
		send(nil, { Stage = "Restart", At = at })
		task.wait(Config.Countdown)
		local players = Players:GetPlayers()
		if #players == 0 then
			return
		end
		-- Partys freigeben, damit der neue Server sie übernimmt
		PartyService.releaseAll()
		send(nil, { Stage = "Go" })
		task.wait(Travel.PrepareTime) -- Ladebildschirm der Clients steht
		players = Players:GetPlayers()
		if depart(players) then
			print("[UpdateService] alle ins Wartezimmer geschickt")
			return
		end
		-- hat nicht geklappt (Roblox-Störung): Hinweis zurücknehmen und später erneut
		warn("[UpdateService] Weiterleitung fehlgeschlagen, neuer Versuch in", Config.RetryDelay, "s")
		send(nil, { Stage = "Failed" })
		task.wait(Config.RetryDelay)
	end
end

-- Öffentlicher Lobby-Server: auf neue Versionen achten
local function watch()
	local baseline = publishedAt()
	local baseVersion = latestVersionId()
	print(`[UpdateService] Lobby-Server Version {game.PlaceVersion}, Place zuletzt geändert: {baseline}`)
	-- Signal für sofort: ein Entwickler hat "Lobby-Server neu starten" gedrückt
	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(Config.RestartTopic, function(message)
				task.spawn(restart, `Entwickler: {tostring(message.Data)}`)
			end)
		end)
	end)
	Players.PlayerAdded:Connect(function(player)
		if restarting and roomCode then
			-- Nachzügler auf dem alten Server: gleich hinterher
			send(player, { Stage = "Go" })
			task.wait(Travel.PrepareTime)
			depart({ player })
		elseif restarting then
			send(player, { Stage = "Restart", At = workspace:GetServerTimeNow() + 5 })
		end
	end)
	if not Config.Automatic then
		return
	end
	-- Signal 1: ein neuerer Server meldet sich
	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(Config.Topic, function(message)
				local version = tonumber(message.Data)
				if version and version > game.PlaceVersion then
					task.spawn(restart, `Server mit Version {version} gemeldet`)
				end
			end)
		end)
		pcall(function()
			MessagingService:PublishAsync(Config.Topic, game.PlaceVersion)
		end)
	end)
	-- Signal 2: das Änderungsdatum des Place hat sich bewegt
	task.spawn(function()
		while not restarting do
			task.wait(Config.PollInterval)
			local current = publishedAt()
			if current and baseline and current ~= baseline then
				task.spawn(restart, `Place geändert: {baseline} -> {current}`)
				return
			elseif current and not baseline then
				baseline = current
			end
			local version = latestVersionId()
			if version and baseVersion and version ~= baseVersion then
				task.spawn(restart, `neue Fassung des Place: {baseVersion} -> {version}`)
				return
			elseif version and not baseVersion then
				baseVersion = version
			end
		end
	end)
end

-- Wartezimmer (reservierter Lobby-Server): kurz sammeln, dann zurück in die Lobby
local function waitingRoom()
	local firstAt: number? = nil
	local lastAt = 0
	local leaving = false
	local function onPlayer(player: Player)
		player:SetAttribute(Config.Attribute, "Return")
		send(player, { Stage = "Return" })
		firstAt = firstAt or os.clock()
		lastAt = os.clock()
		if leaving then
			-- kam nach den anderen an: einzeln hinterher
			send(player, { Stage = "Go" })
			task.wait(Travel.PrepareTime)
			Travel.fromUpdateRoom({ player })
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	task.spawn(function()
		while true do
			task.wait(0.5)
			local first = firstAt
			if first then
				local now = os.clock()
				if now - lastAt >= Config.RoomSettle or now - first >= Config.RoomMax then
					break
				end
			end
		end
		leaving = true
		-- Ladebildschirm zeigen, dann geht es zurück
		send(nil, { Stage = "Go" })
		task.wait(Travel.PrepareTime)
		while #Players:GetPlayers() > 0 do
			if Travel.fromUpdateRoom(Players:GetPlayers()) then
				return
			end
			task.wait(Config.RetryDelay)
		end
	end)
end

-- Entwickler-Probe im Studio: zeigt den Hinweis, ohne dass wirklich gereist wird
function UpdateService.preview()
	send(nil, { Stage = "Restart", At = workspace:GetServerTimeNow() + Config.Countdown })
end

function UpdateService.start()
	if RunService:IsStudio() then
		return
	end
	if game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
		-- reservierter Server der Lobby: das ist immer ein Wartezimmer
		waitingRoom()
	else
		watch()
	end
end

return UpdateService
