--!strict
-- Party-System (Koop mit bis zu 4 Freunden), verbindlich auf dem Server.
--   Lobby: Party gründen, einladen, annehmen, rauswerfen, verlassen, Leitung
--          übergeben, Level wählen (Leiter), "Bereit" (alle), Countdown.
--   Level: die angereiste Party wird aus dem Speicher wiederhergestellt; ohne Party
--          (Solo, Studio-Test mit mehreren Clients) bilden alle Spieler des Servers
--          eine Gruppe für diesen Besuch.
-- Regeln stehen in Shared.Gameplay.PartyCore, das Gedächtnis über Server hinweg in
-- PartyStore. Eine Party hat immer genau einen Server als Gastgeber (Host). Wer zur
-- Party gehört, aber woanders landet (Verbindungsabbruch), bekommt angeboten,
-- zurückzukehren.
-- Der Client sendet nur Wünsche (Net.Events.PartyAction); hier wird alles geprüft.
-- Alle sehen Party und Platz eines Spielers über dessen Attribute (Config.Party).

local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Party)
local Net = require(Shared.Net)
local PartyCore = require(Shared.Gameplay.PartyCore)
local Signal = require(Shared.Util.Signal)

local PartyStore = require(script.Parent.PartyStore)
local Travel = require(script.Parent.Parent.Travel)

export type Party = PartyCore.Party
type Invite = { from: Player, expires: number }

local TOPIC = "SF_PartyLeft"
local ADHOC = "adhoc"

local PartyService = {}

PartyService.Changed = Signal.new() :: Signal.Signal<Party>
-- Lobby: alle sind bereit und der Countdown ist abgelaufen
PartyService.StartRequested = Signal.new() :: Signal.Signal<Party, string>
-- Mitglied ist (wieder) auf diesem Server angekommen
PartyService.MemberArrived = Signal.new() :: Signal.Signal<Player, Party>

local mode: "Lobby" | "Level" = "Lobby"
local parties: { [string]: Party } = {}
local partyOf: { [Player]: Party } = {}
local invites: { [Player]: { [string]: Invite } } = {}
local lastInvite: { [Player]: { [number]: number } } = {}
local offers: { [Player]: string } = {} -- angebotener Wiederbeitritt (PartyId)

local function jobId(): string
	-- im Studio ist die JobId leer; ein fester Name hält die Logik gleich
	return if game.JobId ~= "" then game.JobId else "studio"
end

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.PartyState):FireClient(player, payload)
end

local function notice(player: Player, key: string, name: string?)
	send(player, { Type = "Notice", Key = key, Name = name })
end

