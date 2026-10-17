--!strict
-- Nox' Schatten im Level:
--   Enemy          patrouilliert hin und her, wird durch Draufspringen/Stampfen
--                  oder den Sternenschuss besiegt, weicht Schilden aus
--   ShadowSpitter  schießt Schattenkugeln; Schilde lösen sie auf
--   ShadowBarrier  Schattenwand, zerspringt durch den Sternenschuss
-- Besiegte Gegner und zerstörte Wände kommen bei jedem neuen Lauf zurück.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Enemies = require(Shared.Config.Enemies)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)

local ConstellationService = require(script.Parent.ConstellationService)
local LevelService = require(script.Parent.LevelService)

type Saved = { [BasePart]: { Transparency: number, CanCollide: boolean, CanQuery: boolean } }

type Creature = {
	model: Model,
	id: string,
	origin: CFrame,
	patrol: number,
	speed: number,
	offset: number, -- Position auf der Strecke (-patrol/2 .. patrol/2)
	direction: number,
	pause: number,
	clock: number,
	sent: number, -- Zeitpunkt der letzten übertragenen Position
	alive: boolean,
	saved: Saved,
}

type Spitter = {
	instance: PVInstance,
	interval: number,
	range: number,
	speed: number,
	timer: number,
	alive: boolean,
	saved: Saved,
	aimed: boolean, -- Schattenschütze: zielt und kündigt an
	charge: BasePart?, -- wachsende Kugel während der Ankündigung
	aim: Vector3?, -- festgelegte Schussrichtung
	turned: number?, -- wann sich der Schütze zuletzt gedreht hat (os.clock)
}

type Orb = { part: BasePart, direction: Vector3, speed: number, range: number, travelled: number }

type Barrier = { instance: Instance, alive: boolean, saved: Saved }

local EnemyService = {}

local creatures: { [string]: Creature } = {}
local spitters: { Spitter } = {}
local barriers: { [Instance]: Barrier } = {}
local orbs: { Orb } = {}
local orbFolder: Folder? = nil

local function attr(instance: Instance, name: string, default: any): any
	local value = instance:GetAttribute(name)
	return if value == nil then default else value
end

local function partsOf(instance: Instance): { BasePart }
	local list = {}
	if instance:IsA("BasePart") then
		table.insert(list, instance)
	end
	for _, d in instance:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

local function save(instance: Instance): Saved
	local saved: Saved = {}
	for _, part in partsOf(instance) do
		saved[part] =
			{ Transparency = part.Transparency, CanCollide = part.CanCollide, CanQuery = part.CanQuery }
	end
	return saved
end

local function setHidden(instance: Instance, saved: Saved, hidden: boolean)
	for part, original in saved do
		part.Transparency = if hidden then 1 else original.Transparency
		part.CanCollide = if hidden then false else original.CanCollide
		part.CanQuery = if hidden then false else original.CanQuery
	end
	for _, d in instance:GetDescendants() do
		if d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("BillboardGui") or d:IsA("Beam") then
			(d :: any).Enabled = not hidden
		end
	end
end

-- Kleine Schattenwolke an einer Stelle (für alle sichtbar)
local function poof(position: Vector3, color: Color3, count: number)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_glow or ""
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.3
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(8, 18)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 5
	emitter.Rate = 0
	emitter.Parent = part
	part.Parent = workspace
	emitter:Emit(count)
	task.delay(1, function()
		part:Destroy()
	end)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

---------------------------------------------------------------------------
-- Besiegen / Zurücksetzen
---------------------------------------------------------------------------

local function defeatCreature(creature: Creature)
	if not creature.alive then
		return
	end
	creature.alive = false
	creature.model:SetAttribute("Defeated", true)
	poof(creature.model:GetPivot().Position, Enemies.Colors.ShadowGlow, 24)
	setHidden(creature.model, creature.saved, true)
end

