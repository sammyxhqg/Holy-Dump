--!strict
-- Flug als Sternbild-Drache (Speziallevel, Config.DragonFlight) – der Server führt Buch:
--   * Wer durch ein Drachentor geht (Tag DragonGate), wird zum Drachen. Das steht als
--     Attribut an der Spielfigur; daraus bauen alle Clients den Drachen, und die
--     fliegende Figur steuert sich selbst (DragonController – ihre Physik gehört ihr).
--   * Sternenfeuer: der Client meldet Ursprung und Richtung, der Server prüft Abstand
--     und Abklingzeit und sprengt dann Schattenwände und Schattenwesen (EnemyService).
--   * Schild: zählt wie ein Sternbild-Schild – Kugeln prallen ab, der Schattensturm
--     kann dem Drachen nichts anhaben (ConstellationService.isShielded).
--   * Landeplatz erreicht (Tag DragonLanding): der Drache gleitet hinunter, die Figur
--     steht wieder auf eigenen Füßen.
--   * Schattenfronten (Tag ShadowStorm): wer ohne Schild darin steckt, scheitert.
--   * Himmelstore sind Checkpoints mit dem Attribut Flight: wer dort wieder einsteigt
--     (oder im Koop von einem Fliegenden aus der Sternblase befreit wird), fliegt weiter.
-- Allein spielbar; gemeinsam fliegt jeder seinen eigenen Drachen.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.DragonFlight)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)

local ConstellationService = require(script.Parent.ConstellationService)
local EnemyService = require(script.Parent.EnemyService)
local LevelService = require(script.Parent.LevelService)

type Flight = {
	gate: string,
	fireAt: number,
	shieldAt: number,
	shieldUntil: number,
	fires: number,
	landing: boolean,
}

local SCAN_INTERVAL = 0.1
local Attr = Config.Attributes

local DragonService = {}

-- (Spieler) hat sich verwandelt / ist gelandet oder gescheitert
DragonService.Started = Signal.new() :: Signal.Signal<Player>
DragonService.Ended = Signal.new() :: Signal.Signal<Player, string>

local flights: { [Player]: Flight } = {}
local lastEnded: { [Player]: number } = {}
local elapsed = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function inside(zone: BasePart, position: Vector3): boolean
	local point = zone.CFrame:PointToObjectSpace(position)
	local half = zone.Size / 2
	return math.abs(point.X) <= half.X and math.abs(point.Y) <= half.Y and math.abs(point.Z) <= half.Z
end

local function yawOf(cframe: CFrame): number
	local look = cframe.LookVector
	return math.deg(math.atan2(-look.X, -look.Z))
end

function DragonService.isFlying(player: Player): boolean
	return flights[player] ~= nil
end

local function begin(player: Player, gateId: string, yaw: number)
	local character = player.Character
	if not character or flights[player] then
		return
	end
	flights[player] = {
		gate = gateId,
		fireAt = 0,
		shieldAt = 0,
		shieldUntil = 0,
		fires = 0,
		landing = false,
	}
	character:SetAttribute(Attr.Land, nil)
	character:SetAttribute(Attr.Shield, nil)
	character:SetAttribute(Attr.Fire, 0)
	character:SetAttribute(Attr.Yaw, yaw)
	character:SetAttribute(Attr.Flying, gateId)
	-- kurz geschützt abheben
	LevelService.protect(player, 1.2)
	DragonService.Started:Fire(player)
end

local function finish(player: Player, reason: string)
	if not flights[player] then
		return
	end
	flights[player] = nil
	lastEnded[player] = os.clock()
	local character = player.Character
	if character then
		character:SetAttribute(Attr.Flying, nil)
		character:SetAttribute(Attr.Shield, nil)
		character:SetAttribute(Attr.Land, nil)
	end
	DragonService.Ended:Fire(player, reason)
end

-- Landeplatz erreicht: der Client gleitet zum Landepunkt, dann endet der Flug
local function land(player: Player, flight: Flight, zone: BasePart)
	local character = player.Character
	if not character then
		return
	end
	flight.landing = true
	local spot = zone:GetAttribute("Spot")
	local point: Vector3 = if typeof(spot) == "Vector3" then spot else zone.Position
	LevelService.protect(player, Config.LandTime + 2)
	character:SetAttribute(Attr.Land, point)
	task.delay(Config.LandTime, function()
		if flights[player] == flight then
			finish(player, "Landed")
		end
	end)
end

-- Schattensturm: wer ungeschützt in einer Sturm-Zone steckt, scheitert
local function updateStorms(level: Model)
	local zones = CollectionService:GetTagged(LevelTags.ShadowStorm)
	if #zones == 0 then
		return
	end
	for _, player in LevelService.alivePlayers() do
		local root = rootOf(player)
		if not root then
			continue
		end
		for _, zone in zones do
			if
				zone:IsA("BasePart")
				and zone:IsDescendantOf(level)
				and inside(zone, root.Position)
				and not ConstellationService.isShielded(root.Position)
			then
				LevelService.kill(player, "Storm")
				break
			end
		end
	end
end