local function playerOf(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

function PartyService.playersOf(party: Party): { Player }
	local list = {}
	for _, member in party.Members do
		local player = playerOf(member.UserId)
		if player and partyOf[player] == party then
			table.insert(list, player)
		end
	end
	return list
end

local function stored(party: Party): boolean
	return party.Id ~= ADHOC
end

local function save(party: Party)
	if stored(party) then
		task.spawn(PartyStore.save, party)
	end
end

local function setAttributes(player: Player, party: Party?)
	local member = party and PartyCore.find(party, player.UserId)
	player:SetAttribute(Config.Attributes.Party, if party then party.Id else nil)
	player:SetAttribute(Config.Attributes.Slot, if member then member.Slot else nil)
end

-- Zustand an alle Mitglieder schicken, Attribute setzen, speichern
local function apply(party: Party)
	local payload = { Type = "Party", Party = PartyCore.serialize(party) }
	for _, player in PartyService.playersOf(party) do
		setAttributes(player, party)
		send(player, payload)
	end
	save(party)
	PartyService.Changed:Fire(party)
end

local function detach(player: Player, tell: boolean)
	partyOf[player] = nil
	setAttributes(player, nil)
	if tell and player.Parent then
		send(player, { Type = "Party", Party = false })
	end
end

local function dissolveIfEmpty(party: Party)
	if #party.Members == 0 then
		parties[party.Id] = nil
		if stored(party) then
			task.spawn(PartyStore.remove, party.Id)
		end
	end
end

-- Mitglied entfernen (geht selbst, wird geworfen, Frist abgelaufen)
local function removeMember(party: Party, userId: number, reasonKey: string?)
	local removed = PartyCore.remove(party, userId)
	if not removed then
		return
	end
	if stored(party) then
		task.spawn(PartyStore.setPartyOf, userId, nil)
	end
	local player = playerOf(userId)
	if player and partyOf[player] == party then
		detach(player, true)
		if reasonKey then
			notice(player, reasonKey)
		end
	end
	if #party.Members == 0 then
		dissolveIfEmpty(party)
	else
		apply(party)
	end
end

local function createFor(player: Player): Party
	local party =
		PartyCore.create(HttpService:GenerateGUID(false), player.UserId, player.DisplayName, jobId())
	party.Where = mode
	parties[party.Id] = party
	partyOf[player] = party
	task.spawn(PartyStore.setPartyOf, player.UserId, party.Id)
	return party
end

---------------------------------------------------------------------------
-- Abfragen für andere Services
---------------------------------------------------------------------------

function PartyService.partyOf(player: Player): Party?
	return partyOf[player]
end

-- Wartet, bis feststeht, zu welcher Gruppe ein gerade angekommener Spieler gehört
function PartyService.waitFor(player: Player, timeout: number): Party?
	local deadline = os.clock() + timeout
	while not partyOf[player] and player.Parent and os.clock() < deadline do
		task.wait(0.1)
	end
	return partyOf[player]
end

function PartyService.slotOf(player: Player): number
	local party = partyOf[player]
	local member = party and PartyCore.find(party, player.UserId)
	return if member then member.Slot else 1
end

function PartyService.isLeader(player: Player): boolean
	local party = partyOf[player]
	return party == nil or party.Leader == player.UserId
end

-- Mitspieler eines Spielers auf diesem Server (er selbst eingeschlossen)
function PartyService.groupOf(player: Player): { Player }
	local party = partyOf[player]
	return if party then PartyService.playersOf(party) else { player }
end

-- Spielt hier wirklich eine gespeicherte Party (nicht nur die Studio-Gruppe)?
function PartyService.isStored(party: Party): boolean
	return stored(party)
end

-- Vor einer gemeinsamen Reise: Ziel merken und die Party freigeben, damit der
-- Zielserver sie übernimmt
function PartyService.beginTransit(party: Party, where: "Lobby" | "Level", code: string?, levelId: string?)
	PartyCore.clearSelection(party)
	party.Where = where
	party.Code = code
	party.LevelId = levelId
	party.Host = ""
	if where == "Level" then
		party.Lobby = jobId()
	end
	if stored(party) then
		PartyStore.save(party) -- wartet: der Zielserver liest gleich
	end
end

-- Reise fehlgeschlagen: die Party bleibt hier
function PartyService.cancelTransit(party: Party)
	PartyCore.clearSelection(party)
	party.Where = mode
	party.Host = jobId()
	party.Code = nil
	apply(party)
end

-- Dieser Server gibt alle Partys frei (er startet nach einem Update neu): der
-- nächste Server, auf dem ein Mitglied ankommt, übernimmt sie.
function PartyService.releaseAll()
	for _, party in parties do
		PartyCore.clearSelection(party)
		party.Host = ""
		if stored(party) then
			task.spawn(PartyStore.save, party)
		end
	end
	task.wait(0.4) -- Speicher schreibt, bevor die ersten ankommen
end

-- Lobby-Server, aus dem die Party ins Level gereist ist ("" = unbekannt)
function PartyService.lobbyOf(party: Party): string
	return party.Lobby or ""
end

---------------------------------------------------------------------------
-- Level wählen, bereit, Countdown (Lobby)
---------------------------------------------------------------------------

local function checkCountdown(party: Party)
	if not PartyCore.allReady(party) then
		if party.CountdownEnd then
			party.CountdownEnd = nil
		end
		return
	end
	if party.CountdownEnd then
		return
	end
	local finish = workspace:GetServerTimeNow() + Config.Countdown
	party.CountdownEnd = finish
	task.delay(Config.Countdown, function()
		-- nur starten, wenn in der Zwischenzeit nichts dazwischenkam
		if parties[party.Id] == party and party.CountdownEnd == finish and PartyCore.allReady(party) then
			local levelId = party.Selected :: string
			party.CountdownEnd = nil
			PartyService.StartRequested:Fire(party, levelId)
		end
	end)
end

-- Der Leiter möchte ein Level starten. Liefert false, wenn der Spieler allein
-- unterwegs ist (dann startet der Aufrufer das Level direkt).
function PartyService.requestStart(player: Player, levelId: string): boolean
	local party = partyOf[player]
	if not party or PartyCore.onlineCount(party) < 2 then
		return false
	end
	local ok, err = PartyCore.select(party, player.UserId, levelId)
	if not ok then
		notice(player, err or "party.error.notLeader")
		return true
	end
	checkCountdown(party)
	apply(party)
	return true
end

---------------------------------------------------------------------------
-- Wünsche des Clients
---------------------------------------------------------------------------

local Actions: { [string]: (player: Player, argument: unknown) -> () } = {}

function Actions.Invite(player, argument)
	if mode ~= "Lobby" or type(argument) ~= "number" then
		return
	end
	local target = playerOf(argument)
	if not target or target == player then
		return
	end
	local now = os.clock()
	local sent = lastInvite[player]
	if not sent then
		sent = {}
		lastInvite[player] = sent
	end
	if now - (sent[argument] or -math.huge) < Config.InviteCooldown then
		return
	end
	local party = partyOf[player]
	if party and party.Leader ~= player.UserId then
		notice(player, "party.error.notLeader")
		return
	end
	if party and PartyCore.isFull(party) then
		notice(player, "party.error.full")
		return
	end
	local theirs = partyOf[target]
	if theirs and (theirs == party or #theirs.Members > 1) then
		notice(player, "party.error.targetBusy", target.DisplayName)
		return
	end
	sent[argument] = now
	if not party then
		party = createFor(player)
		apply(party)
	end
	local pending = invites[target]
	if not pending then
		pending = {}
		invites[target] = pending
	end
	local expires = workspace:GetServerTimeNow() + Config.InviteTimeout
	pending[party.Id] = { from = player, expires = expires }
	send(target, {
		Type = "Invite",
		PartyId = party.Id,
		From = { UserId = player.UserId, Name = player.DisplayName },
		Expires = expires,
	})
	notice(player, "party.notice.invited", target.DisplayName)
end

local function takeInvite(player: Player, argument: unknown): (Party?, Invite?)
	local pending = invites[player]
	if type(argument) ~= "string" or not pending then
		return nil, nil
	end
	local invite = pending[argument]
	pending[argument] = nil
	if not invite or invite.expires < workspace:GetServerTimeNow() then
		return nil, nil
	end
	return parties[argument], invite
end

function Actions.Accept(player, argument)
	local party, invite = takeInvite(player, argument)
	if not party or not invite then
		notice(player, "party.error.expired")
		return
	end
	local current = partyOf[player]
	if current == party then
		return
	end
	if PartyCore.isFull(party) then
		notice(player, "party.error.full")
		return
	end
	if current then
		removeMember(current, player.UserId)
	end
	local ok, err = PartyCore.add(party, player.UserId, player.DisplayName)
	if not ok then
		notice(player, err or "party.error.full")
		return
	end
	partyOf[player] = party
	task.spawn(PartyStore.setPartyOf, player.UserId, party.Id)
	apply(party)
	for _, member in PartyService.playersOf(party) do
		if member ~= player then
			notice(member, "party.notice.joined", player.DisplayName)
		end
	end
	PartyService.MemberArrived:Fire(player, party)
end

function Actions.Decline(player, argument)
	local _, invite = takeInvite(player, argument)
	if invite and invite.from.Parent then
		notice(invite.from, "party.notice.declined", player.DisplayName)
	end
end

function Actions.Leave(player, _argument)
	local party = partyOf[player]
	if not party or mode ~= "Lobby" then
		return
	end
	local name = player.DisplayName
	removeMember(party, player.UserId)
	for _, member in PartyService.playersOf(party) do
		notice(member, "party.notice.left", name)
	end
end

function Actions.Kick(player, argument)
	local party = partyOf[player]
	if not party or mode ~= "Lobby" or type(argument) ~= "number" then
		return
	end
	if party.Leader ~= player.UserId or argument == player.UserId or not PartyCore.find(party, argument) then
		notice(player, "party.error.notLeader")
		return
	end
	removeMember(party, argument, "party.notice.kicked")
end

function Actions.Promote(player, argument)
	local party = partyOf[player]
	if not party or mode ~= "Lobby" or type(argument) ~= "number" then
		return
	end
	local ok, err = PartyCore.promote(party, player.UserId, argument)
	if not ok then
		notice(player, err or "party.error.notLeader")
		return
	end
	apply(party)
end

function Actions.Ready(player, argument)
	local party = partyOf[player]
	if not party or mode ~= "Lobby" then
		return
	end
	local ok = PartyCore.setReady(party, player.UserId, argument == true)
	if ok then
		checkCountdown(party)
		apply(party)
	end
end

function Actions.Cancel(player, _argument)
	local party = partyOf[player]
	if not party or mode ~= "Lobby" or not party.Selected then
		return
	end
	if PartyCore.select(party, player.UserId, nil) then
		apply(party)
	end
end

-- Antwort auf "Zurück zur Gruppe?"
function Actions.Rejoin(player, argument)
	local partyId = offers[player]
	offers[player] = nil
	if not partyId then
		return
	end
	if argument ~= true then
		-- bleibt hier: Platz in der alten Party freigeben
		PartyStore.setPartyOf(player.UserId, nil)
		local userId = player.UserId
		PartyStore.update(partyId, function(party)
			PartyCore.remove(party, userId)
			return #party.Members > 0
		end)
		pcall(function()
			MessagingService:PublishAsync(TOPIC, { Id = partyId, UserId = userId })
		end)
		return
	end
	local record = PartyStore.load(partyId)
	if not record or not PartyCore.find(record, player.UserId) or record.Host == "" then
		PartyStore.setPartyOf(player.UserId, nil)
		notice(player, "party.error.gone")
		return
	end
	local ok = Travel.rejoin(player, partyId, record.Where, record.Code, record.Host, record.LevelId)
	if not ok then
		notice(player, "party.error.rejoinFailed")
	end
end

local function onAction(player: Player, action: unknown, argument: unknown)
	if type(action) ~= "string" or player:GetAttribute("Teleporting") then
		return
	end
	local handler = Actions[action]
	if handler then
		handler(player, argument)
	end
end

---------------------------------------------------------------------------
-- Kommen und Gehen
---------------------------------------------------------------------------

-- Party aus dem Speicher auf diesen Server holen (wenn sie gerade keinen Gastgeber hat).
-- Nur für ein Mitglied: die PartyId kommt aus den Teleport-Daten, und die laufen über den
-- Client – ein Fremder darf damit keine Party übernehmen oder ihre Mitglieder abmelden.
local function adopt(partyId: string, userId: number): Party?
	local existing = parties[partyId]
	if existing then
		return existing
	end
	local me = jobId()
	local record = PartyStore.update(partyId, function(party)
		if party.Host ~= "" and party.Host ~= me then
			return false
		end
		if not PartyCore.find(party, userId) then
			return false
		end
		party.Host = me
		party.Where = mode
		-- wer wirklich hier ist, meldet sich gleich selbst an
		local now = os.time()
		for _, member in party.Members do
			if member.Online then
				member.Online = false
				member.OfflineSince = now
			end
		end
		return true
	end)
	if not record then
		return nil
	end
	-- während des Wartens kann ein zweites Mitglied dieselbe Party geholt haben
	local raced = parties[partyId]
	if raced then
		return raced
	end
	parties[partyId] = record
	return record
end

local function joinAdhoc(player: Player)
	local party = parties[ADHOC]
	if not party then
		party = PartyCore.create(ADHOC, player.UserId, player.DisplayName, jobId())
		party.Where = mode
		parties[ADHOC] = party
	elseif not PartyCore.find(party, player.UserId) then
		if not PartyCore.add(party, player.UserId, player.DisplayName) then
			return
		end
	else
		PartyCore.setOnline(party, player.UserId, true, os.time())
	end
	partyOf[player] = party
	apply(party)
	PartyService.MemberArrived:Fire(player, party)
end

-- (onPlayerRemoving steht weiter unten)
local leaveAfterYield: (player: Player) -> ()

local function onPlayerAdded(player: Player)
	local arrival = Travel.arrivalData(player)
	local partyId = arrival and arrival.PartyId
	if not partyId and mode == "Lobby" then
		partyId = PartyStore.partyOf(player.UserId)
	end
	if not player.Parent then
		return
	end
	if partyId then
		local party = adopt(partyId, player.UserId)
		if party and PartyCore.find(party, player.UserId) then
			partyOf[player] = party
			PartyCore.setOnline(party, player.UserId, true, os.time())
			if not player.Parent then
				-- während adopt() (wartet auf den Speicher) schon wieder gegangen: PlayerRemoving
				-- lief ohne Party – jetzt nachholen, sonst bliebe er als online in der Party stehen
				leaveAfterYield(player)
				return
			end
			apply(party)
			PartyService.MemberArrived:Fire(player, party)
			return
		end
		if not party then
			-- die Party spielt auf einem anderen Server: Rückkehr anbieten
			local record = PartyStore.load(partyId)
			if not player.Parent then
				return
			end
			if record and record.Host ~= "" and PartyCore.find(record, player.UserId) and mode == "Lobby" then
				offers[player] = partyId
				send(player, { Type = "Rejoin", Where = record.Where, LevelId = record.LevelId })
				return
			end
		end
		PartyStore.setPartyOf(player.UserId, nil)
		if not player.Parent then
			return
		end
	end
	if mode == "Level" then
		-- ohne Party: alle auf diesem Server spielen zusammen (Solo oder Studio-Test)
		joinAdhoc(player)
	else
		send(player, { Type = "Party", Party = false })
	end
end

local function onPlayerRemoving(player: Player)
	invites[player] = nil
	lastInvite[player] = nil
	offers[player] = nil
	local party = partyOf[player]
	if not party then
		return
	end
	partyOf[player] = nil
	if party.Host == "" then
		-- die Party ist gemeinsam auf Reisen: der Zielserver übernimmt sie
		if #PartyService.playersOf(party) == 0 then
			parties[party.Id] = nil
		end
		return
	end
	PartyCore.setOnline(party, player.UserId, false, os.time())
	local remaining = PartyService.playersOf(party)
	if #remaining == 0 then
		-- niemand mehr hier: Party ohne Gastgeber im Speicher lassen (wer zurückkommt,
		-- holt sie auf seinen Server)
		parties[party.Id] = nil
		if stored(party) then
			party.Host = ""
			task.spawn(PartyStore.save, party)
		end
		return
	end
	apply(party)
	for _, member in remaining do
		notice(member, "party.notice.offline", player.DisplayName)
	end
end

leaveAfterYield = onPlayerRemoving

-- Fristen: Mitglieder, die zu lange weg sind, und abgelaufene Einladungen
local function sweep()
	local now = os.time()
	for _, party in parties do
		local removed = PartyCore.prune(party, now)
		if #removed > 0 then
			for _, userId in removed do
				if stored(party) then
					task.spawn(PartyStore.setPartyOf, userId, nil)
				end
			end
			apply(party)
		end
	end
	local serverNow = workspace:GetServerTimeNow()
	for player, pending in invites do
		for partyId, invite in pending do
			if invite.expires < serverNow then
				pending[partyId] = nil
				send(player, { Type = "InviteClosed", PartyId = partyId })
			end
		end
	end
end

function PartyService.start(where: "Lobby" | "Level")
	mode = where
	Net.on(Net.Events.PartyAction, onAction)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- eine gemeinsame Reise ist nachträglich endgültig gescheitert und niemand ist abgereist:
	-- die Party bleibt hier (wie bei einem sofortigen Fehlschlag)
	Travel.Failed:Connect(function(players, whole)
		if not whole then
			return
		end
		for _, player in players do
			local party = partyOf[player]
			if party and party.Host == "" then
				PartyService.cancelTransit(party)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(10)
			sweep()
		end
	end)
	-- ein Mitglied hat auf einem anderen Server "nicht zurückkehren" gewählt
	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(TOPIC, function(message)
				local data = message.Data
				if type(data) ~= "table" or type(data.Id) ~= "string" or type(data.UserId) ~= "number" then
					return
				end
				local party = parties[data.Id]
				if party then
					removeMember(party, data.UserId)
				end
			end)
		end)
	end)
end

return PartyService
