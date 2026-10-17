--!strict
-- Himmelsrisse im Gameplay-Place. Ein Riss ist für den LevelService ein Sonderlauf: seine
-- Kennung ("rift:<Stufe>:<Seed>" oder "rift:daily:<Tag>") steht nicht in Config.Levels,
-- dieser Service übernimmt dafür
--   * den Aufbau: Stücke aus ServerStorage.RiftChunks aneinanderreihen (Gameplay.RiftCore
--     bestimmt aus der Kennung, welche), Stufe und Modifikatoren anwenden
--   * den Zugang: wer darf diesen Riss spielen (RiftRules)
--   * den Abschluss: Zeit prüfen, Belohnungen vergeben, Fortschritt und Bestzeit speichern,
--     Tages-Riss ins Leaderboard eintragen
-- Alles andere – Checkpoints, Sammeln, Scheitern, Koop – läuft wie in jedem Level.
--
-- Anti-Cheat: Die Zeit misst der Server. Checkpoints zählen nur der Reihe nach (jedes Stück
-- endet mit einem), und kein Stück darf schneller durchlaufen sein, als es seine Länge
-- zulässt (Config.Rifts.MaxSpeed). Ein Lauf, der das verletzt, bekommt weder Belohnung noch
-- Bestzeit noch einen Platz im Leaderboard.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LevelTags = require(Shared.Config.LevelTags)
local Places = require(Shared.Config.Places)
local RiftChunks = require(Shared.Config.RiftChunks)
local RiftCore = require(Shared.Gameplay.RiftCore)
local RiftGuardians = require(Shared.Config.RiftGuardians)
local Rifts = require(Shared.Config.Rifts)
local Signal = require(Shared.Util.Signal)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local AuditLog = require(SharedServer.AuditLog)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local EventService = require(SharedServer.EventService)
local Progress = require(SharedServer.Progress)
local RiftBoard = require(SharedServer.RiftBoard)
local RiftRules = require(SharedServer.RiftRules)

local LevelService = require(script.Parent.LevelService)

-- Was vom laufenden Riss gebraucht wird, um ihn am Ende zu werten
type Active = {
	plan: RiftCore.Plan,
	length: number,
	parTime: number,
	checkpoints: number,
	-- Checkpoint-Nummer -> Länge der Strecke seit dem vorigen Checkpoint
	legs: { number },
	-- Checkpoint-Nummer -> Zeitpunkt (Serverzeit), zu dem er erreicht wurde
	reached: { number },
	startedAt: number,
	-- Höhe jedes Checkpoints (der Abgrund wandert mit)
	heights: { number },
}

local VOID_BELOW = 70 -- so tief unter dem letzten Checkpoint beginnt der Abgrund
local TURN = 18 -- Grad: so stark kann der Weg an einer Nahtstelle abknicken
local MAX_HEADING = 54 -- insgesamt nie weiter von der Grundrichtung weg

local RiftService = {}

-- (Level-Model) Ein Riss mit Riss-Wächter ist geladen: der Wächter-Service übernimmt die Arena
RiftService.GuardianReady = Signal.new() :: Signal.Signal<Model, string>

local active: Active? = nil
local random = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------

-- Im Studio lässt sich der Riss fest vorgeben (Places.StudioRift): Thema und Modifikatoren
-- überschreiben das, was der Seed ergäbe
local function resolvePlan(id: string): RiftCore.Plan?
	local plan = RiftCore.plan(id)
	local studio = Places.StudioRift
	if plan and RunService:IsStudio() and studio.Enabled then
		if studio.Modifiers then
			plan.Modifiers = table.clone(studio.Modifiers)
		end
		if studio.Chunks then
			plan.Chunks = table.clone(studio.Chunks)
			-- Thema und Riss-Wächter ergeben sich dann aus den vorgegebenen Stücken
			plan.Guardian = nil
			local themed = false
			for _, chunkId in plan.Chunks do
				local def = RiftChunks.ById[chunkId]
				if def and def.Theme ~= "Any" and not themed then
					themed = true
					plan.Theme = def.Theme
				end
				if def and def.Guardian then
					plan.Guardian = def.Guardian
				end
			end
		end
	end
	return plan
