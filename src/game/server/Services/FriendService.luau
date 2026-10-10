--!strict
-- Sternbilder mit Freunden: die Spieler selbst sind die Sternpunkte. Wer mitmachen
-- will, hält die Verbinden-Taste (Client meldet nur "halte" / "halte nicht mehr").
-- Der Server prüft, wer nah genug beisammen ist, und bildet die größte mögliche Form
-- (Shared.Gameplay.FriendShapes, Werte in Config.Coop):
--   2 Spieler  Leuchtseil     Seil zwischen beiden: einer hält, der andere schwingt
--                             (Schwung rechnet der Client der schwingenden Figur);
--                             für alle anderen trägt das Seil als Brücke
--   3 Spieler  Schutzdreieck  alles im Dreieck ist geschützt (zählt wie ein Schild:
--                             Kugeln prallen ab, Schattenwesen drehen an den Linien um)
--   4 Spieler  Drache         die vier verschmelzen für kurze Zeit zum Sternbild-Drachen.
--                             Jeder steuert einen Teil (nach Platz in der Party):
--                             lenken, Flügel schlagen, Feuer, Schild. Danach Abklingzeit.
-- Jede aktive Form steht als Eintrag in workspace.SF_Formations (Attribute) – daraus
-- bauen alle Clients die Anzeige, auch wer später dazukommt. Der Drache hat dort
-- zusätzlich ein Teil "Root", das der Server bewegt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Coop = require(Shared.Config.Coop)
local FriendShapes = require(Shared.Gameplay.FriendShapes)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local DataService = require(SharedServer.Data.DataService)
local PartyService = require(SharedServer.Party.PartyService)

local BossService = require(script.Parent.BossService)
local ConstellationService = require(script.Parent.ConstellationService)
local EnemyService = require(script.Parent.EnemyService)
local LevelService = require(script.Parent.LevelService)

type DragonInput = { x: number, y: number, hold: boolean, press: number }

type Dragon = {
	root: Part,
	position: Vector3,
	yaw: number,
	climb: number, -- aktuelle Steig-/Sinkgeschwindigkeit
	ceiling: number,
	roles: { [Player]: string },
	inputs: { [Player]: DragonInput },
	seen: { [Player]: number }, -- zuletzt verarbeiteter Tastendruck
	fireAt: number,
	shieldAt: number,
	shieldUntil: number,
	fires: number,
}

type Formation = {
	id: number,
	shape: Coop.FriendShape,
	players: { Player },
	record: Configuration,
	endsAt: number?, -- os.clock(); nil = so lange gehalten wird
	bridge: Part?,
	dragon: Dragon?,
}

local FOLDER = "SF_Formations"
local GROUP_TETHERED = "SF_Tethered"
local GROUP_BRIDGE = "SF_TetherBridge"
local SCAN_INTERVAL = 0.12

local FriendService = {}

-- Eine Form wurde gebildet / hat sich gelöst (Form-Id, Spieler)
FriendService.Formed = Signal.new() :: Signal.Signal<string, { Player }>
FriendService.Ended = Signal.new() :: Signal.Signal<string, { Player }>
-- Der Drache speit Feuer: (von, nach, Radius) – z. B. für den Bosskampf
FriendService.DragonFire = Signal.new() :: Signal.Signal<Vector3, Vector3, number>

