--!strict
-- Meteorschauer am Himmel der Lobby, solange das Event "MeteorShower" läuft – oder der
-- Supernova-Regen ("NovaRain", in Rosa statt Eisblau). Rein fürs Auge: was die Events bringen,
-- regelt der Server über die Modifikatoren (EventService.modifier).
--   * viele kleine Meteore weit draußen, in unregelmäßigen Abständen und alle in dieselbe
--     Richtung (wie ein echter Schauer), ab und zu ein großer mit langem Schweif
--   * der Himmel bekommt einen Hauch Farbe: ein EIGENER ColorCorrectionEffect in Lighting, der
--     weich ein- und ausblendet und am Ende gelöscht wird – an Lighting selbst ändert sich
--     nichts, also ist danach alles exakt wie vorher
--   * zu Beginn ein Hinweis, bei großen Meteoren ein leises Rauschen
-- Die Menge richtet sich nach der Grafikstufe; auf "Niedrig" gibt es wenige Meteore und keine
-- Himmelsfarbe. Gesteuert allein vom Store des EventControllers.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local EventController = require(Shared.Client.Controllers.EventController)
local ToastController = require(Shared.Client.Controllers.ToastController)

type Look = {
	Type: string,
	Core: Color3,
	Trail: Color3,
	Tint: Color3, -- Farbstich des Himmels (nahe Weiß = kaum merklich)
	ToastKey: string,
}

-- Reihenfolge = Vorrang, falls beide Events gleichzeitig laufen
local LOOKS: { Look } = {
	{
		Type = "NovaRain",
		Core = Theme.Colors.StarWhite,
		Trail = Theme.Colors.Pink,
		Tint = Color3.fromRGB(255, 226, 242),
		ToastKey = "event.nova.start",
	},
	{
		Type = "MeteorShower",
		Core = Theme.Colors.StarWhite,
		Trail = Theme.Colors.Cyan,
		Tint = Color3.fromRGB(220, 236, 255),
		ToastKey = "event.meteor.start",
	},
}

-- Sekunden zwischen zwei Meteoren je Grafikstufe
local INTERVAL: { [string]: NumberRange } = {
	Low = NumberRange.new(1.3, 2.6),
	Medium = NumberRange.new(0.5, 1.2),
	High = NumberRange.new(0.22, 0.75),
}
local BIG_CHANCE = 0.09
local BIG_SOUND_GAP = 9 -- frühestens nach so vielen Sekunden rauscht wieder ein großer
local TINT_TIME = 3
local TOAST_WINDOW = 20 -- Hinweis nur, wenn das Event gerade erst begonnen hat
local EFFECT_NAME = "SF_EventSky"

local MeteorShowerController = {}

local container: Folder
local current: Look? = nil
local run = 0 -- zählt hoch, wenn ein Schauer beginnt oder endet: alte Schleifen hören dann auf
local radiant = Vector3.xAxis -- gemeinsame Flugrichtung dieses Schauers (waagerecht)
local sky: ColorCorrectionEffect? = nil
local lastBigSound = 0

local function random(min: number, max: number): number
	return min + math.random() * (max - min)
end

local function makeMeteor(look: Look, big: boolean): BasePart
	local size = if big then 6 else 2.4
	local meteor = Instance.new("Part")
	meteor.Name = "Meteor"
	meteor.Shape = Enum.PartType.Ball
	meteor.Size = Vector3.one * size
	meteor.Material = Enum.Material.Neon
	meteor.Color = look.Core
	meteor.Anchored = true
	meteor.CanCollide = false
	meteor.CanQuery = false
	meteor.CanTouch = false
	meteor.CastShadow = false

	local head = Instance.new("Attachment")
	head.Position = Vector3.new(0, size * 0.45, 0)
	head.Parent = meteor
	local tail = Instance.new("Attachment")
	tail.Position = Vector3.new(0, -size * 0.45, 0)
	tail.Parent = meteor

	local trail = Instance.new("Trail")
	trail.Attachment0 = head
	trail.Attachment1 = tail
	trail.Lifetime = if big then 1.1 else 0.5
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(look.Core, look.Trail)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Parent = meteor

	-- große Meteore glühen (nicht auf "Niedrig")
	local glowImage = AssetIds.Images.fx_glow
	if big and glowImage and AppStore:get().quality ~= "Low" then
		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromScale(34, 34)
		billboard.LightInfluence = 0
		billboard.Parent = meteor
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Image = glowImage
		image.ImageColor3 = look.Trail
		image.ImageTransparency = 0.3
		image.Size = UDim2.fromScale(1, 1)
		image.Parent = billboard
	end
	return meteor
