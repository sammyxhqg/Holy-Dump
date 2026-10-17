--!strict
-- Teleports zwischen Lobby und Gameplay-Place.
--  * speichert und gibt das Profil vor dem Teleport frei
--  * reserviert pro Level-Start einen eigenen Server; eine Party reist gemeinsam
--    in denselben reservierten Server und gemeinsam zurück in ihre Lobby
--  * lädt das Profil erneut, falls der Teleport fehlschlägt
--
-- Fehler kommen auf zwei Wegen: TeleportAsync wirft sofort (dann gleich neu versuchen) oder
-- Roblox bricht den schon gestarteten Teleport nachträglich ab (TeleportInitFailed, z. B.
-- "Server nicht gefunden", wenn der alte Lobby-Server inzwischen zu ist). Auch dann geht es
-- weiter: mit Wartezeit erneut, bei einem bestimmten Zielserver gleich auf den Ersatz (die
-- öffentliche Lobby). Erst wenn alles scheitert, bekommt der Client unseren eigenen Hinweis
-- (Net.Events.TravelFailed) und bleibt spielbereit hier.
--
-- Sprache: der Client meldet seine Spracheinstellung (Net.Events.Language), jeder Teleport
-- nimmt sie in den Teleport-Daten mit (Languages, je UserId) – der Ladebildschirm im Ziel
-- (ReplicatedFirst) zeigt so von der ersten Sekunde an die richtige Sprache.
--
-- Das Modul richtet sich beim ersten require selbst ein (Zuhörer, Lobby-Lebenszeichen).

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local SettingsSchema = require(Shared.Config.SettingsSchema)
local Signal = require(Shared.Util.Signal)

local DataService = require(script.Parent.Data.DataService)

local RETRIES = 3 -- Versuche, wenn TeleportAsync selbst einen Fehler wirft
local LATE_RETRIES = 3 -- weitere Versuche nach einem nachträglichen Abbruch (TeleportInitFailed)
local LATE_DELAYS = { 1, 2, 4 } -- Wartezeit vor diesen Versuchen (Sekunden)
local FLOOD_DELAY = 5 -- Roblox meldet zu viele Teleports: länger warten
local GATHER_TIME = 0.4 -- Abbrüche einer Gruppe kurz sammeln, damit sie zusammen weiterreist
-- Sicherung: ist ein Reisender so lange nach dem (letzten) Losschicken noch hier, ohne dass
-- Roblox etwas gemeldet hat, gilt die Reise als gescheitert (Profil wieder laden, Hinweis)
local STUCK_TIME = 60

local LANGUAGE_ATTRIBUTE = "SF_Language" -- Spracheinstellung des Spielers (Wert aus SettingsSchema)

-- Lebenszeichen der öffentlichen Lobby-Server: die Party kehrt nur dann in ihren alten
-- Lobby-Server zurück, wenn er noch läuft und Platz hat
local LOBBY_MAP = "SF_Lobbies_v1"
local LOBBY_TTL = 120
local LOBBY_BEAT = 40

export type TeleportData = {
	LevelId: string?, -- Ziel-Level im Gameplay-Place
	ReturnFrom: string?, -- Rückkehr aus diesem Level: Lobby startet auf der Weltkarte
	Completed: boolean?, -- Level wurde in diesem Besuch abgeschlossen
	PartyId: string?, -- die Gruppe reist als Party (Zustand liegt im PartyStore)
	Update: boolean?, -- Zwischenhalt im Wartezimmer, weil die Lobby nach einem Update neu startet
	Requeue: string?, -- Rückkehr aus der Arena mit "Nochmal": "<Modus>:<R|U>" – gleich wieder anstellen
	Ghost: number?, -- Zeitjagd: gegen den Geist dieses Spielers (UserId) antreten
	Languages: { [string]: string }?, -- Spracheinstellung je Reisendem (UserId als Text)
}

-- Wohin genau: neuer reservierter Server, ein bestimmter reservierter Server
-- (Zugangscode) oder ein bestimmter öffentlicher Server (JobId)
type Target = { Reserve: boolean?, Code: string?, Job: string? }

-- Eine laufende Reise (bis der Spieler den Server verlässt)
type Trip = {
	placeId: number,
	data: TeleportData,
	target: Target,
	fallback: Target?,
	travellers: { Player }, -- alle, die mit dieser Reise losgeschickt wurden
	late: number, -- so viele nachträgliche Abbrüche bisher
	failed: { Player }, -- gesammelte Abbrüche, die gleich gemeinsam weiterreisen
	gathering: boolean,
	sentAt: number, -- os.clock() des letzten Losschickens
}

local Travel = {}

