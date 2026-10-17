--!strict
-- Sternschnuppe in der Lobby (Event-Typ "ShootingStar", Kalender in Config.Events).
-- Beginnt das Event, sucht der Server einen freien Fleck auf der Wiese der Insel, sagt allen
-- Clients, von wo die Sternschnuppe kommt und wann sie einschlägt (EventState "Star" – den Flug
-- zeigt der ShootingStarEventController), und legt zum Einschlag einen leuchtenden Stern hin.
-- Wer mit seiner Figur zuerst nah genug ist, bekommt die Belohnung: das prüft allein der
-- Server am Abstand zur Figur – kein Client meldet "ich habe sie". Danach erfahren alle, wer
-- sie gefangen hat ("StarClaimed"). Kommt niemand, verschwindet sie mit dem Ende des Events
-- ("StarGone").
-- Belohnung (Config.Events, Params.Rewards): nach Gewicht eine Kapsel oder ein Sternwesen;
-- ist das Inventar voll, gibt es stattdessen Params.Fallback.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Capsules = require(Shared.Config.Capsules)
local Creatures = require(Shared.Config.Creatures)
local Events = require(Shared.Config.Events)
local LobbyConfig = require(Shared.Config.Lobby)
local Net = require(Shared.Net)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local EventService = require(SharedServer.EventService)
local Progress = require(SharedServer.Progress)
local Rewards = require(SharedServer.Rewards)

local TYPE = "ShootingStar"
local SOURCE = "ShootingStar" -- Herkunft im AuditLog und in den Analytics
local STAR_TAG = "SF_EventStar"
local AREA_TAG = "SF_Area" -- Bereiche der Lobby (Config.LobbyAreas)
local FOLDER_NAME = "SF_Events"

local CHECK_INTERVAL = 0.15 -- so oft wird geprüft, ob jemand bei der Sternschnuppe steht
local MIN_TIME = 25 -- bleibt vom Event weniger übrig (Server gerade gestartet), fällt sie aus
local ATTEMPTS = 40 -- Versuche, einen freien Landeplatz zu finden
local CLEARANCE = 3.5 -- so viel ebener Boden muss rundherum frei sein (Studs)
local SKY_DISTANCE = 420 -- von so weit weg ...
local SKY_HEIGHT = 300 -- ... und so hoch kommt sie angeflogen
local HOVER = 2.4 -- der Stern schwebt so hoch über dem Boden
local FINISH_DELAY = 4 -- nach dem Fang läuft das Event noch kurz weiter (Anzeige, Effekte)

type Area = {
	MinRadius: number,
	MaxRadius: number,
	GroundY: number,
	Tolerance: number,
	AvoidAreas: number,
	AvoidSpawns: number,
}

type Probe = { Solid: RaycastParams, Visible: RaycastParams }

type Star = {
	Event: EventService.ActiveEvent,
	From: Vector3,
	Landing: Vector3,
	LandsAt: number,
	Radius: number,
	Part: BasePart?,
	Claimed: boolean,
}

local ShootingStarService = {}

local rng = Random.new()
local current: Star? = nil
-- Sternwesen je Kapsel-Pool und Seltenheit (für die Belohnung)
local pools: { [string]: { string } } = {}

local function broadcast(payload: { [string]: any })
	Net.event(Net.Events.EventState):FireAllClients(payload)
end

local function starPayload(star: Star): { [string]: any }
	return {
		Type = "Star",
		Id = star.Event.Id,
		From = star.From,
		Landing = star.Landing,
		LandsAt = star.LandsAt,
		EndsAt = star.Event.EndsAt,
		Radius = star.Radius,
	}
end

---------------------------------------------------------------------------
-- Belohnung
---------------------------------------------------------------------------

local function poolFor(capsuleId: string, rarity: string): { string }
	local key = capsuleId .. ":" .. rarity
	local pool = pools[key]
	if not pool then
		pool = {}
		local capsule = Capsules.ById[capsuleId]
		for _, id in if capsule then capsule.Pool else {} do
			local def = Creatures.ById[id]
			if def and def.Rarity == rarity then
				table.insert(pool, id)
			end
		end
		pools[key] = pool
	end
	return pool
