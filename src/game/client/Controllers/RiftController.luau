--!strict
-- Himmelsrisse auf dem Client: liest beim Levelstart, ob ein Riss läuft (Attribute am
-- Level-Model, vom RiftService gesetzt), hält das für die UI bereit (Store) und setzt die
-- Modifikatoren um, die der Client spürt:
--   * Halbe Schwerkraft  – Sprünge tragen höher und weiter
--   * Sternenregen       – Meteore fallen in die Nähe des Spielers; jeder Einschlag ist
--                          vorher als wachsender Ring am Boden zu sehen
-- (Ewige Nacht regelt der AtmosphereController über die Lichtstimmung, brüchiger Boden und
-- Schattensturm kommen als ganz normale Level-Bausteine vom Server.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Rifts = require(Shared.Config.Rifts)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local MovementController = require(Shared.Client.Controllers.MovementController)

local LevelController = require(script.Parent.LevelController)

export type State = {
	active: boolean,
	tier: number,
	theme: string,
	modifiers: { string },
	daily: boolean,
	checkpoints: number,
	guardian: string?,
}

local METEOR_WARN = 1.25 -- Sekunden: so lange wächst der Ring, bevor der Meteor einschlägt
local METEOR_FALL = 0.32
local METEOR_RADIUS = 4.4
local METEOR_COLOR = Color3.fromRGB(255, 196, 96)

local RiftController = {}

RiftController.Store = Store.new({
	active = false,
	tier = 0,
	theme = "",
	modifiers = {} :: { string },
	daily = false,
	checkpoints = 0,
} :: any)

local player = Players.LocalPlayer
local meteorRun = 0 -- zählt hoch, wenn ein neuer Lauf beginnt: alte Schleifen hören auf

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function effectPart(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = METEOR_COLOR
	part.Parent = workspace
	return part
end

-- Ein Meteor: Ring am Boden wächst, dann der Einschlag. Wer im Ring steht, scheitert.
local function meteor(ground: Vector3, onGround: boolean)
	local flat = CFrame.new(ground + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local ring = effectPart("RiftMeteorRing", Vector3.new(0.15, 1, 1), flat)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = if onGround then 0.35 else 1
	TweenService:Create(ring, TweenInfo.new(METEOR_WARN, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.15, METEOR_RADIUS * 2, METEOR_RADIUS * 2),
	}):Play()
	AudioController.playAt("MeteorWarn", ground, 1, 70)
	task.wait(METEOR_WARN)

	local from = ground + Vector3.new(10, 56, -6)
	local rock = effectPart("RiftMeteor", Vector3.one * 3.2, CFrame.new(from))
	rock.Shape = Enum.PartType.Ball
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.2, 0)
	a1.Position = Vector3.new(0, -1.2, 0)
	a0.Parent, a1.Parent = rock, rock
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.35
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(METEOR_COLOR, Color3.fromRGB(255, 120, 200))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = rock
	TweenService:Create(rock, TweenInfo.new(METEOR_FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = ground,
	}):Play()
	task.wait(METEOR_FALL)

	local root = rootPart()
	if root and AppStore:get().phase == "Playing" then
		local offset = root.Position - ground
		if Vector3.new(offset.X, 0, offset.Z).Magnitude <= METEOR_RADIUS and math.abs(offset.Y) < 9 then
			Net.event(Net.Events.Died):FireServer("Meteor")
		end
	end
	AudioController.playAt("MeteorHit", ground, 1, 90)
	ring:Destroy()
	rock.Transparency = 1
	local flash = effectPart("RiftMeteorFlash", Vector3.one * 2, CFrame.new(ground))
	flash.Shape = Enum.PartType.Ball
	flash.Transparency = 0.2
	TweenService:Create(flash, TweenInfo.new(0.35), {
		Size = Vector3.one * METEOR_RADIUS * 2.4,
		Transparency = 1,
	}):Play()
	task.delay(0.5, function()
		flash:Destroy()
		rock:Destroy()
	end)
end

local function meteorLoop(level: Model, interval: number, run: number)
	local random = Random.new()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level }
	params.RespectCanCollide = true
	while meteorRun == run and level.Parent do
		task.wait(interval * random:NextNumber(0.7, 1.3))
		local state = AppStore:get()
		local root = rootPart()
		local levelState = LevelController.Store:get()
		-- (keine Meteore auf Sternblasen und Stürzende: treffen könnten sie dort nichts)
		if
			meteorRun ~= run
			or not root
			or state.phase ~= "Playing"
			or state.modal ~= nil
			or levelState.bubble
			or levelState.fading
		then
			continue
		end
		-- dorthin, wo der Spieler gleich sein wird – mit etwas Streuung, damit Stehenbleiben
		-- nicht sicher ist und Weiterlaufen nicht immer trifft
		local velocity = MovementController.getPlanarVelocity()
		local angle = random:NextNumber(0, math.pi * 2)
		local spread = random:NextNumber(0, 8)
		local target = root.Position
			+ velocity * (METEOR_WARN * 0.7)
			+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * spread
		local hit = workspace:Raycast(target + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), params)
		local ground = if hit then hit.Position else Vector3.new(target.X, root.Position.Y - 3, target.Z)
		task.spawn(meteor, ground, hit ~= nil)
	end
