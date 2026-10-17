--!strict
-- Bosskampf gegen Kürbert (Server), Laternental H-5. Gleiches Muster wie Umbra
-- (BossService): der Server entscheidet, WAS wann passiert, und schickt jeden Angriff mit
-- Startzeit an alle Clients; jeder Client zeichnet ihn und prüft die eigene Figur. Alle
-- Werte stehen in Config.Boss.Kuerbert.
--
-- Die Arena baut der Baukasten (Kit:hollowBossArena): Anker mit Tag SF_Boss und Attribut
-- BossId = "Kuerbert". Der Zustand steht als Attribute am Anker: State, Phase, Hits, MaxHits,
-- Vulnerable, Pose, Target, Face, Weak (Mitte der Trefferstelle), WeakRadius, Shadowed
-- (Trefferstelle im Schatten: nur mit brennender Laterne).
-- Treffer meldet der Client (BossAction "Hit"); der Server prüft Fenster und Abstand.
-- Payloads tragen Boss = "Kuerbert" (der BossController für Umbra hört auf dasselbe Remote,
-- ignoriert sie aber ohne seinen Anker).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boss = require(Shared.Config.Boss)
local Net = require(Shared.Net)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Progress = require(SharedServer.Progress)

local HollowService = require(script.Parent.HollowService)
local LevelService = require(script.Parent.LevelService)
local SceneService = require(script.Parent.SceneService)

local Config = Boss.Kuerbert
local Tags = Config.Tags
local BOSS_ID = "Kuerbert"

type Hidden = { part: BasePart, transparency: number, collide: boolean }
type Group = { Hidden }
type Arena = {
	level: Model,
	anchor: BasePart,
	origin: CFrame,
	ring: Group,
	torches: { Instance },
	baseVoid: number,
}

local KuerbertService = {}

local arena: Arena? = nil
local state = "Idle" -- Idle | Intro | Fight | Done
local phase = 0
local hits = 0
local maxHits = 0
local vulnerable = false
local token = 0 -- läuft hoch, sobald die laufende Angriffsfolge abgebrochen wird
local bossPosition = Vector3.zero
local facing = Vector3.new(0, 0, 1) -- Blickrichtung (flach, Welt)
local weakCenter = Vector3.zero
local targetIndex = 0
local introDeadline = 0
local lastTaunt = 0
local lastHit: { [Player]: number } = {}
local introDone: { [Player]: boolean } = {}

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function now(): number
	return workspace:GetServerTimeNow()
end

local function world(offset: Vector3): Vector3
	return (arena :: Arena).origin:PointToWorldSpace(offset)
end

local function set(name: string, value: any)
	local a = arena
	if a then
		a.anchor:SetAttribute(name, value)
	end
end

local function broadcast(payload: { [string]: any })
	payload.Boss = BOSS_ID
	Net.event(Net.Events.Boss):FireAllClients(payload)
end

local function sleep(mine: number, seconds: number): boolean
	task.wait(seconds)
	return mine == token and state == "Fight"
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function pickTarget(): BasePart?
	local list = LevelService.alivePlayers()
	if #list == 0 then
		list = LevelService.players()
	end
	for _ = 1, #list do
		targetIndex = targetIndex % #list + 1
		local root = rootOf(list[targetIndex])
		if root then
			return root
		end
	end
	return nil
end

local function isCoop(): boolean
	return #LevelService.players() >= 2
end

