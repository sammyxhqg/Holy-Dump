--!strict
-- Mondball: vier gegen vier auf einem schwebenden Spielfeld. Ein großer, federnder Mond muss
-- ins Sternentor des Gegners.
--   * der Mond ist ein unverankertes Teil, dessen Physik der Server rechnet (Netzwerk-Besitz
--     beim Server, eigene Federung, Höchsttempo, Schwerkraft nur zum Teil). Figuren stoßen
--     nicht körperlich an ihn (eigene Kollisionsgruppe): der Client meldet die Berührung
--     (Touch, im Sprung als Kopfball), der Server prüft Abstand und Abklingzeit und stößt ihn.
--     So fühlt sich das Hineinlaufen sofort an, statt gegen ein verzögertes Hindernis zu laufen.
--   * Bodenstampfer (Stomp) in der Nähe: Druckwelle wirft den Mond hoch
--   * Sternenschuss (Pfeil der Stationen am Rand) stößt ihn kräftig (rules.shot)
--   * Tor: Jubel (die Uhr steht), der Mond wächst und federt mehr, Anstoß in der Mitte
--   * Kräfte-Kugeln: Schwerelos, Doppelmond, Magnet, Sternsprung
--   * Gleichstand nach der Zeit: "Goldener Mond" – das nächste Tor gewinnt, sonst Unentschieden
--   * festgefahren (auf dem Tor liegen geblieben) oder draußen: Schubs bzw. zurück zum Anstoß
-- Die Map (tools/studio/arena/moon_*.luau) liefert: MoonPitch (Spielfeld: Mitte, HalfX,
-- HalfZ), MoonGate = Team (Torraum, den dieses Team verteidigt; Mouth = Mitte der Torlinie im
-- Raum des Torraums),
-- MoonBumper (Kollisionsquader des Prallkissens), MoonOrbSpot, MoonKickoff, MoonWall (hält nur den Mond),
-- MoonStation = "a,b,c" (Pfeil-Station für Bots), Startplätze (ArenaSpawn + Team), Vorlagen
-- im Ordner MoonTemplates (MoonBallTemplate = Aussehen des Monds, MoonOrbTemplate).
-- Aussehen, Glätten, Stauchen und Jubel macht der Client (src/arena/client/Modes/MoonBall).

local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)

local MoonBots = require(script.Parent.Parent.Bots.MoonBall)
local Core = require(Shared.Gameplay.MoonBallCore)
local Types = require(script.Parent.Parent.Types)

local BALL_GROUP = "SF_MoonBall"
local WALL_GROUP = "SF_MoonWall"
local WORLD_GROUP = "SF_MoonWorld"
local BALL_TAG = "SF_MoonBall"
local ORB_TAG = "SF_MoonOrb"
local UP = Vector3.new(0, 1, 0)

-- Kollisionsgruppen: der Mond stößt an die Map (Boden, Tore, Prallkissen, Mond-Wände) und an
-- andere Monde, aber nie an Figuren (Default). Die Mond-Wände halten nur ihn.
local function setupGroups()
	local ok, err = pcall(function()
		for _, name in { BALL_GROUP, WALL_GROUP, WORLD_GROUP } do
			if not PhysicsService:IsCollisionGroupRegistered(name) then
				PhysicsService:RegisterCollisionGroup(name)
			end
		end
		PhysicsService:CollisionGroupSetCollidable(BALL_GROUP, "Default", false)
		PhysicsService:CollisionGroupSetCollidable(WALL_GROUP, "Default", false)
		PhysicsService:CollisionGroupSetCollidable(BALL_GROUP, WALL_GROUP, true)
		PhysicsService:CollisionGroupSetCollidable(BALL_GROUP, WORLD_GROUP, true)
		PhysicsService:CollisionGroupSetCollidable(BALL_GROUP, BALL_GROUP, true)
		PhysicsService:CollisionGroupSetCollidable(WORLD_GROUP, "Default", true)
	end)
	if not ok then
		warn(`[MoonBall] Kollisionsgruppen: {err}`)
	end
end

local function rootOf(member: Types.Member): BasePart?
	local player = member.Player
	local character = player and player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

