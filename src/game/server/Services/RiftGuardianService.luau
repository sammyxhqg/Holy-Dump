--!strict
-- Riss-Wächter: der Kampf am Ende eines Himmelsrisses (Stufe 5 und 10, Config.RiftGuardians).
-- Das letzte Stück des Risses ist seine Arena (Slot "Arena" in Config.RiftChunks): dort
-- liegt ein Teil mit Tag SF_GuardianAnchor in der Mitte der Fläche und drei Sternpunkte mit
-- Attribut Guardian = true.
--
-- Ablauf: Der Wächter greift in Wellen an (Muster aus der Config). Der Server gibt nur den
-- Takt vor – jedes Muster geht mit Startzeit und Seed an die Clients, die es ankündigen,
-- zeigen und für ihre eigene Figur prüfen (wie beim Bosskampf gegen Umbra). Nach jeder Welle
-- sinkt der Wächter erschöpft herab, die Sternpunkte erscheinen: wer sie zum Sternenschuss
-- verbindet, trifft seinen Kern. Nach Hits Treffern ist er besiegt und der Riss geschafft.
-- Wer scheitert, steigt am Rand der Arena wieder ein; der Kampf läuft weiter.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Guardians = require(Shared.Config.RiftGuardians)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)

local ConstellationService = require(script.Parent.ConstellationService)
local LevelService = require(script.Parent.LevelService)
local RiftService = require(script.Parent.RiftService)

type Fight = {
	def: Guardians.GuardianDef,
	level: Model,
	center: Vector3, -- Mitte der Arena auf Bodenhöhe
	core: Part,
	points: { BasePart },
	hits: number,
	state: "Waiting" | "Intro" | "Attack" | "Open" | "Defeated",
	struck: boolean, -- in dieser offenen Phase getroffen
	openUntil: number,
	token: number,
}

local ANCHOR_TAG = "SF_GuardianAnchor"
local CORE_TAG = "SF_GuardianCore"
local CORE_HEIGHT = 4.6 -- Kern in der offenen Phase: auf Höhe des Sternenschusses

local RiftGuardianService = {}

local fight: Fight? = nil
local counter = 0
local random = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function broadcast(payload: { [string]: any })
	for _, player in Players:GetPlayers() do
		Net.event(Net.Events.GuardianState):FireClient(player, payload)
	end
end

-- Sternpunkte der Arena zeigen oder verstecken (versteckte lassen sich nicht verbinden)
local function showPoints(current: Fight, visible: boolean)
	for _, point in current.points do
		point:SetAttribute("Eaten", if visible then nil else true)
		point.Transparency = if visible then 0 else 1
		local light = point:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = visible
		end
	end
	current.core.CanQuery = visible
end

-- So lange dauert ein Muster ab seinem Einschlag
local function duration(attack: Guardians.Attack): number
	local kind = attack.Type
	if kind == "Ring" then
		return (attack.Count - 1) * attack.Gap + Guardians.ArenaRadius / attack.Speed
	elseif kind == "Shards" then
		return 1.2
	end
	return attack.Time or 2
end

local function statePayload(current: Fight): { [string]: any }
	return {
		Type = "State",
		Guardian = current.def.Id,
		Center = current.center,
		Hits = current.hits,
		Total = current.def.Hits,
		State = current.state,
		OpenUntil = if current.state == "Open" then current.openUntil else nil,
	}
end

local function playerNear(current: Fight): boolean
	for _, player in LevelService.alivePlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local offset = root.Position - current.center
			if
				Vector3.new(offset.X, 0, offset.Z).Magnitude <= Guardians.ArenaRadius + 4
				and math.abs(offset.Y) < 30
			then
				return true
			end
		end
	end
	return false
end