local linking: { [Player]: number } = {} -- seit wann die Taste gehalten wird
local formations: { Formation } = {}
local formationOf: { [Player]: Formation } = {}
local cooldownUntil: { [string]: number } = {}
local nextId = 0
local scanElapsed = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function folder(): Folder
	local existing = workspace:FindFirstChild(FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER
	created.Parent = workspace
	return created
end

local function setLinking(player: Player, value: boolean)
	linking[player] = if value then os.clock() else nil
	local character = player.Character
	if character then
		character:SetAttribute(Coop.Attributes.Linking, if value then true else nil)
	end
end

local function setCollisionGroup(player: Player, group: string)
	local character = player.Character
	if not character then
		return
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = group
		end
	end
end

local function userIds(players: { Player }): string
	local ids = {}
	for _, player in players do
		table.insert(ids, tostring(player.UserId))
	end
	return table.concat(ids, ",")
end

---------------------------------------------------------------------------
-- Leuchtseil
---------------------------------------------------------------------------

local function startTether(formation: Formation)
	local a, b = rootOf(formation.players[1]), rootOf(formation.players[2])
	if not a or not b then
		return
	end
	local config = Coop.Tether
	-- immer die volle Länge: steht man nah beisammen, hängt das Seil locker; wer
	-- abspringt, fällt bis es sich strafft und pendelt dann um den, der hält
	formation.record:SetAttribute("Length", config.Length)
	-- Brücke für die anderen: die zwei am Seil selbst fallen hindurch
	local bridge = Instance.new("Part")
	bridge.Name = "TetherBridge"
	bridge.Anchored = true
	bridge.CanCollide = false
	bridge.CanQuery = false
	bridge.CanTouch = false
	bridge.Transparency = 1
	bridge.CollisionGroup = GROUP_BRIDGE
	bridge.Size = Vector3.new(config.BridgeWidth, 0.6, 1)
	bridge.Parent = formation.record
	formation.bridge = bridge
	for _, player in formation.players do
		setCollisionGroup(player, GROUP_TETHERED)
	end
end

local function updateTether(formation: Formation): boolean
	local a, b = rootOf(formation.players[1]), rootOf(formation.players[2])
	if not a or not b then
		return false
	end
	local config = Coop.Tether
	local span = b.Position - a.Position
	if span.Magnitude > config.Break then
		return false
	end
	local bridge = formation.bridge
	if bridge then
		-- auf Fußhöhe zwischen beiden; nur wenn es wirklich etwas zu überbrücken gibt
		local flat = Vector3.new(span.X, 0, span.Z).Magnitude
		local carries = flat >= config.BridgeMinSpan
		bridge.CanCollide = carries
		if carries then
			local from = a.Position - Vector3.new(0, 3.1, 0)
			local to = b.Position - Vector3.new(0, 3.1, 0)
			bridge.Size = Vector3.new(config.BridgeWidth, 0.6, (to - from).Magnitude)
			bridge.CFrame = CFrame.lookAt((from + to) / 2, to)
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Schutzdreieck
---------------------------------------------------------------------------

local function guardCorners(formation: Formation): (Vector3?, Vector3?, Vector3?)
	local a, b, c = rootOf(formation.players[1]), rootOf(formation.players[2]), rootOf(formation.players[3])
	if not a or not b or not c then
		return nil, nil, nil
	end
	return a.Position, b.Position, c.Position
end

local function updateGuard(formation: Formation): boolean
	local a, b, c = guardCorners(formation)
	if not a or not b or not c then
		return false
	end
	local limit = formation.shape.Range * 1.25
	return (a - b).Magnitude <= limit and (b - c).Magnitude <= limit and (c - a).Magnitude <= limit
end

---------------------------------------------------------------------------
-- Sternbild-Drache
---------------------------------------------------------------------------

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.RespectCanCollide = true

local function startDragon(formation: Formation)
	local config = Coop.Dragon
	local center = Vector3.zero
	local look = Vector3.zero
	for _, player in formation.players do
		local root = rootOf(player) :: BasePart
		center += root.Position
		look += root.CFrame.LookVector
	end
	center /= #formation.players
	local flat = Vector3.new(look.X, 0, look.Z)
	local yaw = if flat.Magnitude > 0.1 then math.atan2(-flat.X, -flat.Z) else 0
	local position = center + Vector3.new(0, 7, 0)

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(4, 4, 4)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	root.Parent = formation.record

	-- Rollen nach Platz in der Party: wer den kleinsten Platz hat, lenkt
	local ordered = table.clone(formation.players)
	table.sort(ordered, function(a, b)
		return PartyService.slotOf(a) < PartyService.slotOf(b)
	end)
	local roles: { [Player]: string } = {}
	local listed = {}
	for index, player in ordered do
		local role = config.Roles[index] or config.Roles[#config.Roles]
		roles[player] = role
		table.insert(listed, `{player.UserId}:{role}`)
	end
	formation.record:SetAttribute("Roles", table.concat(listed, ","))

	formation.dragon = {
		root = root,
		position = position,
		yaw = yaw,
		climb = 0,
		ceiling = center.Y + config.Ceiling,
		roles = roles,
		inputs = {},
		seen = {},
		fireAt = 0,
		shieldAt = 0,
		shieldUntil = 0,
		fires = 0,
	}
	for _, player in formation.players do
		LevelService.setImmune(player, true)
		local character = player.Character
		local characterRoot = rootOf(player)
		if character and characterRoot then
			character:SetAttribute("SF_InDragon", true)
			characterRoot.Anchored = true
		end
		DataService.update(player, function(data)
			data.Coop.Dragons += 1
		end)
	end
end

local function endDragon(formation: Formation)
	local dragon = formation.dragon
	if not dragon then
		return
	end
	local frame = CFrame.new(dragon.position) * CFrame.Angles(0, dragon.yaw, 0)
	for index, player in formation.players do
		LevelService.setImmune(player, false)
		-- kurz geschützt landen, damit niemand direkt beim Absetzen scheitert
		LevelService.protect(player, 2.5)
		local character = player.Character
		local characterRoot = rootOf(player)
		if character and characterRoot then
			local side = (index - 2.5) * 3.6
			character:PivotTo(frame * CFrame.new(side, 0, 0))
			character:SetAttribute("SF_InDragon", nil)
			characterRoot.Anchored = false
			characterRoot.AssemblyLinearVelocity = Vector3.zero
		end
		-- der Client lässt die Figur sanft herabgleiten
		Net.event(Net.Events.CoopState):FireClient(player, {
			Type = "DragonEnd",
			Position = (frame * CFrame.new((index - 2.5) * 3.6, 0, 0)).Position,
		})
	end
	formation.dragon = nil
end

local function updateDragon(formation: Formation, dt: number): boolean
	local dragon = formation.dragon
	local level = LevelService.getLevel()
	if not dragon then
		return false
	end
	local config = Coop.Dragon
	local now = os.clock()

	local steerX, steerY, wings = 0, 0, false
	for player, role in dragon.roles do
		local input = dragon.inputs[player]
		if not input then
			continue
		end
		local pressed = input.press ~= (dragon.seen[player] or 0)
		dragon.seen[player] = input.press
		if role == "Steer" then
			steerX, steerY = input.x, input.y
		elseif role == "Wings" then
			wings = input.hold
		elseif role == "Fire" and pressed and now >= dragon.fireAt then
			dragon.fireAt = now + config.FireCooldown
			dragon.fires += 1
			local forward = (CFrame.Angles(0, dragon.yaw, 0)).LookVector
			local from = dragon.position + forward * 6
			local to = from + forward * config.FireRange
			EnemyService.blast(from, to, config.FireRadius)
			FriendService.DragonFire:Fire(from, to, config.FireRadius)
			local bossFire = BossService.onDragonFire
			if bossFire then
				bossFire(from, to, config.FireRadius)
			end
			dragon.root:SetAttribute("Fire", dragon.fires)
		elseif role == "Shield" and pressed and now >= dragon.shieldAt then
			dragon.shieldAt = now + config.ShieldCooldown
			dragon.shieldUntil = now + config.ShieldTime
		end
	end
	dragon.root:SetAttribute("Shield", now < dragon.shieldUntil)
	dragon.root:SetAttribute("Wings", wings)

	-- lenken, vorwärts, steigen/sinken
	dragon.yaw -= steerX * math.rad(config.TurnSpeed) * dt
	local speed = config.Speed * (0.6 + 0.4 * math.clamp(steerY, 0, 1))
	local forward = (CFrame.Angles(0, dragon.yaw, 0)).LookVector
	local targetClimb = if wings then config.Lift else -config.Sink
	dragon.climb += (targetClimb - dragon.climb) * math.min(1, 4 * dt)
	local position = dragon.position + forward * speed * dt + Vector3.new(0, dragon.climb * dt, 0)

	-- nicht durch den Boden, nicht über die Decke
	position = Vector3.new(position.X, math.min(position.Y, dragon.ceiling), position.Z)
	if level then
		groundParams.FilterDescendantsInstances = { level }
		local hit = workspace:Raycast(position + Vector3.new(0, 30, 0), Vector3.new(0, -44, 0), groundParams)
		if hit and position.Y < hit.Position.Y + 8 then
			position = Vector3.new(position.X, hit.Position.Y + 8, position.Z)
			dragon.climb = math.max(dragon.climb, 0)
		end
		-- auch über dem Abgrund nicht versinken
		local void = level:GetAttribute("VoidHeight")
		if type(void) == "number" and position.Y < void + 24 then
			position = Vector3.new(position.X, void + 24, position.Z)
			dragon.climb = math.max(dragon.climb, 0)
		end
	end
	dragon.position = position

	local frame = CFrame.new(position) * CFrame.Angles(0, dragon.yaw, 0)
	dragon.root.CFrame = frame
	-- die vier reiten unsichtbar mit (Kamera und Sammelobjekte folgen dem Drachen)
	for _, player in formation.players do
		local character = player.Character
		if character then
			character:PivotTo(frame)
		end
	end
	return true
end

---------------------------------------------------------------------------
-- Formen bilden und lösen
---------------------------------------------------------------------------

local function endFormation(formation: Formation, reason: string)
	local index = table.find(formations, formation)
	if not index then
		return
	end
	table.remove(formations, index)
	local id = formation.shape.Id
	if id == "Dragon" then
		endDragon(formation)
	elseif id == "Tether" then
		for _, player in formation.players do
			setCollisionGroup(player, "Default")
		end
	end
	for _, player in formation.players do
		if formationOf[player] == formation then
			formationOf[player] = nil
		end
		-- erst loslassen, dann neu verbinden: sonst entsteht die Form sofort wieder
		setLinking(player, false)
	end
	cooldownUntil[id] = os.clock() + formation.shape.Cooldown
	formation.record:SetAttribute("Ended", reason)
	formation.record:Destroy()
	FriendService.Ended:Fire(id, formation.players)
end

local function form(match: FriendShapes.Match)
	local players: { Player } = {}
	for _, userId in match.Ids do
		local player = Players:GetPlayerByUserId(userId)
		if not player or formationOf[player] or not rootOf(player) then
			return
		end
		table.insert(players, player)
	end
	nextId += 1
	local record = Instance.new("Configuration")
	record.Name = match.Shape.Id
	record:SetAttribute("Shape", match.Shape.Id)
	record:SetAttribute("Users", userIds(players))
	record:SetAttribute("Start", workspace:GetServerTimeNow())
	record:SetAttribute("Duration", match.Shape.Duration)
	local formation: Formation = {
		id = nextId,
		shape = match.Shape,
		players = players,
		record = record,
		endsAt = if match.Shape.Duration > 0 then os.clock() + match.Shape.Duration else nil,
	}
	for _, player in players do
		formationOf[player] = formation
	end
	if match.Shape.Id == "Tether" then
		startTether(formation)
	elseif match.Shape.Id == "Dragon" then
		startDragon(formation)
	end
	record.Parent = folder()
	table.insert(formations, formation)
	FriendService.Formed:Fire(match.Shape.Id, players)
end

-- Wer hält die Taste lange genug und ist frei? Daraus die größte Form bilden.
local function scan()
	local now = os.clock()
	local alive: { [Player]: boolean } = {}
	for _, player in LevelService.alivePlayers() do
		alive[player] = true
	end
	local points: { FriendShapes.Point } = {}
	for player, since in linking do
		local root = rootOf(player)
		if alive[player] and root and not formationOf[player] and now - since >= Coop.Link.Hold then
			table.insert(points, { Id = player.UserId, Position = root.Position })
		end
	end
	if #points < 2 then
		return
	end
	local match = FriendShapes.pick(points, function(shapeId)
		return now >= (cooldownUntil[shapeId] or 0)
	end)
	if match then
		form(match)
	end
end

-- Schattensturm: wer ungeschützt in einer Sturm-Zone steht, scheitert
local stormElapsed = 0

local function updateStorms(dt: number)
	stormElapsed += dt
	if stormElapsed < 0.2 then
		return
	end
	stormElapsed = 0
	local level = LevelService.getLevel()
	if not level then
		return
	end
	local zones = CollectionService:GetTagged(LevelTags.ShadowStorm)
	if #zones == 0 then
		return
	end
	for _, player in LevelService.alivePlayers() do
		local root = rootOf(player)
		if not root or formationOf[player] and formationOf[player].dragon then
			continue
		end
		for _, zone in zones do
			if zone:IsA("BasePart") and zone:IsDescendantOf(level) then
				local point = zone.CFrame:PointToObjectSpace(root.Position)
				local half = zone.Size / 2
				if
					math.abs(point.X) < half.X
					and math.abs(point.Y) < half.Y
					and math.abs(point.Z) < half.Z
					and not ConstellationService.isShielded(root.Position)
				then
					LevelService.kill(player, "Storm")
					break
				end
			end
		end
	end
end

local function step(dt: number)
	updateStorms(dt)
	local now = os.clock()
	local alive: { [Player]: boolean } = {}
	for _, player in LevelService.alivePlayers() do
		alive[player] = true
	end
	for index = #formations, 1, -1 do
		local formation = formations[index]
		local id = formation.shape.Id
		local intact = true
		for _, player in formation.players do
			-- im Drachen muss niemand weiter halten; sonst gilt: loslassen löst die Form
			if not player.Parent or not alive[player] or (id ~= "Dragon" and not linking[player]) then
				intact = false
			end
		end
		if intact then
			if id == "Tether" then
				intact = updateTether(formation)
			elseif id == "Guard" then
				intact = updateGuard(formation)
			elseif id == "Dragon" then
				intact = updateDragon(formation, dt)
			end
		end
		if not intact then
			endFormation(formation, "Broken")
		elseif formation.endsAt and now >= formation.endsAt then
			endFormation(formation, "Timeout")
		end
	end
	scanElapsed += dt
	if scanElapsed >= SCAN_INTERVAL then
		scanElapsed = 0
		scan()
	end
end

---------------------------------------------------------------------------
-- Schutz (für Gegner, Kugeln, Boss)
---------------------------------------------------------------------------

local function isProtected(position: Vector3): boolean
	for _, formation in formations do
		local id = formation.shape.Id
		if id == "Guard" then
			local a, b, c = guardCorners(formation)
			if a and b and c then
				local middle = (a.Y + b.Y + c.Y) / 3
				if
					math.abs(position.Y - middle) <= Coop.Guard.Height
					and FriendShapes.insideTriangle(position, a, b, c)
				then
					return true
				end
			end
		elseif id == "Dragon" then
			local dragon = formation.dragon
			if dragon and os.clock() < dragon.shieldUntil and (position - dragon.position).Magnitude < 16 then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Schnittstelle
---------------------------------------------------------------------------

function FriendService.formationOf(player: Player): string?
	local formation = formationOf[player]
	return formation and formation.shape.Id
end

-- Position des Drachen, wenn gerade einer fliegt
function FriendService.dragonPosition(): Vector3?
	for _, formation in formations do
		if formation.dragon then
			return formation.dragon.position
		end
	end
	return nil
end

local function clearAll()
	for index = #formations, 1, -1 do
		endFormation(formations[index], "Reset")
	end
	table.clear(cooldownUntil)
end

local function onAction(player: Player, action: unknown, argument: unknown)
	if not Coop.Link.Enabled then
		return
	end
	if action == "Link" then
		local session = LevelService.getSession(player)
		if argument == true then
			if session and not session.finished and not LevelService.isBubbled(player) then
				setLinking(player, true)
			end
		else
			setLinking(player, false)
		end
	elseif action == "Dragon" and type(argument) == "table" then
		local formation = formationOf[player]
		local dragon = formation and formation.dragon
		if not dragon then
			return
		end
		local raw = argument :: any
		local x, y, press = tonumber(raw.X) or 0, tonumber(raw.Y) or 0, tonumber(raw.Press) or 0
		if x ~= x or y ~= y or press ~= press then
			return -- NaN
		end
		dragon.inputs[player] = {
			x = math.clamp(x, -1, 1),
			y = math.clamp(y, -1, 1),
			hold = raw.Hold == true,
			press = math.floor(press),
		}
	end
end

function FriendService.start()
	local PhysicsService = game:GetService("PhysicsService")
	PhysicsService:RegisterCollisionGroup(GROUP_TETHERED)
	PhysicsService:RegisterCollisionGroup(GROUP_BRIDGE)
	PhysicsService:CollisionGroupSetCollidable(GROUP_TETHERED, GROUP_BRIDGE, false)

	folder()
	ConstellationService.addShieldCheck(isProtected)
	Net.on(Net.Events.CoopAction, onAction)
	LevelService.RunStarted:Connect(clearAll)
	LevelService.Died:Connect(function(player)
		setLinking(player, false)
	end)
	Players.PlayerRemoving:Connect(function(player)
		linking[player] = nil
		local formation = formationOf[player]
		if formation then
			endFormation(formation, "Left")
		end
		formationOf[player] = nil
	end)
	RunService.Heartbeat:Connect(step)
end

return FriendService
