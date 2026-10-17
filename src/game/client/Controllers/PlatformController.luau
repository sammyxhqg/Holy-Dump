--!strict
-- Level-Bausteine, die sich bewegen oder den Spieler abschießen. Läuft auf dem
-- Client: ruckelfrei und ohne Netzwerk-Verzögerung. Bewegungen sind über die
-- Server-Zeit synchronisiert, damit sie später im Koop für alle gleich laufen.
--
--   MovingPlatform  pendelt um Offset (Vector3) in Period Sekunden (Phase 0..1)
--   FallingPlatform wackelt nach Betreten, fällt nach Delay, kommt nach Respawn zurück
--   Bouncer         Sprungpilz: schießt beim Landen nach oben (Height)
--   Dandelion       Pusteblume: hoher Abschuss mit sanftem Gleiten (Height)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local LevelTags = require(Shared.Config.LevelTags)
local Movement = require(Shared.Config.Movement)

local InputController = require(Shared.Client.Controllers.InputController)
local LevelReady = require(script.Parent.Parent.LevelReady)
local MovementController = require(Shared.Client.Controllers.MovementController)

type Mover = {
	instance: PVInstance,
	base: CFrame,
	offset: Vector3,
	period: number,
	phase: number,
	part: BasePart?, -- Teil, dessen Geschwindigkeit gesetzt wird (einmal gesucht, nicht jedes Bild)
}
type Faller = { part: BasePart, base: CFrame, delay: number, respawn: number, state: string }

local PlatformController = {}

local player = Players.LocalPlayer
local movers: { [Instance]: Mover } = {}
local fallers: { [Instance]: Faller } = {}
local lastBounce = 0

local function attr(instance: Instance, name: string, default: any): any
	local value = instance:GetAttribute(name)
	return if value == nil then default else value
end

local function primaryPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	elseif instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

-- Pendelbewegung (weich, Sinus) – Position und Geschwindigkeit zur Zeit t
local function moverOffset(mover: Mover, t: number): (Vector3, Vector3)
	local w = 2 * math.pi / mover.period
	local s = math.sin(t * w + mover.phase * 2 * math.pi)
	local c = math.cos(t * w + mover.phase * 2 * math.pi)
	return mover.offset * (0.5 + 0.5 * s), mover.offset * (0.5 * c * w)
end

local function updateMovers()
	local t = workspace:GetServerTimeNow()
	for _, mover in movers do
		if not mover.instance.Parent then
			continue -- (altes Level schon entfernt, das neue ist noch nicht registriert)
		end
		local offset, velocity = moverOffset(mover, t)
		mover.instance:PivotTo(mover.base + offset)
		-- Geschwindigkeit setzen, damit der Humanoid auf der Plattform mitfährt
		local part = mover.part
		if not part or part.Parent == nil then
			part = primaryPart(mover.instance)
			mover.part = part
		end
		if part then
			part.AssemblyLinearVelocity = velocity
		end
	end
end

local standParams = RaycastParams.new()
standParams.FilterType = Enum.RaycastFilterType.Include

local function standingOn(part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not character then
		return false
	end
	standParams.FilterDescendantsInstances = { part }
	return workspace:Raycast(root.Position, Vector3.new(0, -6, 0), standParams) ~= nil
end

-- Sichtbare Teile eines Bausteins: der markierte Teil selbst (oft unsichtbarer
-- Kollisionsteil) plus angeschweißte Mesh-Teile darunter
local function visualParts(part: BasePart): { BasePart }
	local list = { part }
	for _, d in part:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

local function fadeTo(part: BasePart, visible: boolean, time: number)
	for _, p in visualParts(part) do
		local target = if visible then (p:GetAttribute("BaseTransparency") or 0) else 1
		TweenService:Create(p, TweenInfo.new(time), { Transparency = target }):Play()
	end
end

local function triggerFall(faller: Faller)
	if faller.state ~= "Idle" then
		return
	end
	faller.state = "Shaking"
	local part = faller.part
	AudioController.playAt("Crumble", part.Position, nil, 90)
	local start = os.clock()
	-- Wackeln als Vorwarnung
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - start
		if elapsed >= faller.delay then
			connection:Disconnect()
			faller.state = "Falling"
			local tween = TweenService:Create(
				part,
				TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = faller.base - Vector3.new(0, 60, 0) }
			)
			tween:Play()
			fadeTo(part, false, 1.2)
			task.delay(1.2, function()
				part.CanCollide = false
			end)
			task.delay(faller.respawn, function()
				part.CFrame = faller.base
				part.CanCollide = true
				fadeTo(part, true, 0.4)
				faller.state = "Idle"
			end)
			return
		end
		local shake = math.sin(elapsed * 60) * 0.12 * (elapsed / faller.delay)
		part.CFrame = faller.base * CFrame.new(shake, 0, shake * 0.6)
	end)
end

-- Pilz/Pusteblume federt sichtbar ein: alle sichtbaren Teile werden um die
-- Unterkante des Kollisionsteils gestaucht und schwingen elastisch zurück
local squashing: { [BasePart]: boolean } = {}