end

-- Prüft die Belohnungstabelle einmal beim Start (Tippfehler im Config sollen sofort auffallen)
local function checkParams()
	local params = Events.Types[TYPE].Params
	assert(
		RewardCore.valid(params.Fallback),
		"Config.Events ShootingStar: Fallback ist keine gültige Belohnung"
	)
	assert(
		params.Fallback.Kind ~= "Creature",
		"Config.Events ShootingStar: Fallback darf kein Sternwesen sein (das Inventar kann voll sein)"
	)
	assert(
		type(params.Rewards) == "table" and #params.Rewards > 0,
		"Config.Events ShootingStar: Rewards fehlt"
	)
	for index, entry in params.Rewards do
		local where = `Config.Events ShootingStar: Rewards[{index}]`
		assert(type(entry.Weight) == "number" and entry.Weight > 0, `{where}: Weight muss > 0 sein`)
		if entry.Reward then
			assert(RewardCore.valid(entry.Reward), `{where}: Reward ist keine gültige Belohnung`)
			assert(
				entry.Reward.Kind ~= "Capsule" or Capsules.ById[entry.Reward.Id] ~= nil,
				`{where}: Kapsel {tostring(entry.Reward.Id)} gibt es nicht`
			)
			assert(
				entry.Reward.Kind ~= "Creature" or Creatures.ById[entry.Reward.Id] ~= nil,
				`{where}: Sternwesen {tostring(entry.Reward.Id)} gibt es nicht`
			)
		else
			assert(
				type(entry.Rarity) == "string" and #poolFor(params.Pool, entry.Rarity) > 0,
				`{where}: kein Sternwesen der Seltenheit {tostring(entry.Rarity)} im Pool der Kapsel {tostring(
					params.Pool
				)}`
			)
		end
	end
end

