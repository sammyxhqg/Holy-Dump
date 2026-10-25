--!strict
-- Himmelsbeben: acht Spieler auf einer riesigen Sternenuhr hoch im Himmel, jeder für sich.
-- Alle 20 Sekunden dreht sich der Himmel ("Himmelsdrehung"), 3 Sekunden vorher angesagt
-- (der Uhrzeiger fegt über die Insel und zeigt auf das Kommende, Grollen, Countdown-Ring),
-- dann dreht sich die ganze Insel ein Stück weiter und eines von sechs Ereignissen beginnt:
--   Tilt     Kippen: die Insel neigt sich ~18° zu einer Seite, Figuren rutschen bergab
--   Light    Leicht: wenig Schwerkraft, riesige Sprünge (der Client jedes Spielers)
--   Meteors  Meteorschauer: Einschlagkreise leuchten 1.5 s vorher auf, der Einschlag stößt weg
--   Rings    Ringdrehung: die Kränze drehen sich gegeneinander und tragen alle mit
--   Bridges  Sternbrücken: Inselchen mit Kraftsternen tauchen auf und verschwinden wieder;
--            der Kraftstern macht die eigenen Sternenschüsse 6 s lang zum Superstoß
--   Break    Bruch: Segmente der Kränze bekommen Risse, wackeln und stürzen ab
-- Geschubst wird mit dem Sternenschuss (Schild blockt). Wer fällt, wird zum Geist-Stern unter
-- der Insel und lässt Sternschnuppen auf die Überlebenden fallen (Absicht "Ghost", 6 s
-- Abklingzeit, nur Stoß). Punkte: 1 je überlebter Sekunde + 25 je Absturz, den man (bis 4 s
-- vorher) verursacht hat. Wer zuletzt steht, gewinnt; ist die Zeit um, zählen die Punkte.
--
-- Die Insel bewegt sich nur auf den Clients (aus der Serverzeit, SkyquakeCore); der Server
-- rechnet dieselbe Lage für Bots, Einschläge und die Sternpunkte (die setzt er selbst, damit
-- der Sternenschuss von der richtigen Stelle fliegt). Map: tools/studio/arena/quake_clock.luau.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Movement = require(Shared.Config.Movement)
local RankCore = require(Shared.Gameplay.RankCore)
local Core = require(Shared.Gameplay.SkyquakeCore)

local ConstellationService = require(ServerScriptService.Server.Services.ConstellationService)

local QuakeBots = require(script.Parent.Parent.Bots.Skyquake)
local Types = require(script.Parent.Parent.Types)

local POINT_TAG = "SF_StarPoint"
local POINT_RATE = 0.1 -- so oft gehen bewegte Sternpunkte an die Clients
local TAU = math.pi * 2

type Node = QuakeBots.NodeInfo
type Point = QuakeBots.Point
type Impact = QuakeBots.Impact