-- Schickt der Server eine Gruppe von sich aus los (Party, Lobby-Update), sagt er den
-- Clients vorher Bescheid und wartet so lange: sie blenden ihren Ladebildschirm ein und
-- melden ihn als Teleport-Bild an (TravelController, gut eine halbe Sekunde). Ohne
-- diese Frist käme der Teleport zu früh und Roblox zeigte seinen Standard-Bildschirm.
Travel.PrepareTime = 1.5

-- Eine Reise ist auch nach allen Wiederholungen gescheitert: die Spieler bleiben hier.
-- whole: niemand dieser Reise ist abgereist (PartyService nimmt dann die Party wieder auf)
Travel.Failed = Signal.new() :: Signal.Signal<{ Player }, boolean>

local trips: { [Player]: Trip } = {}

local validLanguage: { [string]: boolean } = {}
for _, choice in (SettingsSchema.ById.Language and SettingsSchema.ById.Language.Choices) or {} do
	validLanguage[choice.Value] = true
end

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

local function present(players: { Player }): { Player }
	local here = {}
	for _, player in players do
		if player.Parent == Players then
			table.insert(here, player)
		end
	end
	return here
end

-- Spracheinstellungen der Reisenden in die Teleport-Daten legen
local function withLanguages(data: TeleportData, players: { Player }): TeleportData
	local languages: { [string]: string } = {}
	local any = false
	for _, player in players do
		local value = player:GetAttribute(LANGUAGE_ATTRIBUTE)
		if type(value) == "string" and validLanguage[value] then
			languages[tostring(player.UserId)] = value
			any = true
		end
	end
	if not any then
		return data
	end
	local copy = table.clone(data)
	copy.Languages = languages
	return copy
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
		if try < tries then
			task.wait(try)
		end
	end
	return false, lastError
end

-- Endgültig gescheitert: Spieler bleiben hier, Profile wieder laden, eigener Hinweis
local function giveUp(players: { Player })
	local trip = trips[players[1]]
	local whole = trip == nil or #present(trip.travellers) == #trip.travellers
	local here = {}
	for _, player in players do
		trips[player] = nil
		if player.Parent == Players then
			player:SetAttribute("Teleporting", nil)
			DataService.reload(player)
			Net.event(Net.Events.TravelFailed):FireClient(player, "travel.error.failed")
			table.insert(here, player)
		end
	end
	if #here > 0 then
		Travel.Failed:Fire(here, whole)
	end
end

-- Sicherung gegen eine Reise, die weder ankommt noch gemeldet wird
local function watch(trip: Trip)
	while true do
		task.wait(10)
		local waiting = {}
		for _, player in trip.travellers do
			if trips[player] == trip and player.Parent == Players then
				table.insert(waiting, player)
			end
		end
		if #waiting == 0 then
			return
		end
		if not trip.gathering and os.clock() - trip.sentAt > STUCK_TIME then
			warn(`[Travel] Teleport von {#waiting} Spieler(n) hängt seit {STUCK_TIME} s, Reise abgebrochen`)
			giveUp(waiting)
			return
		end
	end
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
	-- wer schon unterwegs ist (anderer Teleport läuft), bleibt außen vor: ein zweiter Versuch
	-- würde scheitern und dabei das Profil hier wieder laden, während der Spieler abreist
	local here = {}
	for _, player in present(players) do
		if not player:GetAttribute("Teleporting") then
			table.insert(here, player)
		end
	end
	if #here == 0 then
		return false, "Niemand mehr da"
	end
	data = withLanguages(data, here)
	releaseAll(here)
	-- (das Speichern wartet: wer inzwischen gegangen ist, kann nicht mehr teleportiert werden –
	-- er ließe den Teleport der ganzen Gruppe scheitern)
	here = present(here)
	if #here == 0 then
		return false, "Niemand mehr da"
	end

	local used = target
	local ok, lastError = attempt(here, placeId, data, target, if fallback then 1 else RETRIES)
	if not ok and fallback then
		-- z. B. der alte Lobby-Server ist voll oder schon geschlossen
		used = fallback
		ok, lastError = attempt(here, placeId, data, fallback, RETRIES)
	end
	if ok then
		-- bis zur Abreise merken: bricht Roblox den Teleport noch ab, geht es von hier weiter
		local trip: Trip = {
			placeId = placeId,
			data = data,
			target = used,
			fallback = if used == target then fallback else nil,
			travellers = here,
			late = 0,
			failed = {},
			gathering = false,
			sentAt = os.clock(),
		}
		for _, player in here do
			trips[player] = trip
		end
		task.spawn(watch, trip)
		return true, nil
	end

	-- Fehlgeschlagen: Spieler bleiben hier, Profile wieder laden (den Hinweis gibt der Aufrufer)
	for _, player in here do
		trips[player] = nil
		player:SetAttribute("Teleporting", nil)
		DataService.reload(player)
	end
	return false, lastError
