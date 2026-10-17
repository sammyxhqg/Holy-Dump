--!strict
-- Tauschen in der Sternwarte. Alle Regeln stehen in Shared.Gameplay.TradeCore; dieser
-- Service hält die Anfragen und Sessions, schickt beiden Seiten denselben Stand und führt
-- den Tausch aus. Der Client schickt nur Wünsche (TradeAction).
--
-- Sicherheit (keine Dupes):
--   * getauscht wird nur hier, in einem Zug: erst alles prüfen, dann beide Spielstände
--     umbuchen – ohne Warten dazwischen
--   * vorher steht der Tausch im TradeJournal; fällt der Server zwischen den beiden
--     Speicherungen aus, holt der nächste Server die fehlende Seite nach
--   * während ein Tausch gebucht wird, bleibt der Spielstand beider Spieler hier gehalten
--     (DataService-Wächter) – auch wenn einer genau jetzt geht oder teleportiert
--   * Sternwesen in einem Angebot sind für Schmiede und Sperren blockiert (isBusy)
--   * Anfragen, Cooldowns und jede Eingabe werden hier geprüft

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local TradeCore = require(Shared.Gameplay.TradeCore)
local Trading = require(Shared.Config.Trading)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local AuditLog = require(SharedServer.AuditLog)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local Policy = require(SharedServer.Policy)
local Progress = require(SharedServer.Progress)
local TradeJournal = require(SharedServer.Trade.TradeJournal)

type Active = {
	session: TradeCore.Session,
	a: Player,
	b: Player,
	executing: boolean, -- wird gerade gebucht: keine Änderung mehr möglich
}

type Request = { from: Player, to: Player, expires: number }

local TradeService = {}

local sessions: { [Player]: Active } = {}
local requests: { Request } = {}
local lastRequest: { [Player]: number } = {}
local allows: { [Player]: boolean } = {} -- false = nimmt keine Anfragen an (Einstellung)
local elapsed = 0

local function send(player: Player, payload: { [string]: any })
	if player.Parent == Players then
		Net.event(Net.Events.TradeState):FireClient(player, payload)
	end
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Ein Sternwesen steckt in einem laufenden Angebot
local function isBusy(uuid: string): boolean
	for _, active in sessions do
		if table.find(active.session.A.Offer, uuid) or table.find(active.session.B.Offer, uuid) then
			return true
		end
	end
	return false
end

-- Angebot einer Seite so, wie es die andere sehen darf
local function describe(player: Player, offer: { string }): { { [string]: any } }
	local data = DataService.get(player)
	local list = {}
	for _, uuid in offer do
		local creature = data and data.Creatures[uuid]
		if creature then
			table.insert(
				list,
				{ Uuid = uuid, Kind = creature.Kind, Level = creature.Level, Nova = creature.Nova == true }
			)
		end
	end
	return list
end

local function push(active: Active)
	local session = active.session
	local dataA, dataB = DataService.get(active.a), DataService.get(active.b)
	for _, player in { active.a, active.b } do
		local mine, theirs = TradeCore.sides(session, player.UserId)
		local partner = if player == active.a then active.b else active.a
		if mine and theirs then
			send(player, {
				Type = "Session",
				Id = session.Id,
				Partner = { UserId = partner.UserId, Name = partner.DisplayName },
				Mine = { Offer = mine.Offer, Ready = mine.Ready, Confirmed = mine.Confirmed },
				Theirs = {
					Offer = describe(partner, theirs.Offer),
					Ready = theirs.Ready,
					Confirmed = theirs.Confirmed,
				},
				ChangedBy = session.ChangedBy,
				ChangedAt = session.ChangedAt,
				CountdownEnd = session.CountdownEnd,
				Executing = active.executing,
				Warnings = if dataA and dataB
					then TradeCore.warnings(session, dataA, dataB, player.UserId)
					else {},
			})
		end
	end
end

local function close(active: Active, reason: string, record: TradeCore.Record?)
	for _, player in { active.a, active.b } do
		if sessions[player] == active then
			sessions[player] = nil
		end
		send(player, { Type = "Closed", Reason = reason, Success = record ~= nil })
	end
end

local function dropRequests(player: Player)
	for index = #requests, 1, -1 do
		local request = requests[index]
		if request.from == player or request.to == player then
			table.remove(requests, index)
			send(request.to, { Type = "RequestGone", From = request.from.UserId })
			send(request.from, { Type = "RequestGone", To = request.to.UserId })
		end
	end
end

