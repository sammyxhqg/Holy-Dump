--!strict
-- Hindernisse der Glühwiesen. Alles läuft auf dem Client, synchron über die
-- Server-Zeit (im Koop sehen alle dasselbe):
--
--   Rotator   drehende Blütenplattform; Drehgeschwindigkeit wird gesetzt, damit
--             der Humanoid mitgetragen wird
--   Sweeper   rotierender Dornenarm; seine Teile mit Tag Hazard sind tödlich
--   Hazard    tödliche Teile, pro Frame gegen den Spieler geprüft (auch bewegt)
--   Blinker   Kristallblatt, das im Takt erscheint und verschwindet (flackert vorher)
--   Updraft   Pollenstrom: hebt den Spieler an, danach gleitet er
--   Conveyor  Lichtstrom: trägt den Spieler in Laufrichtung des Teils
--   Swing     Pendel-Plattform an einer Ranke

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)

local LevelController = require(script.Parent.LevelController)
local LevelReady = require(script.Parent.Parent.LevelReady)
local MovementController = require(Shared.Client.Controllers.MovementController)

type Spinner = { instance: PVInstance, base: CFrame, speed: number, axis: Vector3, parts: { BasePart } }
type Blinker = {
	shown: boolean?,
	look: number?, -- zuletzt gesetzter Zustand: 0 = weg, 1 = flackert, 2 = da
	lookTick: number?,
	parts: { BasePart },
	period: number,
	phase: number,
	onTime: number,
	collide: { [BasePart]: boolean },
}
type Swing = {
	instance: PVInstance,
	base: CFrame,
	pivot: Vector3,
	length: number,
	amplitude: number,
	period: number,
	phase: number,
	parts: { BasePart },
}
type Conveyor = { part: BasePart, speed: number, texture: Texture? }
type Wind = {
	part: BasePart,
	speed: number,
	period: number?,
	onTime: number,
	phase: number,
	emitters: { ParticleEmitter },
	blowing: boolean?, -- zuletzt gesetzter Zustand der Partikel
}

local ObstacleController = {}

local player = Players.LocalPlayer

local spinners: { Spinner } = {}
local hazards: { BasePart } = {}
local blinkers: { Blinker } = {}
local updrafts: { BasePart } = {}
local conveyors: { Conveyor } = {}
local swings: { Swing } = {}
local winds: { Wind } = {}
local lastHurt = 0
local windSound = false

-- Abstand des Spielerkörpers zu einer Teil-Kante, der noch als Treffer zählt
local HAZARD_PADDING = Vector3.new(1.1, 2.4, 1.1)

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

local function inLevel(instance: Instance): boolean
	local level = workspace:FindFirstChild("Level")
	return level ~= nil and instance:IsDescendantOf(level)
end

-- Pendel anmelden (Level-Pendel beim Laden, Sternenseile auch später zur Laufzeit)
local function addSwing(instance: Instance)
	if not instance:IsA("PVInstance") or not inLevel(instance) then
		return
	end
	for _, swing in swings do
		if swing.instance == instance then
			return
		end
	end
	local base = instance:GetPivot()
	local pivot = attr(instance, "Pivot", base.Position + Vector3.new(0, 14, 0))
	table.insert(swings, {
		instance = instance,
		base = base,
		pivot = pivot,
		length = (base.Position - pivot).Magnitude,
		amplitude = math.rad(attr(instance, "Amplitude", 35)),
		period = attr(instance, "Period", 4),
		phase = attr(instance, "Phase", 0),
		parts = partsOf(instance),
	})
end

local function register()
	table.clear(spinners)
	table.clear(hazards)
	table.clear(blinkers)
	table.clear(updrafts)
	table.clear(conveyors)
	table.clear(swings)
	table.clear(winds)

	for _, tag in { LevelTags.Rotator, LevelTags.Sweeper } do
		for _, instance in CollectionService:GetTagged(tag) do
			if instance:IsA("PVInstance") and inLevel(instance) then
				table.insert(spinners, {
					instance = instance,
					base = instance:GetPivot(),
					speed = attr(instance, "Speed", if tag == LevelTags.Sweeper then 70 else 30),
					axis = attr(instance, "Axis", Vector3.yAxis),
					parts = partsOf(instance),
				})
			end
		end
	end
	for _, part in CollectionService:GetTagged(LevelTags.Hazard) do
		if part:IsA("BasePart") and inLevel(part) then
			table.insert(hazards, part)
		end
	end
	for _, instance in CollectionService:GetTagged(LevelTags.Blinker) do
		if inLevel(instance) then
			local parts = partsOf(instance)
			local collide = {}
			for _, part in parts do
				collide[part] = part.CanCollide
				if part:GetAttribute("BaseTransparency") == nil then
					part:SetAttribute("BaseTransparency", part.Transparency)
				end
			end
			table.insert(blinkers, {
				parts = parts,
				period = attr(instance, "Period", 4),
				phase = attr(instance, "Phase", 0),
				onTime = attr(instance, "OnTime", 0.6),
				collide = collide,
			})
		end
	end
	for _, part in CollectionService:GetTagged(LevelTags.Updraft) do
		if part:IsA("BasePart") and inLevel(part) then
			table.insert(updrafts, part)
		end
	end
	for _, part in CollectionService:GetTagged(LevelTags.Conveyor) do
		if part:IsA("BasePart") and inLevel(part) then
			table.insert(conveyors, {
				part = part,
				speed = attr(part, "Speed", 18),
				texture = part:FindFirstChildOfClass("Texture"),
			})
		end
	end
	for _, instance in CollectionService:GetTagged(LevelTags.Swing) do
		addSwing(instance)
	end
	for _, part in CollectionService:GetTagged(LevelTags.Wind) do
		if part:IsA("BasePart") and inLevel(part) then
			local emitters = {}
			for _, descendant in part:GetDescendants() do
				if descendant:IsA("ParticleEmitter") then
					table.insert(emitters, descendant)
				end
			end
			local period = part:GetAttribute("Period")
			table.insert(winds, {
				part = part,
				speed = attr(part, "Speed", 20),
				period = if type(period) == "number" and period > 0 then period else nil,
				onTime = attr(part, "OnTime", 0.5),
				phase = attr(part, "Phase", 0),
				emitters = emitters,
			})
		end
	end