end

-- Teile, die es auf dieser Stufe nicht gibt, entfernen (Attribute MinTier / MaxTier)
local function prune(chunk: Model, tier: number)
	for _, item in chunk:GetDescendants() do
		local minTier, maxTier = item:GetAttribute("MinTier"), item:GetAttribute("MaxTier")
		if
			(type(minTier) == "number" and tier < minTier)
			or (type(maxTier) == "number" and tier > maxTier)
		then
			item:Destroy()
		end
	end
end

-- Attribute, die eine Richtung oder einen Punkt im Raum meinen, mit dem Stück mitdrehen
local function moveAttributes(chunk: Model, to: CFrame)
	local rotation = to.Rotation
	for _, item in chunk:GetDescendants() do
		local offset = item:GetAttribute("Offset")
		if typeof(offset) == "Vector3" then
			item:SetAttribute("Offset", rotation * offset)
		end
		local axis = item:GetAttribute("Axis")
		if typeof(axis) == "Vector3" then
			item:SetAttribute("Axis", rotation * axis)
		end
		local pivot = item:GetAttribute("Pivot")
		if typeof(pivot) == "Vector3" then
			item:SetAttribute("Pivot", to * pivot)
		end
	end
end

-- Sternpunkte bekommen je Stück eindeutige Ids (in jedem Stück beginnt die Zählung neu)
local function renamePoints(chunk: Model, prefix: string)
	for _, item in chunk:GetDescendants() do
		local pointId = item:GetAttribute("PointId")
		if type(pointId) == "string" then
			item:SetAttribute("PointId", prefix .. pointId)
			item.Name = "StarPoint_" .. prefix .. pointId
		end
		local hint = item:GetAttribute("HintTo")
		if type(hint) == "string" then
			item:SetAttribute("HintTo", prefix .. hint)
		end
		local teach = item:GetAttribute("TeachIds")
		if type(teach) == "string" then
			local ids = {}
			for id in string.gmatch(teach, "[^,]+") do
				table.insert(ids, prefix .. id)
			end
			item:SetAttribute("TeachIds", table.concat(ids, ","))
		end
	end
end

local function scale(item: Instance, attribute: string, factor: number)
	local value = item:GetAttribute(attribute)
	if type(value) == "number" then
		item:SetAttribute(attribute, value * factor)
	end
end

-- Höhere Stufe: alles Bewegte läuft schneller
local function quicken(chunk: Model, factor: number)
	if factor == 1 then
		return
	end
	local slower = { LevelTags.MovingPlatform, LevelTags.Swing, LevelTags.Blinker }
	local faster = { LevelTags.Rotator, LevelTags.Sweeper }
	for _, item in chunk:GetDescendants() do
		for _, tag in slower do
			if CollectionService:HasTag(item, tag) then
				scale(item, "Period", 1 / factor)
			end
		end
		for _, tag in faster do
			if CollectionService:HasTag(item, tag) then
				scale(item, "Speed", factor)
			end
		end
		if CollectionService:HasTag(item, LevelTags.FallingPlatform) then
			scale(item, "Delay", 1 / factor)
		elseif CollectionService:HasTag(item, LevelTags.ShadowSpitter) then
			scale(item, "Interval", 1 / factor)
		end
	end
end

-- Modifikator "Brüchiger Boden": feste kleine Plattformen zerfallen nach dem Betreten
local function makeBrittle(chunk: Model, delay: number, respawn: number)
	for _, item in chunk:GetDescendants() do
		if
			item:GetAttribute("Brittle") == true
			and not CollectionService:HasTag(item, LevelTags.FallingPlatform)
		then
			item:SetAttribute("Delay", delay)
			item:SetAttribute("Respawn", respawn)
			CollectionService:AddTag(item, LevelTags.FallingPlatform)
		end
	end
end