local function coopCount(base: number, extra: number, limit: number): number
	local others = math.max(0, #LevelService.players() - 1)
	return math.min(limit, base + others * extra)
end

-- Kürbert an eine Stelle der Arena (offset), Blick auf face (Welt)
local function moveBoss(offset: Vector3, face: Vector3?, pose: string?)
	bossPosition = world(offset)
	set("Target", bossPosition)
	if face then
		local flat = Vector3.new(face.X - bossPosition.X, 0, face.Z - bossPosition.Z)
		if flat.Magnitude > 0.5 then
			facing = flat.Unit
		end
		set("Face", face)
	end
	if pose then
		set("Pose", pose)
	end
end

local function faceTarget(): BasePart?
	local target = pickTarget()
	if target then
		local flat = Vector3.new(target.Position.X - bossPosition.X, 0, target.Position.Z - bossPosition.Z)
		if flat.Magnitude > 0.5 then
			facing = flat.Unit
		end
		set("Face", target.Position)
	end
	return target
end

-- Trefferstelle relativ zu seinem Stand, gedreht nach seiner Blickrichtung
local function weakAt(kind: "Kneel" | "Head"): (Vector3, number)
	local def = Config.Weak[kind]
	local frame = CFrame.lookAt(bossPosition, bossPosition + facing)
	return frame:PointToWorldSpace(def.Offset), def.Radius
end

local function setVulnerable(value: boolean, kind: ("Kneel" | "Head")?, shadowed: boolean?)
	vulnerable = value
	if value and kind then
		local center, radius = weakAt(kind)
		weakCenter = center
		set("Weak", center)
		set("WeakRadius", radius)
		set("Shadowed", shadowed == true)
	end
	set("Vulnerable", value)
end

local function taunt(index: number?, force: boolean?)
	local clock = os.clock()
	if not force and clock - lastTaunt < Config.Witch.TauntGap then
		return
	end
	lastTaunt = clock
	local key = index or math.random(1, Config.Witch.Taunts)
	broadcast({ Type = "Taunt", Key = "grusella.boss." .. key })
end

---------------------------------------------------------------------------
-- Arena
---------------------------------------------------------------------------

local function collect(instance: Instance, into: Group)
	local function add(part: Instance)
		if part:IsA("BasePart") then
			table.insert(into, { part = part, transparency = part.Transparency, collide = part.CanCollide })
		end
	end
	add(instance)
	for _, descendant in instance:GetDescendants() do
		add(descendant)
	end
end

local function show(group: Group, visible: boolean)
	for _, entry in group do
		entry.part.Transparency = if visible then entry.transparency else 1
		entry.part.CanCollide = visible and entry.collide
	end
end

local function setTorches(lit: boolean)
	local a = arena
	if not a then
		return
	end
	for _, torch in a.torches do
		for _, descendant in torch:GetDescendants() do
			if descendant:IsA("Light") then
				descendant.Enabled = lit
			elseif descendant:IsA("BasePart") and descendant.Material == Enum.Material.Neon then
				descendant.Transparency = if lit then 0 else 1
			end
		end
	end
end

local function spawnFrame(index: number): CFrame
	local position = world(Config.Layout.Spawns[index]) + Vector3.new(0, 3.2, 0)
	local center = (arena :: Arena).origin.Position
	return CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
end

local function setCheckpoints(index: number)
	local frame = spawnFrame(index)
	for _, player in LevelService.players() do
		LevelService.setCheckpoint(player, frame)
	end
end

local function fightVoid(): number
	return (arena :: Arena).origin.Position.Y - Config.VoidDrop
end

---------------------------------------------------------------------------
-- Angriffe
---------------------------------------------------------------------------

-- Stampfen: Bein hoch (Boden glüht), dann Schockwelle von seinen Füßen
local function stomp(mine: number, telegraph: number): boolean
	set("Pose", "Stomp")
	broadcast({ Type = "Telegraph", Kind = "Stomp", Time = telegraph, Origin = bossPosition })
	if not sleep(mine, telegraph) then
		return false
	end
	broadcast({ Type = "Stomp", At = now(), Origin = bossPosition })
	return true
end

-- Rollende Kürbisse über Bahnen (from, to Welt), erst leuchten die Bahnen
local function roll(mine: number, lanes: { { Vector3 } }, telegraph: number, speed: number): boolean
	set("Pose", "Throw")
	broadcast({ Type = "Telegraph", Kind = "Roll", Time = telegraph, Lanes = lanes })
	if not sleep(mine, telegraph) then
		return false
	end
	broadcast({ Type = "Roll", At = now(), Lanes = lanes, Speed = speed, Radius = Config.Guard.RollRadius })
	return true
end

-- Bahnen fächerförmig auf das Ziel zu (Phase 1)
local function fanLanes(target: BasePart?): { { Vector3 } }
	local guard = Config.Guard
	local count = coopCount(guard.RollLanes, Config.Coop.ExtraRolls, Config.Coop.MaxRolls)
	local aim = facing
	if target then
		local flat = Vector3.new(target.Position.X - bossPosition.X, 0, target.Position.Z - bossPosition.Z)
		if flat.Magnitude > 1 then
			aim = flat.Unit
		end
	end
	local lanes = {}
	local floor = (arena :: Arena).origin.Position.Y + guard.RollRadius
	for index = 1, count do
		local angle = math.rad((index - (count + 1) / 2) * guard.RollSpread)
		local direction = CFrame.Angles(0, angle, 0):VectorToWorldSpace(aim)
		local from = Vector3.new(bossPosition.X, floor, bossPosition.Z) + direction * 5
		table.insert(lanes, { from, from + direction * guard.RollRange })
	end
	return lanes
end

-- Bahnen sternförmig von der Mitte nach außen (Phase 3), jede Welle etwas gedreht
local spinStep = 0
local function starLanes(): { { Vector3 } }
	local dark = Config.Dark
	spinStep += 1
	local lanes = {}
	local floor = (arena :: Arena).origin.Position.Y + Config.Guard.RollRadius
	local center = Vector3.new(bossPosition.X, floor, bossPosition.Z)
	local count = coopCount(dark.RollLanes, Config.Coop.ExtraRolls, dark.RollLanes + 2)
	for index = 1, count do
		local angle = (index / count + spinStep * 0.083) * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		table.insert(lanes, { center + direction * 5, center + direction * dark.RollRange })
	end
	return lanes
end

-- Kürbis werfen: der Landeplatz glüht, nach der Flugzeit schlägt er ein
local function throw(mine: number): boolean
	local tower = Config.Tower
	set("Pose", "Throw")
	local count = coopCount(1, Config.Coop.ExtraThrows, Config.Coop.MaxThrows)
	local from = bossPosition + Vector3.new(0, 16, 0)
	local impact = now() + tower.ThrowTelegraph
	for _ = 1, count do
		local target = pickTarget()
		if target then
			-- der Landeplatz ist dort, wo das Ziel jetzt steht (weglaufen hilft)
			local spot = target.Position - Vector3.new(0, 3, 0)
			broadcast({ Type = "Throw", From = from, To = spot, At = impact, Radius = tower.ThrowRadius })
		end
	end
	return sleep(mine, tower.ThrowTelegraph + tower.ThrowGap)
end

---------------------------------------------------------------------------
-- Phasen
---------------------------------------------------------------------------

local startPhase: (number) -> ()
local defeat: () -> ()

local function hitsFor(index: number): number
	local extra = math.max(0, #LevelService.players() - 1) * Config.CoopExtraHits
	return Config.Phases[index].Hits + extra
end

local function setHits(value: number)
	hits = value
	set("Hits", hits)
	set("MaxHits", maxHits)
end

-- Verwundbar warten (kniend oder mit offenem Deckel), bis getroffen oder die Zeit um ist
local function window(mine: number, kind: "Kneel" | "Head", seconds: number, shadowed: boolean): boolean
	set("Pose", "Dizzy")
	faceTarget()
	setVulnerable(true, kind, shadowed)
	broadcast({ Type = if kind == "Head" then "Lid" else "Kneel", Time = seconds, Shadowed = shadowed })
	local untilTime = now() + seconds
	while now() < untilTime and vulnerable do
		if not sleep(mine, 0.1) then
			return false
		end
	end
	if mine ~= token then
		return false -- getroffen: onHit macht weiter
	end
	setVulnerable(false)
	set("Pose", "Roar")
	broadcast({ Type = "Recover" })
	return sleep(mine, 1.2)
end

-- Phase 1: Stampfen, Kürbisse rollen, dann kniet er (Kern im Schatten: Laterne!)
local function guardLoop(mine: number, fresh: boolean)
	local guard = Config.Guard
	if not sleep(mine, if fresh then guard.StartDelay else 0.4) then
		return
	end
	while mine == token do
		for _ = 1, guard.Stomps do
			faceTarget()
			if not stomp(mine, guard.StompTelegraph) or not sleep(mine, guard.StompGap) then
				return
			end
		end
		set("Pose", "Idle")
		if not sleep(mine, guard.Rest) then
			return
		end
		for _ = 1, guard.Rolls do
			local target = faceTarget()
			if not roll(mine, fanLanes(target), guard.RollTelegraph, guard.RollSpeed) then
				return
			end
			if not sleep(mine, guard.RollGap) then
				return
			end
		end
		taunt()
		if not window(mine, "Kneel", guard.KneelTime, true) then
			return
		end
	end
end

-- Phase 2: in der Mitte; Würfe und ein Stampfer, dann öffnet er den Deckel
local function towerLoop(mine: number, fresh: boolean)
	local tower = Config.Tower
	if fresh then
		moveBoss(tower.Stand, world(Vector3.new(0, 0, 30)), "Roar")
		HollowService.setBell(Config.BellGroup, "Orange", true)
		if not sleep(mine, 2.5) then
			return
		end
	end
	while mine == token do
		for _ = 1, tower.Throws do
			faceTarget()
			if not throw(mine) then
				return
			end
		end
		for _ = 1, tower.Stomps do
			if not stomp(mine, Config.Guard.StompTelegraph) or not sleep(mine, Config.Guard.StompGap) then
				return
			end
		end
		taunt()
		if not window(mine, "Head", tower.LidTime, false) then
			return
		end
		if not sleep(mine, tower.Rest) then
			return
		end
	end
end

-- Phase 3: dunkel, der Ring bricht weg (Geisterglas), Kürbisse rollen sternförmig
local function darkLoop(mine: number, fresh: boolean)
	local dark = Config.Dark
	local a = arena :: Arena
	if fresh then
		moveBoss(dark.Stand, world(Vector3.new(0, 0, 30)), "Roar")
		broadcast({ Type = "Break", Time = dark.BreakWarning })
		if not sleep(mine, dark.BreakWarning) then
			return
		end
		show(a.ring, false)
		setTorches(false)
		broadcast({ Type = "Broken" })
		taunt(nil, true)
		if not sleep(mine, 1.5) then
			return
		end
	end
	while mine == token do
		for _ = 1, dark.Rolls do
			if not roll(mine, starLanes(), dark.RollTelegraph, dark.RollSpeed) then
				return
			end
			if not sleep(mine, dark.RollGap) then
				return
			end
		end
		for _ = 1, dark.Stomps do
			faceTarget()
			if not stomp(mine, Config.Guard.StompTelegraph) or not sleep(mine, Config.Guard.StompGap) then
				return
			end
		end
		taunt()
		if not window(mine, "Kneel", dark.KneelTime, true) then
			return
		end
		if not sleep(mine, dark.Rest) then
			return
		end
	end
end

-- Angriffsfolge der aktuellen Phase (neu) beginnen; fresh = mit dem Auftakt der Phase
local function resume(fresh: boolean)
	token += 1
	local mine = token
	setVulnerable(false)
	if phase == 1 then
		task.spawn(guardLoop, mine, fresh)
	elseif phase == 2 then
		task.spawn(towerLoop, mine, fresh)
	else
		task.spawn(darkLoop, mine, fresh)
	end
end

function startPhase(index: number)
	phase = index
	maxHits = hitsFor(index)
	setHits(maxHits)
	set("Phase", index)
	setCheckpoints(index)
	broadcast({ Type = "Phase", Phase = index })
	taunt(index, true)
	if index == 1 then
		local a = arena
		if a then
			a.level:SetAttribute("VoidHeight", fightVoid())
		end
		moveBoss(Config.Guard.Stand, world(Vector3.new(0, 0, 30)), "Roar")
	end
	resume(true)
end

local function onHit(player: Player, position: unknown)
	local a = arena
	if not a or state ~= "Fight" or not vulnerable then
		return
	end
	local root = rootOf(player)
	if not root or LevelService.isBubbled(player) then
		return
	end
	local clock = os.clock()
	if clock - (lastHit[player] or 0) < 0.6 then
		return
	end
	-- großzügig (Netz-Verzug): die Figur muss bei der Trefferstelle sein
	local radius = a.anchor:GetAttribute("WeakRadius")
	local reach = (if type(radius) == "number" then radius else 4) + 9
	if (root.Position - weakCenter).Magnitude > reach then
		return
	end
	if typeof(position) == "Vector3" and (position - weakCenter).Magnitude > reach then
		return
	end
	lastHit[player] = clock
	setVulnerable(false)
	setHits(hits - 1)
	set("Pose", "Hurt")
	broadcast({ Type = "Hit", Hits = hits, By = player.UserId, Position = weakCenter })
	token += 1
	local mine = token
	if hits > 0 then
		-- kurz durchschütteln, dann geht die Phase weiter
		task.delay(Config.Guard.HurtTime, function()
			if mine == token and state == "Fight" then
				resume(false)
			end
		end)
		return
	end
	if phase >= #Config.Phases then
		defeat()
	else
		task.delay(Config.Guard.HurtTime, function()
			if mine == token and state == "Fight" then
				startPhase(phase + 1)
			end
		end)
	end
end

function defeat()
	token += 1
	state = "Done"
	set("State", state)
	set("Pose", "Calm")
	setVulnerable(false)
	local a = arena
	if a then
		a.level:SetAttribute("VoidHeight", a.baseVoid)
	end
	broadcast({ Type = "Defeated", Position = bossPosition })
	taunt(Config.Witch.Taunts + 1, true) -- (letzter Satz: sie ist traurig, nicht böse)
	local reward = Config.Reward
	for _, player in LevelService.players() do
		LevelService.award(player, reward.Stardust, reward.Shard)
	end
	task.delay(Config.DefeatDelay, function()
		if state ~= "Done" then
			return
		end
		local winners = LevelService.players()
		for _, player in winners do
			LevelService.complete(player)
		end
		for _, player in winners do
			Progress.report(player, "BossDown")
			-- Titel "Held des Laternentals" (einmal; Rewards prüft doppelte selbst)
			pcall(function()
				local Rewards = require(SharedServer.Rewards) :: any
				Rewards.grant(player, { Kind = "Title", Id = reward.Title }, "Boss:" .. BOSS_ID)
			end)
		end
	end)
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function reset()
	token += 1
	state = "Idle"
	phase = 0
	local a = arena
	if not a then
		return
	end
	show(a.ring, true)
	setTorches(true)
	setVulnerable(false)
	a.level:SetAttribute("VoidHeight", a.baseVoid)
	-- (nach dem Laden erst, wenn auch der HollowService das Level kennt)
	task.defer(HollowService.setBell, Config.BellGroup, "Orange", false)
	set("State", state)
	set("Phase", 0)
	maxHits = hitsFor(1)
	setHits(maxHits)
	moveBoss(Config.Guard.Stand, world(Vector3.new(0, 0, 30)), "Sleep")
	broadcast({ Type = "Reset" })
end

local function beginFight()
	if state ~= "Intro" then
		return
	end
	state = "Fight"
	set("State", state)
	startPhase(1)
end

local function beginIntro()
	state = "Intro"
	set("State", state)
	introDeadline = os.clock() + Config.IntroTimeout
	setCheckpoints(1)
	table.clear(introDone)
	broadcast({ Type = "Intro", Play = SceneService.open(Config.IntroCutscene, LevelService.players()) })
end

local function onLevelLoaded(level: Model)
	arena = nil
	state = "Idle"
	token += 1
	local anchor: BasePart? = nil
	for _, instance in level:GetDescendants() do
		if instance:IsA("BasePart") and CollectionService:HasTag(instance, Tags.Anchor) then
			anchor = instance
			break
		end
	end
	if not anchor or Boss.idFor(level:GetAttribute("LevelId"), anchor) ~= BOSS_ID then
		return
	end
	local ring: Group = {}
	local torches: { Instance } = {}
	for _, instance in level:GetDescendants() do
		if CollectionService:HasTag(instance, Tags.Ring) then
			collect(instance, ring)
		elseif CollectionService:HasTag(instance, Tags.Torch) then
			table.insert(torches, instance)
		end
	end
	local void = level:GetAttribute("VoidHeight")
	arena = {
		level = level,
		anchor = anchor,
		origin = CFrame.new(anchor.Position) * anchor.CFrame.Rotation,
		ring = ring,
		torches = torches,
		baseVoid = if type(void) == "number" then void else -80,
	}
	reset()
end

local function step()
	local a = arena
	if not a or not a.level.Parent then
		return
	end
	if state == "Idle" then
		for _, player in LevelService.players() do
			local root = rootOf(player)
			if root then
				local localPosition = a.origin:PointToObjectSpace(root.Position)
				local flat = Vector3.new(localPosition.X, 0, localPosition.Z).Magnitude
				if flat < Config.TriggerRadius and math.abs(localPosition.Y) < 14 then
					beginIntro()
					break
				end
			end
		end
	elseif state == "Intro" then
		if os.clock() > introDeadline then
			beginFight()
		end
	end
end

function KuerbertService.start()
	-- Studio: Test-Abkürzungen über das Workspace-Attribut SF_BossDebug ("Phase:2" | "Phase:3" |
	-- "Win"), z. B. aus der Befehlszeile – im Kampf springt der Boss sofort dorthin
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("SF_BossDebug"):Connect(function()
			local text = workspace:GetAttribute("SF_BossDebug")
			if type(text) ~= "string" or text == "" then
				return
			end
			workspace:SetAttribute("SF_BossDebug", nil)
			if not arena or state ~= "Fight" then
				warn("[Kuerbert] SF_BossDebug geht nur im Kampf")
				return
			end
			token += 1
			local index = tonumber(string.match(text, "^Phase:(%d)$"))
			if text == "Win" then
				defeat()
			elseif index and Config.Phases[index] then
				startPhase(index)
			end
		end)
	end
	LevelService.LevelLoaded:Connect(onLevelLoaded)
	-- Neustart des Levels (allein oder durch den Leiter für alle): der Kampf beginnt von vorn.
	-- RunStarted kommt nie für jemanden, der zu einem laufenden Lauf dazukommt.
	LevelService.RunStarted:Connect(function()
		if arena and state ~= "Idle" then
			reset()
		end
	end)
	LevelService.Died:Connect(function()
		if state ~= "Fight" then
			return
		end
		local heal = Config.HealOnDeath
		if isCoop() then
			heal = if #LevelService.alivePlayers() == 0 then Config.Coop.HealOnWipe else 0
		end
		if heal > 0 and hits < maxHits then
			setHits(math.min(maxHits, hits + heal))
			broadcast({ Type = "Heal", Hits = hits })
		end
		taunt()
	end)
	Net.on(Net.Events.BossAction, function(player, action, payload)
		if not arena then
			return
		end
		if action == "IntroDone" and state == "Intro" then
			introDone[player] = true
			for _, other in LevelService.players() do
				if not introDone[other] then
					return
				end
			end
			beginFight()
		elseif action == "Hit" then
			onHit(player, payload)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastHit[player] = nil
		introDone[player] = nil
		task.defer(function()
			if #LevelService.players() == 0 and arena and state ~= "Idle" then
				reset()
			end
		end)
	end)
	RunService.Heartbeat:Connect(step)
end

return KuerbertService
