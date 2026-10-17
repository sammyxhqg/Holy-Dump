--!strict
-- Riss-Wächter auf dem Client: stellt den Wächter in die Arena, zeigt seine Angriffe und
-- prüft sie für die eigene Figur. Der Server (RiftGuardianService) schickt jedes Muster mit
-- Einschlagzeit und Seed – was hier läuft, sieht bei allen gleich aus. Jede Gefahr ist vor
-- dem Einschlag am Boden zu sehen (Vorwarnzeit aus Config.RiftGuardians):
--   Ring    Stoßwellen laufen von der Mitte nach außen     -> drüber springen
--   Shards  Splitter schlagen in markierte Kreise ein      -> rausgehen
--   Sweep   Lichtbalken drehen sich um die Mitte           -> drüber springen
--   Pull    der Schlund zieht alles zur Mitte              -> dagegen anlaufen
--   Tiles   markierte Bodenfelder brechen weg              -> runtergehen
-- Wer getroffen wird, scheitert wie überall im Level (Net Died).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Guardians = require(Shared.Config.RiftGuardians)
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local MovementController = require(Shared.Client.Controllers.MovementController)

local LevelController = require(script.Parent.LevelController)

export type State = {
	active: boolean,
	guardian: string?,
	hits: number,
	total: number,
	open: boolean,
	defeated: boolean,
}

local RADIUS = Guardians.ArenaRadius
local HOVER = 7 -- so hoch schwebt der Wächter über dem Boden
local JUMP_CLEAR = 2.6 -- Füße so hoch über dem Boden: Ring und Balken gehen drunter durch
local RING_WIDTH = 1.5
local BEAM_WIDTH = 2.2
local HURT_COOLDOWN = 1.2

local RiftGuardianController = {}

RiftGuardianController.Store = Store.new({
	active = false,
	hits = 0,
	total = 0,
	open = false,
	defeated = false,
} :: any)