local function disableSpitter(spitter: Spitter)
	if not spitter.alive then
		return
	end
	spitter.alive = false
	-- angefangene Ladekugel eines Schützen verschwindet mit ihm
	if spitter.charge then
		spitter.charge:Destroy()
		spitter.charge = nil
	end
	spitter.aim = nil
	spitter.instance:SetAttribute("Charging", nil)
	poof(spitter.instance:GetPivot().Position, Enemies.Colors.ShadowGlow, 30)
	setHidden(spitter.instance, spitter.saved, true)
end

local function shatterBarrier(barrier: Barrier)
	if not barrier.alive then
		return
	end
	barrier.alive = false
	local pivot = if barrier.instance:IsA("PVInstance")
		then barrier.instance:GetPivot().Position
		else Vector3.zero
	poof(pivot, Enemies.Colors.ShadowGlow, 40)
	setHidden(barrier.instance, barrier.saved, true)
end

local function clearOrbs()
	for _, orb in orbs do
		orb.part:Destroy()
	end
	table.clear(orbs)
end

-- angefangene Ladekugel eines Schützen entfernen
local function clearCharge(spitter: Spitter)
	if spitter.charge then
		spitter.charge:Destroy()
		spitter.charge = nil
	end
	spitter.aim = nil
	spitter.instance:SetAttribute("Charging", nil)
end

local function resetAll()
	for _, creature in creatures do
		creature.alive = true
		creature.offset = 0
		creature.direction = 1
		creature.pause = 0
		creature.model:SetAttribute("Defeated", nil)
		setHidden(creature.model, creature.saved, false)
		creature.model:PivotTo(creature.origin)
	end
	for _, spitter in spitters do
		spitter.alive = true
		spitter.timer = 0
		-- angefangene Ladekugel eines Schützen vom alten Lauf weg (hinge sonst in der Luft)
		clearCharge(spitter)
		setHidden(spitter.instance, spitter.saved, false)
	end
	for _, barrier in barriers do
		barrier.alive = true
		setHidden(barrier.instance, barrier.saved, false)
	end
	clearOrbs()
end

---------------------------------------------------------------------------
-- Level einlesen
---------------------------------------------------------------------------

local function onLevelLoaded(level: Model)
	table.clear(creatures)
	table.clear(spitters)
	table.clear(barriers)
	clearOrbs()

	local counter = 0
	for _, instance in level:GetDescendants() do
		if CollectionService:HasTag(instance, LevelTags.Enemy) and instance:IsA("Model") then
			counter += 1
			local id = tostring(counter)
			instance:SetAttribute("EnemyId", id)
			creatures[id] = {
				model = instance,
				id = id,
				origin = instance:GetPivot(),
				patrol = attr(instance, "Patrol", Enemies.Creature.Patrol),
				speed = attr(instance, "Speed", Enemies.Creature.Speed),
				offset = 0,
				direction = 1,
				pause = 0,
				clock = math.random() * 10,
				sent = 0,
				alive = true,
				saved = save(instance),
			}
		elseif CollectionService:HasTag(instance, LevelTags.ShadowSpitter) and instance:IsA("PVInstance") then
			table.insert(spitters, {
				instance = instance,
				interval = attr(
					instance,
					"Interval",
					if instance:GetAttribute("Aimed")
						then Enemies.Archer.Interval
						else Enemies.Spitter.Interval
				),
				range = attr(
					instance,
					"Range",
					if instance:GetAttribute("Aimed") then Enemies.Archer.Range else Enemies.Spitter.Range
				),
				speed = attr(
					instance,
					"OrbSpeed",
					if instance:GetAttribute("Aimed")
						then Enemies.Archer.OrbSpeed
						else Enemies.Spitter.OrbSpeed
				),
				timer = attr(instance, "Phase", 0),
				alive = true,
				saved = save(instance),
				aimed = instance:GetAttribute("Aimed") == true,
				charge = nil,
				aim = nil,
			})
		elseif CollectionService:HasTag(instance, LevelTags.ShadowBarrier) then
			barriers[instance] = { instance = instance, alive = true, saved = save(instance) }
		end
	end
end

---------------------------------------------------------------------------
-- Simulation
---------------------------------------------------------------------------