-- Modifikator "Schattensturm": Böen quer über das ganze Stück, von Stück zu Stück von der
-- anderen Seite
local function addStorm(chunk: Model, frame: CFrame, index: number, effects: { [string]: any })
	local boxFrame, size = chunk:GetBoundingBox()
	local zone = Instance.new("Part")
	zone.Name = "RiftStorm"
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.CastShadow = false
	-- Windzonen schieben entlang ihrer Blickrichtung: quer zur Laufrichtung des Stücks
	local side = if index % 2 == 0 then 1 else -1
	local look = frame.RightVector * side
	local extent = math.max(size.X, size.Z) + 40
	zone.Size = Vector3.new(extent, size.Y + 60, extent)
	zone.CFrame = CFrame.lookAt(boxFrame.Position, boxFrame.Position + look)
	zone:SetAttribute("Speed", effects.Wind)
	zone:SetAttribute("Period", effects.WindPeriod)
	zone:SetAttribute("OnTime", effects.WindOnTime)
	zone:SetAttribute("Phase", 0)
	CollectionService:AddTag(zone, LevelTags.Wind)
	zone.Parent = chunk
end

local function build(id: string): Model?
	local plan = resolvePlan(id)
	local folder = ServerStorage:FindFirstChild("RiftChunks")
	if not plan or not folder then
		warn(`[RiftService] Riss lässt sich nicht bauen: {id}`)
		return nil
	end
	local theme = Rifts.ThemeById[plan.Theme]
	local effects = RiftCore.effects(plan.Modifiers)
	local speed = RiftCore.speedFactor(plan.Tier)
	local turns = Random.new(plan.Seed + 7919)

	local level = Instance.new("Model")
	level.Name = id
	local info: Active = {
		plan = plan,
		length = 0,
		parTime = 0,
		checkpoints = 0,
		legs = {},
		reached = {},
		startedAt = 0,
		heights = {},
	}

	local cursor = CFrame.new()
	local heading = 0
	local lowest = math.huge
	local pending = 0 -- Strecke seit dem letzten Checkpoint
	for index, chunkId in plan.Chunks do
		local template = folder:FindFirstChild(chunkId)
		if not template or not template:IsA("Model") then
			warn(`[RiftService] Stück fehlt: ServerStorage.RiftChunks.{chunkId}`)
			level:Destroy()
			return nil
		end
		local chunk = template:Clone()
		chunk.Name = string.format("%02d_%s", index, chunkId)
		prune(chunk, plan.Tier)
		moveAttributes(chunk, cursor)
		chunk:PivotTo(cursor)
		renamePoints(chunk, `c{index}_`)
		quicken(chunk, speed)
		if effects.BrittleDelay then
			makeBrittle(chunk, effects.BrittleDelay, effects.BrittleRespawn or 3)
		end
		if effects.Wind then
			addStorm(chunk, cursor, index, effects)
		end

		-- Checkpoints laufen über den ganzen Riss durch
		local length = template:GetAttribute("Length")
		pending += if type(length) == "number" then length else 0
		local own: { BasePart } = {}
		for _, part in chunk:GetDescendants() do
			if CollectionService:HasTag(part, LevelTags.Checkpoint) and part:IsA("BasePart") then
				table.insert(own, part)
			end
		end
		table.sort(own, function(a, b)
			return (a:GetAttribute("Order") or 0) < (b:GetAttribute("Order") or 0)
		end)
		for _, part in own do
			info.checkpoints += 1
			part:SetAttribute("Order", info.checkpoints)
			info.legs[info.checkpoints] = pending / math.max(1, #own)
			info.heights[info.checkpoints] = part.Position.Y
		end
		if #own > 0 then
			pending = 0
		end

		info.length += if type(length) == "number" then length else 0
		local par = template:GetAttribute("ParTime")
		info.parTime += if type(par) == "number" then par else 0
		lowest = math.min(lowest, cursor.Position.Y)
		chunk.Parent = level

		-- Ausgang dieses Stücks ist der Ursprung des nächsten; dazwischen darf der Weg leicht
		-- abknicken (nie zu weit von der Grundrichtung weg, damit sich nichts überkreuzt)
		local exit = template:GetAttribute("Exit")
		cursor *= if typeof(exit) == "CFrame" then exit else CFrame.new(0, 0, -40)
		if index < #plan.Chunks - 1 then
			local turn = turns:NextInteger(-1, 1) * TURN
			if math.abs(heading + turn) > MAX_HEADING then
				turn = -turn
			end
			heading += turn
			cursor *= CFrame.Angles(0, math.rad(turn), 0)
		end
	end

	level:SetAttribute("Rift", true)
	level:SetAttribute("Tier", plan.Tier)
	level:SetAttribute("Seed", plan.Seed)
	level:SetAttribute("Daily", plan.Daily)
	level:SetAttribute("Theme", plan.Theme)
	level:SetAttribute("Modifiers", table.concat(plan.Modifiers, ","))
	level:SetAttribute("Look", theme.Look)
	level:SetAttribute("ParTime", info.parTime)
	level:SetAttribute("Checkpoints", info.checkpoints)
	level:SetAttribute("Guardian", plan.Guardian)
	level:SetAttribute("StrictCheckpoints", true)
	level:SetAttribute("VoidHeight", -VOID_BELOW)
	-- Wirkungen der Modifikatoren, die Client-Controller und andere Services lesen
	for _, key in { "Gravity", "Dark", "MeteorInterval", "ConstellationTime", "StardustFactor" } do
		level:SetAttribute(key, effects[key])
	end
	if theme.Sea then
		level:SetAttribute("Sea", theme.Sea)
		level:SetAttribute("SeaHeight", lowest - 54)
		level:SetAttribute("SeaColor", theme.SeaColor)
		level:SetAttribute("SeaBase", theme.SeaBase)
	end

	active = info
	return level
end

---------------------------------------------------------------------------
-- Zugang
---------------------------------------------------------------------------

local function allowed(_player: Player, data: any, id: string, withParty: boolean): boolean
	return (RiftRules.canPlay(data, id, os.time(), withParty))
end

-- Studio-Test: Riss aus Config.Places.StudioRift statt eines Story-Levels
local function studioId(): string?
	local studio = Places.StudioRift
	if not RunService:IsStudio() or not studio.Enabled then
		return nil
	end
	if studio.Daily then
		return RiftCore.formatDaily(RiftCore.day(os.time()))
	end
	return RiftCore.format(studio.Tier, studio.Seed)
end

-- "Nochmal": derselbe Tages-Riss bzw. ein neuer Riss derselben Stufe
local function again(id: string): string?
	local parsed = RiftCore.parse(id)
	if not parsed then
		return nil
	end
	if parsed.Daily then
		return RiftCore.formatDaily(RiftCore.day(os.time()))
	end
	return RiftCore.format(parsed.Tier, random:NextInteger(1, 2 ^ 31 - 1))
end

---------------------------------------------------------------------------
-- Lauf verfolgen
---------------------------------------------------------------------------

local function onRunStarted()
	local current = active
	local level = LevelService.getLevel()
	if not current or not level then
		return
	end
	table.clear(current.reached)
	current.startedAt = now()
	level:SetAttribute("VoidHeight", -VOID_BELOW)
end

local function onCheckpoint(_player: Player, order: number)
	local current = active
	local level = LevelService.getLevel()
	if not current or not level or current.reached[order] then
		return
	end
	current.reached[order] = now()
	-- der Abgrund wandert mit: wer fällt, ist schnell wieder im Spiel
	local height = current.heights[order]
	if height then
		level:SetAttribute("VoidHeight", height - VOID_BELOW)
	end
end

-- Ist der Lauf plausibel? Alle Checkpoints der Reihe nach, kein Abschnitt schneller als möglich.
local function validate(current: Active, finishedAt: number, lastOrder: number): (boolean, string?)
	-- (das letzte Stück endet am Ziel, nicht an einem Checkpoint)
	if lastOrder < current.checkpoints then
		return false, "Checkpoints"
	end
	local previous = current.startedAt
	for order = 1, current.checkpoints do
		local at = current.reached[order]
		if not at then
			return false, "Checkpoints"
		end
		if at - previous < RiftCore.minTime(current.legs[order] or 0) * 0.85 then
			return false, "Speed"
		end
		previous = at
	end
	if finishedAt - current.startedAt < RiftCore.minTime(current.length) then
		return false, "Speed"
	end
	return true, nil
end

---------------------------------------------------------------------------
-- Abschluss
---------------------------------------------------------------------------

type Context = {
	Id: string,
	Time: number,
	Coop: boolean,
	Checkpoint: number,
	Sessions: { [Player]: { stardust: number, deaths: number } },
}

local function finish(context: Context): { [Player]: { [string]: any } }
	local extras: { [Player]: { [string]: any } } = {}
	local current = active
	if not current then
		return extras
	end
	local plan = current.plan
	local tier = plan.Tier
	local finishedAt = now()
	local valid, reason = validate(current, finishedAt, context.Checkpoint)
	-- im Studio lässt sich mit Entwickler-Sprüngen testen: dort zählt jeder Lauf
	if RunService:IsStudio() then
		valid = true
	end

	local flawless = true
	local userIds = {}
	for player, session in context.Sessions do
		flawless = flawless and session.deaths == 0
		table.insert(userIds, player.UserId)
	end
	local party = #userIds >= 2
	local guardian = plan.Guardian and RiftGuardians.ById[plan.Guardian]
	local effects = RiftCore.effects(plan.Modifiers)
	local day = plan.Day or 0
	-- Event-Faktor auf den Sternenstaub der Belohnung (1 = kein Event)
	local stardustFactor = math.max(0, EventService.modifier("RiftStardust"))
	local dailyStardust = math.floor(Rifts.Daily.Stardust * stardustFactor + 0.5)

	for player, session in context.Sessions do
		local data = DataService.get(player)
		if not data then
			continue
		end
		local rifts = data.Rifts
		local tierKey = tostring(tier)
		local firstClear = not plan.Daily and (rifts.Cleared[tierKey] or 0) == 0
		local extra: { [string]: any } = {
			Tier = tier,
			Theme = plan.Theme,
			Modifiers = plan.Modifiers,
			Daily = plan.Daily,
			Guardian = plan.Guardian,
			Valid = valid,
			ParTime = current.parTime,
		}
		if not valid then
			AuditLog.write(
				player.UserId,
				"RiftRejected",
				{ Id = plan.Id, Time = context.Time, Reason = reason }
			)
			extras[player] = { Rift = extra }
			continue
		end

		local reward = RiftCore.reward(
			plan,
			{ Time = context.Time, ParTime = current.parTime, Flawless = flawless, FirstClear = firstClear },
			{ random:NextNumber(), random:NextNumber(), random:NextNumber() },
			guardian and guardian.Creature
		)
		if stardustFactor ~= 1 then
			reward.Stardust = math.floor(reward.Stardust * stardustFactor + 0.5)
		end
		-- Sternenregen: der unterwegs gesammelte Sternenstaub zählt mehr
		local rain = if type(effects.StardustFactor) == "number"
			then math.floor(session.stardust * (effects.StardustFactor - 1) + 0.5)
			else 0

		-- Tages-Riss: erste Teilnahme des Tages
		local dailyReward = false
		local newBest = false
		local unlocked: number? = nil
		local saved = DataService.update(player, function(current_: any)
			local own = current_.Rifts
			-- geschafft: dieser Seed lässt sich nicht noch einmal von außen betreten
			if own.Ticket == plan.Id then
				own.Ticket = nil
			end
			current_.Stardust += reward.Stardust + rain
			own.Splinters += reward.Splinters
			own.Runs += 1
			if flawless then
				own.Flawless += 1
			end
			if plan.Guardian then
				own.Guardians += 1
			end
			if plan.Daily then
				if own.Daily.Day ~= day then
					own.Daily = {
						Day = day,
						Time = nil,
						Party = nil,
						Rewarded = false,
						RankDay = own.Daily.RankDay or 0,
					}
				end
				if not own.Daily.Rewarded then
					own.Daily.Rewarded = true
					dailyReward = true
					current_.Stardust += dailyStardust
				end
				if own.Daily.Time == nil or context.Time < own.Daily.Time then
					own.Daily.Time = context.Time
					own.Daily.Party = party
					newBest = true
				end
			else
				own.Cleared[tierKey] = (own.Cleared[tierKey] or 0) + 1
				local best = own.Best[tierKey]
				if best == nil or context.Time < best then
					own.Best[tierKey] = context.Time
					newBest = true
				end
				if tier >= own.Unlocked and tier < Rifts.MaxTier then
					own.Unlocked = tier + 1
					unlocked = tier + 1
				end
			end
		end)

		for capsuleId, amount in reward.Capsules do
			CreatureService.grantCapsule(player, capsuleId, amount, "Rift:" .. tier)
		end
		if dailyReward then
			CreatureService.grantCapsule(player, Rifts.Daily.Capsule, 1, "RiftDaily")
		end
		local creature = reward.Creature
		if creature and not CreatureService.grant(player, creature, "Rift", plan.Id) then
			-- Inventar voll: stattdessen eine Kapsel des Themas
			creature = nil
			CreatureService.grantCapsule(player, Rifts.ThemeById[plan.Theme].Capsule, 1, "Rift:Guardian")
		end
		AuditLog.write(player.UserId, "Rift", {
			Id = plan.Id,
			Time = context.Time,
			Stardust = reward.Stardust + rain,
			Capsules = reward.Capsules,
			Splinters = reward.Splinters,
			Creature = creature,
			Daily = dailyReward,
		})
		-- Meldungen (nach dem Speichern): Wirtschaft, Aufgaben/Erfolge/Pass
		if saved then
			local earned = reward.Stardust + rain
			local daily = if dailyReward then dailyStardust else 0
			Analytics.economy(player, "Source", "Stardust", earned, data.Stardust - daily, "Rift", tierKey)
			Analytics.economy(player, "Source", "Stardust", daily, data.Stardust, "RiftDaily")
			Progress.report(player, "RiftDone", 1, tierKey)
			if flawless then
				Progress.report(player, "RiftFlawless")
			end
			if plan.Daily then
				Progress.report(player, "RiftDaily")
			end
			if plan.Guardian then
				Progress.report(player, "GuardianDown", 1, plan.Guardian)
			end
			Progress.report(player, "StardustEarned", earned + daily)
		end

		extra.Reward = {
			Stardust = reward.Stardust,
			Rain = rain,
			Capsules = reward.Capsules,
			Splinters = reward.Splinters,
			Creature = creature,
			Flawless = reward.Flawless,
			Fast = reward.Fast,
			FirstClear = reward.FirstClear,
			DailyStardust = if dailyReward then dailyStardust else nil,
			DailyCapsule = if dailyReward then Rifts.Daily.Capsule else nil,
		}
		extra.NewBest = newBest
		extra.UnlockedTier = unlocked
		local saved = DataService.get(player)
		extra.Best = if saved
			then (if plan.Daily then saved.Rifts.Daily.Time else saved.Rifts.Best[tierKey])
			else nil
		extras[player] = { Rift = extra, NewBest = newBest, BestTime = extra.Best }
	end

	-- Tages-Riss: beste Zeit ins Leaderboard (Solo und Party getrennt)
	if valid and plan.Daily and #userIds > 0 then
		local mode: RiftBoard.Mode = if party then "Party" else "Solo"
		local time = context.Time
		task.spawn(function()
			RiftBoard.submit(day, mode, userIds, time)
		end)
	end
	return extras
end

function RiftService.current(): RiftCore.Plan?
	return active and active.plan
end

function RiftService.start()
	LevelService.setSpecial({
		owns = RiftCore.isRift,
		build = function(id: string): Model?
			local level = build(id)
			if level then
				local plan = (active :: Active).plan
				if plan.Guardian then
					-- erst nach dem Laden (LevelService setzt das Model in die Welt)
					task.defer(function()
						if level.Parent then
							RiftService.GuardianReady:Fire(level, plan.Guardian :: string)
						end
					end)
				end
			else
				active = nil
			end
			return level
		end,
		allowed = allowed,
		finish = finish :: any,
		again = again,
		studio = studioId,
		-- Analytics: Pfad "Rift", Kennung = Stufe (der Tages-Riss für sich)
		track = function(id: string)
			local parsed = RiftCore.parse(id)
			if not parsed then
				return nil
			end
			return { Path = "Rift", Id = if parsed.Daily then "Daily" else tostring(parsed.Tier) }
		end,
	})
	LevelService.RunStarted:Connect(onRunStarted)
	LevelService.CheckpointReached:Connect(onCheckpoint)
end

return RiftService
