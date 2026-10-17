--!strict
-- Nox-Raid (Lobby-Server): alle Spieler der Sternwarte gemeinsam gegen Nox. Der Raid läuft,
-- solange das Event "NoxRaid" läuft (EventService.register) – Wochenend-Termine stehen in
-- Config.Events, ein Admin kann ihn jederzeit von Hand starten.
--
-- Ablauf: Lichtfunken regnen auf den Ringweg (der Server legt die Stellen fest). Wer nah genug
-- an einem Funken steht, trägt ihn (höchstens Config.Raid.Sparks.Carry), wer nah genug an der
-- Sternenlinse steht, gibt alle ab – beides entscheidet der Server aus den Positionen der
-- Figuren, der Client fragt nicht. Ist die Linse voll, feuert das Teleskop: Nox verliert ein
-- Segment. Drei Phasen, dazwischen eine Atempause mit einem Spruch von Nox.
--
-- Angriffe: der Server entscheidet, WAS wann passiert, und schickt jedes Muster mit seinem
-- Einschlag-Zeitpunkt (Server-Zeit) an alle. Jeder Client zeichnet es und prüft für die eigene
-- Figur, ob es trifft (wie beim Bosskampf); den Treffer meldet er, der Server prüft die Meldung
-- (Angriff läuft, Schonfrist vorbei) und lässt die getragenen Funken fallen. Meteore prüft der
-- Server zusätzlich selbst, damit Verschweigen nichts bringt.
--
-- Beitrag je Spieler (Funken, Treffer, ausgewichene Angriffe, Zeit) bleibt über Verlassen und
-- Wiederkommen erhalten (Schlüssel UserId). Am Ende gibt es die Belohnung nach Stufe – einmal
-- je Raid: der Spielstand merkt die Event-Id (Live.Events.Claimed), auch über Server hinweg.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Raid)
local Net = require(Shared.Net)
local RaidCore = require(Shared.Gameplay.RaidCore)
local RewardCore = require(Shared.Gameplay.RewardCore)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local DataService = require(SharedServer.Data.DataService)
local EventService = require(SharedServer.EventService)
local Progress = require(SharedServer.Progress)
local Rewards = require(SharedServer.Rewards)

local Plaza = require(script.Parent.Parent.Plaza)

local EVENT_TYPE = "NoxRaid"
-- so viele Funken trägt eine Figur gerade (Attribut am Spieler, für die Anzeige bei allen)
local CARRY_ATTRIBUTE = "SF_RaidSparks"
local LOSE_LINGER = 9 -- so lange bleibt das Ergebnis stehen, wenn Nox entkommt

type Entry = {
	Delivered: number,
	Hits: number,
	Dodged: number,
	Present: number,
	Carry: number,
	Active: boolean, -- in der Zone und nicht AFK (Stand des letzten Ticks)
	InZone: boolean,
	Offset: Vector3, -- Position relativ zum Anker (letzter Tick)
	Flat: number,
	Angle: number,
	LastPosition: Vector3?,
	LastActive: number,
	GraceUntil: number,
	PickAfter: number,
	LastHit: number,
	ExpectAt: number?, -- der Server hat einen Meteor-Treffer gesehen und wartet auf die Meldung
	Dirty: boolean, -- eigener Stand muss an den Client
	Rewarded: boolean,
}

type Spark = { Id: number, Position: Vector3, Until: number }

type Attack = {
	Id: number,
	Kind: string,
	LaunchedAt: number,
	From: number, -- Einschlag
	Until: number, -- Ende der Gefahr
	Payload: { [string]: any },
	Witnesses: { number }, -- UserIds, die beim Start aktiv dabei waren
	Checked: boolean,
}

type Raid = {
	event: EventService.ActiveEvent,
	origin: Vector3,
	startedAt: number,
	endsAt: number,
	stage: string, -- Intro | Fight | Break | Won | Lost
	phase: number,
	segments: number, -- restliche Segmente dieser Phase
	left: number, -- restliche Segmente insgesamt
	total: number,
	charge: number,
	need: number,
	firing: boolean, -- ein Strahl ist unterwegs: bis zur nächsten Angriffsfolge kein zweiter
	token: number, -- läuft hoch, sobald die laufende Folge abgebrochen wird
	patternIndex: number,
	targetIndex: number,
	sparks: { [number]: Spark },
	sparkCount: number,
	nextSpark: number,
	attacks: { [number]: Attack },
	nextAttack: number,
	entries: { [number]: Entry },
}