end

local function inside(part: BasePart, point: Vector3, padding: Vector3): boolean
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2 + padding
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

local function update(dt: number)
	local t = workspace:GetServerTimeNow()

	for _, spinner in spinners do
		local angle = math.rad(spinner.speed * t) % (2 * math.pi)
		spinner.instance:PivotTo(spinner.base * CFrame.fromAxisAngle(spinner.axis, angle))
		local omega = spinner.base:VectorToWorldSpace(spinner.axis) * math.rad(spinner.speed)
		for _, part in spinner.parts do
			part.AssemblyAngularVelocity = omega
		end
	end

	for index = #swings, 1, -1 do
		if not swings[index].instance.Parent then
			table.remove(swings, index) -- Sternenseil ist verblasst
		end
	end
	for _, swing in swings do
		local w = 2 * math.pi / swing.period
		local theta = swing.amplitude * math.sin(t * w + swing.phase * 2 * math.pi)
		local dTheta = swing.amplitude * w * math.cos(t * w + swing.phase * 2 * math.pi)
		local rotation = swing.base.Rotation
		local offset = rotation
			* Vector3.new(math.sin(theta) * swing.length, -math.cos(theta) * swing.length, 0)
		local velocity = rotation
			* Vector3.new(math.cos(theta) * swing.length, math.sin(theta) * swing.length, 0)
			* dTheta
		swing.instance:PivotTo(CFrame.new(swing.pivot + offset) * rotation)
		for _, part in swing.parts do
			part.AssemblyLinearVelocity = velocity
		end
	end

	for _, blinker in blinkers do
		local local01 = (t / blinker.period + blinker.phase) % 1
		local visible = local01 < blinker.onTime
		-- erscheint gerade wieder: leiser Glockenton von dort
		if visible and blinker.shown == false then
			local first = blinker.parts[1]
			if first then
				AudioController.playAt("Blink", first.Position, nil, 90)
			end
		end
		blinker.shown = visible
		-- kurz vor dem Verschwinden flackern
		local warning = visible and local01 > blinker.onTime - 0.12
		local flicker = warning and (math.floor(t * 14) % 2 == 0)
		-- Teile nur anfassen, wenn sich der Zustand ändert (und zur Sicherheit einige Male pro
		-- Sekunde, falls jemand anders an ihnen gedreht hat) – nicht jeden Frame jedes Teil
		local look = if not visible then 0 elseif flicker then 1 else 2
		local tick = math.floor(t * 4)
		if look ~= blinker.look or tick ~= blinker.lookTick then
			blinker.look = look
			blinker.lookTick = tick
			for _, part in blinker.parts do
				local base = part:GetAttribute("BaseTransparency") or 0
				part.Transparency = if not visible
					then 0.88
					elseif flicker then math.min(1, base + 0.5)
					else base
				part.CanCollide = visible and blinker.collide[part] == true
			end
		end
	end

	for _, conveyor in conveyors do
		conveyor.part.AssemblyLinearVelocity = conveyor.part.CFrame.LookVector * conveyor.speed
		if conveyor.texture then
			conveyor.texture.OffsetStudsV -= conveyor.speed * dt
		end
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	for _, zone in updrafts do
		if inside(zone, root.Position, Vector3.zero) then
			MovementController.setUpdraft(attr(zone, "Speed", 30))
			break
		end
	end

	-- Wind: schiebt in Blickrichtung der Zone; Böen wehen nur zeitweise
	local push = Vector3.zero
	for _, zone in winds do
		local blowing = true
		if zone.period then
			blowing = ((t / zone.period + zone.phase) % 1) < zone.onTime
		end
		if blowing ~= zone.blowing then
			zone.blowing = blowing
			for _, emitter in zone.emitters do
				emitter.Enabled = blowing
			end
		end
		if blowing and inside(zone.part, root.Position, Vector3.zero) then
			push += zone.part.CFrame.LookVector * zone.speed
		end
	end
	if push.Magnitude > 0 then
		MovementController.setWind(push)
	end
	-- Windgeräusch, solange die Figur im Wind steht
	local inWind = push.Magnitude > 0
	if inWind ~= windSound then
		windSound = inWind
		AudioController.setLoop("Wind", inWind, if inWind then 0.3 else 0.7)
	end

	local state = LevelController.Store:get()
	if state.result or state.fading or state.bubble then
		return
	end
	local now = os.clock()
	if now - lastHurt < 1.5 then
		return
	end
	for _, part in hazards do
		if part.Parent and inside(part, root.Position, HAZARD_PADDING) then
			lastHurt = now
			Net.event(Net.Events.Died):FireServer("Hazard")
			break
		end
	end
end

function ObstacleController.start()
	-- erst registrieren, wenn das Level vollständig angekommen ist
	LevelReady.onReady(register)
	-- Sternenseile entstehen erst im Spiel: kurz warten, bis ihre Teile da sind
	CollectionService:GetInstanceAddedSignal(LevelTags.Swing):Connect(function(instance)
		task.delay(0.25, addSwing, instance)
	end)
	RunService.PreSimulation:Connect(update)
end

return ObstacleController