local function scan()
	local level = LevelService.getLevel()
	if not level then
		return
	end
	updateStorms(level)
	local gates = CollectionService:GetTagged(LevelTags.DragonGate)
	if #gates == 0 then
		return
	end
	local landings = CollectionService:GetTagged(LevelTags.DragonLanding)
	local now = os.clock()
	for _, player in LevelService.alivePlayers() do
		local root = rootOf(player)
		if not root then
			continue
		end
		local flight = flights[player]
		if flight then
			if not flight.landing then
				for _, zone in landings do
					-- (ein Landeplatz gehört zu einer Strecke: das Tor daneben startet die nächste)
					if
						zone:IsA("BasePart")
						and zone:IsDescendantOf(level)
						and zone:GetAttribute("GateId") == flight.gate
						and inside(zone, root.Position)
					then
						land(player, flight, zone)
						break
					end
				end
			end
			-- Schild läuft ab
			local character = player.Character
			if character and character:GetAttribute(Attr.Shield) == true and now >= flight.shieldUntil then
				character:SetAttribute(Attr.Shield, nil)
			end
		elseif now - (lastEnded[player] or 0) >= Config.GateCooldown then
			for _, gate in gates do
				if gate:IsA("BasePart") and gate:IsDescendantOf(level) and inside(gate, root.Position) then
					local id = gate:GetAttribute("GateId")
					begin(player, if type(id) == "string" then id else gate.Name, yawOf(gate.CFrame))
					break
				end
			end
		end
	end
end

-- Schutz durch den Schild eines Drachen (für Kugeln, Schattenwesen, Schattensturm)
local function isProtected(position: Vector3): boolean
	local now = os.clock()
	for player, flight in flights do
		if now < flight.shieldUntil then
			local root = rootOf(player)
			if root and (root.Position - position).Magnitude <= Config.ShieldRadius then
				return true
			end
		end
	end
	return false
end

local function isVector(value: unknown): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	local v = value :: Vector3
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local function onAction(player: Player, action: unknown, origin: unknown, direction: unknown)
	local flight = flights[player]
	local root = rootOf(player)
	local character = player.Character
	if not flight or flight.landing or not root or not character or LevelService.isBubbled(player) then
		return
	end
	local now = os.clock()
	if action == "Fire" then
		-- (etwas Spielraum: der Client zählt seine Abklingzeit selbst)
		if now < flight.fireAt - 0.15 or not isVector(origin) or not isVector(direction) then
			return
		end
		local aim = direction :: Vector3
		if aim.Magnitude < 0.5 then
			return
		end
		aim = aim.Unit
		-- der Client ist seiner Figur ein Stück voraus; zu weit weg zählt nicht
		local from = origin :: Vector3
		if (from - root.Position).Magnitude > 45 then
			from = root.Position
		end
		flight.fireAt = now + Config.FireCooldown
		flight.fires += 1
		EnemyService.blast(from + aim * 4, from + aim * Config.FireRange, Config.FireRadius)
		character:SetAttribute(Attr.Fire, flight.fires)
	elseif action == "Shield" then
		if now < flight.shieldAt - 0.15 then
			return
		end
		flight.shieldAt = now + Config.ShieldCooldown
		flight.shieldUntil = now + Config.ShieldTime
		character:SetAttribute(Attr.Shield, true)
	end
end

-- Wiedereinstieg: an einem Himmelstor oder neben einem fliegenden Retter geht es als
-- Drache weiter (sonst fiele die Figur ins Wolkenmeer)
local function onRespawned(player: Player)
	local level = LevelService.getLevel()
	local root = rootOf(player)
	if not level or not root or flights[player] then
		return
	end
	lastEnded[player] = nil
	for other, flight in flights do
		local otherRoot = rootOf(other)
		if other ~= player and otherRoot and (otherRoot.Position - root.Position).Magnitude < 40 then
			begin(player, flight.gate, yawOf(otherRoot.CFrame))
			return
		end
	end
	local order = LevelService.getCheckpointOrder()
	for _, part in CollectionService:GetTagged(LevelTags.Checkpoint) do
		if part:IsA("BasePart") and part:IsDescendantOf(level) and part:GetAttribute("Order") == order then
			local gateId = part:GetAttribute("Flight")
			if type(gateId) == "string" and (part.Position - root.Position).Magnitude < 60 then
				begin(player, gateId, yawOf(part.CFrame))
			end
			return
		end
	end
end

function DragonService.start()
	ConstellationService.addShieldCheck(isProtected)
	Net.on(Net.Events.DragonAction, onAction)
	LevelService.Died:Connect(function(player)
		finish(player, "Died")
	end)
	LevelService.RunStarted:Connect(function()
		for player in flights do
			finish(player, "Reset")
		end
		table.clear(lastEnded)
	end)
	LevelService.PlayerRespawned:Connect(function(player)
		-- nach dem Versetzen: erst dann stimmt die Position
		task.defer(onRespawned, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		flights[player] = nil
		lastEnded[player] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= SCAN_INTERVAL then
			elapsed = 0
			scan()
		end
	end)
end

return DragonService