return function(match: Types.Match): Types.Rules
	local settings = Config.Skyquake
	local level = match.Level
	local graph = match.Graph
	local random = match.Random

	local geometry = Core.read(level)
	if not geometry then
		warn("[Skyquake] Map ohne Insel-Attribute (QuakeCenter, QuakeCore, QuakeRings)")
		geometry = {
			Center = Vector3.zero,
			Core = 15,
			Rings = { { Inner = 15.8, Outer = 27, Count = 8 } },
			Islets = {},
		}
	end
	local geo = geometry :: Core.Geometry
	local center = geo.Center
	local ringCount = #geo.Rings

	---------------------------------------------------------------------------
	-- Map lesen
	---------------------------------------------------------------------------

	local spawns: { [number]: CFrame } = {}
	local ghostBox = CFrame.new(center + Vector3.new(0, 3.2, -1300))
	local starPoints: { Point } = {}
	local pointParts: { BasePart } = {}
	local pointFrames: { CFrame } = {}
	local solids: { [string]: { BasePart } } = {} -- "k:s" bzw. "I<i>"/"B<i>" -> Kollisionsteile
	local segmentPoints: { [string]: { BasePart } } = {}

	local function groupKey(holder: Instance): string?
		local kind = holder:GetAttribute("QuakeGroup")
		if kind == "Ring" then
			return `{holder:GetAttribute("QuakeRing")}:{holder:GetAttribute("QuakeSeg")}`
		elseif kind == "Islet" then
			return `I{holder:GetAttribute("QuakeIslet")}`
		elseif kind == "Bridge" then
			return `B{holder:GetAttribute("QuakeIslet")}`
		end
		return nil
	end

	local island = level:FindFirstChild("QuakeIsland")
	if island then
		for _, holder in island:GetChildren() do
			local key = groupKey(holder)
			local ring = if holder:GetAttribute("QuakeGroup") == "Ring"
				then holder:GetAttribute("QuakeRing") :: number
				else 0
			for _, part in holder:GetDescendants() do
				if not part:IsA("BasePart") then
					continue
				end
				if key and part:GetAttribute("QuakeSolid") == true then
					local list = solids[key] or {}
					solids[key] = list
					table.insert(list, part)
				end
				if CollectionService:HasTag(part, POINT_TAG) then
					local offset = part:GetAttribute("QuakeLocal")
					table.insert(starPoints, {
						Part = part,
						Ring = ring,
						Local = if typeof(offset) == "Vector3" then offset else part.Position - center,
					})
					table.insert(pointParts, part)
					table.insert(pointFrames, part.CFrame)
					if key then
						local list = segmentPoints[key] or {}
						segmentPoints[key] = list
						table.insert(list, part)
					end
				end
			end
		end
	end
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			local slot = item:GetAttribute("ArenaSpawn")
			if type(slot) == "number" then
				spawns[slot] = item.CFrame
			elseif item:GetAttribute("QuakeGhostBox") == true then
				ghostBox = item.CFrame
			end
		end
	end

	-- Knoten: in welcher Gruppe, Lage darin
	local nodes: { [number]: Node } = {}
	local nodesByKey: { [string]: { number } } = {}
	for id, navNode in graph.Nodes do
		local part = navNode.Part
		local offset = part:GetAttribute("QuakeLocal")
		local info: Node = {
			Id = id,
			Ring = (part:GetAttribute("QuakeRing") :: number?) or 0,
			Seg = (part:GetAttribute("QuakeSeg") :: number?) or 0,
			Islet = (part:GetAttribute("QuakeIslet") :: number?) or 0,
			Local = if typeof(offset) == "Vector3" then offset else navNode.Base - center,
		}
		nodes[id] = info
		local key = if info.Islet > 0
			then `I{info.Islet}`
			elseif info.Ring > 0 then `{info.Ring}:{info.Seg}`
			else "Core"
		local list = nodesByKey[key] or {}
		nodesByKey[key] = list
		table.insert(list, id)
	end

	---------------------------------------------------------------------------
	-- Zustand
	---------------------------------------------------------------------------

	local motion = Core.motion(ringCount)
	local pose = Core.newPose(ringCount)
	local previous = Core.newPose(ringCount)
	local broken: { [string]: boolean } = {}
	local brokenList: { string } = {}
	local cracking: { [string]: number } = {} -- Segment -> Absturz (Serverzeit)
	local islets: { [number]: boolean } = {}
	local isletUntil: { [number]: number } = {}
	local stars: { [number]: boolean } = {} -- Kraftstern auf Inselchen i noch da
	local impacts: { Impact } = {}
	local timers: { { At: number, Run: () -> () } } = {}
	local nextWarn = math.huge
	local turns = 0
	local bag: { string } = {}
	local lastKind: string? = nil
	local upcoming: { Kind: string, At: number }? = nil
	local lightUntil = 0
	local outCount = 0
	local pointsDirty = true
	local nextPointPush = 0

	local function now(): number
		return workspace:GetServerTimeNow()
	end

	local function data(member: Types.Member): { [string]: any }
		local own = member.Data
		if own.Takes == nil then
			own.Takes = 0
			own.Pushes = 0
			own.GhostReady = 0
		end
		return own
	end

	local function alive(): { Types.Member }
		local list = {}
		for _, member in match.Members do
			if not member.Out and not member.Left then
				table.insert(list, member)
			end
		end
		return list
	end

	local function survived(member: Types.Member): number
		local own = data(member)
		if own.OutAt then
			return own.OutAt
		end
		return math.clamp(now() - match.GoAt, 0, match.Mode.Time)
	end

	local function score(member: Types.Member): number
		return Core.points(survived(member), data(member).Takes, settings.Takedown)
	end

	local function progress(): number
		return math.clamp((now() - match.GoAt) / match.Mode.Time, 0, 1)
	end

	local function after(at: number, run: () -> ())
		table.insert(timers, { At = at, Run = run })
	end

	-- Rahmen der Gruppe eines Knotens (oder Sternpunkts)
	local function frameOf(ring: number, which: Core.Pose): CFrame
		return if ring > 0 then which.Rings[ring] else which.Island
	end

	local function updateNodes()
		for id, info in nodes do
			local navNode = graph.Nodes[id]
			navNode.Base = frameOf(info.Ring, pose):PointToWorldSpace(info.Local)
		end
	end

	-- Bewegt sich gerade etwas? (dann gehen die Sternpunkte öfter an die Clients)
	local function moving(t: number): boolean
		local function active(tween: Core.Tween): boolean
			return t >= tween.T0 - 0.1 and t <= tween.T1 + 0.1
		end
		if active(motion.Yaw) or (t >= motion.Tilt.T0 - 0.1 and t <= motion.Tilt.T1 + 0.1) then
			return true
		end
		for _, tween in motion.Rings do
			if active(tween) then
				return true
			end
		end
		return false
	end

	local function pushPoints()
		for index, point in starPoints do
			pointFrames[index] = CFrame.new(frameOf(point.Ring, pose):PointToWorldSpace(point.Local))
		end
		workspace:BulkMoveTo(pointParts, pointFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	local function setSolid(key: string, solid: boolean)
		for _, part in solids[key] or {} do
			part.CanCollide = solid
			part.CanQuery = solid
		end
	end

	local function setNodesGone(key: string, gone: boolean)
		for _, id in nodesByKey[key] or {} do
			graph.Nodes[id].Part:SetAttribute("Gone", if gone then true else nil)
		end
	end

	---------------------------------------------------------------------------
	-- Ausscheiden, Wertung
	---------------------------------------------------------------------------

	-- silent: gegangen (keine Meldung "gefallen", der Rahmen meldet das Verlassen)
	---------------------------------------------------------------------------
	-- Wiederholung (Highlight): der Absturz steht erst an der Abgrund-Höhe fest – Sekunden nach
	-- dem Stoß. Darum meldet der Modus den Moment selbst, sobald jemand neben der Insel tiefer
	-- als DOOM unter die Fläche gefallen ist (von dort rettet ihn auch kein Doppelsprung mehr):
	-- dann liegt der Stoß knapp vor dem Moment, mitten in der Zeitlupe.
	---------------------------------------------------------------------------

	local DOOM = 9 -- Studs unter der Fläche, neben der Insel
	local COMBO = 8 -- Sekunden: zweiter Absturz desselben Schubsers = Doppelschlag

	-- Stand auf der Insel merken (Ort, an dem er zuletzt sicher stand) und Absturz erkennen
	local function watchFalls()
		for _, member in alive() do
			local position = match.positionOf(member)
			if not position then
				continue
			end
			local own = data(member)
			local kind, _, _, height = Core.locate(geo, pose, position, broken, islets)
			if kind and height > -2 and height < 6 then
				own.SafeP = position
				own.Doomed = nil
			elseif not kind and height < -DOOM and not own.Doomed then
				own.Doomed = true
				local others = #alive() - 1
				local by = own.LastHitBy and match.ById[own.LastHitBy]
				local spot = own.SafeP or position
				if by and by ~= member and os.clock() - (own.LastHitAt or 0) <= settings.Credit then
					local mine = data(by)
					local ghostly = own.HitGhost == true
					local final = others <= 1 and #match.Members >= 2
					local score = 60
						+ (if ghostly then 20 else 0)
						+ (if own.HitSuper then 10 else 0)
						+ (if final then 30 elseif others == 2 then 12 else 0)
						+ (if mine.LastTakeAt and now() - mine.LastTakeAt <= COMBO then 10 else 0)
					mine.LastTakeAt = now()
					match.highlight(
						if final then "LastPush" elseif ghostly then "GhostTakedown" else "Takedown",
						{
							Id = by.Id,
							Victim = member.Id,
							victim = member.Name,
							name = by.Name,
							P = spot, -- Inselrand, über den er flog (Kamera)
							Hit = own.HitP, -- dort traf ihn der Stoß
							HitAt = own.HitT, -- Serverzeit des Stoßes (Einschlag-Blitz in der Wiederholung)
							Fall = position,
							Ghost = ghostly,
							Super = own.HitSuper == true,
							Final = final,
						},
						score
					)
				else
					-- allein gepurzelt (Kippen, Bruch, Meteor)
					local blasted = own.BlastT and now() - own.BlastT <= settings.Credit
					-- (eigene Art "Tumble": das Feed-Ereignis "Fell" kommt erst an der Abgrund-Höhe
					-- und würde den Moment sonst dorthin verschieben)
					match.highlight(
						"Tumble",
						{
							Id = member.Id,
							Victim = member.Id,
							name = member.Name,
							P = spot,
							Hit = if blasted then own.BlastP else nil,
							HitAt = if blasted then own.BlastT else nil,
							Fall = position,
							Final = others <= 1 and #match.Members >= 2,
						},
						30
							+ (if others <= 1 and #match.Members >= 2 then 15 else 0)
							+ (if blasted then 8 else 0)
					)
				end
			end
		end
	end

	local function knockOut(member: Types.Member, silent: boolean?)
		local own = data(member)
		if own.OutAt then
			return
		end
		outCount += 1
		own.OutAt = math.clamp(now() - match.GoAt, 0, match.Mode.Time)
		own.OutOrder = outCount
		own.GhostReady = now() + 2
		-- wer ihn kurz davor geschubst hat (Sternenschuss oder Sternschnuppe), bekommt den Absturz
		local by = own.LastHitBy and match.ById[own.LastHitBy]
		if by and by ~= member and os.clock() - (own.LastHitAt or 0) <= settings.Credit then
			data(by).Takes += 1
			match.event("Takedown", { Id = member.Id, By = by.Id, P = own.SafeP })
		elseif not silent then
			match.event("Fell", { Id = member.Id, P = own.SafeP })
		end
	end

	---------------------------------------------------------------------------
	-- Einschläge (Meteore und Sternschnuppen der Geister)
	---------------------------------------------------------------------------

	local function impact(hit: Impact)
		local world = pose.Island:PointToWorldSpace(hit.Local)
		for _, member in alive() do
			local position = match.positionOf(member)
			if not position then
				continue
			end
			local offset = position - world
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude > hit.Radius or math.abs(offset.Y) > 7 then
				continue
			end
			if ConstellationService.isShielded(position + Vector3.new(0, 2, 0)) then
				match.event("Blocked", { Id = member.Id, P = position, Ghost = hit.By ~= nil })
				continue
			end
			local direction = if flat.Magnitude > 0.4
				then flat
				else Vector3.new(random:NextNumber(-1, 1), 0, random:NextNumber(-1, 1))
			-- näher an der Mitte des Einschlags = kräftiger
			local strength = hit.Speed * (0.75 + 0.25 * (1 - flat.Magnitude / hit.Radius))
			match.push(member, direction, strength, hit.Lift, 0.5)
			local own = data(member)
			if hit.By then
				own.LastHitBy = hit.By
				own.LastHitAt = os.clock()
				own.HitP = position
				own.HitT = now()
				own.HitGhost = true
				own.HitSuper = false
				local shooter = match.ById[hit.By]
				if shooter then
					data(shooter).Pushes += 1
				end
			else
				-- Meteor: für die Wiederholung (Absturz ohne Schubser)
				own.BlastP = position
				own.BlastT = now()
			end
		end
	end

	-- Einschlag ankündigen: Kreis auf der Insel (Lage im Insel-Rahmen), At = Einschlag
	local function telegraph(kind: string, localPoint: Vector3, delay: number, by: number?)
		local isGhost = kind == "GhostShot"
		local radius = if isGhost then settings.Ghost.Radius else settings.Meteors.Radius
		local hit: Impact = {
			Local = Vector3.new(localPoint.X, 0, localPoint.Z),
			At = now() + delay,
			Radius = radius,
			Speed = if isGhost then settings.Ghost.Speed else settings.Meteors.Speed,
			Lift = if isGhost then settings.Ghost.Lift else settings.Meteors.Lift,
			By = by,
		}
		table.insert(impacts, hit)
		match.message(kind, { Id = by, Local = hit.Local, At = hit.At, Radius = radius })
	end

	-- zufälliger fester Punkt der Insel (Insel-Rahmen)
	local function randomSpot(): Vector3?
		local outer = geo.Rings[ringCount].Outer - 2
		for _ = 1, 12 do
			local radius = math.sqrt(random:NextNumber(0.02, 1)) * outer
			local angle = random:NextNumber(0, TAU)
			local localPoint = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			local kind = Core.locate(geo, pose, pose.Island:PointToWorldSpace(localPoint), broken, islets)
			if kind then
				return localPoint
			end
		end
		return nil
	end

	local function dropMeteor()
		local target: Vector3? = nil
		if random:NextNumber() < settings.Meteors.Aimed then
			local list = alive()
			if #list > 0 then
				local victim = list[random:NextInteger(1, #list)]
				-- jedes zweite Mal dorthin, wo die meisten beieinander stehen
				if random:NextNumber() < 0.5 then
					local most = -1
					for _, member in list do
						local spot = match.positionOf(member)
						local near = 0
						for _, other in list do
							local there = match.positionOf(other)
							if spot and there and other ~= member and (there - spot).Magnitude < 9 then
								near += 1
							end
						end
						if near > most then
							victim, most = member, near
						end
					end
				end
				local position = match.positionOf(victim)
				if position then
					local localPoint = pose.Island:PointToObjectSpace(position)
					target = localPoint
						+ Vector3.new(random:NextNumber(-2.5, 2.5), 0, random:NextNumber(-2.5, 2.5))
				end
			end
		end
		local spot = target or randomSpot()
		if spot then
			telegraph("Meteor", spot, settings.Meteors.Telegraph, nil)
		end
	end

	-- Sternschnuppe eines Geists: target = Weltpunkt; false, wenn er nicht auf die Insel zielt
	local function ghostShot(member: Types.Member, target: Vector3): boolean
		local own = data(member)
		local t = now()
		if t < (own.GhostReady or 0) then
			return false
		end
		local localPoint = pose.Island:PointToObjectSpace(target)
		local flat = Vector3.new(localPoint.X, 0, localPoint.Z)
		if
			flat.Magnitude > geo.Rings[ringCount].Outer + settings.Ghost.Reach
			or math.abs(localPoint.Y) > 30
		then
			return false
		end
		own.GhostReady = t + settings.Ghost.Cooldown
		telegraph("GhostShot", flat, settings.Ghost.Telegraph, member.Id)
		match.message("GhostReady", { Until = own.GhostReady }, member)
		return true
	end

	---------------------------------------------------------------------------
	-- Ereignisse
	---------------------------------------------------------------------------

	local function breakSegment(key: string)
		if broken[key] then
			return
		end
		broken[key] = true
		cracking[key] = nil
		table.insert(brokenList, key)
		setSolid(key, false)
		setNodesGone(key, true)
		for _, id in nodesByKey[key] or {} do
			graph.Nodes[id].Part:SetAttribute("Warn", nil)
		end
		-- Sternpunkte darauf sind mit abgestürzt
		for _, part in segmentPoints[key] or {} do
			part:SetAttribute("Eaten", true)
		end
	end

	-- Segmente für einen Bruch: außen lieber als innen, dort wo Leute stehen lieber
	local function pickSegments(count: number): { { number } }
		local weights: { [string]: number } = {}
		local candidates: { string } = {}
		local late = progress() > 0.45
		for ringIndex, ring in geo.Rings do
			if ringIndex == 1 and not late then
				continue
			end
			for segment = 1, ring.Count do
				local key = `{ringIndex}:{segment}`
				if not broken[key] and not cracking[key] then
					table.insert(candidates, key)
					weights[key] = ringIndex
				end
			end
		end
		for _, member in alive() do
			local position = match.positionOf(member)
			if position then
				local kind, ringIndex, segment = Core.locate(geo, pose, position, broken, islets)
				local key = `{ringIndex}:{segment}`
				if kind == "Ring" and weights[key] then
					weights[key] += 2
				end
			end
		end
		local picked = {}
		for _ = 1, count do
			local total = 0
			for _, key in candidates do
				total += weights[key] or 0
			end
			if total <= 0 then
				break
			end
			local roll = random:NextNumber(0, total)
			for index, key in candidates do
				roll -= weights[key]
				if roll <= 0 then
					local ringIndex, segment = string.match(key, "^(%d+):(%d+)$")
					table.insert(picked, { tonumber(ringIndex) :: number, tonumber(segment) :: number })
					table.remove(candidates, index)
					break
				end
			end
		end
		return picked
	end

	local function setIslet(index: number, on: boolean)
		islets[index] = if on then true else nil
		setSolid(`I{index}`, on)
		setSolid(`B{index}`, on)
		setNodesGone(`I{index}`, not on)
		if not on then
			stars[index] = nil
			isletUntil[index] = nil
		end
	end

	local function nextKind(): string
		if #bag == 0 then
			local events = settings.Events
			for _, kind in events do
				table.insert(bag, kind)
			end
			if turns >= #events then
				table.insert(bag, "Break")
			end
			for index = #bag, 2, -1 do
				local other = random:NextInteger(1, index)
				bag[index], bag[other] = bag[other], bag[index]
			end
			-- nicht zweimal dasselbe hintereinander
			if bag[#bag] == lastKind and #bag > 1 then
				bag[#bag], bag[1] = bag[1], bag[#bag]
			end
		end
		local kind = table.remove(bag) :: string
		-- ohne Inselchen in der Map keine Sternbrücken
		if kind == "Bridges" and #geo.Islets == 0 then
			kind = "Meteors"
		end
		lastKind = kind
		return kind
	end

	-- Zeigerwinkel, unter dem der Uhrzeiger zum Polarwinkel phi im Insel-Rahmen zeigt
	-- (Angles(0, h, 0) dreht +X auf den Polarwinkel -h)
	local function handFor(phi: number, at: number): Core.Tween
		local current = Core.value(motion.Hand, now())
		local target = -phi
		local delta = (target - current) % TAU
		-- erst eine ganze Runde fegen, dann auf das Ziel
		return { A = current, D = delta + TAU, T0 = now(), T1 = at - 0.15 }
	end

	local function announce()
		local t = now()
		local at = t + settings.Warn
		local kind = nextKind()
		turns += 1
		local info: { [string]: any } = { Kind = kind, At = at, Turn = turns }
		-- die ganze Insel dreht sich ein Stück weiter
		local yaw = math.rad(settings.TurnYaw) * (if random:NextNumber() < 0.5 then -1 else 1)
		motion.Yaw = Core.continue(motion.Yaw, yaw, at, at + settings.TurnTime)
		local yawAt = Core.value(motion.Yaw, at + settings.TurnTime)
		local pointAt: number? = nil
		local share = progress()

		if kind == "Tilt" then
			local tilt = settings.Tilt
			local dir = random:NextNumber(0, TAU)
			local from = at + 0.4
			motion.Tilt = {
				Dir = dir,
				Amount = math.rad(tilt.Angle),
				T0 = from,
				T1 = from + tilt.Ramp * 2 + tilt.Hold,
				Ramp = tilt.Ramp,
			}
			-- der Zeiger zeigt bergab (Polarwinkel im Insel-Rahmen nach der Drehung)
			pointAt = dir + yawAt
		elseif kind == "Light" then
			info.From = at
			info.Until = at + settings.Light.Time
			info.Gravity = settings.Light.Gravity
			after(at, function()
				lightUntil = at + settings.Light.Time
			end)
		elseif kind == "Meteors" then
			local count = math.floor(
				settings.Meteors.Count[1]
					+ (settings.Meteors.Count[2] - settings.Meteors.Count[1]) * share
					+ 0.5
			)
			for index = 1, count do
				local drop = at
					+ 0.3
					+ (index - 1) / count * settings.Meteors.Time
					+ random:NextNumber(0, 0.4)
				after(drop - settings.Meteors.Telegraph, dropMeteor)
			end
		elseif kind == "Rings" then
			local spin = if random:NextNumber() < 0.5 then -1 else 1
			for index, tween in motion.Rings do
				local turn = settings.Rings.Turn[index] or 90
				motion.Rings[index] =
					Core.continue(tween, math.rad(turn) * spin, at + 0.6, at + 0.6 + settings.Rings.Time)
			end
		elseif kind == "Bridges" then
			local bridges = settings.Bridges
			local options = {}
			for index in geo.Islets do
				table.insert(options, index)
			end
			local chosen = {}
			for _ = 1, math.min(bridges.Count, #options) do
				table.insert(chosen, table.remove(options, random:NextInteger(1, #options)))
			end
			local from = at + 0.3
			local untilAt = from + bridges.Rise + bridges.Time
			info.Islets = chosen
			info.From = from
			info.Until = untilAt
			info.Blink = bridges.Blink
			if chosen[1] then
				pointAt = geo.Islets[chosen[1]].Angle
			end
			after(from, function()
				for _, index in chosen do
					setIslet(index, true)
					stars[index] = true
					isletUntil[index] = untilAt
				end
			end)
			after(untilAt, function()
				for _, index in chosen do
					setIslet(index, false)
				end
			end)
		elseif kind == "Break" then
			local range = settings.Break.Segments
			local count = math.floor(range[1] + (range[2] - range[1]) * share + 0.5)
			local picked = pickSegments(math.max(1, count))
			local fallAt = at + settings.Break.Telegraph
			info.Segments = picked
			info.FallAt = fallAt
			for _, pair in picked do
				local key = `{pair[1]}:{pair[2]}`
				cracking[key] = fallAt
				for _, id in nodesByKey[key] or {} do
					graph.Nodes[id].Part:SetAttribute("Warn", true)
				end
			end
			local first = picked[1]
			if first then
				-- Mitte des Segments im Insel-Rahmen (zur Zeit der Ansage)
				local ring = geo.Rings[first[1]]
				local ringAngle = Core.value(motion.Rings[first[1]], at)
				pointAt = Core.segmentAngle(ring, first[2]) - ringAngle
			end
			after(fallAt, function()
				for _, pair in picked do
					breakSegment(`{pair[1]}:{pair[2]}`)
				end
			end)
		end

		motion.Hand = handFor(pointAt or (Core.value(motion.Hand, t) * -1 + math.pi), at)
		info.Motion = motion
		upcoming = { Kind = kind, At = at }
		match.message("Warn", info)
		after(at, function()
			match.message("Turn", { Kind = kind, At = at, Turn = turns })
			upcoming = nil
		end)
		local every = if at - match.GoAt >= match.Mode.Time - 60 then settings.EveryLate else settings.Every
		nextWarn = at + every - settings.Warn
	end

	---------------------------------------------------------------------------
	-- Bots
	---------------------------------------------------------------------------

	local world: QuakeBots.World = {
		geometry = geo,
		pose = pose,
		previous = previous,
		broken = broken,
		islets = islets,
		stars = stars,
		cracking = cracking,
		impacts = impacts,
		nodes = nodes,
		isLight = function(): boolean
			return now() < lightUntil
		end,
		isletEnds = isletUntil,
		points = starPoints,
		score = score,
		ghostShot = ghostShot,
		fell = function(member: Types.Member)
			knockOut(member)
			match.eliminate(member, "Fall")
		end,
	}
	local bots = QuakeBots.new(match, world)

	---------------------------------------------------------------------------
	-- Regeln
	---------------------------------------------------------------------------

	local rules = {} :: Types.Rules

	function rules.spawn(member: Types.Member): CFrame
		data(member)
		return spawns[member.Slot] or spawns[1] or CFrame.new(center + Vector3.new(0, 3.2, 30))
	end

	function rules.begin()
		local t = now()
		nextWarn = match.GoAt + settings.First - settings.Warn
		for index in geo.Islets do
			setIslet(index, false)
		end
		Core.pose(motion, center, t, pose)
		Core.pose(motion, center, t, previous)
		updateNodes()
		pushPoints()
	end

	function rules.step(_dt: number)
		local t = now()
		-- Lage: vorige merken (Bots fahren um den Unterschied mit), neue rechnen
		previous.Island = pose.Island
		for index = 1, ringCount do
			previous.Rings[index] = pose.Rings[index]
		end
		Core.pose(motion, center, t, pose)
		updateNodes()
		local isMoving = moving(t)
		if isMoving then
			pointsDirty = true
		end
		if pointsDirty and os.clock() >= nextPointPush then
			pushPoints()
			nextPointPush = os.clock() + POINT_RATE
			pointsDirty = isMoving
		end

		if t >= nextWarn then
			announce()
		end
		-- fällige Zeitpunkte
		local index = 1
		while index <= #timers do
			local timer = timers[index]
			if t >= timer.At then
				table.remove(timers, index)
				timer.Run()
			else
				index += 1
			end
		end
		-- Einschläge
		index = 1
		while index <= #impacts do
			local hit = impacts[index]
			if t >= hit.At then
				table.remove(impacts, index)
				impact(hit)
			else
				index += 1
			end
		end
		-- Kraftsterne aufsammeln
		for isletIndex in stars do
			local islet = geo.Islets[isletIndex]
			local spot = pose.Island:PointToWorldSpace(
				Vector3.new(math.cos(islet.Angle), 0, math.sin(islet.Angle)) * islet.Distance
			)
			for _, member in alive() do
				local position = match.positionOf(member)
				if position then
					local offset = position - spot
					if
						Vector3.new(offset.X, 0, offset.Z).Magnitude <= settings.Bridges.Pickup
						and math.abs(offset.Y) < 6
					then
						stars[isletIndex] = nil
						data(member).PowerUntil = t + settings.Bridges.Power
						match.event(
							"Power",
							{ Id = member.Id, Islet = isletIndex, Until = t + settings.Bridges.Power }
						)
						break
					end
				end
			end
		end
		if match.State == "Playing" then
			watchFalls()
		end
		bots.step(t)
	end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		if match.State ~= "Playing" then
			return rules.spawn(member), nil
		end
		knockOut(member)
		return nil, nil
	end

	function rules.out(member: Types.Member): CFrame?
		if member.Bot then
			return nil -- Bots verschwinden (ihr Geist-Stern lebt nur auf den Clients)
		end
		local spread = Vector3.new(random:NextNumber(-6, 6), 0, random:NextNumber(-6, 6))
		return ghostBox + spread
	end

	function rules.hit(attacker: Types.Member?, victim: Types.Member)
		if not attacker then
			return
		end
		local own = data(attacker)
		own.Pushes += 1
		local hurt = data(victim)
		hurt.LastHitBy = attacker.Id
		hurt.LastHitAt = os.clock()
		hurt.HitT = now()
		hurt.HitGhost = false
		hurt.HitSuper = false
		-- (überschreibt den gewöhnlichen Stoß): hier immer etwas kräftiger, mit Kraftstern super
		local from, to = match.positionOf(attacker), match.positionOf(victim)
		hurt.HitP = to
		if from and to then
			local super = (own.PowerUntil or 0) > now()
			hurt.HitSuper = super
			local speed = Config.Push.Speed * settings.PushScale
			local lift = Config.Push.Lift
			if super then
				speed = Config.Push.Speed * settings.Bridges.PowerSpeed
				lift *= settings.Bridges.PowerLift
			end
			-- Richtung des Schusses (rules.shot kam kurz vorher), sonst vom Schützen weg
			local aimed = own.ShotDir
			local direction = if aimed and os.clock() - (own.ShotAt or 0) < 1 then aimed else to - from
			match.push(victim, direction, speed, lift, Config.Push.Stun + (if super then 0.3 else 0))
			if super then
				match.message("SuperPush", { Id = victim.Id, By = attacker.Id })
			end
		end
	end

	function rules.shot(attacker: Types.Member, _tip: Vector3, direction: Vector3, _range: number)
		local own = data(attacker)
		own.ShotDir = direction
		own.ShotAt = os.clock()
	end

	function rules.intent(member: Types.Member, kind: string, payload: any)
		if match.State ~= "Playing" or kind ~= "Ghost" or not member.Out or member.Left or member.Bot then
			return
		end
		if type(payload) ~= "table" then
			return
		end
		local target = payload.Target
		if typeof(target) ~= "Vector3" then
			return
		end
		local vector = target :: Vector3
		if vector.X ~= vector.X or vector.Y ~= vector.Y or vector.Z ~= vector.Z or vector.Magnitude > 1e5 then
			return
		end
		ghostShot(member, vector)
	end

	function rules.left(member: Types.Member)
		knockOut(member, true)
	end

	function rules.done(): boolean
		if now() >= match.EndAt then
			return true
		end
		-- (allein im Studio-Test: nicht sofort vorbei)
		return #match.Members >= 2 and #alive() <= 1
	end

	function rules.standings(): { Types.Standing }
		local standing = alive()
		local lastOne = if #standing == 1 and #match.Members >= 2 then standing[1] else nil
		-- (einmal ausrechnen: die Zeit läuft während des Sortierens weiter)
		local totals: { [Types.Member]: number } = {}
		local times: { [Types.Member]: number } = {}
		for _, member in match.Members do
			times[member] = survived(member)
			totals[member] = Core.points(times[member], data(member).Takes, settings.Takedown)
				+ (if not member.Out and not member.Left then settings.Survivor else 0)
		end
		local function total(member: Types.Member): number
			return totals[member]
		end
		local order = table.clone(match.Members)
		table.sort(order, function(a, b)
			if lastOne and (a == lastOne) ~= (b == lastOne) then
				return a == lastOne
			end
			local pa, pb = total(a), total(b)
			if pa ~= pb then
				return pa > pb
			end
			return times[a] > times[b]
		end)
		local list: { Types.Standing } = {}
		local place = 0
		for index, member in order do
			local previousMember = order[index - 1]
			local tied = previousMember ~= nil
				and previousMember ~= lastOne
				and member ~= lastOne
				and total(previousMember) == total(member)
			if not tied then
				place = index
			end
			local own = data(member)
			table.insert(list, {
				Member = member,
				Place = place,
				Score = RankCore.placeScore(place, #order),
				Detail = {
					Points = total(member),
					Hits = own.Takes,
					Pushes = own.Pushes,
					Survived = math.floor(times[member]),
				},
			})
		end
		return list
	end

	function rules.mvp(): Types.Mvp?
		local best: Types.Member? = nil
		for _, member in match.Members do
			if data(member).Takes > 0 and (not best or data(member).Takes > data(best).Takes) then
				best = member
			end
		end
		if best then
			return { Member = best, Stat = "arena.Skyquake.mvp", Value = data(best).Takes }
		end
		return nil
	end

	-- Wiederholung: Abstürze meldet watchFalls selbst (match.highlight, zum richtigen Zeitpunkt);
	-- die Feed-Ereignisse Takedown/Fell kommen erst an der Abgrund-Höhe und zählen hier nicht.
	-- Ein Schild, der einen Einschlag abhält, ist ein kleiner Moment.
	function rules.highlightScore(kind: string, payload: { [string]: any }): number?
		if kind == "Blocked" then
			return if payload.Ghost == true then 40 else 35
		end
		return nil
	end

	function rules.speedLimit(_member: Types.Member): number?
		-- die drehende und kippende Insel trägt die Figur zusätzlich
		return math.max(Movement.SprintSpeed, Movement.LongJumpSpeed) + settings.RideSpeed
	end

	function rules.state(): { [string]: any }
		local ids = {}
		local out: { [string]: number } = {}
		local takes: { [string]: number } = {}
		local power: { [string]: number } = {}
		local t = now()
		for _, member in match.Members do
			local own = data(member)
			if not member.Out and not member.Left then
				table.insert(ids, member.Id)
			elseif own.OutAt then
				out[tostring(member.Id)] = own.OutAt
			end
			if own.Takes > 0 then
				takes[tostring(member.Id)] = own.Takes
			end
			if (own.PowerUntil or 0) > t then
				power[tostring(member.Id)] = own.PowerUntil
			end
		end
		local active: { [string]: number } = {}
		for index, untilAt in isletUntil do
			active[tostring(index)] = untilAt
		end
		local starList = {}
		for index in stars do
			table.insert(starList, index)
		end
		local crackList = {}
		for key, fallAt in cracking do
			table.insert(crackList, { Key = key, FallAt = fallAt })
		end
		return {
			Alive = ids,
			Out = out,
			Takes = takes,
			Power = power,
			Motion = motion,
			Broken = brokenList,
			Cracking = crackList,
			Islets = active,
			Stars = starList,
			Next = upcoming,
			LightUntil = if lightUntil > t then lightUntil else nil,
		}
	end

	rules.brain = bots.brain

	return rules
end