local RaidService = {}

local raid: Raid? = nil
local random = Random.new()
local activeList: { Player } = {} -- aktive Spieler des letzten Ticks
local elapsed = 0
local serial = 0 -- Zähler für token: über alle Raids eindeutig, damit keine alte Folge weiterläuft

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function now(): number
	return workspace:GetServerTimeNow()
end

local function broadcast(payload: { [string]: any })
	Net.event(Net.Events.RaidState):FireAllClients(payload)
end

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.RaidState):FireClient(player, payload)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function alive(mine: number): boolean
	local current = raid
	return current ~= nil and current.token == mine
end

-- Bricht die laufende Folge ab und liefert das Zeichen der neuen
local function renew(current: Raid): number
	serial += 1
	current.token = serial
	return serial
end

-- Unterbrechbares Warten: false, wenn die Folge inzwischen abgebrochen wurde
local function sleep(mine: number, seconds: number): boolean
	task.wait(seconds)
	return alive(mine)
end

local function activeCount(): number
	return math.max(1, #activeList)
end

local function newEntry(time: number): Entry
	return {
		Delivered = 0,
		Hits = 0,
		Dodged = 0,
		Present = 0,
		Carry = 0,
		Active = false,
		InZone = false,
		Offset = Vector3.zero,
		Flat = 0,
		Angle = 0,
		LastPosition = nil,
		LastActive = time,
		GraceUntil = 0,
		PickAfter = 0,
		LastHit = 0,
		ExpectAt = nil,
		Dirty = true,
		Rewarded = false,
	}
end

local function contributionOf(entry: Entry): RaidCore.Contribution
	return {
		Delivered = entry.Delivered,
		Hits = entry.Hits,
		Dodged = entry.Dodged,
		Present = entry.Present,
	}
end

local function youPayload(entry: Entry): { [string]: any }
	return {
		Delivered = entry.Delivered,
		Hits = entry.Hits,
		Dodged = entry.Dodged,
		Carry = entry.Carry,
		Tier = RaidCore.tierPreview(contributionOf(entry)) or "None",
	}
end

local function stagePayload(current: Raid, kind: string): { [string]: any }
	return {
		Type = kind,
		Stage = current.stage,
		Phase = current.phase,
		Segments = current.segments,
		MaxSegments = Config.Phases[current.phase].Segments,
		Left = current.left,
		Total = current.total,
		Charge = current.charge,
		Need = current.need,
	}
end

local function pushStage()
	local current = raid
	if current then
		broadcast(stagePayload(current, "Stage"))
	end
end

-- Kompletter Stand für jemanden, der dazukommt (oder "kein Raid")
local function statePayload(player: Player?): { [string]: any }
	local current = raid
	if not current then
		return { Type = "State", Active = false }
	end
	local time = now()
	local payload = stagePayload(current, "State")
	payload.Active = true
	payload.Id = current.event.Id
	payload.Origin = current.origin
	payload.StartedAt = current.startedAt
	payload.EndsAt = current.endsAt
	local sparks = {}
	for _, spark in current.sparks do
		table.insert(sparks, { Id = spark.Id, Position = spark.Position })
	end
	payload.Sparks = sparks
	local attacks = {}
	for _, attack in current.attacks do
		if attack.Until > time then
			table.insert(attacks, attack.Payload)
		end
	end
	payload.Attacks = attacks
	local entry = if player then current.entries[player.UserId] else nil
	if entry then
		payload.You = youPayload(entry)
	end
	return payload
end

local function say(line: { Key: string, Expression: string }, hold: number?)
	broadcast({ Type = "Line", Key = line.Key, Expression = line.Expression, At = now(), Hold = hold or 3.6 })
end

local function setCarry(player: Player, entry: Entry, value: number)
	entry.Carry = value
	entry.Dirty = true
	player:SetAttribute(CARRY_ATTRIBUTE, if value > 0 then value else nil)
end

---------------------------------------------------------------------------
-- Lichtfunken
---------------------------------------------------------------------------

local function addSpark(current: Raid, position: Vector3, lifetime: number): { [string]: any }
	local id = current.nextSpark
	current.nextSpark += 1
	current.sparks[id] = { Id = id, Position = position, Until = now() + lifetime }
	current.sparkCount += 1
	return { Id = id, Position = position }
end

-- Stelle für einen neuen Funken: meist in der Nähe eines aktiven Spielers, nie auf einer Treppe
local function sparkSpot(current: Raid): Vector3?
	local rule = Config.Sparks
	for _ = 1, 8 do
		local angle = random:NextNumber(0, math.pi * 2)
		if #activeList > 0 and random:NextNumber() < rule.NearShare then
			local entry = current.entries[activeList[random:NextInteger(1, #activeList)].UserId]
			if entry then
				local spread = math.rad(rule.NearSpread)
				angle = entry.Angle + random:NextNumber(-spread, spread)
			end
		end
		local radius = random:NextNumber(rule.Inner, rule.Outer)
		if not RaidCore.onStairs(angle, radius) then
			return current.origin + RaidCore.polar(angle, radius) + Vector3.new(0, rule.Float, 0)
		end
	end
	return nil
end

local function deliver(player: Player, entry: Entry)
	local current = raid
	if not current or entry.Carry <= 0 then
		return
	end
	local amount = entry.Carry
	setCarry(player, entry, 0)
	entry.Delivered += amount
	current.charge += amount
	broadcast({
		Type = "Deliver",
		UserId = player.UserId,
		Amount = amount,
		Charge = current.charge,
		Need = current.need,
	})
end

---------------------------------------------------------------------------
-- Treffer
---------------------------------------------------------------------------

local function applyHit(player: Player, entry: Entry, forced: boolean)
	local current = raid
	if not current then
		return
	end
	local time = now()
	entry.Hits += 1
	entry.LastHit = time
	entry.GraceUntil = time + Config.Hit.Grace
	entry.PickAfter = time + Config.Sparks.PickDelay
	entry.ExpectAt = nil
	local dropped = entry.Carry
	setCarry(player, entry, 0)

	local root = rootOf(player)
	local position = if root then root.Position else current.origin
	-- die getragenen Funken fliegen auseinander und bleiben eine Weile liegen
	local scattered = {}
	if root then
		for _ = 1, dropped do
			local rule = Config.Sparks
			local offset = (position - current.origin)
				+ RaidCore.polar(
					random:NextNumber(0, math.pi * 2),
					random:NextNumber(rule.DropSpread * 0.5, rule.DropSpread)
				)
			local _, flat = RaidCore.angleOf(offset)
			local spot = current.origin
				+ Vector3.new(offset.X, RaidCore.groundHeight(flat) + rule.Float, offset.Z)
			table.insert(scattered, addSpark(current, spot, rule.DropLifetime))
		end
	end
	broadcast({
		Type = "Struck",
		UserId = player.UserId,
		Position = position,
		Dropped = dropped,
		Forced = forced,
		Sparks = scattered,
	})
end

local function onHitReport(player: Player, attackId: unknown)
	local current = raid
	if not current or type(attackId) ~= "number" then
		return
	end
	if current.stage ~= "Fight" and current.stage ~= "Break" then
		return
	end
	local attack = current.attacks[attackId]
	local entry = current.entries[player.UserId]
	local time = now()
	if not attack or not entry or not entry.InZone or time < entry.GraceUntil then
		return
	end
	if time < attack.From - 0.3 or time > attack.Until + Config.Hit.ReportSlack then
		return
	end
	applyHit(player, entry, false)
end

---------------------------------------------------------------------------
-- Angriffe
---------------------------------------------------------------------------

-- Stelle am Boden (relativ zum Anker) in der Arena; nil, wenn dort nichts landen soll
local function arenaSpot(offset: Vector3, taken: { Vector3 }, spacing: number, meadowOnly: boolean): Vector3?
	local angle, flat = RaidCore.angleOf(offset)
	if flat > Config.Arena.Outer + 8 or RaidCore.nearSpawn(offset) then
		return nil
	end
	local onPlateau = flat <= Config.Plateau.Radius
	if (meadowOnly and flat < Config.Arena.Inner) or (not onPlateau and RaidCore.onStairs(angle, flat)) then
		return nil
	end
	local spot = Vector3.new(offset.X, RaidCore.groundHeight(flat), offset.Z)
	for _, other in taken do
		if (other - spot).Magnitude < spacing then
			return nil
		end
	end
	return spot
end

local function randomSpot(margin: number): Vector3
	local arena = Config.Arena
	return RaidCore.polar(
		random:NextNumber(0, math.pi * 2),
		random:NextNumber(arena.Inner + margin, arena.Outer - margin)
	)
end

local function nextTarget(current: Raid): Entry?
	if #activeList == 0 then
		return nil
	end
	current.targetIndex = current.targetIndex % #activeList + 1
	return current.entries[activeList[current.targetIndex].UserId]
end

local function toWorld(current: Raid, spots: { Vector3 }): { Vector3 }
	local result = table.create(#spots)
	for index, spot in spots do
		result[index] = current.origin + spot
	end
	return result
end

local function meteorSpots(current: Raid): { Vector3 }
	local def = Config.Attacks.Meteor
	local count =
		math.min(def.Count.Max, RaidCore.scale(def.Count, #activeList) + (current.phase - 1) * def.PhaseBonus)
	local spots: { Vector3 } = {}
	-- ein Teil zielt reihum auf aktive Spieler (auch auf dem Plateau)
	local aimed = math.min(#activeList, math.max(1, math.floor(count * def.Aimed)))
	for _ = 1, aimed do
		local entry = nextTarget(current)
		local spot = if entry then arenaSpot(entry.Offset, spots, def.Spacing, false) else nil
		if spot then
			table.insert(spots, spot)
		end
	end
	local attempts = 0
	while #spots < count and attempts < count * 6 do
		attempts += 1
		local spot = arenaSpot(randomSpot(def.Radius * 0.5), spots, def.Spacing, true)
		if spot then
			table.insert(spots, spot)
		end
	end
	return toWorld(current, spots)
end

local function puddleSpots(current: Raid): { Vector3 }
	local def = Config.Attacks.Puddle
	local count = RaidCore.scale(def.Count, #activeList)
	local spots: { Vector3 } = {}
	local attempts = 0
	while #spots < count and attempts < count * 8 do
		attempts += 1
		local offset = randomSpot(def.Radius)
		-- jede zweite landet neben einem aktiven Spieler (nicht genau auf ihm)
		local entry = if attempts % 2 == 1 then nextTarget(current) else nil
		if entry then
			offset = entry.Offset
				+ RaidCore.polar(random:NextNumber(0, math.pi * 2), random:NextNumber(6, 14))
		end
		local _, flat = RaidCore.angleOf(offset)
		if flat <= Config.Arena.Outer - def.Radius * 0.5 then
			local spot = arenaSpot(offset, spots, def.Spacing, true)
			if spot then
				table.insert(spots, spot)
			end
		end
	end
	return toWorld(current, spots)
end

-- Schattenstrahl: beginnt ein Stück vor einem aktiven Spieler und fegt über ihn hinweg
local function sweepPath(current: Raid): (number, number)
	local def = Config.Attacks.Sweep
	local direction = if random:NextInteger(0, 1) == 0 then 1 else -1
	local start = random:NextNumber(0, math.pi * 2)
	local entry = nextTarget(current)
	if entry then
		start = entry.Angle - direction * math.rad(def.Lead)
	end
	return start, math.rad(def.Arc) * direction
end

-- Startet ein Muster und liefert, wie lange es dauert (0: nichts gestartet)
local function launch(kind: string): number
	local current = raid
	if not current then
		return 0
	end
	local time = now()
	local id = current.nextAttack
	local payload: { [string]: any } = { Type = "Attack", Kind = kind, Id = id }
	local at: number
	local last: number
	if kind == "Ring" then
		local def = Config.Attacks.Ring
		local waves = def.Waves[current.phase] or 1
		at = time + def.Warn
		payload.Waves = waves
		last = at + RaidCore.ringTime(waves)
	elseif kind == "Meteor" then
		local def = Config.Attacks.Meteor
		at = time + def.Warn
		payload.Spots = meteorSpots(current)
		last = at + 0.3
	elseif kind == "Sweep" then
		local def = Config.Attacks.Sweep
		at = time + def.Warn
		payload.Start, payload.Arc = sweepPath(current)
		payload.Arms = def.Arms[current.phase] or 1
		last = at + RaidCore.sweepTime()
	elseif kind == "Puddle" then
		local def = Config.Attacks.Puddle
		at = time + def.Warn
		payload.Spots = puddleSpots(current)
		last = at + def.Linger
	else
		warn(`[RaidService] unbekannter Angriff: {kind}`)
		return 0
	end
	if payload.Spots and #payload.Spots == 0 then
		return 0
	end
	payload.At = at
	current.nextAttack += 1
	local witnesses = table.create(#activeList)
	for index, player in activeList do
		witnesses[index] = player.UserId
	end
	current.attacks[id] = {
		Id = id,
		Kind = kind,
		LaunchedAt = time,
		From = at,
		Until = last,
		Payload = payload,
		Witnesses = witnesses,
		Checked = false,
	}
	broadcast(payload)
	return last - time
end

---------------------------------------------------------------------------
-- Ablauf: Phasen, Strahl, Ende
---------------------------------------------------------------------------

local fireBeam: () -> ()

local function attackLoop(mine: number)
	if not sleep(mine, 1.4) then
		return
	end
	while alive(mine) do
		local current = raid :: Raid
		-- in der Pause weiter aufgeladen: gleich der nächste Strahl
		if current.charge >= current.need then
			fireBeam()
			return
		end
		-- niemand da (alle auf der Weltkarte oder AFK): Nox wartet
		if #activeList == 0 then
			if not sleep(mine, 1) then
				return
			end
			continue
		end
		local def = Config.Phases[current.phase]
		local count = RaidCore.simultaneous(#activeList, current.phase)
		local longest = 0
		for index = 1, count do
			current.patternIndex = current.patternIndex % #def.Pattern + 1
			longest = math.max(longest, launch(def.Pattern[current.patternIndex]))
			if index < count and not sleep(mine, Config.Simultaneous.Stagger) then
				return
			end
		end
		if not sleep(mine, math.min(longest, Config.MaxAttackWait) + def.Gap) then
			return
		end
	end
end

local function startFight()
	local current = raid
	if not current then
		return
	end
	local mine = renew(current)
	current.stage = "Fight"
	current.firing = false
	current.need = RaidCore.sparksNeeded(activeCount())
	pushStage()
	task.spawn(attackLoop, mine)
end

-- Belohnung eines Spielers (einmal je Raid) und sein Ergebnis
local function reward(player: Player, current: Raid, won: boolean)
	local entry = current.entries[player.UserId]
	if not entry or entry.Rewarded then
		return
	end
	local contribution = contributionOf(entry)
	local tier = RaidCore.tier(contribution)
	local result: { [string]: any } = {
		Type = "Result",
		Outcome = if won then "Won" else "Lost",
		Tier = tier or "None",
		Delivered = entry.Delivered,
		Hits = entry.Hits,
		Dodged = entry.Dodged,
		Rewards = {},
		Claimed = false,
	}
	local data = DataService.get(player)
	if tier and data then
		local key = RaidCore.claimKey(current.event.Id)
		if data.Live.Events.Claimed[key] then
			-- auf einem anderen Server schon abgeholt
			result.Claimed = true
		else
			entry.Rewarded = true
			-- erst merken, dann vergeben: so wird nichts doppelt ausgezahlt
			DataService.update(player, function(save)
				local claimed = save.Live.Events.Claimed
				local time = os.time()
				for name, at in claimed do
					if string.sub(name, 1, 5) == "Raid:" and time - at > Config.Rewards.KeepClaims then
						claimed[name] = nil
					end
				end
				claimed[key] = time
				save.Live.Events.Joined[EVENT_TYPE] = time
			end)
			local list: { RewardCore.Reward } = {}
			for _, item in RaidCore.rewards(tier, won, random:NextNumber()) do
				-- den Titel gibt es nur einmal
				if not (item.Kind == "Title" and item.Id and data.Titles[item.Id]) then
					table.insert(list, item)
				end
			end
			result.Rewards = Rewards.grantAll(player, list, "Raid")
			-- (detail = Beitragsstufe: danach richten sich z. B. die Kürbislichter)
			Progress.report(player, "RaidJoined", 1, tier)
			if won then
				Progress.report(player, "RaidWon")
			end
			Analytics.custom(player, "EventJoined", 1, { EVENT_TYPE, result.Outcome, tier })
		end
	end
	send(player, result)
end

local function cleanup()
	local current = raid
	if not current then
		return
	end
	renew(current)
	raid = nil
	table.clear(activeList)
	for _, player in Players:GetPlayers() do
		player:SetAttribute(CARRY_ATTRIBUTE, nil)
	end
	broadcast({ Type = "State", Active = false })
end

-- Raid entscheiden: gewonnen (Leben weg) oder Nox entkommt (Zeit um)
local function conclude(won: boolean)
	local current = raid
	if not current or current.stage == "Won" or current.stage == "Lost" then
		return
	end
	local mine = renew(current)
	current.stage = if won then "Won" else "Lost"
	table.clear(current.attacks)
	table.clear(current.sparks)
	current.sparkCount = 0
	for _, player in Players:GetPlayers() do
		player:SetAttribute(CARRY_ATTRIBUTE, nil)
	end
	broadcast({ Type = "End", Outcome = current.stage, Left = current.left })
	say(if won then Config.Lines.Won else Config.Lines.Lost, 4.5)
	for _, player in Players:GetPlayers() do
		task.spawn(reward, player, current, won)
	end
	task.delay(if won then Config.Aftermath else LOSE_LINGER, function()
		if not alive(mine) then
			return
		end
		if won then
			-- das Event auf diesem Server beenden: der EventService ruft dann stop() auf
			local finish = (EventService :: any).finish
			if type(finish) == "function" then
				finish(current.event.Id)
				task.wait(3)
			end
		end
		if alive(mine) then
			cleanup()
		end
	end)
end

function fireBeam()
	local current = raid
	if not current or current.stage ~= "Fight" or current.firing then
		return
	end
	local mine = renew(current)
	current.firing = true
	current.charge = math.max(0, current.charge - current.need)
	current.left -= 1
	local phase, segments = RaidCore.locate(current.left)
	broadcast({ Type = "Beam", At = now() + Config.BeamDelay, Left = current.left })
	task.spawn(function()
		if not sleep(mine, Config.BeamDelay) then
			return
		end
		if current.left <= 0 then
			current.segments = 0
			conclude(true)
			return
		end
		current.segments = segments
		if phase ~= current.phase then
			-- nächste Phase: Atempause, Nox spricht
			current.phase = phase
			current.patternIndex = 0
			current.stage = "Break"
			pushStage()
			local def = Config.Phases[phase]
			say({ Key = def.LineKey, Expression = def.Expression })
			if not sleep(mine, Config.BeamStagger + Config.Break) then
				return
			end
		else
			pushStage()
			if not sleep(mine, Config.BeamStagger) then
				return
			end
		end
		startFight()
	end)
end

local function begin(event: EventService.ActiveEvent)
	if raid then
		cleanup()
	end
	local time = now()
	-- Zeiten des Events laufen auf der Uhr des Kalenders (im Studio evtl. verschoben)
	local shift = EventService.now() - math.floor(time)
	local startedAt = event.StartedAt - shift
	local endsAt = event.EndsAt - shift
	if endsAt - time < 20 or endsAt - time > 6 * 3600 then
		endsAt = time + Config.Duration
	end
	if startedAt > time or startedAt < endsAt - 6 * 3600 then
		startedAt = time
	end
	-- dieser Server kommt mitten im Raid dazu: entsprechend weniger Leben
	local late = time - startedAt
	local total = RaidCore.totalSegments()
	local left = if late > 20
		then RaidCore.startingSegments(late / math.max(1, endsAt - startedAt))
		else total
	local phase, segments = RaidCore.locate(left)

	local current: Raid = {
		event = event,
		origin = Plaza.origin(),
		startedAt = startedAt,
		endsAt = endsAt,
		stage = "Intro",
		phase = phase,
		segments = segments,
		left = left,
		total = total,
		charge = 0,
		need = RaidCore.sparksNeeded(1),
		firing = false,
		token = 0,
		patternIndex = 0,
		targetIndex = 0,
		sparks = {},
		sparkCount = 0,
		nextSpark = 1,
		attacks = {},
		nextAttack = 1,
		entries = {},
	}
	raid = current
	elapsed = 0
	local mine = renew(current)
	broadcast(statePayload(nil))
	local def = Config.Phases[phase]
	task.spawn(function()
		if not sleep(mine, 2.4) then
			return
		end
		say({ Key = def.LineKey, Expression = def.Expression })
		if sleep(mine, math.max(0, Config.Intro - 2.4)) then
			startFight()
		end
	end)
end

local function stop(event: EventService.ActiveEvent)
	local current = raid
	if not current or current.event.Id ~= event.Id then
		return
	end
	if current.stage == "Won" then
		cleanup()
	elseif current.stage ~= "Lost" then
		-- (nach "Lost" räumt conclude selbst auf, sobald das Ergebnis kurz zu sehen war)
		conclude(false)
	end
end

---------------------------------------------------------------------------
-- Tick: Aktivität, Funken, Abgabe, Nachprüfung
---------------------------------------------------------------------------

local function tick(dt: number)
	local current = raid
	if not current then
		return
	end
	local time = now()
	local stage = current.stage
	local running = stage == "Fight" or stage == "Break"
	if stage == "Won" or stage == "Lost" then
		return
	end
	if time >= current.endsAt then
		conclude(false)
		return
	end

	local origin = current.origin
	local lens = origin + Config.Lens.Offset
	local rule = Config.Sparks
	local taken = {}
	table.clear(activeList)

	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local entry = current.entries[player.UserId]
		if not root then
			if entry then
				entry.Active = false
				entry.InZone = false
			end
			continue
		end
		local offset = root.Position - origin
		local angle, flat = RaidCore.angleOf(offset)
		local inZone = flat <= Config.Zone.Radius and math.abs(offset.Y) <= Config.Zone.Height
		if not entry then
			if not inZone then
				continue
			end
			entry = newEntry(time)
			current.entries[player.UserId] = entry
		end
		local mine = entry :: Entry
		mine.Offset, mine.Flat, mine.Angle, mine.InZone = offset, flat, angle, inZone

		-- AFK: wer sich nicht bewegt, zählt nicht und wird nicht anvisiert
		local last = mine.LastPosition
		if not last or (root.Position - last).Magnitude > Config.Afk.Move then
			mine.LastPosition = root.Position
			mine.LastActive = time
		end
		local active = inZone and time - mine.LastActive < Config.Afk.Idle
		mine.Active = active
		if active then
			table.insert(activeList, player)
			if running then
				mine.Present += dt
			end
		elseif not inZone and mine.Carry > 0 then
			-- die Insel verlassen (Weltkarte, Himmelsinsel): das Licht bleibt nicht am Spieler
			setCarry(player, mine, 0)
		end

		if running and active then
			-- Funken in Reichweite aufnehmen
			if mine.Carry < rule.Carry and time >= mine.PickAfter then
				for id, spark in current.sparks do
					local delta = spark.Position - root.Position
					if
						math.abs(delta.Y) < rule.PickHeight
						and delta.X * delta.X + delta.Z * delta.Z < rule.PickRadius * rule.PickRadius
					then
						current.sparks[id] = nil
						current.sparkCount -= 1
						setCarry(player, mine, mine.Carry + 1)
						table.insert(taken, { Id = id, UserId = player.UserId })
						if mine.Carry >= rule.Carry then
							break
						end
					end
				end
			end
			-- an der Linse abgeben
			if mine.Carry > 0 then
				local delta = root.Position - lens
				if
					math.abs(delta.Y) < Config.Lens.Height
					and delta.X * delta.X + delta.Z * delta.Z < Config.Lens.Radius * Config.Lens.Radius
				then
					deliver(player, mine)
				end
			end
		end

		-- Meteor laut Server getroffen, aber keine Meldung: der Server holt den Treffer nach
		local expected = mine.ExpectAt
		if expected and time - expected > Config.Hit.ReportSlack then
			mine.ExpectAt = nil
			if mine.LastHit < expected - 0.3 and time >= mine.GraceUntil then
				applyHit(player, mine, true)
			end
		end
	end

	-- Angriffe: Meteore nachprüfen, beendete abrechnen
	for id, attack in current.attacks do
		if attack.Kind == "Meteor" and not attack.Checked and time >= attack.From then
			attack.Checked = true
			local def = Config.Attacks.Meteor
			for _, player in activeList do
				local root = rootOf(player)
				local entry = current.entries[player.UserId]
				if root and entry and time >= entry.GraceUntil then
					local feet = root.Position - Vector3.new(0, 3, 0)
					for _, spot in attack.Payload.Spots do
						-- nur eindeutige Fälle (deutlich im Kreis)
						if RaidCore.hitsCircle(def.Radius * 0.6, def.Height, feet - spot) then
							entry.ExpectAt = time
							break
						end
					end
				end
			end
		end
		if time > attack.Until + Config.Hit.ReportSlack then
			-- wer dabei war und nicht getroffen wurde, ist ausgewichen
			for _, userId in attack.Witnesses do
				local entry = current.entries[userId]
				if entry and entry.Active and entry.LastHit < attack.LaunchedAt then
					entry.Dodged += 1
					entry.Dirty = true
				end
			end
			current.attacks[id] = nil
		end
	end

	-- Funken: alte verglühen, neue regnen herab
	local removed = {}
	local added = {}
	if running then
		for id, spark in current.sparks do
			if time > spark.Until then
				current.sparks[id] = nil
				current.sparkCount -= 1
				table.insert(removed, id)
			end
		end
		if #activeList > 0 then
			local target = RaidCore.scale(rule.Field, #activeList)
			local batch = math.min(RaidCore.scale(rule.Batch, #activeList), target - current.sparkCount)
			for _ = 1, batch do
				local spot = sparkSpot(current)
				if spot then
					table.insert(added, addSpark(current, spot, rule.Lifetime))
				end
			end
		end
	end
	if #added > 0 or #removed > 0 or #taken > 0 then
		broadcast({ Type = "Sparks", Add = added, Remove = removed, Taken = taken })
	end

	-- Linse voll: Strahl
	if stage == "Fight" and not current.firing and current.charge >= current.need then
		fireBeam()
	end

	-- eigenen Stand an die Clients, bei denen sich etwas geändert hat
	for _, player in Players:GetPlayers() do
		local entry = current.entries[player.UserId]
		if entry and entry.Dirty then
			entry.Dirty = false
			local payload = youPayload(entry)
			payload.Type = "You"
			send(player, payload)
		end
	end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

-- Nur im Studio, zum Testen mit einem Spieler (Befehlsleiste / MCP):
--   RaidService.debug("Charge", 99)   Linse füllen (nächster Strahl sofort)
--   RaidService.debug("Attack", "Sweep")   ein Muster starten
--   RaidService.debug("Win") / ("Lose")    Raid entscheiden
function RaidService.debug(action: string, value: any?)
	local current = raid
	if not RunService:IsStudio() or not current then
		return
	end
	if action == "Charge" then
		current.charge += if type(value) == "number" then value else current.need
	elseif action == "Attack" and type(value) == "string" then
		launch(value)
	elseif action == "Win" then
		conclude(true)
	elseif action == "Lose" then
		conclude(false)
	end
end

-- Läuft gerade ein Raid auf diesem Server?
function RaidService.isRunning(): boolean
	return raid ~= nil
end

function RaidService.start()
	-- Studio: Test-Abkürzungen über das Workspace-Attribut SF_RaidDebug
	-- ("Charge" | "Win" | "Lose" | "Attack:Ring" ...), z. B. aus der Befehlszeile
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("SF_RaidDebug"):Connect(function()
			local text = workspace:GetAttribute("SF_RaidDebug")
			if type(text) == "string" and text ~= "" then
				local action, value = string.match(text, "^(%a+):?(%a*)$")
				if action then
					RaidService.debug(action, if value ~= "" then value else nil)
				end
				workspace:SetAttribute("SF_RaidDebug", nil)
			end
		end)
	end
	Net.on(Net.Events.RaidAction, function(player, payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Type == "Sync" then
			send(player, statePayload(player))
		elseif payload.Type == "Hit" then
			onHitReport(player, payload.Attack)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		local current = raid
		local entry = current and current.entries[player.UserId]
		if entry then
			entry.Carry = 0
			entry.Active = false
			entry.InZone = false
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		if not raid then
			return
		end
		elapsed += dt
		if elapsed >= Config.Tick then
			local step = elapsed
			elapsed = 0
			tick(step)
		end
	end)

	EventService.register(EVENT_TYPE, { start = begin, stop = stop })
end

return RaidService
