--!strict
-- Kürbislichter in der Sternwarte (Kürbisnacht). Solange das Event läuft, liegen ein paar
-- leuchtende Kürbislichter auf den Wegen und der Wiese (Config.Halloween.Lights). Wer mit
-- seiner Figur nah genug herankommt, bekommt ein paar Kürbislichter gutgeschrieben – das
-- prüft allein der Server am Abstand zur Figur, kein Client meldet "ich habe es". Das Licht
-- verschwindet und taucht nach einer Weile an einer anderen Stelle wieder auf. Pro Tag gibt
-- es eine Grenze je Spieler (HalloweenService.collectLight); wer sie erreicht hat, lässt die
-- Lichter für die anderen liegen.
--
-- Plätze: die Marken mit dem Tag SF_HwLightSpot aus der Halloween-Deko
-- (tools/studio/03_dress_lobby.luau); ist die Deko nicht gebaut, die Plätze aus dem Config.
-- Aussehen: ein kleiner Kürbis aus der Deko (HwPumpkinS), sonst eine leuchtende Kugel.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Config = require(Shared.Config.Halloween)
local LiveCore = require(Shared.Gameplay.LiveCore)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local DataService = require(SharedServer.Data.DataService)
local HalloweenService = require(SharedServer.HalloweenService)

local SPOT_TAG = "SF_HwLightSpot"
local LIGHT_TAG = "SF_HwLight"
local FOLDER_NAME = "SF_Events" -- derselbe Ordner wie die Sternschnuppe (sie landet nie darauf)
local CHECK_INTERVAL = 0.2
local ORANGE = Color3.fromRGB(255, 160, 70)
local MODEL_SCALE = 0.6

type Pickup = { Instance: Instance, Spot: Vector3 }

local PumpkinLightService = {}

local rng = Random.new()
local started = false
local running = false
local run = 0 -- zählt hoch, wenn das Event beginnt oder endet: alte Wartezeiten verfallen
local pickups: { Pickup } = {}
-- Spieler, die ihre Tagesgrenze erreicht haben -> UTC-Tagesnummer, für die das gilt
local cappedDay: { [Player]: number } = {}

local function eventFolder(): Instance
	local folder = workspace:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = workspace
	end
	return folder :: Instance
end

-- Alle Plätze (Bodenpunkte), an denen ein Licht liegen kann
local function allSpots(): { Vector3 }
	local list: { Vector3 } = {}
	for _, marker in CollectionService:GetTagged(SPOT_TAG) do
		if marker:IsA("BasePart") and marker:IsDescendantOf(workspace) then
			table.insert(list, marker.Position)
		end
	end
	if #list == 0 then
		for _, spot in Config.Lights.Spots do
			table.insert(list, spot)
		end
	end
	return list
end

local function decorate(holder: BasePart)
	local light = Instance.new("PointLight")
	light.Color = ORANGE
	light.Range = 14
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = holder
	CollectionService:AddTag(light, "SF_DecorLight")

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_sparkle or ""
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), ORANGE)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(1, 1.8)
	emitter.Speed = NumberRange.new(0.6, 1.6)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, 1.2, 0)
	emitter.Rate = 5
	emitter.Parent = holder
	CollectionService:AddTag(emitter, "SF_Particle")
end

-- Kleiner Kürbis aus der gebauten Deko (ohne Kollision, Lichter und Marken)
local function pumpkinModel(position: Vector3): Model?
	local store = ServerStorage:FindFirstChild("LobbyEvents")
	local template = store and store:FindFirstChild("Halloween")
	local source = template and template:FindFirstChild("HwPumpkinS", true)
	if not source or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	for _, item in model:GetDescendants() do
		if item:IsA("Light") or item:IsA("ParticleEmitter") or item.Name == "Collider" then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
		end
	end
	local holder = model:FindFirstChildWhichIsA("BasePart", true)
	if not holder then
		model:Destroy()
		return nil
	end
	model:ScaleTo(MODEL_SCALE)
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	decorate(holder)
	return model
end

local function ballPart(position: Vector3): BasePart
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 1.5
	part.Material = Enum.Material.Neon
	part.Color = ORANGE
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position)
	decorate(part)
	return part