-- Kann dieser Spieler gerade tauschen? Liefert sonst den Grund (Locale-Schlüssel)
local function eligible(player: Player): string?
	local data = DataService.get(player)
	if not data or not CreatureService.isReady(player) then
		return "trade.error.loading"
	elseif player:GetAttribute("Teleporting") then
		return "trade.error.leaving"
	elseif not CreatureService.tradeUnlocked(data) then
		return "trade.error.playtime"
	elseif sessions[player] then
		return "trade.error.busy"
	end
	return nil
end

---------------------------------------------------------------------------
-- Tausch ausführen
---------------------------------------------------------------------------

local function execute(active: Active)
	local session = active.session
	local a, b = active.a, active.b
	local dataA, dataB = DataService.get(a), DataService.get(b)
	if not dataA or not dataB then
		return close(active, "Left")
	end
	local record, reason = TradeCore.prepare(session, dataA, dataB, os.time())
	if not record then
		-- Gründe aus TradeCore auf die Texte trade.closed.* abbilden (FullA/FullB, Missing ...)
		local closed = if reason == "FullA" or reason == "FullB"
			then "Full"
			elseif
				reason == "Missing"
				or reason == "Locked"
				or reason == "Displayed"
				or reason == "Busy"
				or reason == "Conflict"
			then "Changed"
			else "Invalid"
		return close(active, closed)
	end
	-- ab hier ist das Angebot eingefroren; beide Spielstände bleiben gehalten
	active.executing = true
	push(active)

	if not TradeJournal.begin(record) then
		TradeJournal.abandon(record)
		active.executing = false
		return close(active, "Storage")
	end
	-- nach dem Warten noch einmal prüfen: sind beide Spielstände da und unverändert?
	dataA, dataB = DataService.get(a), DataService.get(b)
	if not dataA or not dataB or not TradeCore.check(session, dataA, dataB) then
		TradeJournal.abandon(record)
		active.executing = false
		return close(active, "Changed")
	end
	if not TradeJournal.commit(record) then
		TradeJournal.abandon(record)
		active.executing = false
		return close(active, "Storage")
	end

	-- Der Tausch gilt. Beide Seiten buchen – in einem Zug, ohne Warten. (Die Spielstände
	-- sind auch dann noch da, wenn ein Spieler inzwischen geht: der Wächter hält sie.)
	local appliedA, appliedB = false, false
	DataService.update(a, function(data)
		appliedA = TradeCore.applySide(data, record, a.UserId)
		data.Collection.Trades += 1
	end)
	DataService.update(b, function(data)
		appliedB = TradeCore.applySide(data, record, b.UserId)
		data.Collection.Trades += 1
	end)
	local function ids(map: { [string]: any }): { string }
		local list = {}
		for uuid in map do
			table.insert(list, uuid)
		end
		return list
	end
	AuditLog.write(
		a.UserId,
		"Trade",
		{ Id = record.Id, With = b.UserId, Gave = ids(record.GiveA), Got = ids(record.GiveB) }
	)
	AuditLog.write(
		b.UserId,
		"Trade",
		{ Id = record.Id, With = a.UserId, Gave = ids(record.GiveB), Got = ids(record.GiveA) }
	)

	active.executing = false
	close(active, "Done", record)
	for _, player in { a, b } do
		if player.Parent == Players then
			CreatureService.sync(player)
		end
	end
	-- sofort speichern; erst wenn der Stand geschrieben ist, wird die Vormerkung entfernt
	-- (eine nicht gebuchte Seite holt der nächste Server beim Laden nach)
	for _, entry in { { a, appliedA }, { b, appliedB } } do
		local player, applied = entry[1] :: Player, entry[2] :: boolean
		if applied then
			Progress.report(player, "TradeDone")
		end
		task.spawn(function()
			-- (geprüft wird der wirklich geschriebene Stand: ein Auto-Save, das schon vor der
			-- Buchung unterwegs war, darf die Vormerkung nicht entfernen)
			if
				applied
				and DataService.saveChecked(player, function(saved: any): boolean
					return type(saved) == "table"
						and type(saved.AppliedTrades) == "table"
						and saved.AppliedTrades[record.Id] ~= nil
				end)
			then
				TradeJournal.finish(player.UserId, record.Id)
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------

local function onRequest(player: Player, targetId: unknown)
	local target = if type(targetId) == "number" then Players:GetPlayerByUserId(targetId) else nil
	if not target or target == player then
		return fail(player, "trade.error.target")
	end
	local reason = eligible(player)
	if reason then
		return fail(player, reason)
	end
	local clock = os.clock()
	if clock - (lastRequest[player] or -math.huge) < Trading.RequestCooldown then
		return fail(player, "trade.error.cooldown")
	end
	if allows[target] == false then
		return fail(player, "trade.error.disabled")
	end
	local targetReason = eligible(target)
	if targetReason then
		return fail(
			player,
			if targetReason == "trade.error.playtime"
				then "trade.error.targetPlaytime"
				else "trade.error.targetBusy"
		)
	end
	for _, request in requests do
		if request.from == player and request.to == target then
			return
		end
	end
	lastRequest[player] = clock
	local expires = now() + Trading.RequestTimeout
	table.insert(requests, { from = player, to = target, expires = expires })
	send(target, {
		Type = "Request",
		From = { UserId = player.UserId, Name = player.DisplayName },
		Expires = expires,
	})
	send(player, {
		Type = "RequestSent",
		To = { UserId = target.UserId, Name = target.DisplayName },
		Expires = expires,
	})
end

local function onAnswer(player: Player, fromId: unknown, accept: boolean)
	for index, request in requests do
		if request.to == player and request.from.UserId == fromId then
			table.remove(requests, index)
			send(request.from, { Type = "RequestGone", To = player.UserId, Declined = not accept })
			if not accept then
				return
			end
			if eligible(player) or eligible(request.from) then
				fail(player, "trade.error.targetBusy")
				return
			end
			local active: Active = {
				session = TradeCore.new(
					HttpService:GenerateGUID(false),
					request.from.UserId,
					player.UserId,
					now()
				),
				a = request.from,
				b = player,
				executing = false,
			}
			sessions[request.from] = active
			sessions[player] = active
			dropRequests(request.from)
			dropRequests(player)
			push(active)
			return
		end
	end
end

local function onAction(player: Player, action: unknown, argument: unknown)
	if action == "Allow" then
		allows[player] = argument ~= false
		return
	elseif action == "Request" then
		return onRequest(player, argument)
	elseif action == "Accept" then
		return onAnswer(player, argument, true)
	elseif action == "Decline" then
		return onAnswer(player, argument, false)
	end

	local active = sessions[player]
	if not active or active.executing then
		return
	end
	local session = active.session
	local data = DataService.get(player)
	if not data then
		return
	end
	if action == "Offer" then
		-- Richtlinie von Roblox: wo der Handel mit bezahlten Gegenständen nicht erlaubt ist,
		-- bleiben Sternwesen aus Robux-Kapseln beim Besitzer (gilt für beide Seiten)
		local partner = if player == active.a then active.b else active.a
		if
			TradeCore.hasPaid(data, argument)
			and (Policy.limits(player).Trading or Policy.limits(partner).Trading)
		then
			fail(player, "trade.error.paid")
			push(active)
			return
		end
		-- (ein Spieler hat nur eine Session: ein Wesen kann in keinem zweiten Angebot liegen)
		local ok, reason = TradeCore.setOffer(session, player.UserId, argument, data, now())
		if not ok then
			fail(player, "trade.error." .. string.lower(reason or "invalid"))
		end
		push(active)
	elseif action == "Ready" then
		local ok, reason = TradeCore.setReady(session, player.UserId, argument == true, now())
		if not ok then
			fail(player, "trade.error." .. string.lower(reason or "invalid"))
		end
		push(active)
	elseif action == "Confirm" then
		local ok, reason = TradeCore.confirm(session, player.UserId, now())
		if not ok then
			fail(player, "trade.error." .. string.lower(reason or "invalid"))
		end
		push(active)
	elseif action == "Cancel" then
		close(active, "Cancelled")
	end
end

local function step(dt: number)
	elapsed += dt
	if elapsed < 0.2 then
		return
	end
	elapsed = 0
	local time = now()
	for index = #requests, 1, -1 do
		local request = requests[index]
		if time >= request.expires then
			table.remove(requests, index)
			send(request.to, { Type = "RequestGone", From = request.from.UserId })
			send(request.from, { Type = "RequestGone", To = request.to.UserId, Expired = true })
		end
	end
	local seen: { [Active]: boolean } = {}
	for _, active in sessions do
		if not seen[active] then
			seen[active] = true
			local countdown = active.session.CountdownEnd
			if not active.executing and countdown and time >= countdown then
				task.spawn(execute, active)
			end
		end
	end
end

-- Spieler geht oder teleportiert: laufenden Tausch erst zu Ende buchen lassen
local function settle(player: Player)
	local active = sessions[player]
	if not active then
		return
	end
	if active.executing then
		local deadline = os.clock() + 12
		while active.executing and os.clock() < deadline do
			task.wait(0.05)
		end
	end
	if sessions[player] == active then
		close(active, "Left")
	end
end

function TradeService.start()
	CreatureService.addBusyCheck(isBusy)
	DataService.addReleaseGuard(settle)
	Net.on(Net.Events.TradeAction, onAction)
	Players.PlayerRemoving:Connect(function(player)
		dropRequests(player)
		lastRequest[player] = nil
		allows[player] = nil
	end)
	RunService.Heartbeat:Connect(step)
end

return TradeService