local SEND_INTERVAL = 1 / 12
local SEND_RANGE = 220

local function playerNear(position: Vector3, range: number): boolean
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - position).Magnitude < range then
			return true
		end
	end
	return false
end

local function updateCreature(creature: Creature, dt: number)
	if not creature.alive then
		return
	end
	creature.clock += dt
	local look = creature.origin.LookVector
	local half = creature.patrol / 2

	if creature.pause > 0 then
		creature.pause -= dt
	else
		local nextOffset = creature.offset + creature.direction * creature.speed * dt
		local nextPosition = creature.origin.Position + look * nextOffset
		-- Schilde sind für Schatten undurchdringlich: umdrehen
		if math.abs(nextOffset) > half or ConstellationService.isShielded(nextPosition) then
			creature.direction = -creature.direction
			creature.pause = Enemies.Creature.TurnPause
		else
			creature.offset = nextOffset
		end
	end

	-- Position nur einige Male pro Sekunde setzen und nur, wenn jemand in der Nähe ist:
	-- jede Änderung geht übers Netz, und viele Wesen pro Frame verstopfen die Leitung.
	-- Der Client stellt die Bewegung weich dar (game/client/Smooth).
	if creature.clock - creature.sent < SEND_INTERVAL then
		return
	end
	local position = creature.origin.Position + look * creature.offset
	if not playerNear(position, SEND_RANGE) then
		return
	end
	creature.sent = creature.clock
	local bob = math.abs(math.sin(creature.clock * 7)) * 0.5
	local facing = look * creature.direction
	creature.model:PivotTo(CFrame.lookAt(position, position + facing) + Vector3.new(0, bob, 0))
end

-- Nächster Spieler in Reichweite eines Schützen
local function nearestTarget(origin: Vector3, range: number): BasePart?
	local best: BasePart? = nil
	local bestDistance = range
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		-- (Sternblasen und Stürzende sind kein Ziel: sie können nicht getroffen werden)
		if root and not LevelService.isBubbled(player) then
			local distance = (root.Position - origin).Magnitude
			if distance < bestDistance then
				best, bestDistance = root, distance
			end
		end
	end
	return best
end

-- Schattenschütze: dreht sich zum Ziel, lässt eine Kugel anwachsen (Ankündigung)
-- und schießt sie dann gerade ab. Ohne Ziel in Reichweite wartet er.
local function updateArcher(spitter: Spitter, dt: number)
	local config = Enemies.Archer
	local pivot = spitter.instance:GetPivot()
	local muzzle = pivot.Position + Vector3.new(0, config.MuzzleHeight, 0)
	local target = nearestTarget(muzzle, spitter.range)
	if not target then
		clearCharge(spitter)
		spitter.timer = math.min(spitter.timer, spitter.interval - config.Telegraph)
		return
	end
	-- zum Ziel drehen (nur um die Hochachse) – wie bei den Schattenwesen nur einige Male pro
	-- Sekunde: jedes Drehen schickt alle Teile des Modells übers Netz, der Client glättet es
	local flat = Vector3.new(target.Position.X - pivot.Position.X, 0, target.Position.Z - pivot.Position.Z)
	local clock = os.clock()
	if flat.Magnitude > 0.5 and clock - (spitter.turned or 0) >= SEND_INTERVAL then
		spitter.turned = clock
		spitter.instance:PivotTo(CFrame.lookAt(pivot.Position, pivot.Position + flat))
	end

	spitter.timer += dt
	local untilShot = spitter.interval - spitter.timer
	if untilShot <= config.Telegraph then
		local charge = spitter.charge
		if not charge then
			local part = Instance.new("Part")
			part.Name = "ArcherCharge"
			part.Shape = Enum.PartType.Ball
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Material = Enum.Material.Neon
			part.Color = Enemies.Colors.Eyes
			part.CastShadow = false
			local light = Instance.new("PointLight")
			light.Color = Enemies.Colors.Eyes
			light.Brightness = 3
			light.Range = 14
			light.Parent = part
			part.Parent = spitter.instance
			spitter.charge = part
			spitter.instance:SetAttribute("Charging", true)
			charge = part
		end
		local grow = 1 - math.clamp(untilShot / config.Telegraph, 0, 1)
		local forward = spitter.instance:GetPivot().LookVector
		local c = charge :: BasePart
		c.Size = Vector3.one * (0.6 + grow * Enemies.Spitter.OrbRadius * 2)
		c.CFrame = CFrame.new(muzzle + forward * 2.6)
		-- kurz vor dem Schuss steht die Richtung fest: so kann man noch ausweichen
		if untilShot <= 0.25 and not spitter.aim then
			spitter.aim = (target.Position - c.Position).Unit
		end
	end
	if spitter.timer >= spitter.interval then
		spitter.timer = 0
		local charge = spitter.charge
		local direction = spitter.aim
		if charge and not direction then
			direction = (target.Position - charge.Position).Unit
		end
		if charge and direction then
			charge.Name = "ShadowOrb"
			charge.Color = Enemies.Colors.Shadow
			charge.Size = Vector3.one * Enemies.Spitter.OrbRadius * 2
			local folder = orbFolder
			if not folder or not folder.Parent then
				local created = Instance.new("Folder")
				created.Name = "ShadowOrbs"
				created.Parent = workspace
				folder = created
				orbFolder = created
			end
			charge.Parent = folder
			table.insert(orbs, {
				part = charge,
				direction = direction,
				speed = spitter.speed,
				range = spitter.range,
				travelled = 0,
			})
		end
		spitter.charge = nil
		spitter.aim = nil
		spitter.instance:SetAttribute("Charging", nil)
	end