return function(match: Types.Match): Types.Rules
	local level = match.Level
	local settings = Config.MoonBall
	local moonSettings = settings.Moon
	local powers = settings.PowerUps

	setupGroups()

	---------------------------------------------------------------------------
	-- Map lesen
	---------------------------------------------------------------------------

	local pitch: Core.Pitch = {
		CFrame = CFrame.new(),
		Center = Vector3.zero,
		HalfX = 60,
		HalfZ = 40,
		Floor = 0,
	}
	local gates: { [number]: Core.Gate } = {}
	local bumpers: { Core.Bumper } = {}
	local orbSpots: { Vector3 } = {}
	local stations: { Core.Station } = {}
	local spawns: { [number]: { CFrame } } = { {}, {} }
	local kickoffSpot: Vector3? = nil
	local templates = level:FindFirstChild("MoonTemplates")
	local starPoints: { [string]: Vector3 } = {}

	for _, item in level:GetDescendants() do
		if not item:IsA("BasePart") then
			continue
		end
		if item:GetAttribute("MoonPitch") == true then
			pitch.CFrame = item.CFrame
			pitch.Center = item.Position
			pitch.Floor = item.Position.Y
			pitch.HalfX = (item:GetAttribute("HalfX") :: number?) or pitch.HalfX
			pitch.HalfZ = (item:GetAttribute("HalfZ") :: number?) or pitch.HalfZ
		end
		local gateTeam = item:GetAttribute("MoonGate")
		if type(gateTeam) == "number" then
			-- (Mouth steht im Raum des Torraums)
			local mouth = item:GetAttribute("Mouth")
			local position = if typeof(mouth) == "Vector3"
				then item.CFrame:PointToWorldSpace(mouth)
				else item.Position
			gates[gateTeam] = {
				Team = gateTeam,
				CFrame = item.CFrame,
				Size = item.Size,
				Mouth = position,
				Forward = Vector3.zero, -- unten aus der Spielfeldmitte
				HalfWidth = (item:GetAttribute("HalfWidth") :: number?) or item.Size.X / 2,
			}
		end
		if item:GetAttribute("MoonBumper") == true then
			table.insert(bumpers, { CFrame = item.CFrame, Size = item.Size, Part = item, Ready = 0 })
		end
		if item:GetAttribute("MoonOrbSpot") == true then
			table.insert(orbSpots, item.Position)
		end
		if item:GetAttribute("MoonKickoff") == true then
			kickoffSpot = item.Position
		end
		local station = item:GetAttribute("MoonStation")
		if type(station) == "string" then
			table.insert(stations, { Ids = station, Tip = Vector3.zero, Direction = Vector3.zero })
		end
		local pointId = item:GetAttribute("PointId")
		if type(pointId) == "string" and CollectionService:HasTag(item, "SF_StarPoint") then
			starPoints[pointId] = item.Position
		end
		local slot = item:GetAttribute("ArenaSpawn")
		local spawnTeam = item:GetAttribute("Team")
		if type(slot) == "number" and type(spawnTeam) == "number" and spawns[spawnTeam] then
			spawns[spawnTeam][slot] = item.CFrame
		end
		-- Kollisionsgruppen der Map
		if item:GetAttribute("MoonWall") == true then
			item.CollisionGroup = WALL_GROUP
		elseif item.CanCollide then
			item.CollisionGroup = WORLD_GROUP
		end
	end
	for _, gate in gates do
		gate.Forward = Core.unitOr(Core.flat(pitch.Center - gate.Mouth), Vector3.new(1, 0, 0))
	end
	-- Pfeil-Stationen: Spitze und Richtung aus den Sternpunkten (wie ConstellationShapes.arrowRay)
	for index = #stations, 1, -1 do
		local station = stations[index]
		local positions = {}
		for id in string.gmatch(station.Ids, "[^,]+") do
			table.insert(positions, starPoints[id])
		end
		if #positions ~= 3 then
			table.remove(stations, index)
			continue
		end
		station.Tip = positions[2]
		station.Direction =
			Core.unitOr(positions[2] - (positions[1] + positions[3]) / 2, Vector3.new(0, 0, -1))
	end
	local kickoff = kickoffSpot or pitch.Center

	local orbTemplate = templates and templates:FindFirstChild("MoonOrbTemplate")
	local holder = Instance.new("Folder")
	holder.Name = "MoonBall"
	holder.Parent = level

	---------------------------------------------------------------------------
	-- Zustand
	---------------------------------------------------------------------------

	local score = { 0, 0 }
	local moons: { Core.Moon } = {}
	local orbs: { Core.Orb } = {}
	local nextMoonId = 0
	local grow = 1 -- Größe als Vielfaches der Anfangsgröße
	local elasticity = moonSettings.Elasticity
	local golden = false
	-- "Play" | "Celebrate" (nach einem Tor) | "Kickoff" (Mond liegt fest in der Mitte)
	local phase = "Kickoff"
	local phaseUntil = math.huge -- Serverzeit
	local finishAt: number? = nil -- Goldener Mond entschieden: Ende nach dem Jubel
	local nextOrb = math.huge
	local floatyUntil = 0
	local magnet: { Member: Types.Member, Until: number }? = nil
	local doubleUntil = 0
	local lastTeam = 0 -- Team des letzten Tors (die Bots jubeln)

	local function now(): number
		return workspace:GetServerTimeNow()
	end

	local function data(member: Types.Member): { [string]: any }
		local own = member.Data
		if own.Goals == nil then
			own.Goals = 0
			own.Assists = 0
			own.Touches = 0
			own.Shots = 0
			own.Hits = 0
			own.Saves = 0
		end
		return own
	end

	-- Uhr anhalten: die Runde endet so viel später (Jubel, Anstoß)
	local function extendClock(seconds: number)
		if match.EndAt == math.huge then
			return
		end
		match.EndAt += seconds
		match.send({ Type = "Clock", EndAt = match.EndAt })
	end

	---------------------------------------------------------------------------
	-- Monde
	---------------------------------------------------------------------------

	local function radiusNow(): number
		return moonSettings.Radius * grow
	end

	local function gravityScale(): number
		if now() < floatyUntil then
			return powers.Floaty.Gravity
		end
		return moonSettings.Gravity
	end

	local function setPhysics(moon: Core.Moon)
		local part = moon.Part
		part.Size = Vector3.one * moon.Radius * 2
		part.CustomPhysicalProperties =
			PhysicalProperties.new(moonSettings.Density, moonSettings.Friction, elasticity, 1, 100)
		part:SetAttribute("Radius", moon.Radius)
		part:SetAttribute("Grow", grow)
	end

	local function makeMoon(position: Vector3, extra: boolean): Core.Moon
		nextMoonId += 1
		local radius = radiusNow()
		local part = Instance.new("Part")
		part.Name = "Moon" .. nextMoonId
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * radius * 2
		-- (schlichter Mond als Rückfall: der Client blendet ihn aus und zeigt sein geglättetes Modell)
		part.Material = Enum.Material.Slate
		part.Color = Color3.fromRGB(222, 220, 238)
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CanTouch = false
		part.CanQuery = false
		part.CollisionGroup = BALL_GROUP
		part.Anchored = true
		part.CFrame = CFrame.new(position)
		part:SetAttribute("MoonBall", nextMoonId)
		part:SetAttribute("Extra", extra)
		part:SetAttribute("Golden", golden)
		local attachment = Instance.new("Attachment")
		attachment.Name = "Center"
		attachment.Parent = part
		-- trägt einen Teil des Gewichts: der Mond fällt langsamer (Schwerelos: fast gar nicht)
		local force = Instance.new("VectorForce")
		force.Name = "Lift"
		force.Attachment0 = attachment
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = true
		force.Force = Vector3.zero
		force.Parent = part
		local moon: Core.Moon = {
			Id = nextMoonId,
			Part = part,
			Force = force,
			Radius = radius,
			Extra = extra,
			Until = math.huge,
			Toucher = nil,
			TouchAt = 0,
			Before = nil,
			BeforeAt = 0,
			Still = 0,
			Last = Vector3.zero,
			Ready = {},
		}
		setPhysics(moon)
		CollectionService:AddTag(part, BALL_TAG)
		part.Parent = holder
		table.insert(moons, moon)
		return moon
	end

	local function release(moon: Core.Moon, velocity: Vector3?)
		local part = moon.Part
		part.Anchored = false
		pcall(function()
			part:SetNetworkOwner(nil)
		end)
		part.AssemblyLinearVelocity = velocity or Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
	end

	local function removeMoon(moon: Core.Moon, poof: boolean)
		local index = table.find(moons, moon)
		if index then
			table.remove(moons, index)
		end
		if poof then
			match.message("MoonPoof", { M = moon.Id, P = moon.Part.Position })
		end
		moon.Part:Destroy()
	end

	local function mainMoon(): Core.Moon
		for _, moon in moons do
			if not moon.Extra then
				return moon
			end
		end
		return makeMoon(kickoff + Vector3.new(0, radiusNow() + 1, 0), false)
	end

	-- Mond zurück zum Anstoßpunkt (festgehalten)
	local function hold(moon: Core.Moon)
		local part = moon.Part
		part.Anchored = true
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.CFrame = CFrame.new(kickoff + Vector3.new(0, moon.Radius + 1, 0))
		moon.Still = 0
		moon.Last = Vector3.zero
	end

	-- Stoß: neues Tempo setzen, Berührung merken, allen zeigen (Stauchen, Ton)
	local function kick(moon: Core.Moon, velocity: Vector3, member: Types.Member?, kind: string)
		local part = moon.Part
		if part.Anchored then
			return
		end
		local v = Core.clamp(velocity, moonSettings.MaxSpeed)
		part.AssemblyLinearVelocity = v
		-- rollt in Stoßrichtung (Drehachse = oben × Tempo)
		part.AssemblyAngularVelocity = Core.clamp(UP:Cross(Core.flat(v)) / moon.Radius, moonSettings.MaxSpin)
		moon.Still = 0
		if member then
			if moon.Toucher ~= member.Id then
				moon.Before, moon.BeforeAt = moon.Toucher, moon.TouchAt
			end
			moon.Toucher, moon.TouchAt = member.Id, now()
			local own = data(member)
			own.Touches += 1
			-- Rettung: Abwehr im eigenen Strafraum, wenn der Mond aufs Tor zuflog
			local gate = gates[member.Team]
			if gate then
				local position = part.Position
				local incoming = moon.Last:Dot(-gate.Forward)
				if (position - gate.Mouth).Magnitude < 24 and incoming > 25 and v:Dot(gate.Forward) > 0 then
					own.Saves += 1
					-- (P: dahin schaut die Wiederholung, S: so schnell flog er aufs Tor)
					match.event("Save", { Id = member.Id, Team = member.Team, P = position, S = incoming })
				end
			end
		end
		match.stream("Hit", {
			M = moon.Id,
			K = kind,
			P = part.Position,
			V = v,
			Id = if member then member.Id else nil,
		})
	end

	---------------------------------------------------------------------------
	-- Tore, Anstoß
	---------------------------------------------------------------------------

	-- (rules.spawn steht weiter unten)
	local spawnOf: (member: Types.Member) -> CFrame = function(_member)
		return CFrame.new(pitch.Center + Vector3.new(0, 6, 0))
	end

	local function placeAll()
		for _, member in match.Members do
			if member.Left or not member.Present then
				continue
			end
			member.Data.PlacedAt = os.clock()
			if member.Bot then
				member.Bot.Data.Vel = Vector3.zero
				member.Bot.Data.Vy = 0
				member.Bot.Data.Air = false
			end
			match.place(member, spawnOf(member))
		end
	end

	local function startKickoff()
		-- Doppelmond endet mit jedem Anstoß
		for index = #moons, 1, -1 do
			local moon = moons[index]
			if moon.Extra then
				removeMoon(moon, true)
			end
		end
		doubleUntil = 0
		local moon = mainMoon()
		moon.Radius = radiusNow()
		setPhysics(moon)
		moon.Part:SetAttribute("Golden", golden)
		hold(moon)
		moon.Toucher, moon.Before = nil, nil
		placeAll()
		phase = "Kickoff"
		phaseUntil = now() + settings.Kickoff
		match.message("Kickoff", { Until = phaseUntil, Grow = grow, Golden = golden })
	end

	---------------------------------------------------------------------------
	-- Wiederholung nach dem Spielende: wie schön war ein Moment?
	---------------------------------------------------------------------------

	local GOAL_SCORES: { [string]: number } = { Goal = 100, OwnGoal = 70, LuckyGoal = 60 }

	-- Tore sind die Stars: Goldenes Tor +50, Wucht bis +15, Ausgleich/Führung +8, Vorlage +5
	local function goalScore(kind: string, info: { [string]: any }): number
		local value = GOAL_SCORES[kind] or 60
		if info.Golden == true then
			value += 50
		end
		local velocity = info.V
		if typeof(velocity) == "Vector3" then
			value += math.clamp((velocity.Magnitude - 50) / 4, 0, 15)
		end
		local team = info.Team
		local board = info.Score
		if type(team) == "number" and type(board) == "table" then
			local own, other = board[team] or 0, board[3 - team] or 0
			if own == other or own == other + 1 then
				value += 8
			end
		end
		if kind == "Goal" and info.By ~= nil then
			value += 5
		end
		return value
	end

	local function goal(moon: Core.Moon, gate: Core.Gate)
		local clock = now()
		local scoring = 3 - gate.Team
		score[scoring] += 1
		lastTeam = scoring
		local position = moon.Part.Position
		local velocity = moon.Part.AssemblyLinearVelocity
		local toucher = moon.Toucher and match.ById[moon.Toucher]
		local scorer: Types.Member? = nil
		local assist: Types.Member? = nil
		local kind = "LuckyGoal"
		if toucher and toucher.Team == scoring then
			scorer = toucher
			kind = "Goal"
			data(toucher).Goals += 1
			local before = moon.Before and match.ById[moon.Before]
			if before and before ~= toucher and before.Team == scoring and clock - moon.BeforeAt < 8 then
				assist = before
				data(before).Assists += 1
			end
		elseif toucher then
			kind = "OwnGoal"
		end
		-- alle Monde halten an (der im Tor bleibt, wo er ist – der Client zeigt die Zeitlupe)
		for _, other in moons do
			local part = other.Part
			part.Anchored = true
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
		magnet = nil
		floatyUntil = 0
		-- jedes Tor: größer und federnder
		grow = math.min(moonSettings.GrowMax, grow + moonSettings.GrowPerGoal)
		elasticity = math.min(moonSettings.ElasticityMax, elasticity + moonSettings.ElasticityPerGoal)
		phase = "Celebrate"
		phaseUntil = clock + settings.Celebrate
		if golden and match.Overtime then
			finishAt = phaseUntil
		else
			extendClock(settings.Celebrate + settings.Kickoff)
		end
		local info: { [string]: any } = {
			Id = if scorer then scorer.Id elseif toucher then toucher.Id else nil,
			By = if assist then assist.Id else nil,
			Team = scoring,
			Gate = gate.Team,
			Score = table.clone(score),
			M = moon.Id,
			P = position,
			V = velocity,
			Mouth = gate.Mouth,
			Forward = gate.Forward,
			Golden = golden,
			Until = phaseUntil,
		}
		match.event(kind, info)
		-- Goldenes Tor: eigener Moment für die Wiederholung (eigene Bauchbinde), das gewöhnliche
		-- "Goal" lässt highlightScore dafür aus. (Die Nachricht ist live unsichtbar; die Aufnahme
		-- der Clients findet daran den Moment so, wie sie ihn gesehen haben.)
		if golden and kind == "Goal" then
			match.message("GoldenGoal", info)
			match.highlight("GoldenGoal", info, goalScore(kind, info))
		end
	end

	---------------------------------------------------------------------------
	-- Kräfte-Kugeln
	---------------------------------------------------------------------------

	local function randomSpot(): Vector3
		local free = {}
		for _, spot in orbSpots do
			local taken = false
			for _, orb in orbs do
				if (orb.Spot - spot).Magnitude < 1 then
					taken = true
				end
			end
			if not taken then
				table.insert(free, spot)
			end
		end
		if #free > 0 then
			return free[match.Random:NextInteger(1, #free)]
		end
		local x = match.Random:NextNumber(-0.7, 0.7) * pitch.HalfX
		local z = match.Random:NextNumber(-0.7, 0.7) * pitch.HalfZ
		return pitch.CFrame:PointToWorldSpace(Vector3.new(x, 0, z)) + Vector3.new(0, 3.2, 0)
	end

	local function spawnOrb()
		local kind = Core.pick(powers.Kinds, powers.Weights :: any, match.Random:NextNumber())
		local spot = randomSpot()
		local color = (powers.Colors :: any)[kind] :: Color3
		local part = Instance.new("Part")
		part.Name = "Orb" .. kind
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * 2.6
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = 0.25
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CFrame = CFrame.new(spot)
		part:SetAttribute("MoonOrb", kind)
		part:SetAttribute("Icon", (powers.Icons :: any)[kind])
		if orbTemplate and orbTemplate:IsA("Model") then
			-- Schale um den Kern (Ar2PowerOrb), in der Farbe der Kraft
			local shell = orbTemplate:Clone()
			shell.Name = "Shell"
			shell:PivotTo(part.CFrame)
			for _, piece in shell:GetDescendants() do
				if piece:IsA("BasePart") then
					piece.Anchored = true
					piece.CanCollide = false
					piece.CanQuery = false
					piece.CanTouch = false
					if piece.Name == "Ar2OrbGlow" then
						piece.Color = color
					end
				end
			end
			shell.Parent = part
			-- (der leuchtende Kern steckt jetzt in der Schale)
			part.Transparency = 1
		end
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 12
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = part
		CollectionService:AddTag(part, ORB_TAG)
		part.Parent = holder
		table.insert(orbs, { Kind = kind, Part = part, Spot = spot, Until = now() + powers.Life })
		match.message("Orb", { Kind = kind, P = spot })
	end

	local function grant(member: Types.Member, orb: Core.Orb)
		local clock = now()
		local kind = orb.Kind
		if kind == "Floaty" then
			floatyUntil = clock + powers.Floaty.Time
		elseif kind == "Double" then
			local extra: Core.Moon? = nil
			for _, moon in moons do
				if moon.Extra then
					extra = moon
				end
			end
			doubleUntil = clock + powers.Double.Time
			if extra then
				extra.Until = doubleUntil
			else
				local moon = makeMoon(orb.Spot + Vector3.new(0, radiusNow() + 3, 0), true)
				moon.Until = doubleUntil
				release(moon, Vector3.new(0, 30, 0))
			end
		elseif kind == "Magnet" then
			magnet = { Member = member, Until = clock + powers.Magnet.Time }
		elseif kind == "Jump" then
			local bot = member.Bot
			if bot then
				bot.Data.SuperJump = clock + powers.Jump.Time
			else
				match.message(
					"SuperJump",
					{ Until = clock + powers.Jump.Time, Gravity = powers.Jump.Gravity },
					member
				)
			end
		end
		match.event("Power" .. kind, { Id = member.Id, Team = member.Team, Kind = kind, P = orb.Spot })
	end

	local function stepOrbs()
		local clock = now()
		if phase == "Play" and clock >= nextOrb then
			nextOrb = clock + match.Random:NextNumber(powers.Every[1], powers.Every[2])
			if #orbs < powers.Max then
				spawnOrb()
			end
		end
		for index = #orbs, 1, -1 do
			local orb = orbs[index]
			if clock >= orb.Until then
				table.remove(orbs, index)
				match.message("OrbGone", { P = orb.Spot })
				orb.Part:Destroy()
				continue
			end
			if phase ~= "Play" then
				continue
			end
			for _, member in match.Members do
				if member.Left or member.Out then
					continue
				end
				local feet = match.positionOf(member)
				if not feet then
					continue
				end
				local offset = orb.Spot - feet
				if Core.flat(offset).Magnitude <= powers.Pickup and offset.Y > -3 and offset.Y < 9 then
					table.remove(orbs, index)
					orb.Part:Destroy()
					grant(member, orb)
					break
				end
			end
		end
	end

	---------------------------------------------------------------------------
	-- Physik je Schritt
	---------------------------------------------------------------------------

	local reset = settings.Reset

	local function stepMoon(moon: Core.Moon, dt: number)
		local part = moon.Part
		local clock = now()
		local position = part.Position
		local velocity = part.AssemblyLinearVelocity
		local changed = false

		-- trägt einen Teil des Gewichts (Masse ändert sich mit der Größe)
		local lift = part:GetMass() * workspace.Gravity * (1 - gravityScale())
		if math.abs(moon.Force.Force.Y - lift) > 0.01 then
			moon.Force.Force = Vector3.new(0, lift, 0)
		end

		-- Luftwiderstand
		if velocity.Magnitude > 1 then
			velocity *= math.max(0, 1 - moonSettings.Drag * dt)
			changed = true
		end

		-- Magnet: zieht sanft zum Sammler
		local pull = magnet
		if pull then
			if clock >= pull.Until or pull.Member.Left then
				magnet = nil
			else
				local feet = match.positionOf(pull.Member)
				if feet then
					local offset = feet + Vector3.new(0, 3, 0) - position
					local distance = offset.Magnitude
					if distance < powers.Magnet.Range and distance > moon.Radius + 1 then
						velocity += offset / distance * powers.Magnet.Pull * dt
						local flat = Core.flat(velocity)
						if flat.Magnitude > powers.Magnet.MaxSpeed and flat:Dot(offset) > 0 then
							flat = flat.Unit * powers.Magnet.MaxSpeed
							velocity = Vector3.new(flat.X, velocity.Y, flat.Z)
						end
						changed = true
					end
				end
			end
		end

		-- weiche Prallkissen: federn ihn zusätzlich zurück
		for index, bumper in bumpers do
			if clock < bumper.Ready then
				continue
			end
			local bounced =
				Core.bumper(position, velocity, moon.Radius, bumper.CFrame, bumper.Size, settings.Bumper.Kick)
			if bounced then
				velocity = bounced
				changed = true
				bumper.Ready = clock + settings.Bumper.Cooldown
				match.stream(
					"Bumper",
					{ B = index, M = moon.Id, P = Core.closest(bumper.CFrame, bumper.Size, position) }
				)
			end
		end

		-- Höchsttempo
		if velocity.Magnitude > moonSettings.MaxSpeed then
			velocity = Core.clamp(velocity, moonSettings.MaxSpeed)
			changed = true
		end
		if changed then
			part.AssemblyLinearVelocity = velocity
		end
		local spin = part.AssemblyAngularVelocity
		if spin.Magnitude > moonSettings.MaxSpin then
			part.AssemblyAngularVelocity = Core.clamp(spin, moonSettings.MaxSpin)
		end

		-- Aufprall (für Stauchen und Ton beim Client)
		if moon.Last.Y < -16 and velocity.Y > 2 then
			match.stream("Bounce", { M = moon.Id, P = position, S = -moon.Last.Y })
		end
		moon.Last = velocity

		-- draußen oder ins Leere gefallen: zurück zum Anstoß (Doppelmond verpufft)
		local localPosition = pitch.CFrame:PointToObjectSpace(position)
		if
			math.abs(localPosition.X) > pitch.HalfX + reset.Outside
			or math.abs(localPosition.Z) > pitch.HalfZ + reset.Outside
			or position.Y < pitch.Floor - reset.Below
		then
			if moon.Extra then
				removeMoon(moon, true)
			else
				match.message("MoonReset", { M = moon.Id, From = position })
				hold(moon)
				release(moon, Vector3.new(0, 12, 0))
			end
			return
		end

		-- festgefahren: still und erhöht (liegt auf einem Tor oder Kissen) – Schubs zur Mitte
		local raised = position.Y > pitch.Floor + moon.Radius + 1.5
		if raised and velocity.Magnitude < reset.StuckSpeed then
			moon.Still += dt
			if moon.Still >= reset.Stuck then
				moon.Still = 0
				local toCenter = Core.unitOr(Core.flat(pitch.Center - position), Vector3.new(1, 0, 0))
				kick(moon, toCenter * 24 + UP * 20, nil, "Nudge")
			end
		else
			moon.Still = 0
		end

		-- Tor?
		if phase == "Play" then
			for _, gate in gates do
				if Core.inBox(gate.CFrame, gate.Size, position, 0) then
					goal(moon, gate)
					return
				end
			end
		end
	end

	---------------------------------------------------------------------------
	-- Absichten der Spieler
	---------------------------------------------------------------------------

	local function moonById(id: unknown): Core.Moon?
		if type(id) ~= "number" then
			return nil
		end
		for _, moon in moons do
			if moon.Id == id then
				return moon
			end
		end
		return nil
	end

	local function finite(v: Vector3): boolean
		return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
	end

	-- Stampfer: Druckwelle am Punkt at (Füße). Für Spieler und Bots.
	local function stomp(member: Types.Member, at: Vector3)
		local own = member.Data
		local clock = os.clock()
		if clock < (own.StompReady or 0) then
			return
		end
		own.StompReady = clock + settings.Stomp.Cooldown
		for _, moon in moons do
			local part = moon.Part
			if not part.Anchored then
				local popped =
					Core.stomp(part.Position, part.AssemblyLinearVelocity, moon.Radius, at, settings.Stomp)
				if popped then
					kick(moon, popped, member, "Stomp")
				end
			end
		end
		match.stream("Wave", { P = at, Id = member.Id, R = settings.Stomp.Radius })
	end

	-- Berührung: body = Körpermitte, runner = Lauftempo, normal = Richtung zum Mond (Client),
	-- header = im Sprung mit dem Kopf
	local function touch(
		member: Types.Member,
		moon: Core.Moon,
		body: Vector3,
		runner: Vector3,
		normal: Vector3?,
		header: boolean
	)
		local clock = os.clock()
		local ready = moon.Ready[member.Id] or 0
		if clock < ready then
			return
		end
		moon.Ready[member.Id] = clock + settings.Touch.Cooldown
		local part = moon.Part
		local velocity = Core.touch(
			part.Position,
			part.AssemblyLinearVelocity,
			body,
			runner,
			settings.Touch,
			if header then settings.Header else nil,
			normal
		)
		kick(moon, velocity, member, if header then "Header" else "Touch")
	end

	local rules = {} :: Types.Rules

	function rules.intent(member: Types.Member, kind: string, payload: any)
		if match.State ~= "Playing" or member.Out or member.Left or phase ~= "Play" then
			return
		end
		if type(kind) ~= "string" or type(payload) ~= "table" then
			return
		end
		local root = rootOf(member)
		if not root then
			return
		end
		if kind == "Touch" then
			local moon = moonById(payload.M)
			if not moon or moon.Part.Anchored then
				return
			end
			local body = root.Position
			local center = moon.Part.Position
			-- (der Server sieht Figur und Mond etwas verzögert: Spielraum Slack)
			local limit = moon.Radius + settings.Touch.Reach + settings.Touch.Slack
			if (center - body).Magnitude > limit then
				return
			end
			local runner = if typeof(payload.U) == "Vector3" and finite(payload.U)
				then Core.clamp(Core.flat(payload.U), settings.Touch.MaxRun)
				else Core.flat(root.AssemblyLinearVelocity)
			-- Richtung des Clients nur, wenn sie ungefähr zur Lage passt
			local normal: Vector3? = nil
			if typeof(payload.D) == "Vector3" and finite(payload.D) then
				local wanted = Core.unitOr(Core.flat(payload.D), Vector3.zero)
				local seen = Core.unitOr(Core.flat(center - body), wanted)
				if
					wanted.Magnitude > 0.5
					and (wanted:Dot(seen) > 0.2 or Core.flat(center - body).Magnitude < 3)
				then
					normal = wanted
				end
			end
			-- Kopfball: in der Luft (über dem Boden) und der Kopf reicht an den Mond
			local header = payload.Air == true
				and body.Y > pitch.Floor + 4
				and body.Y + 2.5 >= center.Y - moon.Radius - settings.Touch.Slack * 0.5
			touch(member, moon, body, runner, normal, header)
		elseif kind == "Stomp" then
			local at = payload.P
			if typeof(at) ~= "Vector3" or not finite(at) then
				return
			end
			if (at - root.Position).Magnitude > settings.Stomp.Reach then
				return
			end
			stomp(member, at)
		end
	end

	function rules.shot(attacker: Types.Member, tip: Vector3, direction: Vector3, range: number)
		if match.State ~= "Playing" or phase ~= "Play" then
			return
		end
		local best: Core.Moon? = nil
		local bestAlong = math.huge
		for _, moon in moons do
			if not moon.Part.Anchored then
				local hit, along =
					Core.ray(tip, direction, range, moon.Part.Position, moon.Radius, settings.Shot.Radius)
				if hit and along < bestAlong then
					best, bestAlong = moon, along
				end
			end
		end
		if best then
			local push = Core.unitOr(Core.flat(direction), Vector3.new(0, 0, -1)) * settings.Shot.Speed
			kick(best, push + UP * settings.Shot.Lift, attacker, "Shot")
			data(attacker).Shots += 1
			match.event("MoonShot", { Id = attacker.Id, Team = attacker.Team, P = best.Part.Position })
		end
	end

	---------------------------------------------------------------------------
	-- Regeln
	---------------------------------------------------------------------------

	function rules.spawn(member: Types.Member): CFrame
		data(member)
		local list = spawns[member.Team] or {}
		local index = 0
		for _, other in match.Members do
			if other.Team == member.Team and not other.Left then
				index += 1
				if other == member then
					break
				end
			end
		end
		local count = #list
		if count == 0 then
			local gate = gates[member.Team]
			local spot = if gate then gate.Mouth + gate.Forward * 20 else pitch.Center
			return match.stand(spot + Vector3.new(0, 6, 0), if gate then gate.Forward else nil)
		end
		return list[(index - 1) % count + 1]
	end
	spawnOf = rules.spawn

	function rules.begin()
		-- der Mond lag während Vorstellung und Countdown schon in der Mitte
		local moon = mainMoon()
		hold(moon)
		phase = "Kickoff"
		phaseUntil = now() + 0.6
		nextOrb = now() + powers.First
		match.message("Kickoff", { Until = phaseUntil, Grow = grow, Golden = golden })
	end

	function rules.step(dt: number)
		local clock = now()
		if phase == "Celebrate" then
			if clock >= phaseUntil and not finishAt then
				startKickoff()
			end
		elseif phase == "Kickoff" then
			if clock >= phaseUntil then
				phase = "Play"
				for _, moon in moons do
					if moon.Part.Anchored then
						release(moon, Vector3.new(0, 6, 0))
					end
				end
				match.message("Release", { At = clock })
			end
		end
		for index = #moons, 1, -1 do
			local moon = moons[index]
			if moon.Extra and clock >= moon.Until then
				removeMoon(moon, true)
			elseif not moon.Part.Anchored then
				stepMoon(moon, dt)
				if phase ~= "Play" then
					break
				end
			end
		end
		stepOrbs()
	end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		member.Data.PlacedAt = os.clock()
		return rules.spawn(member), nil
	end

	function rules.hit(attacker: Types.Member?, _victim: Types.Member)
		if attacker then
			data(attacker).Hits += 1
		end
	end

	function rules.left(member: Types.Member)
		local pull = magnet
		if pull and pull.Member == member then
			magnet = nil
		end
	end

	-- Bewertung für die Wiederholung (Highlight.luau): Tore vor Paraden vor Sternenschüssen
	function rules.highlightScore(kind: string, info: { [string]: any }): number?
		if GOAL_SCORES[kind] then
			-- (das Goldene Tor kommt als "GoldenGoal" über match.highlight)
			if kind == "Goal" and info.Golden == true then
				return nil
			end
			return goalScore(kind, info)
		elseif kind == "Save" then
			-- je schneller der Mond aufs Tor flog, desto schöner die Parade
			local speed = if type(info.S) == "number" then info.S else 25
			return 45 + math.clamp((speed - 25) / 3, 0, 15)
		elseif kind == "MoonShot" then
			return 25
		end
		return nil
	end

	function rules.overtime(): number?
		if score[1] ~= score[2] then
			return nil
		end
		-- Goldener Mond: das nächste Tor entscheidet
		golden = true
		startKickoff()
		return settings.Overtime + settings.Kickoff
	end

	function rules.done(): boolean
		local clock = now()
		local ends = finishAt
		if ends then
			return clock >= ends
		end
		if clock < match.EndAt or phase == "Celebrate" then
			return false
		end
		return match.Overtime or score[1] ~= score[2]
	end

	local function points(own: { [string]: any }): number
		return own.Goals * 10 + own.Assists * 5 + own.Saves * 4 + own.Shots * 2 + own.Touches
	end

	function rules.standings(): { Types.Standing }
		local winner = Core.winner(score[1], score[2])
		local list: { Types.Standing } = {}
		for _, member in match.Members do
			local own = data(member)
			local won = winner == member.Team
			table.insert(list, {
				Member = member,
				Place = if winner == 0 or won then 1 else 2,
				Score = if winner == 0 then 0.5 elseif won then 1 else 0,
				Detail = {
					Points = points(own),
					Goals = own.Goals,
					Assists = own.Assists,
					Saves = own.Saves,
					Touches = own.Touches,
					Shots = own.Shots,
					Hits = own.Hits,
					TeamScore = score[member.Team] or 0,
					Enemy = score[3 - member.Team] or 0,
				},
			})
		end
		table.sort(list, function(x, y)
			if x.Place ~= y.Place then
				return x.Place < y.Place
			end
			return x.Detail.Points > y.Detail.Points
		end)
		return list
	end

	function rules.mvp(): Types.Mvp?
		local best: Types.Member? = nil
		local bestPoints = -1
		local winner = Core.winner(score[1], score[2])
		for _, member in match.Members do
			local own = data(member)
			-- (bei Sieg kommt der Beste aus dem Siegerteam)
			local value = points(own) + (if winner ~= 0 and member.Team == winner then 1000 else 0)
			if not member.Left and value > bestPoints then
				best, bestPoints = member, value
			end
		end
		if not best then
			return nil
		end
		local own = data(best)
		if own.Goals > 0 then
			return { Member = best, Stat = "arena.MoonBall.mvp.goals", Value = own.Goals }
		elseif own.Saves > 0 then
			return { Member = best, Stat = "arena.MoonBall.mvp.saves", Value = own.Saves }
		end
		return { Member = best, Stat = "arena.MoonBall.mvp.touches", Value = own.Touches }
	end

	function rules.state(): { [string]: any }
		local clock = now()
		local effects = {}
		if clock < floatyUntil then
			table.insert(effects, { K = "Floaty", U = floatyUntil })
		end
		if clock < doubleUntil then
			table.insert(effects, { K = "Double", U = doubleUntil })
		end
		local pull = magnet
		if pull and clock < pull.Until then
			table.insert(effects, { K = "Magnet", U = pull.Until, Id = pull.Member.Id, T = pull.Member.Team })
		end
		return {
			Score = { score[1], score[2] },
			Golden = golden,
			Phase = phase,
			Until = if phaseUntil == math.huge then 0 else phaseUntil,
			Grow = grow,
			Fx = effects,
		}
	end

	-- Bots: frei auf dem Spielfeld (drive), Rollen Stürmer / Helfer / Torhüter
	rules.brain = MoonBots.new({
		match = match,
		pitch = pitch,
		gates = gates,
		bumpers = bumpers,
		stations = stations,
		moons = function()
			return moons
		end,
		phase = function()
			return phase
		end,
		cheerTeam = function()
			return lastTeam
		end,
		touch = touch,
		stomp = stomp,
		spawnOf = rules.spawn,
	})

	-- der Mond liegt schon in der Mitte, während die Vorstellung läuft
	makeMoon(kickoff + Vector3.new(0, radiusNow() + 1, 0), false)

	return rules
end
