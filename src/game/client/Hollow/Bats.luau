--!strict
-- Fledermausschwarm (Tag BatSwarm): ein Schwarm fliegt eine Bahn hin und zurück (Mode
-- "Path", P1 … Pn) oder kreist (Mode "Circle", Center + Radius). Über die Server-Zeit –
-- im Koop sehen alle denselben Schwarm. Berührung der Schwarm-Mitte trifft; auf dem Besen
-- schubst ein Treffer nur zurück (Broom fragt Bats.touching).
-- Die einzelnen Fledermäuse ("Bat1" …) flattern um die Mitte; weiter weg als AnimateRange
-- bleibt der Schwarm stehen (nur Optik), auf niedriger Grafikstufe schlagen die Flügel nicht.
-- Die Bahn ist eine weiche Kurve (Catmull-Rom), der Schwarm dreht an den Enden in einem Bogen
-- um. Jede Fledermaus hat ihren eigenen Takt: schlägt etwas schneller oder langsamer, gleitet
-- ab und zu mit ausgebreiteten Flügeln, hebt sich beim Abschlag, legt sich in die Kurven.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local HollowCore = require(Shared.Gameplay.HollowCore)
local HollowMechanics = require(Shared.Config.HollowMechanics)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Bats

-- localRest: Ruhelage relativ zum Drehpunkt (fest, einmal ausgerechnet)
type Wing = { part: BasePart, rest: CFrame, hinge: Vector3, side: number, localRest: CFrame }
type Bat = {
	model: Model,
	offset: Vector3, -- fester Platz im Schwarm
	phase: number,
	flap: number, -- eigenes Schlagtempo (Faktor)
	beat: number, -- Flügelschlag-Phase (läuft mit dem eigenen Tempo)
	glide: number, -- 0 = schlägt, 1 = gleitet (geglättet)
	roll: number, -- Schräglage (geglättet, Bogenmaß)
	last: Vector3, -- letzte Lage (für die Kurve)
	wings: { Wing },
	body: { BasePart }, -- übrige Teile mit Lage relativ zum Pivot
	rests: { CFrame },
}
type Swarm = {
	model: Model,
	mode: string,
	path: HollowCore.Path?,
	center: Vector3,
	radius: number,
	speed: number,
	phase: number,
	spread: number,
	bats: { Bat },
	position: Vector3, -- aktuelle Mitte
	heading: Vector3,
	facing: Vector3, -- geglättete Flugrichtung (für die Anordnung und die Drehung)
}

local Bats = {}

local swarms: { [Instance]: Swarm } = {}

-- Flügel an der Schulter drehen: Drehpunkt = Attribut Hinge oder innere Kante
local function wingOf(part: BasePart, pivot: CFrame, side: number): Wing
	local rest = pivot:ToObjectSpace(part.CFrame)
	local hinge = part:GetAttribute("Hinge")
	-- HollowBat (build_hollow_characters.py): Schultern bei (±0.3, 0.18, 0.12)
	local known = if string.sub(part.Name, 1, 9) == "HollowBat"
		then Vector3.new(side * 0.3, 0.18, 0.12)
		else nil
	local point = if typeof(hinge) == "Vector3"
		then hinge
		elseif known then known
		else rest.Position - Vector3.new(side * part.Size.X * 0.45, 0, 0)
	return {
		part = part,
		rest = rest,
		hinge = point,
		side = side,
		localRest = CFrame.new(point):Inverse() * rest,
	}
end