local function run(current: Fight)
	local token = current.token
	local function alive(): boolean
		return fight == current and current.token == token and current.level.Parent ~= nil
	end
	local function pause(seconds: number): boolean
		task.wait(seconds)
		return alive()
	end

	-- warten, bis jemand die Arena betritt
	while alive() and not playerNear(current) do
		task.wait(0.3)
	end
	if not alive() then
		return
	end
	current.state = "Intro"
	local payload = statePayload(current)
	payload.Type = "Intro"
	broadcast(payload)
	if not pause(3.2) then
		return
	end

	local def = current.def
	while current.hits < def.Hits do
		current.state = "Attack"
		local wave = def.Waves[math.min(current.hits + 1, #def.Waves)]
		for _, attack in wave do
			local at = now() + def.Telegraph
			broadcast({
				Type = "Attack",
				Attack = attack,
				At = at,
				Seed = random:NextInteger(1, 1e6),
				Telegraph = def.Telegraph,
			})
			if not pause(def.Telegraph + duration(attack) + def.WavePause) then
				return
			end
		end

		-- erschöpft: Sternpunkte erscheinen, der Kern liegt frei
		current.state = "Open"
		current.struck = false
		current.openUntil = now() + def.OpenTime
		showPoints(current, true)
		broadcast({ Type = "Open", Until = current.openUntil })
		while alive() and not current.struck and now() < current.openUntil do
			task.wait(0.1)
		end
		if not alive() then
			return
		end
		showPoints(current, false)
		if current.struck then
			current.hits += 1
			broadcast({ Type = "Hit", Hits = current.hits, Total = def.Hits })
			if not pause(1.8) then
				return
			end
		else
			broadcast({ Type = "Recover" })
			if not pause(1) then
				return
			end
		end
	end

	current.state = "Defeated"
	broadcast({ Type = "Defeated" })
	if pause(2.6) then
		LevelService.complete(nil)
	end
end

-- Riss mit Wächter geladen: Arena suchen, Kampf vorbereiten
local function prepare(level: Model, guardianId: string)
	local def = Guardians.ById[guardianId]
	local anchor: BasePart? = nil
	local points: { BasePart } = {}
	for _, part in level:GetDescendants() do
		if part:IsA("BasePart") then
			if CollectionService:HasTag(part, ANCHOR_TAG) then
				anchor = part
			elseif
				CollectionService:HasTag(part, LevelTags.StarPoint)
				and part:GetAttribute("Guardian") == true
			then
				table.insert(points, part)
			end
		end
	end
	if not def or not anchor then
		warn(`[RiftGuardian] Arena unvollständig für {guardianId}`)
		return
	end

	-- Trefferfläche des Kerns (nur in der offenen Phase abfragbar)
	local core = Instance.new("Part")
	core.Name = "GuardianCore"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.one * 7
	core.Position = anchor.Position + Vector3.new(0, CORE_HEIGHT, 0)
	core.Anchored = true
	core.Transparency = 1
	core.CanCollide = false
	core.CanTouch = false
	core.CanQuery = false
	CollectionService:AddTag(core, CORE_TAG)
	core.Parent = level

	counter += 1
	local current: Fight = {
		def = def,
		level = level,
		center = anchor.Position,
		core = core,
		points = points,
		hits = 0,
		state = "Waiting",
		struck = false,
		openUntil = 0,
		token = counter,
	}
	fight = current
	showPoints(current, false)
	task.spawn(run, current)
end

-- Neuer Lauf (Neustart): Kampf von vorn
local function restart()
	local current = fight
	if not current or not current.level.Parent then
		return
	end
	counter += 1
	current.token = counter
	current.hits = 0
	current.state = "Waiting"
	showPoints(current, false)
	broadcast({ Type = "Reset" })
	task.spawn(run, current)
end

function RiftGuardianService.start()
	ConstellationService.addArrowTarget(CORE_TAG)
	ConstellationService.Hit:Connect(function(instance: Instance)
		local current = fight
		if current and instance == current.core and current.state == "Open" then
			current.struck = true
		end
	end)

	RiftService.GuardianReady:Connect(prepare)
	LevelService.LevelLoaded:Connect(function(level)
		-- ein anderes Level (oder ein Riss ohne Wächter): alter Kampf ist vorbei
		local current = fight
		if current and current.level ~= level then
			fight = nil
		end
	end)

	local lastRestart = 0
	LevelService.RunStarted:Connect(function()
		-- (feuert je Spieler: nur einmal neu beginnen)
		local current = fight
		if current and current.state ~= "Waiting" and os.clock() - lastRestart > 1 then
			lastRestart = os.clock()
			restart()
		end
	end)

	-- Wer dazukommt oder neu lädt, bekommt den Stand
	Net.on(Net.Events.GuardianAction, function(player, action)
		local current = fight
		if action == "Sync" and current and current.state ~= "Waiting" then
			Net.event(Net.Events.GuardianState):FireClient(player, statePayload(current))
		end
	end)
end

return RiftGuardianService