local function rollReward(params: { [string]: any }): RewardCore.Reward
	local total = 0
	for _, entry in params.Rewards do
		total += entry.Weight
	end
	local roll = rng:NextNumber() * total
	for _, entry in params.Rewards do
		roll -= entry.Weight
		if roll < 0 then
			if entry.Reward then
				return entry.Reward
			end
			local pool = poolFor(params.Pool, entry.Rarity)
			if #pool > 0 then
				return { Kind = "Creature", Id = pool[rng:NextInteger(1, #pool)] }
			end
			break
		end
	end
	return params.Fallback
end

---------------------------------------------------------------------------
-- Landeplatz
---------------------------------------------------------------------------

-- Höhe dessen, was man an dieser Stelle von oben SIEHT (Baumkrone, Dach, Laterne, Wiese).
-- Unsichtbare Teile (Auslöser, Zonen) zählen nicht: sie werden übersprungen.
local function visibleTop(origin: Vector3, down: Vector3, params: RaycastParams): number?
	for _ = 1, 5 do
		local hit = workspace:Raycast(origin, down, params)
		if not hit then
			return nil
		end
		if hit.Instance.Transparency < 1 then
			return hit.Position.Y
		end
		params:AddToFilter(hit.Instance)
	end
	return nil
end

-- Boden an dieser Stelle – nur, wenn dort ebene, begehbare Wiese auf der erwarteten Höhe ist
-- (kein Wasser, keine Leere, keine Treppe) und nichts Sichtbares darüber aufragt
local function groundAt(x: number, z: number, area: Area, probe: Probe): Vector3?
	local origin = Vector3.new(x, area.GroundY + 120, z)
	local down = Vector3.new(0, -240, 0)
	local solid = workspace:Raycast(origin, down, probe.Solid)
	if
		not solid
		or solid.Material == Enum.Material.Water
		or solid.Normal.Y < 0.95
		or math.abs(solid.Position.Y - area.GroundY) > area.Tolerance
	then
		return nil
	end
	local top = visibleTop(origin, down, probe.Visible)
	if top and top - area.GroundY > area.Tolerance then
		return nil
	end
	return solid.Position
end

local function pickLanding(area: Area): Vector3?
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local folder = workspace:FindFirstChild(FOLDER_NAME)
	if folder then
		table.insert(ignore, folder)
	end
	-- worauf man stehen kann: die Deko-Meshes der Insel kollidieren nicht (unsichtbare
	-- Kollisionsteile übernehmen das), als Boden zählt nur, was trägt
	local solid = RaycastParams.new()
	solid.FilterType = Enum.RaycastFilterType.Exclude
	solid.FilterDescendantsInstances = ignore
	solid.RespectCanCollide = true
	solid.IgnoreWater = false
	-- was man sieht: alles, auch was nicht kollidiert
	local visible = RaycastParams.new()
	visible.FilterType = Enum.RaycastFilterType.Exclude
	visible.FilterDescendantsInstances = ignore
	visible.IgnoreWater = true
	local probe: Probe = { Solid = solid, Visible = visible }

	-- Plätze der Bereiche (Tore, Markt) und der Ankunftsplatz bleiben frei
	local avoid: { { At: Vector3, Radius: number } } = {}
	for _, model in CollectionService:GetTagged(AREA_TAG) do
		if model:IsA("PVInstance") and model:IsDescendantOf(workspace) then
			table.insert(avoid, { At = model:GetPivot().Position, Radius = area.AvoidAreas })
		end
	end
	for _, spawn in CollectionService:GetTagged(LobbyConfig.SpawnTag) do
		if spawn:IsA("BasePart") and spawn:IsDescendantOf(workspace) then
			table.insert(avoid, { At = spawn.Position, Radius = area.AvoidSpawns })
		end
	end

	for _ = 1, ATTEMPTS do
		local angle = rng:NextNumber(0, math.pi * 2)
		-- gleichmäßig über die Fläche des Rings verteilt
		local radius = math.sqrt(rng:NextNumber(area.MinRadius ^ 2, area.MaxRadius ^ 2))
		local x, z = math.sin(angle) * radius, math.cos(angle) * radius
		local free = true
		for _, zone in avoid do
			if (Vector3.new(x - zone.At.X, 0, z - zone.At.Z)).Magnitude < zone.Radius then
				free = false
				break
			end
		end
		local ground = if free then groundAt(x, z, area, probe) else nil
		if ground then
			-- rundherum muss auch freie Wiese sein (nicht am Zaun, unter einem Vordach, am Rand)
			local clear = groundAt(x + CLEARANCE, z, area, probe) ~= nil
				and groundAt(x - CLEARANCE, z, area, probe) ~= nil
				and groundAt(x, z + CLEARANCE, area, probe) ~= nil
				and groundAt(x, z - CLEARANCE, area, probe) ~= nil
			if clear then
				return ground
			end
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Der liegende Stern
---------------------------------------------------------------------------

local function eventFolder(): Instance
	local folder = workspace:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = workspace
	end
	return folder :: Instance
end

local function makeStar(star: Star): BasePart
	local part = Instance.new("Part")
	part.Name = "EventStar"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 2.6
	part.Material = Enum.Material.Neon
	part.Color = Theme.Colors.StarPale
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(star.Landing + Vector3.new(0, HOVER, 0))
	part:SetAttribute("EventId", star.Event.Id)
	-- wippt auf den Clients (WorldAnimationController)
	part:SetAttribute("BobHeight", 0.5)
	part:SetAttribute("BobSpeed", 0.5)
	part:SetAttribute("BobTilt", 0)

	local light = Instance.new("PointLight")
	light.Color = Theme.Colors.Star
	light.Range = 22
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = part
	CollectionService:AddTag(light, "SF_DecorLight")

	CollectionService:AddTag(part, STAR_TAG)
	CollectionService:AddTag(part, "SF_Bob")
	part.Parent = eventFolder()
	return part
end

local function removePart(star: Star)
	if star.Part then
		star.Part:Destroy()
		star.Part = nil
	end
end

---------------------------------------------------------------------------
-- Fangen
---------------------------------------------------------------------------

local function claim(star: Star, player: Player)
	local params = star.Event.Params
	star.Claimed = true

	local reward = rollReward(params)
	-- Inventar voll: statt des Sternwesens die Ersatz-Belohnung
	if reward.Kind == "Creature" and not Rewards.canTake(player, { reward }) then
		reward = params.Fallback
	end
	local ok = Rewards.grant(player, reward, SOURCE)
	if not ok and reward ~= params.Fallback then
		reward = params.Fallback
		ok = Rewards.grant(player, reward, SOURCE)
	end
	if not ok then
		-- nichts angekommen (Spielstand gerade weg): die Sternschnuppe bleibt für andere liegen
		star.Claimed = false
		return
	end

	DataService.update(player, function(data)
		data.Live.Events.Joined[TYPE] = os.time()
	end)
	Progress.report(player, "ShootingStar")
	Analytics.custom(player, "EventJoined", 1, { TYPE })

	removePart(star)
	broadcast({
		Type = "StarClaimed",
		Id = star.Event.Id,
		UserId = player.UserId,
		Name = player.DisplayName,
		Reward = reward,
	})
	-- das Event ist auf diesem Server vorbei (die Anzeige soll nicht weiterzählen)
	task.delay(FINISH_DELAY, EventService.finish, star.Event.Id)
end

local function checkClaim()
	local star = current
	if not star or star.Claimed or not star.Part then
		return
	end
	local centre = star.Landing + Vector3.new(0, HOVER, 0)
	local nearest: Player? = nil
	local nearestDistance = star.Radius
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			root
			and root:IsA("BasePart")
			and humanoid
			and humanoid.Health > 0
			and not player:GetAttribute("Teleporting")
			-- nur Spieler mit geladenem Spielstand und geladener Sammlung
			and DataService.get(player) ~= nil
			and CreatureService.isReady(player)
		then
			local distance = (root.Position - centre).Magnitude
			if distance <= nearestDistance then
				nearest = player
				nearestDistance = distance
			end
		end
	end
	if nearest then
		claim(star, nearest)
	end
end

---------------------------------------------------------------------------
-- Event beginnt / endet
---------------------------------------------------------------------------

local function onStart(event: EventService.ActiveEvent)
	local now = EventService.now()
	local remaining = event.EndsAt - now
	if current or remaining < MIN_TIME then
		return
	end
	local params = event.Params
	local landing = pickLanding(params.Area)
	if not landing then
		warn("[ShootingStarService] kein freier Landeplatz gefunden – diese Sternschnuppe fällt aus")
		return
	end
	local heading = rng:NextNumber(0, math.pi * 2)
	local flight = math.min(params.FlightTime, remaining - MIN_TIME / 2)
	local star: Star = {
		Event = event,
		From = landing
			+ Vector3.new(math.sin(heading) * SKY_DISTANCE, SKY_HEIGHT, math.cos(heading) * SKY_DISTANCE),
		Landing = landing,
		LandsAt = workspace:GetServerTimeNow() + flight,
		Radius = params.ClaimRadius,
		Part = nil,
		Claimed = false,
	}
	current = star
	broadcast(starPayload(star))

	task.delay(flight, function()
		if current == star and not star.Claimed then
			star.Part = makeStar(star)
		end
	end)
end

local function onStop(event: EventService.ActiveEvent)
	local star = current
	if not star or star.Event.Id ~= event.Id then
		return
	end
	current = nil
	removePart(star)
	if not star.Claimed then
		broadcast({ Type = "StarGone", Id = event.Id })
	end
end

function ShootingStarService.start()
	checkParams()

	EventService.register(TYPE, { start = onStart, stop = onStop })
	-- wer später dazukommt, sieht die fallende oder liegende Sternschnuppe trotzdem
	EventService.onSync(function(player)
		local star = current
		if star and not star.Claimed then
			Net.event(Net.Events.EventState):FireClient(player, starPayload(star))
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_INTERVAL then
			elapsed = 0
			checkClaim()
		end
	end)
end

return ShootingStarService
