--!strict
-- Gegner, die es nur in den Himmelsrissen gibt (Werte in Config.Enemies):
--   Rissgeist (Tag SF_RiftWisp)       schwebt an seinem Platz; kommt jemand in seine Nähe,
--       gleitet er geradewegs auf ihn zu – durch Plattformen und Wände hindurch. Berührung
--       = gescheitert (prüft der Client), der Sternenschuss vertreibt ihn. Entfernt sich der
--       Spieler, kehrt er um.
--   Sternenfresser (Tag SF_StarEater) lauert neben Sternpunkten. Betritt jemand sein Revier,
--       läuft seine Geduld ab (er schwillt sichtbar an, Attribut Hunger 0..1); ist sie zu
--       Ende, verschluckt er die Sternpunkte in seiner Nähe für eine Weile – wer trödelt,
--       muss warten. Der Sternenschuss vertreibt auch ihn.
-- Besiegte Gegner kommen bei jedem neuen Lauf zurück.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared.Config.Enemies)
local LevelTags = require(Shared.Config.LevelTags)

local ConstellationService = require(script.Parent.ConstellationService)
local LevelService = require(script.Parent.LevelService)

type Wisp = {
	model: Model,
	home: CFrame,
	position: Vector3,
	alive: boolean,
}

type Eater = {
	model: Model,
	home: CFrame,
	hunger: number, -- 0..1
	fullUntil: number, -- hat gefressen: bis dahin sind die Sternpunkte weg
	points: { BasePart },
	alive: boolean,
}

local WISP_TAG = "SF_RiftWisp"
local EATER_TAG = "SF_StarEater"

local RiftEnemyService = {}

local wisps: { Wisp } = {}
local eaters: { Eater } = {}

local function setVisible(model: Model, visible: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if part:GetAttribute("Shown") == nil then
				part:SetAttribute("Shown", part.Transparency)
			end
			part.Transparency = if visible then part:GetAttribute("Shown") :: number else 1
			if part.Name == "Hitbox" then
				part.CanQuery = visible
			end
		elseif part:IsA("Light") or part:IsA("ParticleEmitter") then
			part.Enabled = visible
		end
	end
	model:SetAttribute("Gone", if visible then nil else true)
end

local function nearestPlayer(alive: { Player }, position: Vector3, range: number): Vector3?
	local best = range
	local found: Vector3? = nil
	for _, player in alive do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local distance = (root.Position - position).Magnitude
			if distance < best then
				best, found = distance, root.Position
			end
		end
	end
	return found
end

-- Sternpunkte im Revier eines Sternenfressers zeigen oder verstecken
local function setPoints(eater: Eater, visible: boolean)
	for _, point in eater.points do
		if point.Parent then
			point:SetAttribute("Eaten", if visible then nil else true)
			point.Transparency = if visible then 0 else 1
			local light = point:FindFirstChildOfClass("PointLight")
			if light then
				light.Enabled = visible
			end
		end
	end
end

local function onLevelLoaded(level: Model)
	table.clear(wisps)
	table.clear(eaters)
	local config = Enemies.RiftEater
	for _, item in level:GetDescendants() do
		if not item:IsA("Model") then
			continue
		end
		if CollectionService:HasTag(item, WISP_TAG) then
			table.insert(
				wisps,
				{ model = item, home = item:GetPivot(), position = item:GetPivot().Position, alive = true }
			)
		elseif CollectionService:HasTag(item, EATER_TAG) then
			local home = item:GetPivot()
			local points = {}
			for _, part in level:GetDescendants() do
				if
					part:IsA("BasePart")
					and CollectionService:HasTag(part, LevelTags.StarPoint)
					and part:GetAttribute("Guardian") ~= true
					and (part.Position - home.Position).Magnitude <= config.Reach
				then
					table.insert(points, part)
				end
			end
			table.insert(
				eaters,
				{ model = item, home = home, hunger = 0, fullUntil = 0, points = points, alive = true }
			)
		end
	end
end

local function reset()
	for _, wisp in wisps do
		if wisp.model.Parent then
			wisp.alive = true
			wisp.position = wisp.home.Position
			wisp.model:PivotTo(wisp.home)
			setVisible(wisp.model, true)
		end
	end
	for _, eater in eaters do
		if eater.model.Parent then
			eater.alive = true
			eater.hunger = 0
			eater.fullUntil = 0
			eater.model:SetAttribute("Hunger", 0)
			setVisible(eater.model, true)
			setPoints(eater, true)
		end
	end
end

local function step(dt: number)
	if #wisps == 0 and #eaters == 0 then
		return
	end
	-- (einmal pro Bild statt für jedes Wesen eine neue Liste)
	local alive = LevelService.alivePlayers()
	local wispConfig = Enemies.RiftWisp
	for _, wisp in wisps do
		if wisp.alive and wisp.model.Parent then
			local target = nearestPlayer(alive, wisp.home.Position, wispConfig.Range)
			local goal = target or wisp.home.Position
			local offset = goal - wisp.position
			local speed = if target then wispConfig.Speed else wispConfig.Speed * 0.6
			if offset.Magnitude > 0.2 then
				wisp.position += offset.Unit * math.min(offset.Magnitude, speed * dt)
				local flat = Vector3.new(offset.X, 0, offset.Z)
				wisp.model:PivotTo(
					if flat.Magnitude > 0.1
						then CFrame.lookAt(wisp.position, wisp.position + flat)
						else CFrame.new(wisp.position) * wisp.home.Rotation
				)
			end
		end
	end

	local eaterConfig = Enemies.RiftEater
	local clock = os.clock()
	for _, eater in eaters do
		if not eater.alive or not eater.model.Parent then
			continue
		end
		if eater.fullUntil > 0 then
			-- satt: nach einer Weile spuckt er die Sterne wieder aus
			if clock >= eater.fullUntil then
				eater.fullUntil = 0
				eater.hunger = 0
				setPoints(eater, true)
			end
		elseif nearestPlayer(alive, eater.home.Position, eaterConfig.Range) then
			eater.hunger = math.min(1, eater.hunger + dt / eaterConfig.Patience)
			if eater.hunger >= 1 then
				eater.fullUntil = clock + eaterConfig.FullTime
				setPoints(eater, false)
			end
		else
			eater.hunger = math.max(0, eater.hunger - dt / eaterConfig.Patience)
		end
		eater.model:SetAttribute(
			"Hunger",
			if eater.fullUntil > 0 then 1 else math.floor(eater.hunger * 20) / 20
		)
	end
end

function RiftEnemyService.start()
	ConstellationService.addArrowTarget(WISP_TAG)
	ConstellationService.addArrowTarget(EATER_TAG)
	ConstellationService.Hit:Connect(function(instance: Instance)
		for _, wisp in wisps do
			if wisp.model == instance and wisp.alive then
				wisp.alive = false
				setVisible(wisp.model, false)
			end
		end
		for _, eater in eaters do
			if eater.model == instance and eater.alive then
				eater.alive = false
				eater.fullUntil = 0
				setVisible(eater.model, false)
				setPoints(eater, true)
			end
		end
	end)
	LevelService.LevelLoaded:Connect(onLevelLoaded)
	local lastReset = 0
	LevelService.RunStarted:Connect(function()
		if os.clock() - lastReset > 1 then
			lastReset = os.clock()
			reset()
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return RiftEnemyService