end

local function spawnOrb(spitter: Spitter)
	local folder = orbFolder
	if not folder or not folder.Parent then
		local created = Instance.new("Folder")
		created.Name = "ShadowOrbs"
		created.Parent = workspace
		folder = created
		orbFolder = created
	end
	local pivot = spitter.instance:GetPivot()
	local part = Instance.new("Part")
	part.Name = "ShadowOrb"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * Enemies.Spitter.OrbRadius * 2
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = Enemies.Colors.Shadow
	part.CastShadow = false
	part.CFrame = CFrame.new(pivot.Position + pivot.LookVector * 2.5)

	local light = Instance.new("PointLight")
	light.Color = Enemies.Colors.ShadowGlow
	light.Brightness = 1.2
	light.Range = 8
	light.Parent = part

	part.Parent = folder
	table.insert(orbs, {
		part = part,
		direction = pivot.LookVector,
		speed = spitter.speed,
		range = spitter.range,
		travelled = 0,
	})
end

local orbParams = RaycastParams.new()
orbParams.FilterType = Enum.RaycastFilterType.Exclude

local function updateOrbs(dt: number)
	if #orbs == 0 then
		return -- (kein Filter, keine Spielerliste, solange nichts fliegt)
	end
	local players = Players:GetPlayers()
	local exclude: { Instance } = {}
	if orbFolder then
		table.insert(exclude, orbFolder)
	end
	for _, player in players do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	orbParams.FilterDescendantsInstances = exclude

	for i = #orbs, 1, -1 do
		local orb = orbs[i]
		local from = orb.part.Position
		local step = orb.direction * orb.speed * dt
		local to = from + step
		orb.travelled += step.Magnitude

		local blocked = ConstellationService.isShielded(to)
		local hitWall = workspace:Raycast(from, step, orbParams)
		local remove = blocked
			or orb.travelled > orb.range
			or (hitWall ~= nil and hitWall.Instance.CanCollide)

		if not remove then
			orb.part.Position = to
			for _, player in players do
				local root = rootOf(player)
				if
					root
					and (root.Position - to).Magnitude < Enemies.Spitter.HitRadius + Enemies.Spitter.OrbRadius
					and not ConstellationService.isShielded(root.Position)
				then
					LevelService.kill(player, "Enemy")
					remove = true
				end
			end
		end

		if remove then
			if blocked then
				poof(to, Color3.fromRGB(150, 226, 255), 10)
			end
			orb.part:Destroy()
			table.remove(orbs, i)
		end
	end