local function squash(part: BasePart)
	if squashing[part] then
		return
	end
	squashing[part] = true
	local pivot = part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)
	local entries = {}
	for _, p in visualParts(part) do
		table.insert(entries, { part = p, size = p.Size, offset = pivot:ToObjectSpace(p.CFrame) })
	end
	local value = Instance.new("NumberValue")
	value.Value = 1
	local function apply(t: number)
		-- t = 1: gestaucht, t = 0: Ruhe
		local scale = Vector3.new(1 + 0.15 * t, 1 - 0.4 * t, 1 + 0.15 * t)
		for _, entry in entries do
			local offset = entry.offset
			local position = offset.Position * scale
			entry.part.Size = entry.size * scale
			entry.part.CFrame = pivot * (CFrame.new(position) * offset.Rotation)
		end
	end
	apply(1)
	value.Changed:Connect(apply)
	local tween = TweenService:Create(value, TweenInfo.new(0.45, Enum.EasingStyle.Elastic), { Value = 0 })
	tween.Completed:Connect(function()
		apply(0)
		value:Destroy()
		squashing[part] = nil
	end)
	tween:Play()
end

local function bounce(part: BasePart, glide: boolean)
	local now = os.clock()
	if now - lastBounce < 0.25 then
		return
	end
	lastBounce = now
	local height = attr(part, "Height", if glide then Movement.DandelionHeight else Movement.BounceHeight)
	-- Sprung gehalten beim Aufkommen: höher hinaus (wie ein Trampolin-Timing)
	if InputController.isHeld("Jump") then
		height *= Movement.BounceBoost
	end
	MovementController.launch(height, glide)
	AudioController.play(if glide then "Puff" else "Bounce")
	squash(part)
end

local function onTouched(hit: BasePart)
	if CollectionService:HasTag(hit, LevelTags.Bouncer) then
		bounce(hit, false)
	elseif CollectionService:HasTag(hit, LevelTags.Dandelion) then
		bounce(hit, true)
	elseif CollectionService:HasTag(hit, LevelTags.FallingPlatform) then
		local faller = fallers[hit]
		if faller and standingOn(hit) then
			triggerFall(faller)
		end
	end
end

-- Sprunghilfen jeden Frame prüfen: das Touched-Ereignis allein kommt nicht immer
-- (z. B. wenn man ohne Sprung auf den Pilz läuft oder schon darauf steht)
local pads: { { part: BasePart, glide: boolean } } = {}

local function checkPads()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or root.Anchored or root.AssemblyLinearVelocity.Y > 4 then
		return
	end
	local feet = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	for _, pad in pads do
		local part = pad.part
		if not part.Parent then
			continue
		end
		if pad.glide or part.Shape == Enum.PartType.Ball then
			-- Pusteblume: Kugel
			if (root.Position - part.Position).Magnitude < part.Size.X / 2 + 2.8 then
				bounce(part, pad.glide)
				return
			end
		elseif part.Shape == Enum.PartType.Cylinder then
			-- liegender Zylinder: lokale X-Achse zeigt nach oben
			local point = part.CFrame:PointToObjectSpace(feet)
			local radial = math.sqrt(point.Y * point.Y + point.Z * point.Z)
			local above = point.X - part.Size.X / 2
			if radial < part.Size.Y / 2 + 0.6 and above > -1.2 and above < 1.4 then
				bounce(part, false)
				return
			end
		end
	end
end

local function register()
	table.clear(movers)
	table.clear(fallers)
	table.clear(pads)
	for _, entry in { { LevelTags.Bouncer, false }, { LevelTags.Dandelion, true } } do
		for _, part in CollectionService:GetTagged(entry[1] :: string) do
			if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
				table.insert(pads, { part = part, glide = entry[2] :: boolean })
			end
		end
	end
	for _, instance in CollectionService:GetTagged(LevelTags.MovingPlatform) do
		if instance:IsA("PVInstance") and instance:IsDescendantOf(workspace) then
			movers[instance] = {
				instance = instance,
				base = instance:GetPivot(),
				offset = attr(instance, "Offset", Vector3.new(0, 0, 20)),
				period = attr(instance, "Period", 4),
				phase = attr(instance, "Phase", 0),
				part = primaryPart(instance),
			}
		end
	end
	for _, part in CollectionService:GetTagged(LevelTags.FallingPlatform) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			fallers[part] = {
				part = part,
				base = part.CFrame,
				delay = attr(part, "Delay", 0.6),
				respawn = attr(part, "Respawn", 3),
				state = "Idle",
			}
		end
	end
end

function PlatformController.start()
	-- erst registrieren, wenn das Level vollständig angekommen ist
	LevelReady.onReady(register)

	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Touched:Connect(onTouched)
	end
	if player.Character then
		task.spawn(watch, player.Character)
	end
	player.CharacterAdded:Connect(watch)

	-- Vor der Physik bewegen, damit Mitfahren sauber funktioniert
	RunService.PreSimulation:Connect(updateMovers)
	RunService.Heartbeat:Connect(checkPads)
end

return PlatformController