-- Alle Teile eines Bildes gehen gesammelt in ein BulkMoveTo (statt jedes einzeln zu setzen)
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function batOf(model: Model, index: number, spread: number): Bat
	local pivot = model:GetPivot()
	local wings = {}
	local body, rests = {}, {}
	for _, part in Common.parts(model) do
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		local name = part.Name
		if string.find(name, "WingL") then
			table.insert(wings, wingOf(part, pivot, -1))
		elseif string.find(name, "WingR") then
			table.insert(wings, wingOf(part, pivot, 1))
		else
			table.insert(body, part)
			table.insert(rests, pivot:ToObjectSpace(part.CFrame))
		end
	end
	-- fester, gleichmäßig gestreuter Platz (goldener Winkel)
	local angle = index * 2.399
	local r = spread * math.sqrt((index - 0.5) / 8)
	return {
		model = model,
		offset = Vector3.new(math.cos(angle) * r, math.sin(index * 1.7) * spread * 0.4, math.sin(angle) * r),
		phase = index * 0.83,
		flap = 0.86 + ((index * 0.37) % 1) * 0.3,
		beat = index * 1.9,
		glide = 0,
		roll = 0,
		last = pivot.Position,
		wings = wings,
		body = body,
		rests = rests,
	}
end

function Bats.add(instance: Instance)
	if not instance:IsA("Model") or swarms[instance] then
		return
	end
	local spread = Common.attr(instance, "Spread", Config.Spread)
	local bats = {}
	local index = 0
	for _, child in instance:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 3) == "Bat" then
			index += 1
			table.insert(bats, batOf(child, index, spread))
		end
	end
	local mode = Common.attr(instance, "Mode", "Path")
	local points = HollowCore.readPoints(instance)
	local center = Common.attr(instance, "Center", instance:GetPivot().Position)
	swarms[instance] = {
		model = instance,
		mode = mode,
		path = if #points >= 3
			then HollowCore.smooth(points, 2)
			elseif #points == 2 then HollowCore.path(points)
			else nil,
		center = center,
		radius = Common.attr(instance, "Radius", 12),
		speed = Common.attr(instance, "Speed", if mode == "Circle" then Config.CircleSpeed else Config.Speed),
		phase = Common.attr(instance, "Phase", 0),
		spread = spread,
		bats = bats,
		position = center,
		heading = Vector3.new(0, 0, -1),
		facing = Vector3.new(0, 0, -1),
	}
	local first = bats[1]
	local primary = first
		and (first.model.PrimaryPart or first.model:FindFirstChildWhichIsA("BasePart", true))
	if primary then
		AudioController.loopAt("HwBatFlutter", primary, 55)
	end
end

function Bats.remove(instance: Instance)
	swarms[instance] = nil
end

function Bats.clear()
	table.clear(swarms)
end

-- Mitte und Flugrichtung eines Schwarms zur Server-Zeit now
local function locate(swarm: Swarm, now: number): (Vector3, Vector3)
	local path = swarm.path
	if swarm.mode == "Circle" or not path then
		local angle = math.rad(swarm.speed * now + swarm.phase * 360)
		local r = swarm.radius
		local position = swarm.center
			+ Vector3.new(math.cos(angle) * r, math.sin(angle * 2) * 1.2, math.sin(angle) * r)
		local heading = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			* (if swarm.speed >= 0 then 1 else -1)
		return position, heading
	end
	local travelled = now * swarm.speed + swarm.phase * path.length * 2
	local distance = HollowCore.pingPong(path, travelled)
	local position, direction = HollowCore.at(path, distance)
	local cycle = travelled % (path.length * 2)
	return position, if cycle <= path.length then direction else -direction
end

-- Trifft ein Schwarm diesen Punkt? (für den Besenflug)
function Bats.touching(position: Vector3, radius: number): boolean
	for _, swarm in swarms do
		if (swarm.position - position).Magnitude < Config.HitRadius + radius then
			return true
		end
	end
	return false
end