end

local function step(dt: number)
	for _, creature in creatures do
		updateCreature(creature, dt)
	end
	for _, spitter in spitters do
		if spitter.alive and spitter.aimed then
			updateArcher(spitter, dt)
		elseif spitter.alive then
			spitter.timer += dt
			if spitter.timer >= spitter.interval then
				spitter.timer -= spitter.interval
				-- (der Takt läuft weiter, aber geschossen wird nur, wenn jemand in der Nähe ist:
				-- jede Kugel ist ein neues Teil, das jeden Frame an alle Clients geht)
				if playerNear(spitter.instance:GetPivot().Position, SEND_RANGE) then
					spawnOrb(spitter)
				end
			end
		end
	end
	updateOrbs(dt)
end

---------------------------------------------------------------------------
-- Meldungen vom Client / Sternenschuss
---------------------------------------------------------------------------

local function onStomp(player: Player, id: unknown)
	if type(id) ~= "string" then
		return
	end
	local creature = creatures[id]
	local root = rootOf(player)
	if not creature or not creature.alive or not root then
		return
	end
	local session = LevelService.getSession(player)
	-- (eine Sternblase schwebt durch Gegner hindurch: das ist kein Stampfen)
	if not session or session.finished or LevelService.isBubbled(player) then
		return
	end
	local center = creature.model:GetPivot().Position
	if (root.Position - center).Magnitude > Enemies.ReportTolerance then
		return
	end
	defeatCreature(creature)
end

local function onArrowHit(instance: Instance, _player: Player)
	if CollectionService:HasTag(instance, LevelTags.Enemy) then
		local id = instance:GetAttribute("EnemyId")
		local creature = type(id) == "string" and creatures[id]
		if creature then
			defeatCreature(creature)
		end
	elseif CollectionService:HasTag(instance, LevelTags.ShadowSpitter) then
		for _, spitter in spitters do
			if spitter.instance == instance then
				disableSpitter(spitter)
			end
		end
	elseif CollectionService:HasTag(instance, LevelTags.ShadowBarrier) then
		local barrier = barriers[instance]
		if barrier then
			shatterBarrier(barrier)
		end
	end
end

-- Abstand eines Punkts zur Strecke a-b
local function distanceToSegment(point: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local lengthSquared = ab:Dot(ab)
	local t = if lengthSquared > 0 then math.clamp((point - a):Dot(ab) / lengthSquared, 0, 1) else 0
	return (point - (a + ab * t)).Magnitude
end

-- Alles Schattenhafte nahe einer Strecke besiegen (Feuerstoß des Sternbild-Drachen).
-- Liefert, wie viel getroffen wurde.
function EnemyService.blast(from: Vector3, to: Vector3, radius: number): number
	local hits = 0
	for _, creature in creatures do
		if creature.alive and distanceToSegment(creature.model:GetPivot().Position, from, to) <= radius then
			defeatCreature(creature)
			hits += 1
		end
	end
	for _, spitter in spitters do
		if spitter.alive and distanceToSegment(spitter.instance:GetPivot().Position, from, to) <= radius then
			disableSpitter(spitter)
			hits += 1
		end
	end
	for _, barrier in barriers do
		local instance = barrier.instance
		if
			barrier.alive
			and instance:IsA("PVInstance")
			and distanceToSegment(instance:GetPivot().Position, from, to) <= radius + 4
		then
			shatterBarrier(barrier)
			hits += 1
		end
	end
	return hits
end

function EnemyService.start()
	ConstellationService.addArrowTarget(LevelTags.Enemy)
	ConstellationService.addArrowTarget(LevelTags.ShadowSpitter)
	ConstellationService.addArrowTarget(LevelTags.ShadowBarrier)
	ConstellationService.Hit:Connect(onArrowHit)

	LevelService.LevelLoaded:Connect(onLevelLoaded)
	LevelService.RunStarted:Connect(resetAll)
	Net.on(Net.Events.Stomp, onStomp)
	RunService.Heartbeat:Connect(step)
end

return EnemyService
