--!strict
-- Bosskampf (Server). Steuert Umbra als Zustandsmaschine: Phasen, Angriffsfolgen,
-- Trefferfenster, Wiedereinstieg. Alle Werte stehen in Config.Boss.
--
-- Aufteilung: Der Server entscheidet, WAS wann passiert, und schickt jeden Angriff
-- mit seiner Startzeit (Server-Zeit) an alle Clients. Jeder Client zeichnet den
-- Angriff und prüft für die eigene Figur, ob er trifft (wie bei den Hindernissen) –
-- so sehen im Koop alle dasselbe und die Treffer fühlen sich direkt an.
-- Schattenkugeln fliegen auf dem Server (Schild und Zurückwerfen müssen stimmen).
--
-- Die Arena kommt aus dem Level (Baukasten: Kit:bossArena). Der Zustand steht als
-- Attribute am Anker-Teil (Tag SF_Boss): State, Phase, Hits, MaxHits, Vulnerable,
-- Pose, Target, Face, Scale, Darkness – daraus zeichnet der Client Figur und Leiste.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boss = require(Shared.Config.Boss)
local Net = require(Shared.Net)

local Progress = require(game:GetService("ServerScriptService"):WaitForChild("Shared").Progress)

local ConstellationService = require(script.Parent.ConstellationService)
local LevelService = require(script.Parent.LevelService)
local SceneService = require(script.Parent.SceneService)

local Config = Boss.Umbra
local Tags = Config.Tags

type Hidden = { part: BasePart, transparency: number, collide: boolean }
type Group = { Hidden }

type Arena = {
	level: Model,
	anchor: BasePart,
	origin: CFrame,
	floor: Group,
	shards: { [string]: Group },
	climb: { Instance },
	climbParent: Instance?,
	torches: { Instance },
	weak: BasePart,
	baseVoid: number,
}

type Orb = {
	part: BasePart,
	direction: Vector3,
	speed: number,
	travelled: number,
	range: number,
	reflected: boolean,
}

local BossService = {}

local arena: Arena? = nil
local state = "Idle" -- Idle | Intro | Fight | Done
local phase = 0
local hits = 0
local maxHits = 0
local vulnerable = false
local staggered = false
local token = 0 -- läuft hoch, sobald die aktuelle Angriffsfolge abgebrochen wird
local bossPosition = Vector3.zero -- Welt
local orbs: { Orb } = {}
local orbFolder: Folder? = nil
local targetIndex = 0
local landSide = "N"
local darknessStart: number? = nil -- Server-Zeit, ab der die Dunkelheit steigt
local darknessSent = 0 -- wann ihre Höhe zuletzt an die Clients ging (os.clock)
local DARKNESS_INTERVAL = 0.1
local introDeadline = 0

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function now(): number
	return workspace:GetServerTimeNow()
end

local function world(offset: Vector3): Vector3
	local a = arena :: Arena
	return a.origin:PointToWorldSpace(offset)
end

local function set(name: string, value: any)
	local a = arena
	if a then
		a.anchor:SetAttribute(name, value)
	end
end

local function broadcast(payload: { [string]: any })
	Net.event(Net.Events.Boss):FireAllClients(payload)
end

-- Unterbrechbares Warten: false, wenn die Angriffsfolge inzwischen abgebrochen wurde
local function sleep(mine: number, seconds: number): boolean
	task.wait(seconds)
	return mine == token and state == "Fight"
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Ziel reihum unter allen, die gerade kämpfen (im Koop bekommt jeder Angriffe ab)
local function pickTarget(): BasePart?
	local list = LevelService.alivePlayers()
	if #list == 0 then
		list = LevelService.players()
	end
	if #list == 0 then
		return nil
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

local function moveBoss(offset: Vector3, face: Vector3?, pose: string?)
	bossPosition = world(offset)
	set("Target", bossPosition)
	if face then
		set("Face", face)
	end
	if pose then
		set("Pose", pose)
	end
end

local function facePlayers()
	local target = pickTarget()
	if target then
		set("Face", target.Position)
	end
end