end

local function used(spot: Vector3): boolean
	for _, pickup in pickups do
		if (pickup.Spot - spot).Magnitude < 1 then
			return true
		end
	end
	return false
end

-- Ein neues Licht an einem freien Platz, an dem gerade niemand steht
local function spawnOne()
	if not running or #pickups >= Config.Lights.Active then
		return
	end
	local free: { Vector3 } = {}
	local quiet: { Vector3 } = {}
	for _, spot in allSpots() do
		if not used(spot) then
			table.insert(free, spot)
			local empty = true
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if
					root
					and root:IsA("BasePart")
					and (root.Position - spot).Magnitude < Config.Lights.Radius * 2.5
				then
					empty = false
					break
				end
			end
			if empty then
				table.insert(quiet, spot)
			end
		end
	end
	local pool = if #quiet > 0 then quiet else free
	if #pool == 0 then
		return
	end
	local spot = pool[rng:NextInteger(1, #pool)]
	local position = spot + Vector3.new(0, Config.Lights.Hover, 0)
	local instance: Instance = pumpkinModel(position) or ballPart(position)
	instance.Name = "PumpkinLight"
	-- wippt auf den Clients (WorldAnimationController)
	instance:SetAttribute("BobHeight", 0.4)
	instance:SetAttribute("BobSpeed", 0.45)
	instance:SetAttribute("BobTilt", 0)
	CollectionService:AddTag(instance, "SF_Bob")
	CollectionService:AddTag(instance, LIGHT_TAG)
	instance.Parent = eventFolder()
	table.insert(pickups, { Instance = instance, Spot = spot })
end

local function remove(pickup: Pickup)
	local index = table.find(pickups, pickup)
	if index then
		table.remove(pickups, index)
	end
	pickup.Instance:Destroy()
end

-- Spieler in Reichweite, die heute noch sammeln dürfen – der nächste zuerst
local function candidates(center: Vector3): { Player }
	local today = LiveCore.dayKey(os.time())
	local found: { { Player: Player, Distance: number } } = {}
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
			and cappedDay[player] ~= today
			and DataService.get(player) ~= nil
		then
			local distance = (root.Position - center).Magnitude
			if distance <= Config.Lights.Radius then
				table.insert(found, { Player = player, Distance = distance })
			end
		end
	end
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	local list: { Player } = {}
	for _, entry in found do
		table.insert(list, entry.Player)
	end
	return list
end

local function check()
	if not running then
		return
	end
	local hover = Vector3.new(0, Config.Lights.Hover, 0)
	for index = #pickups, 1, -1 do
		local pickup = pickups[index]
		for _, player in candidates(pickup.Spot + hover) do
			local result = HalloweenService.collectLight(player)
			if result == "Granted" then
				remove(pickup)
				local token = run
				task.delay(Config.Lights.Respawn, function()
					if run == token then
						spawnOne()
					end
				end)
				break
			elseif result == "Capped" then
				cappedDay[player] = LiveCore.dayKey(os.time())
			end
		end
	end
end

local function setRunning(active: boolean)
	if active == running then
		return
	end
	running = active
	run += 1
	if active then
		for _ = 1, Config.Lights.Active do
			spawnOne()
		end
	else
		for index = #pickups, 1, -1 do
			remove(pickups[index])
		end
	end
end

-- Nach SeasonLookService starten (dann stehen die Marken der Deko schon in der Lobby).
function PumpkinLightService.start()
	if started then
		return
	end
	started = true
	if not Config.Enabled then
		return
	end

	HalloweenService.start()
	HalloweenService.Changed:Connect(function(active: boolean)
		-- (einen Moment warten: die Deko mit ihren Marken wird im selben Augenblick aufgestellt)
		task.defer(setRunning, active)
	end)
	task.defer(function()
		setRunning(HalloweenService.active())
	end)

	Players.PlayerRemoving:Connect(function(player)
		cappedDay[player] = nil
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_INTERVAL then
			elapsed = 0
			check()
		end
	end)
end

return PumpkinLightService