end

-- Ein Meteor weit draußen, im Blickfeld der Kamera
local function launch(look: Look, big: boolean)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cf = camera.CFrame
	local flat = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	local forward = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local right = forward:Cross(Vector3.yAxis)

	local start = cf.Position
		+ forward * random(520, 900)
		+ right * random(-640, 640)
		+ Vector3.yAxis * random(200, 470)
	local direction = (radiant + Vector3.new(random(-0.1, 0.1), random(-0.6, -0.42), random(-0.1, 0.1))).Unit
	local distance = random(250, 420) * (if big then 1.6 else 1)
	local finish = start + direction * distance
	local time = distance / (if big then random(210, 260) else random(280, 380))

	local meteor = makeMeteor(look, big)
	meteor.CFrame = CFrame.lookAt(start, finish)
	meteor.Parent = container
	TweenService:Create(
		meteor,
		TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = CFrame.lookAt(finish, finish + direction), Size = meteor.Size * 0.3 }
	):Play()
	Debris:AddItem(meteor, time + 1.2)

	if big and os.clock() - lastBigSound >= BIG_SOUND_GAP then
		lastBigSound = os.clock()
		AudioController.play("MeteorWarn", 1.25)
	end
end

local function loop(look: Look, token: number)
	while run == token do
		local quality = AppStore:get().quality
		local range = INTERVAL[quality] or INTERVAL.High
		task.wait(random(range.Min, range.Max))
		if run ~= token then
			break
		end
		launch(look, math.random() < BIG_CHANCE)
		-- ab und zu zwei, drei kurz hintereinander (nicht auf "Niedrig")
		if quality ~= "Low" and math.random() < 0.25 then
			for _ = 1, math.random(1, 2) do
				task.wait(random(0.05, 0.18))
				if run == token then
					launch(look, false)
				end
			end
		end
	end
end

-- Himmelsfarbe ein- oder ausblenden (look = nil: zurück zum normalen Himmel, Effekt löschen)
local function setSky(look: Look?)
	local info = TweenInfo.new(TINT_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	if look and AppStore:get().quality ~= "Low" then
		local effect = sky
		if not effect then
			effect = Instance.new("ColorCorrectionEffect")
			effect.Name = EFFECT_NAME
			effect.Parent = Lighting
			sky = effect
		end
		TweenService:Create(effect :: ColorCorrectionEffect, info, {
			TintColor = look.Tint,
			Saturation = 0.08,
			Brightness = 0.015,
		}):Play()
	elseif sky then
		local effect = sky
		sky = nil
		local tween = TweenService:Create(effect, info, {
			TintColor = Color3.new(1, 1, 1),
			Saturation = 0,
			Brightness = 0,
		})
		tween.Completed:Once(function()
			effect:Destroy()
		end)
		tween:Play()
	end
end

local function wantedLook(): (Look?, EventController.ActiveEvent?)
	for _, look in LOOKS do
		local event = EventController.isActive(look.Type)
		if event then
			return look, event
		end
	end
	return nil, nil
end

local function update()
	local look, event = wantedLook()
	if look == current then
		return
	end
	current = look
	run += 1
	setSky(look)
	if not look or not event then
		return
	end

	local angle = random(0, math.pi * 2)
	radiant = Vector3.new(math.cos(angle), 0, math.sin(angle))
	task.spawn(loop, look, run)

	-- Hinweis nur zum echten Beginn und nur, wer in der Sternwarte unterwegs ist
	local phase = AppStore:get().phase
	if EventController.now() - event.StartedAt < TOAST_WINDOW and (phase == "Lobby" or phase == "Map") then
		ToastController.show(look.ToastKey)
		AudioController.play("Sparkle")
	end
end

function MeteorShowerController.start()
	container = Instance.new("Folder")
	container.Name = "SF_MeteorShower"
	container.Parent = workspace

	-- Rest eines früheren Laufs (z. B. nach einem Neustart der Skripte im Studio)
	local stale = Lighting:FindFirstChild(EFFECT_NAME)
	if stale then
		stale:Destroy()
	end

	EventController.start()
	EventController.Store.Changed:Connect(update)
	update()
end

return MeteorShowerController