local player = Players.LocalPlayer
local center = Vector3.zero
local model: Model? = nil
local basePivot = CFrame.new()
local def: Guardians.GuardianDef? = nil
local folder: Folder? = nil
local sink = 0 -- 0 = schwebt, 1 = erschöpft am Boden
local sinkTarget = 0
local flinch = 0
local lastHurt = 0
-- laufende Muster: jede Funktion wird pro Frame aufgerufen und liefert false, wenn sie fertig ist
local running: { (now: number, dt: number) -> boolean } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function effects(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_GuardianFx"
	created.Parent = workspace
	folder = created
	return created
end

local function fx(name: string, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = effects()
	return part
end

local function flatDisc(
	name: string,
	position: Vector3,
	radius: number,
	color: Color3,
	transparency: number
): Part
	local part = fx(
		name,
		Enum.PartType.Cylinder,
		Vector3.new(0.2, radius * 2, radius * 2),
		CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		color
	)
	part.Transparency = transparency
	return part
end

-- Füße der eigenen Figur relativ zur Arena: (Abstand von der Mitte, Winkel, Höhe über dem Boden)
local function footing(): (number?, number?, number?, Vector3?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, nil, nil, nil
	end
	local offset = root.Position - center
	local height = offset.Y - 3
	return Vector3.new(offset.X, 0, offset.Z).Magnitude, math.atan2(offset.X, offset.Z), height, root.Position
end

local function hurt()
	local clock = os.clock()
	local app = AppStore:get()
	local level = LevelController.Store:get()
	if clock - lastHurt < HURT_COOLDOWN or app.phase ~= "Playing" or level.bubble or level.fading then
		return
	end
	lastHurt = clock
	Net.event(Net.Events.Died):FireServer("Guardian")
end

---------------------------------------------------------------------------
-- Muster
---------------------------------------------------------------------------

local function ringAttack(attack: Guardians.Attack, at: number, accent: Color3)
	local warn = flatDisc("RingWarn", center + Vector3.new(0, 0.3, 0), 5, accent, 0.5)
	local rings: { { part: Part?, start: number } } = {}
	for index = 1, attack.Count do
		rings[index] = { part = nil, start = at + (index - 1) * attack.Gap }
	end
	table.insert(running, function(clock: number)
		local busy = false
		if clock < at then
			-- Vorwarnung: die Mitte pulsiert
			warn.Transparency = 0.35 + 0.3 * math.sin(clock * 14)
			busy = true
		elseif warn.Parent then
			warn:Destroy()
			AudioController.playAt("GuardianSlam", center, 1.1, 140)
		end
		local distance, _, height = footing()
		for _, ring in rings do
			local radius = (clock - ring.start) * attack.Speed
			if clock < ring.start then
				busy = true
			elseif radius <= RADIUS then
				busy = true
				local part = ring.part
				if not part then
					part = flatDisc("Ring", center + Vector3.new(0, 0.5, 0), 1, accent, 0.55)
					ring.part = part
				end
				part.Size = Vector3.new(0.5, radius * 2, radius * 2)
				part.Transparency = 0.45 + 0.4 * (radius / RADIUS)
				if
					distance
					and height
					and math.abs(distance - radius) < RING_WIDTH
					and height < JUMP_CLEAR
				then
					hurt()
				end
			elseif ring.part then
				ring.part:Destroy()
				ring.part = nil
			end
		end
		return busy
	end)
end

local function shardAttack(attack: Guardians.Attack, at: number, seed: number, accent: Color3)
	local random = Random.new(seed)
	local spots: { { position: Vector3, mark: Part } } = {}
	-- ein Splitter dort, wo die Figur gerade steht, der Rest verteilt
	local _, _, _, position = footing()
	for index = 1, attack.Count do
		local spot: Vector3
		if index == 1 and position then
			spot = Vector3.new(position.X, center.Y, position.Z)
		else
			local angle = random:NextNumber(0, math.pi * 2)
			local distance = math.sqrt(random:NextNumber()) * (RADIUS - attack.Radius)
			spot = center + Vector3.new(math.sin(angle) * distance, 0, math.cos(angle) * distance)
		end
		local mark = flatDisc("ShardMark", spot + Vector3.new(0, 0.3, 0), 0.5, accent, 0.4)
		TweenService:Create(mark, TweenInfo.new(math.max(0.1, at - now()), Enum.EasingStyle.Linear), {
			Size = Vector3.new(0.2, attack.Radius * 2, attack.Radius * 2),
		}):Play()
		spots[index] = { position = spot, mark = mark }
	end
	local landed = false
	table.insert(running, function(clock: number)
		if clock < at then
			return true
		end
		if not landed then
			landed = true
			AudioController.playAt("GuardianSlam", center, 1.25, 140)
			local _, _, height, foot = footing()
			for _, spot in spots do
				local shard = fx(
					"Shard",
					Enum.PartType.Block,
					Vector3.new(1.6, 9, 1.6),
					CFrame.new(spot.position + Vector3.new(0, 30, 0))
						* CFrame.Angles(0.2, random:NextNumber(0, 3), 0.15),
					accent
				)
				TweenService
					:Create(shard, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
						Position = spot.position + Vector3.new(0, 3.5, 0),
					})
					:Play()
				task.delay(0.9, function()
					TweenService:Create(shard, TweenInfo.new(0.3), { Transparency = 1 }):Play()
					task.delay(0.35, shard.Destroy, shard)
				end)
				spot.mark:Destroy()
				if foot and height and height < 8 then
					local offset = foot - spot.position
					if Vector3.new(offset.X, 0, offset.Z).Magnitude <= attack.Radius then
						hurt()
					end
				end
			end
		end
		return clock < at + 1.2
	end)
end

local function sweepAttack(attack: Guardians.Attack, at: number, seed: number, accent: Color3)
	local direction = if seed % 2 == 0 then 1 else -1
	local start = (seed % 360) * math.pi / 180
	local beams: { Part } = {}
	for index = 1, attack.Arms do
		local beam =
			fx("Beam", Enum.PartType.Block, Vector3.new(BEAM_WIDTH, 0.8, RADIUS), CFrame.new(center), accent)
		beam.Transparency = 0.75
		beams[index] = beam
	end
	local speed = math.rad(attack.Speed) * direction
	table.insert(running, function(clock: number)
		local live = clock >= at
		local elapsed = math.max(0, clock - at)
		local distance, angle, height = footing()
		for index, beam in beams do
			local heading = start + elapsed * speed + (index - 1) * (math.pi * 2 / attack.Arms)
			local forward = Vector3.new(math.sin(heading), 0, math.cos(heading))
			beam.CFrame = CFrame.lookAt(
				center + forward * (RADIUS / 2) + Vector3.new(0, 1.1, 0),
				center + forward * RADIUS + Vector3.new(0, 1.1, 0)
			)
			-- Vorwarnung: blass und blinkend, dann scharf
			beam.Transparency = if live then 0.15 else 0.6 + 0.25 * math.sin(clock * 16)
			if live and distance and angle and height and height < JUMP_CLEAR and distance > 3 then
				local delta = math.abs((angle - heading + math.pi) % (math.pi * 2) - math.pi)
				if delta * distance < BEAM_WIDTH * 0.75 and delta < 0.5 then
					hurt()
				end
			end
		end
		if clock > at + attack.Time then
			for _, beam in beams do
				beam:Destroy()
			end
			return false
		end
		return true
	end)
end

local function pullAttack(attack: Guardians.Attack, at: number, accent: Color3)
	local maw = flatDisc("Maw", center + Vector3.new(0, 0.35, 0), 7, Color3.fromRGB(20, 8, 40), 0.25)
	local rim = flatDisc("MawRim", center + Vector3.new(0, 0.3, 0), 7.6, accent, 0.5)
	table.insert(running, function(clock: number)
		if clock < at then
			rim.Transparency = 0.3 + 0.3 * math.sin(clock * 14)
			return true
		end
		if clock > at + attack.Time then
			maw:Destroy()
			rim:Destroy()
			return false
		end
		local distance, _, height, position = footing()
		if distance and position and height and height < 20 and distance <= RADIUS + 2 then
			local inward = Vector3.new(center.X - position.X, 0, center.Z - position.Z)
			if inward.Magnitude > 0.5 then
				MovementController.setWind(inward.Unit * attack.Speed)
			end
			if distance < 6.2 and height < 4 then
				hurt()
			end
		end
		return true
	end)
end

local function tileAttack(attack: Guardians.Attack, at: number, seed: number, accent: Color3)
	local random = Random.new(seed)
	-- die Arena hat acht Felder (je 45°): Count davon brechen weg
	local chosen: { [number]: boolean } = {}
	local picked = 0
	while picked < math.min(attack.Count, 7) do
		local wedge = random:NextInteger(0, 7)
		if not chosen[wedge] then
			chosen[wedge] = true
			picked += 1
		end
	end
	local plates: { Part } = {}
	for wedge in chosen do
		local middle = math.rad(wedge * 45 + 22.5)
		local forward = Vector3.new(math.sin(middle), 0, math.cos(middle))
		-- Feld aus Streifen: nach außen breiter
		local strips = 6
		for index = 1, strips do
			local inner, outer =
				12 + (RADIUS - 12) * (index - 1) / strips, 12 + (RADIUS - 12) * index / strips
			local radius = (inner + outer) / 2
			local plate = fx(
				"Tile",
				Enum.PartType.Block,
				Vector3.new(2 * radius * math.tan(math.rad(22.5)) * 0.96, 0.3, outer - inner + 0.1),
				CFrame.lookAt(
					center + forward * radius + Vector3.new(0, 0.3, 0),
					center + forward * (radius + 1) + Vector3.new(0, 0.3, 0)
				),
				accent
			)
			plate.Transparency = 0.6
			table.insert(plates, plate)
		end
	end
	local broken = false
	table.insert(running, function(clock: number)
		if clock < at then
			for _, plate in plates do
				plate.Transparency = 0.45 + 0.3 * math.sin(clock * 14)
			end
			return true
		end
		if not broken then
			broken = true
			AudioController.playAt("GuardianSlam", center, 0.9, 140)
			for _, plate in plates do
				plate.Color = Color3.fromRGB(16, 6, 30)
				plate.Material = Enum.Material.SmoothPlastic
				plate.Transparency = 0.1
			end
		end
		if clock > at + attack.Time then
			for _, plate in plates do
				plate:Destroy()
			end
			return false
		end
		local distance, angle, height = footing()
		if distance and angle and height and height < 1.2 and distance > 12 and distance <= RADIUS then
			local wedge = math.floor(((math.deg(angle) % 360) + 360) % 360 / 45)
			if chosen[wedge] then
				hurt()
			end
		end
		return true
	end)
end

local function startAttack(payload: { [string]: any })
	local guardian = def
	local attack = payload.Attack
	if not guardian or type(attack) ~= "table" or type(payload.At) ~= "number" then
		return
	end
	local seed = if type(payload.Seed) == "number" then payload.Seed else 1
	local kind = attack.Type
	AudioController.play("GuardianWarn")
	if kind == "Ring" then
		ringAttack(attack, payload.At, guardian.Accent)
	elseif kind == "Shards" then
		shardAttack(attack, payload.At, seed, guardian.Accent)
	elseif kind == "Sweep" then
		sweepAttack(attack, payload.At, seed, guardian.Accent)
	elseif kind == "Pull" then
		pullAttack(attack, payload.At, guardian.Accent)
	elseif kind == "Tiles" then
		tileAttack(attack, payload.At, seed, guardian.Accent)
	end
end

---------------------------------------------------------------------------
-- Der Wächter selbst
---------------------------------------------------------------------------

local function clear()
	table.clear(running)
	if folder then
		folder:Destroy()
		folder = nil
	end
	if model then
		model:Destroy()
		model = nil
	end
	def = nil
	sink, sinkTarget, flinch = 0, 0, 0
	RiftGuardianController.Store:set({ active = false, open = false, defeated = false, hits = 0 })
end

local function spawnGuardian(guardianId: string, position: Vector3)
	if model and def and def.Id == guardianId then
		return
	end
	clear()
	local guardian = Guardians.ById[guardianId]
	if not guardian then
		return
	end
	def = guardian
	center = position
	local characters = ReplicatedStorage:FindFirstChild("Characters")
	local template = characters and characters:FindFirstChild(guardian.Model)
	local created: Model
	if template and template:IsA("Model") then
		created = template:Clone()
	else
		-- Modell noch nicht importiert: schlichter Platzhalter
		created = Instance.new("Model")
		local body = Instance.new("Part")
		body.Shape = Enum.PartType.Ball
		body.Size = Vector3.one * 9
		body.Color = guardian.Accent
		body.Material = Enum.Material.Neon
		body.CFrame = CFrame.new(0, 5, 0)
		body.Parent = created
		created.WorldPivot = CFrame.new()
	end
	for _, part in created:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	created.Name = "RiftGuardian"
	basePivot = CFrame.new(position + Vector3.new(0, HOVER, 0)) * CFrame.Angles(0, math.pi, 0)
	created:PivotTo(basePivot)
	created.Parent = effects()
	model = created
end

local function step(dt: number)
	local clock = now()
	for index = #running, 1, -1 do
		local ok, busy = pcall(running[index], clock, dt)
		if not ok or not busy then
			table.remove(running, index)
		end
	end
	local current = model
	if current then
		sink += (sinkTarget - sink) * math.min(1, dt * 3)
		flinch = math.max(0, flinch - dt * 2.2)
		local bob = math.sin(clock * 1.4) * 0.6 * (1 - sink)
		local shake = math.sin(clock * 40) * 0.5 * flinch
		-- zum nächsten Spieler schauen (die eigene Figur reicht für den Eindruck)
		local look = basePivot
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local flat = Vector3.new(root.Position.X, basePivot.Position.Y, root.Position.Z)
			if (flat - basePivot.Position).Magnitude > 2 then
				look = CFrame.lookAt(basePivot.Position, flat)
			end
		end
		current:PivotTo(
			look
				* CFrame.new(shake, bob - sink * (HOVER - 0.6), 0)
				* CFrame.Angles(math.rad(14) * sink, 0, math.rad(6) * sink)
		)
	end
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "Intro" or kind == "State" then
		if type(payload.Guardian) == "string" and typeof(payload.Center) == "Vector3" then
			spawnGuardian(payload.Guardian, payload.Center)
			sinkTarget = if payload.State == "Open" then 1 else 0
			RiftGuardianController.Store:set({
				active = true,
				guardian = payload.Guardian,
				hits = payload.Hits or 0,
				total = payload.Total or 0,
				open = payload.State == "Open",
				defeated = false,
			})
			if kind == "Intro" then
				AudioController.play("Roar")
			end
		end
	elseif kind == "Attack" then
		sinkTarget = 0
		RiftGuardianController.Store:set({ open = false })
		startAttack(payload)
	elseif kind == "Open" then
		sinkTarget = 1
		RiftGuardianController.Store:set({ open = true })
		AudioController.play("GuardianOpen")
	elseif kind == "Hit" then
		flinch = 1
		sinkTarget = 0
		RiftGuardianController.Store:set({ hits = payload.Hits or 0, open = false })
		AudioController.play("BossHurt")
	elseif kind == "Recover" then
		sinkTarget = 0
		RiftGuardianController.Store:set({ open = false })
	elseif kind == "Defeated" then
		table.clear(running)
		sinkTarget = 1
		RiftGuardianController.Store:set({ defeated = true, open = false })
		AudioController.play("GuardianDown")
		local current = model
		if current then
			for _, part in current:GetDescendants() do
				if part:IsA("BasePart") then
					TweenService:Create(part, TweenInfo.new(2.2), { Transparency = 1 }):Play()
				end
			end
		end
	elseif kind == "Reset" then
		table.clear(running)
		if folder then
			for _, item in folder:GetChildren() do
				if item ~= model then
					item:Destroy()
				end
			end
		end
		sinkTarget = 0
		RiftGuardianController.Store:set({ hits = 0, open = false, defeated = false })
	end
end

function RiftGuardianController.start()
	Net.event(Net.Events.GuardianState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
	LevelController.Event:Connect(function(kind)
		if kind == "Start" then
			clear()
			-- läuft der Kampf schon (Wiederbeitritt)? Stand holen
			local level = workspace:FindFirstChild("Level")
			if level and type(level:GetAttribute("Guardian")) == "string" then
				Net.event(Net.Events.GuardianAction):FireServer("Sync")
			end
		end
	end)
	RunService.RenderStepped:Connect(step)
end

return RiftGuardianController