end

local function onStart()
	meteorRun += 1
	local level = workspace:FindFirstChild("Level")
	local isRift = level ~= nil and level:GetAttribute("Rift") == true
	if not level or not isRift then
		RiftController.Store:set({ active = false, modifiers = {}, guardian = Store.None })
		MovementController.setGravityScale(1)
		return
	end
	local modifiers = {}
	local text = level:GetAttribute("Modifiers")
	if type(text) == "string" then
		for id in string.gmatch(text, "[^,]+") do
			if Rifts.ModifierById[id] then
				table.insert(modifiers, id)
			end
		end
	end
	local guardian = level:GetAttribute("Guardian")
	RiftController.Store:set({
		active = true,
		tier = level:GetAttribute("Tier") or 1,
		theme = level:GetAttribute("Theme") or "",
		modifiers = modifiers,
		daily = level:GetAttribute("Daily") == true,
		checkpoints = level:GetAttribute("Checkpoints") or 0,
		guardian = if type(guardian) == "string" then guardian else Store.None,
	})
	local gravity = level:GetAttribute("Gravity")
	MovementController.setGravityScale(if type(gravity) == "number" then gravity else 1)
	local interval = level:GetAttribute("MeteorInterval")
	if type(interval) == "number" and interval > 0 then
		task.spawn(meteorLoop, level :: Model, interval, meteorRun)
	end
end

-- Am Ziel springt die Belohnungs-Truhe auf: der Deckel (Teil "BtChestLid") klappt um sein
-- Scharnier an der Rückseite nach hinten, das Licht im Inneren flammt auf
local function openChest()
	local level = workspace:FindFirstChild("Level")
	local chest = level and level:FindFirstChild("RiftChest", true)
	local lid = chest and chest:FindFirstChild("BtChestLid")
	if not chest or not chest:IsA("Model") or not lid or not lid:IsA("BasePart") then
		return
	end
	if lid:GetAttribute("Open") then
		return
	end
	lid:SetAttribute("Open", true)
	local hinge = chest:GetPivot() * CFrame.new(0, 1.93, -1.38)
	local offset = hinge:ToObjectSpace(lid.CFrame)
	AudioController.playAt("RiftChest", chest:GetPivot().Position, 1, 160)
	local glow = chest:FindFirstChild("BtGlow")
	if glow and glow:IsA("BasePart") then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(190, 240, 255)
		light.Range = 22
		light.Brightness = 0
		light.Shadows = false
		light.Parent = glow
		TweenService:Create(light, TweenInfo.new(0.5), { Brightness = 2.4 }):Play()
	end
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local alpha = math.min(1, (os.clock() - started) / 0.55)
		-- schwingt etwas über das Ziel hinaus und kommt zurück
		local eased = 1 - (1 - alpha) ^ 3 + math.sin(alpha * math.pi) * 0.08
		if not lid.Parent then
			connection:Disconnect()
			return
		end
		lid.CFrame = hinge * CFrame.Angles(-math.rad(105) * eased, 0, 0) * offset
		if alpha >= 1 then
			connection:Disconnect()
		end
	end)
end

function RiftController.start()
	LevelController.Event:Connect(function(kind)
		if kind == "Start" then
			onStart()
		elseif kind == "Result" then
			-- Lauf vorbei: keine neuen Meteore mehr
			meteorRun += 1
			if RiftController.Store:get().active then
				openChest()
			end
		end
	end)
end

return RiftController