local function setVulnerable(value: boolean, center: Vector3?, radius: number?)
	vulnerable = value
	local a = arena
	if not a then
		return
	end
	a.weak.CanQuery = value
	if center then
		a.weak.Size = Vector3.one * (radius or Config.WeakRadius) * 2
		a.weak.Position = center
	end
	set("Vulnerable", value)
end

local function weakCenter(): Vector3
	return bossPosition + Vector3.new(0, Config.WeakHeight, 0)
end

---------------------------------------------------------------------------
-- Arena: Teile ein- und ausblenden
---------------------------------------------------------------------------

local function collect(instance: Instance): Group
	local group: Group = {}
	local function add(part: Instance)
		if part:IsA("BasePart") then
			table.insert(group, { part = part, transparency = part.Transparency, collide = part.CanCollide })
		end
	end
	add(instance)
	for _, descendant in instance:GetDescendants() do
		add(descendant)
	end
	return group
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

local function setClimb(present: boolean)
	local a = arena
	if not a then
		return
	end
	for _, piece in a.climb do
		piece.Parent = if present then a.climbParent else nil
	end
	-- der Client zählt die Teile des Levels, um zu wissen, wann es vollständig ist
	a.level:SetAttribute("DescendantCount", #a.level:GetDescendants())
end

local function spawnFrame(index: number): CFrame
	local position = world(Config.Layout.Spawns[index]) + Vector3.new(0, 3.2, 0)
	return CFrame.lookAt(position, position + (arena :: Arena).origin.LookVector)
end

-- Im Kampf endet ein Sturz kurz unter der Arena (nicht erst am Fuß des Turms)
local function fightVoid(): number
	local a = arena :: Arena
	return a.origin.Position.Y - Config.VoidDrop
end

local function setCheckpoints(index: number)
	local frame = spawnFrame(index)
	for _, player in LevelService.players() do
		LevelService.setCheckpoint(player, frame)
	end
end

---------------------------------------------------------------------------
-- Schattenkugeln (fliegen auf dem Server)
---------------------------------------------------------------------------

local function folder(): Folder
	local existing = orbFolder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "BossOrbs"
	created.Parent = workspace
	orbFolder = created
	return created
end

local function clearOrbs()
	for _, orb in orbs do
		orb.part:Destroy()
	end
	table.clear(orbs)
end

local function throwOrb(from: Vector3, at: Vector3, speed: number, range: number)
	local part = Instance.new("Part")
	part.Name = "BossOrb"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * Config.Guard.OrbRadius * 2
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Config.Colors.Shadow
	part.Position = from
	local light = Instance.new("PointLight")
	light.Color = Config.Colors.Glow
	light.Brightness = 2
	light.Range = 12
	light.Parent = part
	part.Parent = folder()
	table.insert(orbs, {
		part = part,
		direction = (at - from).Unit,
		speed = speed,
		travelled = 0,
		range = range,
		reflected = false,
	})
end

local onReflectedHit: () -> ()

local function updateOrbs(dt: number)
	for index = #orbs, 1, -1 do
		local orb = orbs[index]
		local from = orb.part.Position
		local step = orb.direction * orb.speed * dt
		local to = from + step
		orb.travelled += step.Magnitude
		local remove = orb.travelled > orb.range

		if orb.reflected then
			-- zurück zu Umbra: trifft sie ihn, taumelt er
			if
				(to - (bossPosition + Vector3.new(0, Config.WeakHeight, 0))).Magnitude
				< 6 * math.max(1, phase - 1)
			then
				-- der Treffer räumt alle Kugeln ab (clearOrbs): Schleife danach beenden
				orb.part:Destroy()
				table.remove(orbs, index)
				onReflectedHit()
				return
			end
		elseif ConstellationService.isShielded(to) then
			orb.reflected = true
			orb.direction = (bossPosition + Vector3.new(0, Config.WeakHeight, 0) - to).Unit
			orb.speed = Config.Guard.ReflectSpeed
			orb.travelled = 0
			orb.range = 400
			orb.part.Color = Config.Colors.Lantern
			broadcast({ Type = "Reflect", Position = to })
		else
			for _, player in LevelService.players() do
				local root = rootOf(player)
				if
					root
					and (root.Position - to).Magnitude < Config.Guard.OrbRadius + Config.Guard.OrbHitSlack
					and not ConstellationService.isShielded(root.Position)
				then
					LevelService.kill(player, "Boss")
					remove = true
				end
			end
		end

		if remove then
			orb.part:Destroy()
			table.remove(orbs, index)
		else
			orb.part.Position = to
		end
	end
end

---------------------------------------------------------------------------
-- Phasen
---------------------------------------------------------------------------

local startPhase: (number) -> ()
local defeat: () -> ()

-- Treffer einer Phase: im Koop ein paar mehr (abgerundet, gedeckelt), nie in SoloHits-Phasen
local function hitsFor(index: number): number
	local def = Config.Phases[index]
	if def.SoloHits then
		return def.Hits
	end
	local others = math.max(0, #LevelService.players() - 1)
	local extra = math.min(Config.CoopMaxExtraHits, math.floor(others * Config.CoopExtraHits))
	return def.Hits + extra
end

local function setHits(value: number)
	hits = value
	set("Hits", hits)
	set("MaxHits", maxHits)
end

-- 1 allein; im Koop je weiterem Spieler um extra mehr (höchstens limit)
local function coopCount(extra: number, limit: number?): number
	local others = math.max(0, #LevelService.players() - 1)
	local total = 1 + others * extra
	return if limit then math.min(limit, total) else total
end

local function isCoop(): boolean
	return #LevelService.players() >= 2
end

-- Phase 1: Schwerthiebe, dann Schattenkugeln. Eine zurückgeworfene Kugel lässt ihn taumeln.
local function guardLoop(mine: number)
	local guard = Config.Guard
	if not sleep(mine, guard.StartDelay) then
		return
	end
	while mine == token do
		for _ = 1, guard.Slams do
			facePlayers()
			set("Pose", "Windup")
			broadcast({ Type = "Telegraph", Kind = "Slam", Time = guard.SlamTelegraph })
			if not sleep(mine, guard.SlamTelegraph) then
				return
			end
			set("Pose", "Slam")
			broadcast({ Type = "Slam", At = now(), Origin = bossPosition })
			if not sleep(mine, guard.SlamGap) then
				return
			end
		end
		set("Pose", "Guard")
		if not sleep(mine, guard.Rest) then
			return
		end
		for _ = 1, guard.Throws do
			local target = pickTarget()
			if target then
				set("Face", target.Position)
			end
			set("Pose", "Charge")
			broadcast({ Type = "Telegraph", Kind = "Throw", Time = guard.ThrowTelegraph })
			if not sleep(mine, guard.ThrowTelegraph) then
				return
			end
			set("Pose", "Throw")
			-- im Koop fliegen mehrere Kugeln zugleich, jede auf einen anderen Spieler
			for _ = 1, coopCount(Config.Coop.ExtraThrows, Config.Coop.MaxThrows) do
				local aim = pickTarget() or target
				if aim then
					local from = bossPosition + Vector3.new(0, 9, 0) + (aim.Position - bossPosition).Unit * 3
					throwOrb(from, aim.Position, guard.OrbSpeed, guard.OrbRange)
					broadcast({ Type = "Throw", Position = from })
				end
			end
			if not sleep(mine, guard.ThrowGap) then
				return
			end
		end
		set("Pose", "Guard")
		if not sleep(mine, guard.Rest) then
			return
		end
	end
end

-- Phase 2: er fliegt, fegt Schattenwellen über eine Bahn und landet dann erschöpft
local function darkLoop(mine: number)
	local dark = Config.Dark
	local layout = Config.Layout
	-- Boden bebt, die sicheren Stücke leuchten – dann fällt er
	moveBoss(Vector3.new(0, dark.FlyHeight, -dark.FlyDistance), world(Vector3.zero), "Roar")
	broadcast({ Type = "Break", Time = dark.BreakWarning })
	if not sleep(mine, dark.BreakWarning) then
		return
	end
	local a = arena :: Arena
	show(a.floor, false)
	for _, group in a.shards do
		show(group, true)
	end
	setTorches(false)
	broadcast({ Type = "Broken" })
	if not sleep(mine, 1.5) then
		return
	end

	while mine == token do
		for _ = 1, dark.Waves do
			-- die Bahn geht durch das Stück, auf dem das Ziel steht
			local target = pickTarget()
			local axis = "NS"
			if target then
				local localPosition = a.origin:PointToObjectSpace(target.Position)
				axis = if math.abs(localPosition.X) > math.abs(localPosition.Z) then "WE" else "NS"
			end
			local half = dark.WaveLength / 2
			local from: Vector3, to: Vector3
			if axis == "NS" then
				from, to = Vector3.new(0, 0, -half), Vector3.new(0, 0, half)
			else
				from, to = Vector3.new(-half, 0, 0), Vector3.new(half, 0, 0)
			end
			moveBoss(from + Vector3.new(0, dark.FlyHeight, 0), world(to), "Sweep")
			if isCoop() and Config.Coop.ChaseOpen then
				-- Koop: während er einen jagt, steht die Laterne offen – die anderen schießen
				setVulnerable(true, weakCenter(), Config.Coop.ChaseWeakRadius)
			end
			broadcast({
				Type = "Telegraph",
				Kind = "Wave",
				Time = dark.WaveTelegraph,
				From = world(from),
				To = world(to),
			})
			if not sleep(mine, dark.WaveTelegraph) then
				return
			end
			set("Pose", "Slam")
			broadcast({ Type = "Wave", At = now(), From = world(from), To = world(to) })
			if isCoop() and Config.Coop.CrossWave then
				-- Koop: eine zweite Welle quer dazu, kurz danach (auseinander bleiben!)
				local crossFrom, crossTo = Vector3.new(from.Z, 0, from.X), Vector3.new(to.Z, 0, to.X)
				broadcast({
					Type = "Telegraph",
					Kind = "Wave",
					Time = Config.Coop.CrossWaveDelay,
					From = world(crossFrom),
					To = world(crossTo),
				})
				if not sleep(mine, Config.Coop.CrossWaveDelay) then
					return
				end
				broadcast({ Type = "Wave", At = now(), From = world(crossFrom), To = world(crossTo) })
			end
			if not sleep(mine, dark.WaveGap) then
				return
			end
		end
		-- Landung: abwechselnd Norden und Süden, Laterne offen
		local side = landSide
		landSide = if landSide == "N" then "S" else "N"
		local perch = layout.Perches[side]
		moveBoss(perch, world(Vector3.zero), "Stagger")
		if not sleep(mine, dark.LandDelay) then
			return
		end
		staggered = true
		setVulnerable(true, weakCenter(), Config.WeakRadius)
		broadcast({ Type = "Landed", Side = side, Time = dark.LandTime })
		local untilTime = now() + dark.LandTime
		while now() < untilTime and staggered do
			if not sleep(mine, 0.1) then
				return
			end
		end
		staggered = false
		setVulnerable(false)
		moveBoss(Vector3.new(0, dark.FlyHeight, -dark.FlyDistance), world(Vector3.zero), "Roar")
		if not sleep(mine, dark.Rest + dark.HurtTime) then
			return
		end
	end
end

-- Dunkelheit: steigt ab darknessStart (eine zurückgeworfene Kugel verschiebt den Beginn)
local function darknessHeight(): number?
	local start = darknessStart
	local a = arena
	if not start or not a then
		return nil
	end
	local eater = Config.Eater
	local elapsed = math.max(0, now() - start)
	-- (steigt nie bis zur Spitze: oben zählt nur noch der Schuss)
	return a.origin.Position.Y
		+ math.min(eater.DarknessMax, eater.DarknessStart + elapsed * eater.DarknessSpeed)
end

local function resetDarkness()
	darknessStart = now() + Config.Eater.ClimbDelay
	darknessSent = 0 -- den neuen Stand sofort melden
end

-- Phase 3: die Brust ist offen (ein Trefferfenster ohne Ende)
local function openChest()
	staggered = true
	setVulnerable(true, world(Config.Eater.WeakOffset), Config.Eater.WeakRadius)
end

-- Phase 3: riesig im Norden. Plattform-Hiebe und Kugelsalven, während die Dunkelheit steigt.
local function eaterLoop(mine: number)
	local eater = Config.Eater
	local a = arena :: Arena
	set("Scale", eater.Scale)
	moveBoss(eater.Stand, world(Vector3.zero), "Roar")
	setClimb(true)
	broadcast({ Type = "Collapse", Time = eater.CollapseWarning })
	if not sleep(mine, eater.CollapseWarning) then
		return
	end
	for name, group in a.shards do
		if name ~= "N" then
			show(group, false)
		end
	end
	broadcast({ Type = "Collapsed" })
	resetDarkness()
	-- die Brust ist von Anfang an offen: der letzte Pfeil entscheidet
	openChest()

	local volley = false
	while mine == token do
		if not sleep(mine, eater.AttackGap) then
			return
		end
		local target = pickTarget()
		if target then
			set("Face", target.Position)
			if volley then
				set("Pose", "Charge")
				broadcast({ Type = "Telegraph", Kind = "Volley", Time = eater.VolleyTelegraph })
				if not sleep(mine, eater.VolleyTelegraph) then
					return
				end
				set("Pose", "Throw")
				-- im Koop ein paar Kugeln mehr (höchstens Coop.MaxVolleyOrbs)
				local extra = coopCount(Config.Coop.ExtraVolleyOrbs) - 1
				local count =
					math.max(eater.VolleyOrbs, math.min(Config.Coop.MaxVolleyOrbs, eater.VolleyOrbs + extra))
				for _ = 1, count do
					local aim = target.Parent and target or pickTarget()
					if aim then
						local from = world(eater.WeakOffset) + Vector3.new(0, 4, 12)
						throwOrb(from, aim.Position, eater.OrbSpeed, eater.OrbRange)
						broadcast({ Type = "Throw", Position = from })
					end
					if not sleep(mine, eater.VolleyGap) then
						return
					end
				end
			else
				set("Pose", "Windup")
				broadcast({
					Type = "Telegraph",
					Kind = "Platform",
					Time = eater.SlamTelegraph,
					Position = target.Position,
				})
				if not sleep(mine, eater.SlamTelegraph) then
					return
				end
				set("Pose", "Slam")
				broadcast({ Type = "PlatformSlam", At = now(), Position = target.Position })
			end
			volley = not volley
		end
	end
end

function startPhase(index: number)
	token += 1
	local mine = token
	phase = index
	staggered = false
	setVulnerable(false)
	clearOrbs()
	maxHits = hitsFor(index)
	setHits(maxHits)
	set("Phase", index)
	setCheckpoints(index)
	broadcast({ Type = "Phase", Phase = index })
	if index == 1 then
		set("Scale", 1)
		local a = arena
		if a then
			a.level:SetAttribute("VoidHeight", fightVoid())
		end
		moveBoss(Config.Guard.Stand, world(Vector3.zero), "Guard")
		task.spawn(guardLoop, mine)
	elseif index == 2 then
		task.spawn(darkLoop, mine)
	else
		task.spawn(eaterLoop, mine)
	end
end

-- Kugel kam zurück: in Phase 1 taumelt er, in Phase 3 stockt die Dunkelheit
function onReflectedHit()
	if state ~= "Fight" then
		return
	end
	if phase == 1 and not staggered then
		token += 1
		local mine = token
		staggered = true
		clearOrbs()
		set("Pose", "Stagger")
		setVulnerable(true, weakCenter(), Config.WeakRadius)
		broadcast({ Type = "Staggered", Time = Config.Guard.StaggerTime })
		task.spawn(function()
			local untilTime = now() + Config.Guard.StaggerTime
			while now() < untilTime and staggered do
				if not sleep(mine, 0.1) then
					return
				end
			end
			-- kein Treffer (oder Treffer verarbeitet): weiter mit der Angriffsfolge
			staggered = false
			setVulnerable(false)
			set("Pose", "Roar")
			broadcast({ Type = "Recover" })
			if sleep(mine, Config.Guard.HurtTime) then
				set("Pose", "Guard")
				guardLoop(mine)
			end
		end)
	elseif phase == 3 then
		if darknessStart then
			darknessStart += Config.Eater.FlinchTime
		end
		broadcast({ Type = "Flinch", Time = Config.Eater.FlinchTime })
	end
end

local function onArrowHit(instance: Instance, player: Player)
	local a = arena
	if not a or instance ~= a.weak or state ~= "Fight" or not vulnerable then
		return
	end
	setVulnerable(false)
	staggered = false -- beendet das Trefferfenster der laufenden Folge
	setHits(hits - 1)
	broadcast({ Type = "Hit", Hits = hits, By = player.UserId })
	if hits <= 0 and phase >= #Config.Phases and isCoop() then
		-- der letzte Schuss gehört allen: Sternenlicht von jedem Spieler trifft Umbras Inneres
		local from = {}
		for _, other in LevelService.players() do
			local root = rootOf(other)
			if root then
				table.insert(from, { UserId = other.UserId, Position = root.Position })
			end
		end
		broadcast({ Type = "FinalShot", From = from, Target = a.weak.Position })
	end
	if hits > 0 then
		if phase == 3 then
			-- Phase 3 hat kein eigenes Trefferfenster, das sich wieder öffnet (die Brust steht
			-- von Anfang an offen). Bleiben Treffer übrig (Koop-Zusatztreffer, Spieler kam
			-- dazu), muss sie nach kurzer Pause wieder aufgehen – sonst geht nichts mehr.
			local mine = token
			task.delay(Config.Eater.HurtTime, function()
				if mine == token and state == "Fight" and phase == 3 and hits > 0 then
					openChest()
				end
			end)
		end
		return
	end
	if phase >= #Config.Phases then
		defeat()
	else
		-- kurze Pause, dann die nächste Phase
		token += 1
		local mine = token
		set("Pose", "Stagger")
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
	set("Pose", "Stagger")
	clearOrbs()
	darknessStart = nil
	local a = arena
	if a then
		a.level:SetAttribute("VoidHeight", a.baseVoid)
		set("Darkness", nil)
	end
	broadcast({ Type = "Defeated", Position = bossPosition })
	local reward = Config.Reward
	for _, player in LevelService.players() do
		LevelService.award(player, reward.Stardust, reward.Shard)
	end
	task.delay(Config.DefeatDelay, function()
		if state ~= "Done" then
			return
		end
		-- (nach dem Abschluss ist der Lauf beendet: vorher merken, wer dabei war)
		local winners = LevelService.players()
		for _, player in winners do
			LevelService.complete(player)
		end
		-- erst jetzt melden: der Sieg ist gespeichert
		for _, player in winners do
			Progress.report(player, "BossDown")
		end
	end)
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

-- Alles auf Anfang (Level neu gestartet)
local function reset()
	token += 1
	state = "Idle"
	phase = 0
	staggered = false
	clearOrbs()
	darknessStart = nil
	local a = arena
	if not a then
		return
	end
	show(a.floor, true)
	for _, group in a.shards do
		show(group, false)
	end
	setTorches(true)
	setClimb(false)
	setVulnerable(false)
	a.level:SetAttribute("VoidHeight", a.baseVoid)
	set("State", state)
	set("Phase", 0)
	set("Scale", 1)
	set("Darkness", nil)
	maxHits = hitsFor(1)
	setHits(maxHits)
	moveBoss(Config.Guard.Stand, world(Vector3.new(0, 0, 40)), "Guard")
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

local introDone: { [Player]: boolean } = {}
local introShown: { [Player]: boolean } = {} -- wer beim Start des Intros dabei war

-- es geht erst los, wenn alle ihr Intro gesehen (oder übersprungen) haben. Wer erst während
-- des Intros dazukam, hat es nie bekommen und zählt nicht (sonst warten alle bis IntroTimeout).
local function checkIntro()
	if state ~= "Intro" then
		return
	end
	for _, other in LevelService.players() do
		if introShown[other] and not introDone[other] then
			return
		end
	end
	beginFight()
end

local function beginIntro()
	state = "Intro"
	set("State", state)
	introDeadline = os.clock() + Config.IntroTimeout
	setCheckpoints(1)
	table.clear(introDone)
	table.clear(introShown)
	for _, player in LevelService.players() do
		introShown[player] = true
	end
	-- die Intro-Cutscene spielt für alle, sobald einer sie noch nicht kennt
	broadcast({ Type = "Intro", Play = SceneService.open(Config.IntroCutscene, LevelService.players()) })
end

local function onLevelLoaded(level: Model)
	arena = nil
	state = "Idle"
	token += 1
	clearOrbs()
	local anchor: BasePart? = nil
	for _, instance in level:GetDescendants() do
		if instance:IsA("BasePart") and CollectionService:HasTag(instance, Tags.Anchor) then
			anchor = instance
			break
		end
	end
	-- andere Bosse (Config.Boss.idFor, z. B. Kürbert) haben ihren eigenen Service
	if not anchor or Boss.idFor(level:GetAttribute("LevelId"), anchor) ~= "Umbra" then
		return
	end
	local floor: Group = {}
	local shards: { [string]: Group } = {}
	local climb: { Instance } = {}
	local climbParent: Instance? = nil
	local torches: { Instance } = {}
	for _, instance in level:GetDescendants() do
		if CollectionService:HasTag(instance, Tags.Floor) then
			-- mehrere Teile möglich (Boden und die Turmspitze darunter)
			for _, entry in collect(instance) do
				table.insert(floor, entry)
			end
		elseif CollectionService:HasTag(instance, Tags.Shard) then
			local piece = instance:GetAttribute("Piece")
			shards[if type(piece) == "string" then piece else instance.Name] = collect(instance)
		elseif CollectionService:HasTag(instance, Tags.Climb) then
			table.insert(climb, instance)
			climbParent = instance.Parent
		elseif CollectionService:HasTag(instance, Tags.Torch) then
			table.insert(torches, instance)
		end
	end
	local weak = Instance.new("Part")
	weak.Name = "BossWeak"
	weak.Shape = Enum.PartType.Ball
	weak.Size = Vector3.one * Config.WeakRadius * 2
	weak.Anchored = true
	weak.CanCollide = false
	weak.CanTouch = false
	weak.CanQuery = false
	weak.Transparency = 1
	weak.Position = anchor.Position
	weak.Parent = level
	CollectionService:AddTag(weak, Tags.Weak)

	local void = level:GetAttribute("VoidHeight")
	arena = {
		level = level,
		anchor = anchor,
		origin = CFrame.new(anchor.Position) * anchor.CFrame.Rotation,
		floor = floor,
		shards = shards,
		climb = climb,
		climbParent = climbParent,
		torches = torches,
		weak = weak,
		baseVoid = if type(void) == "number" then void else -80,
	}
	reset()
end

local function step(dt: number)
	local a = arena
	if not a or not a.level.Parent then
		return
	end
	if state == "Idle" then
		-- der erste Spieler, der die Arena betritt, löst den Kampf aus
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
	elseif state == "Fight" then
		updateOrbs(dt)
		if phase == 3 then
			-- die Höhe nur einige Male pro Sekunde melden: beide Attribute gehen an alle Clients,
			-- und die Dunkelheit steigt langsam (der Client führt sie weich nach)
			local height = darknessHeight()
			local clock = os.clock()
			if height and clock - darknessSent >= DARKNESS_INTERVAL then
				darknessSent = clock
				set("Darkness", height)
				a.level:SetAttribute("VoidHeight", math.max(fightVoid(), height))
			end
		end
	end
end

-- Studio: Test-Abkürzungen über das Workspace-Attribut SF_UmbraDebug, z. B. aus der Befehlszeile:
-- "Phase:2" | "Phase:3" springt im Kampf sofort in die Phase, "Hits:2" setzt die Treffer der
-- laufenden Phase (so prüft man allein, was im Koop mit Zusatztreffern passiert), "Win" gewinnt.
-- (Eigenes Attribut: Kürberts SF_BossDebug würde sonst von beiden gelesen und geleert.)
local function watchDebug()
	workspace:GetAttributeChangedSignal("SF_UmbraDebug"):Connect(function()
		local text = workspace:GetAttribute("SF_UmbraDebug")
		if type(text) ~= "string" or text == "" then
			return
		end
		workspace:SetAttribute("SF_UmbraDebug", nil)
		if not arena or state ~= "Fight" then
			warn("[Umbra] SF_UmbraDebug geht nur im Kampf")
			return
		end
		local index = tonumber(string.match(text, "^Phase:(%d)$"))
		local count = tonumber(string.match(text, "^Hits:(%d+)$"))
		if text == "Win" then
			defeat()
		elseif index and Config.Phases[index] then
			startPhase(index)
		elseif count and count > 0 then
			maxHits = math.max(maxHits, count)
			setHits(count)
		end
	end)
end

function BossService.start()
	ConstellationService.addArrowTarget(Tags.Weak)
	ConstellationService.Hit:Connect(onArrowHit)
	LevelService.LevelLoaded:Connect(onLevelLoaded)
	if RunService:IsStudio() then
		watchDebug()
	end
	-- Neustart des Levels: der Kampf beginnt von vorn. RunStarted kommt nur, wenn ein neuer
	-- Lauf für alle beginnt (Neustart allein oder durch den Leiter, nächstes Level) – nie für
	-- jemanden, der zu einem laufenden Lauf dazukommt. (Früher nur allein: im Koop blieb der
	-- Kampf nach einem Neustart mit zerbrochenem Boden mitten in Phase 2 oder 3 stehen.)
	LevelService.RunStarted:Connect(function()
		if arena and state ~= "Idle" then
			reset()
		end
	end)
	-- Wiedereinstieg im Kampf (Checkpoint, Befreiung aus der Sternblase): kurz unverwundbar
	LevelService.PlayerRespawned:Connect(function(player)
		if state ~= "Fight" then
			return
		end
		local session = LevelService.getSession(player)
		if session then
			session.shieldUntil = math.max(session.shieldUntil or 0, os.clock() + Config.RespawnShield)
		end
	end)
	-- Tod im Kampf: Umbra erholt sich (wenn so eingestellt), die Dunkelheit beginnt neu
	LevelService.Died:Connect(function()
		if state ~= "Fight" then
			return
		end
		local heal = Config.HealOnDeath
		if isCoop() then
			-- gemeinsam: nur wenn gerade niemand mehr spielt
			heal = if #LevelService.alivePlayers() == 0 then Config.Coop.HealOnWipe else 0
		end
		if heal > 0 and hits > 0 and hits < maxHits then
			setHits(math.min(maxHits, hits + heal))
			broadcast({ Type = "Heal", Hits = hits })
		end
		if phase == 3 then
			-- nur neu beginnen, wenn niemand mehr über der Dunkelheit steht. Es zählen nur, die
			-- wirklich noch spielen: Sternblasen schweben den anderen hinterher (oft hoch oben) –
			-- sonst begänne die Dunkelheit beim letzten Sturz nicht neu, und alle stiegen unter
			-- ihr wieder ein.
			local height = darknessHeight() or -math.huge
			local someoneAbove = false
			for _, player in LevelService.alivePlayers() do
				local root = rootOf(player)
				if root and root.Position.Y > height + 4 then
					someoneAbove = true
				end
			end
			if not someoneAbove or #LevelService.players() <= 1 then
				resetDarkness()
				local a = arena
				if a then
					a.level:SetAttribute("VoidHeight", fightVoid())
				end
			end
		end
	end)
	Net.on(Net.Events.BossAction, function(player, action)
		if action == "IntroDone" and state == "Intro" then
			introDone[player] = true
			checkIntro()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		task.defer(function()
			introDone[player] = nil
			introShown[player] = nil
			if not arena or state == "Idle" then
				return
			end
			if #LevelService.players() == 0 then
				reset()
			elseif state == "Intro" then
				-- vielleicht hat nur noch er gefehlt
				checkIntro()
			elseif state == "Fight" and phase > 0 and hits > 0 then
				-- wer geht, nimmt seine Zusatztreffer mit (der Fortschritt der Phase bleibt)
				local wanted = hitsFor(phase)
				if wanted < maxHits then
					local done = maxHits - hits
					maxHits = wanted
					setHits(math.max(1, wanted - done))
				end
			end
		end)
	end)
	RunService.Heartbeat:Connect(step)
end

return BossService