end

-- Abbrüche, nach denen ein bestimmter Zielserver (Zugangscode, JobId) sicher nicht mehr klappt
local HARD_RESULTS: { [string]: boolean } = {
	GameNotFound = true,
	GameEnded = true,
	GameFull = true,
	Unauthorized = true,
}

-- Die gesammelten Abbrüche einer Reise gemeinsam erneut losschicken
local function resend(trip: Trip, delay: number)
	trip.gathering = true
	task.wait(GATHER_TIME + delay)
	trip.gathering = false
	local group = present(trip.failed)
	trip.failed = {}
	if #group == 0 then
		return
	end
	trip.sentAt = os.clock()
	local ok, err = attempt(group, trip.placeId, trip.data, trip.target, RETRIES)
	local fallback = trip.fallback
	if not ok and fallback then
		trip.target = fallback
		trip.fallback = nil
		ok, err = attempt(group, trip.placeId, trip.data, fallback, RETRIES)
	end
	if not ok then
		warn(`[Travel] Erneuter Teleport fehlgeschlagen: {err}`)
		giveUp(group)
	end
end

-- Roblox hat einen schon gestarteten Teleport abgebrochen
local function onInitFailed(player: Player, result: Enum.TeleportResult, message: string)
	if result == Enum.TeleportResult.IsTeleporting then
		return -- ist schon unterwegs
	end
	local trip = trips[player]
	if not trip then
		warn(`[Travel] Teleport für {player.Name} fehlgeschlagen: {result.Name} {message}`)
		giveUp({ player })
		return
	end
	if trip.gathering then
		-- der Rest der Gruppe ist schon auf dem Weg zum nächsten Versuch: mit dazu
		if not table.find(trip.failed, player) then
			table.insert(trip.failed, player)
		end
		return
	end
	trip.late += 1
	local specific = trip.target.Code ~= nil or trip.target.Job ~= nil
	local delay: number
	if specific and HARD_RESULTS[result.Name] then
		local fallback = trip.fallback
		if not fallback then
			warn(`[Travel] Zielserver für {player.Name} nicht erreichbar: {result.Name} {message}`)
			giveUp({ player })
			return
		end
		-- Zielserver weg oder voll: gleich in den Ersatz (öffentliche Lobby)
		trip.target = fallback
		trip.fallback = nil
		delay = 0
	elseif trip.late > LATE_RETRIES then
		warn(`[Travel] Teleport für {player.Name} aufgegeben: {result.Name} {message}`)
		giveUp({ player })
		return
	elseif result == Enum.TeleportResult.Flooded then
		delay = FLOOD_DELAY
	else
		delay = LATE_DELAYS[math.clamp(trip.late, 1, #LATE_DELAYS)]
	end
	print(`[Travel] Teleport für {player.Name} abgebrochen ({result.Name}), neuer Versuch`)
	trip.failed = { player }
	trip.gathering = true
	task.spawn(resend, trip, delay)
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

local lobbies: MemoryStoreHashMap? = nil
local function lobbyMap(): MemoryStoreHashMap?
	if not lobbies then
		local ok, map = pcall(function()
			return MemoryStoreService:GetHashMap(LOBBY_MAP)
		end)
		lobbies = if ok then map else nil
	end
	return lobbies
end

-- Läuft dieser Lobby-Server noch und hat er Platz für count weitere Spieler?
local function lobbyOpen(job: string, count: number): boolean
	local map = lobbyMap()
	if not map then
		return false
	end
	local ok, entry = pcall(function()
		return (map :: MemoryStoreHashMap):GetAsync(job)
	end)
	return ok
		and type(entry) == "table"
		and type(entry.Count) == "number"
		and type(entry.Max) == "number"
		and entry.Count + count <= entry.Max
end

-- Die ganze Party gemeinsam zurück: in den alten Lobby-Server (JobId), wenn er laut
-- Lebenszeichen noch läuft und Platz hat – sonst (oder wenn es dort scheitert) zusammen in
-- einen neuen öffentlichen. (Der alte schließt oft, sobald die Party ihn verlassen hat.)
function Travel.partyToLobby(
	players: { Player },
	fromLevel: string?,
	completed: boolean?,
	partyId: string,
	lobbyJob: string?
): (boolean, string?)
	local data = { ReturnFrom = fromLevel, Completed = completed == true, PartyId = partyId }
	if lobbyJob and lobbyJob ~= "" and not RunService:IsStudio() and lobbyOpen(lobbyJob, #players) then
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

-- Lobby-Update: alle gemeinsam ins Wartezimmer (klappt das nicht, gleich in die öffentliche Lobby) ...
function Travel.toUpdateRoom(players: { Player }, code: string): (boolean, string?)
	return teleport(players, Places.Lobby, { Update = true }, { Code = code }, {})
end

-- ... und von dort zurück in die öffentliche Lobby (jetzt auf neuen Servern)
function Travel.fromUpdateRoom(players: { Player }): (boolean, string?)
	return teleport(players, Places.Lobby, {}, {})
end

-- Liest die Teleport-Daten eines ankommenden Spielers (nur aus unseren Places).
--
-- ACHTUNG: Teleport-Daten laufen über den Client und lassen sich fälschen. Sie sagen nur, was
-- der Spieler WILL (Ziel-Level, Party, "Nochmal", Geist, Sprache) – nie, was er DARF oder
-- bekommt. Jeder Empfänger prüft selbst gegen den Spielstand bzw. den Server-Speicher:
--   LevelId    LevelService: Freischaltung (DataService.isUnlocked / RiftRules / Zeitjagd),
--              Laternental (HollowWorld) – oder das Level steht in der Party (PartyStore)
--   PartyId    PartyService: nur, wenn der Spieler laut PartyStore Mitglied ist
--   Requeue    QueueService.join: dieselben Prüfungen wie der Knopf
--   ReturnFrom nur Startpunkt in der Lobby (Weltkarte, Riss-Portal, Arena-Tor)
--   Ghost      nur, gegen wessen (öffentlichen) Geist man antritt
--   Completed, Update  werden auf dem Server nicht ausgewertet
-- Hier wird nur die Form geprüft (Typ, Länge), damit nichts Übergroßes durchrutscht.
local MAX_TEXT = 100

local function text(value: unknown): string?
	return if type(value) == "string" and #value > 0 and #value <= MAX_TEXT then value else nil
end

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
	local ghost = data.Ghost
	local languages: { [string]: string }? = nil
	if type(data.Languages) == "table" then
		-- (nur die eigene Einstellung wird gebraucht)
		local own = data.Languages[tostring(player.UserId)]
		if type(own) == "string" and validLanguage[own] then
			languages = { [tostring(player.UserId)] = own }
		end
	end
	return {
		LevelId = text(data.LevelId),
		ReturnFrom = text(data.ReturnFrom),
		Completed = data.Completed == true,
		PartyId = text(data.PartyId),
		Update = data.Update == true,
		Requeue = text(data.Requeue),
		Ghost = if type(ghost) == "number"
				and ghost == math.floor(ghost)
				and ghost > 0
				and ghost < 2 ^ 53
			then ghost
			else nil,
		Languages = languages,
	}
end

-- Steht in der Dienst-Liste der Server-Skripte (Lobby, Gameplay, Arena). Die Einrichtung
-- selbst läuft schon beim ersten require (unten) – auch dort, wo Travel nur benutzt wird.
function Travel.start() end

---------------------------------------------------------------------------
-- Einrichtung beim ersten require (einmal pro Server)
---------------------------------------------------------------------------

TeleportService.TeleportInitFailed:Connect(onInitFailed)

Players.PlayerRemoving:Connect(function(player)
	trips[player] = nil
end)

-- Sprache: die mitgebrachte Einstellung gleich übernehmen, danach meldet der Client selbst
local function adoptLanguage(player: Player)
	local arrival = Travel.arrivalData(player)
	local languages = arrival and arrival.Languages
	local value = languages and languages[tostring(player.UserId)]
	if type(value) == "string" and validLanguage[value] then
		player:SetAttribute(LANGUAGE_ATTRIBUTE, value)
	end
end
Players.PlayerAdded:Connect(adoptLanguage)
for _, player in Players:GetPlayers() do
	task.spawn(adoptLanguage, player)
end
task.spawn(function()
	Net.on(Net.Events.Language, function(player: Player, value: unknown)
		if type(value) == "string" and validLanguage[value] then
			player:SetAttribute(LANGUAGE_ATTRIBUTE, value)
		end
	end)
end)

-- Öffentlicher Lobby-Server: Lebenszeichen mit Spielerzahl (für partyToLobby)
if
	game.PlaceId == Places.Lobby
	and game.PrivateServerId == ""
	and game.JobId ~= ""
	and not RunService:IsStudio()
then
	local closing = false
	task.spawn(function()
		while not closing do
			local map = lobbyMap()
			if map then
				pcall(function()
					map:SetAsync(
						game.JobId,
						{ Count = #Players:GetPlayers(), Max = Players.MaxPlayers },
						LOBBY_TTL
					)
				end)
			end
			task.wait(LOBBY_BEAT)
		end
	end)
	game:BindToClose(function()
		closing = true
		local map = lobbyMap()
		if map then
			pcall(function()
				map:RemoveAsync(game.JobId)
			end)
		end
	end)
end

return Travel