function Bats.update(frame: Common.Frame)
	local now, clock, dt = frame.now, frame.clock, frame.dt
	local eye = frame.camera.Position
	local flap = GraphicsController.getPreset().WorldAnimation ~= "Reduced"
	local turnAlpha = 1 - math.exp(-3.2 * dt)
	table.clear(moveParts)
	table.clear(moveFrames)
	local count = 0
	for _, swarm in swarms do
		if not swarm.model.Parent then
			continue
		end
		local position, heading = locate(swarm, now)
		swarm.position, swarm.heading = position, heading

		-- Berührung (zu Fuß; auf dem Besen entscheidet Broom)
		if
			frame.alive
			and frame.root
			and not frame.riding
			and (frame.position - position).Magnitude < Config.HitRadius + 1
		then
			if Common.hurt("Bats") then
				AudioController.playAt("HwBatHit", position, 1, 80)
			end
		end

		if (position - eye).Magnitude > Config.AnimateRange then
			continue
		end
		-- an den Enden der Bahn kehrt der Schwarm im Bogen um statt auf der Stelle
		local flatHeading = Vector3.new(heading.X, 0, heading.Z)
		if flatHeading.Magnitude > 0.01 then
			local blended = swarm.facing:Lerp(flatHeading.Unit, turnAlpha)
			if blended.Magnitude < 0.05 then
				-- (genau gegenüber: seitlich ausweichen, damit er wirklich einen Bogen fliegt)
				blended = swarm.facing:Cross(Vector3.yAxis) * 0.2 + swarm.facing * 0.01
			end
			swarm.facing = blended.Unit
		end
		local face = CFrame.lookAt(Vector3.zero, swarm.facing)
		for _, bat in swarm.bats do
			local t = clock * 1.3 + bat.phase
			-- jede Fledermaus taumelt um ihren Platz (Rauschen statt reiner Sinus: nie im Takt)
			local jitter = Vector3.new(
				math.noise(t * 0.7, bat.phase, 0.5) * 1.6,
				math.noise(bat.phase, t * 0.9, 3.1) * 1.2,
				math.noise(5.3, bat.phase, t * 0.6) * 1.6
			)
			-- Flügelschlag: eigenes Tempo, ab und zu gleiten (Flügel ausgebreitet)
			local wantGlide = if math.noise(t * 0.25, bat.phase * 3.7, 7.7) > 0.28 then 1 else 0
			bat.glide += (wantGlide - bat.glide) * (1 - math.exp(-4 * dt))
			bat.beat += Config.FlapSpeed * bat.flap * (1 - bat.glide * 0.85) * dt
			local wave = math.sin(bat.beat)
			-- Abschlag kräftig und schnell, Aufschlag weicher; gleitend nur leichtes Zittern
			local stroke = (if wave > 0 then wave ^ 0.7 else -((-wave) ^ 1.3)) * (1 - bat.glide)
				+ 0.15 * bat.glide
			-- der Körper hebt sich beim Abschlag
			local lift = -math.cos(bat.beat) * 0.14 * (1 - bat.glide)
			local spot = position + face:VectorToWorldSpace(bat.offset + jitter) + Vector3.new(0, lift, 0)
			-- Schräglage aus der eigenen Kurve (seitliche Bewegung), Nase folgt dem Steigen
			local moved = (spot - bat.last) / math.max(dt, 1e-3)
			bat.last = spot
			local side = face.RightVector:Dot(moved)
			local climb = math.clamp(moved.Y * 0.05, -0.4, 0.4)
			bat.roll += (math.clamp(-side * 0.035, -0.7, 0.7) - bat.roll) * (1 - math.exp(-6 * dt))
			local pivot = CFrame.new(spot)
				* face.Rotation
				* CFrame.Angles(
					climb + math.noise(t * 0.5, 2.2, bat.phase) * 0.25,
					math.noise(t * 0.4, bat.phase, 9.1) * 0.5,
					bat.roll
				)
			for index, part in bat.body do
				count += 1
				moveParts[count] = part
				moveFrames[count] = pivot * bat.rests[index]
			end
			local beat = if flap then stroke * 0.95 else 0.3
			for _, wing in bat.wings do
				local hinge = pivot * CFrame.new(wing.hinge)
				-- (Flügel falten sich beim Aufschlag etwas nach hinten)
				local sweep = math.max(0, stroke) * 0.35
				count += 1
				moveParts[count] = wing.part
				moveFrames[count] = hinge
					* CFrame.Angles(0, sweep * wing.side, beat * wing.side)
					* wing.localRest
			end
		end
	end
	if count > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Bats
