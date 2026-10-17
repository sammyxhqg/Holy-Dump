--!strict
-- Die Sternschnuppe des Lobby-Events, wie die Spieler sie sehen (der Server entscheidet alles:
-- lobby ShootingStarService). Nachrichten kommen über den EventController:
--   "Star"         eine Sternschnuppe fällt: heller Stern mit Schweif im Bogen über den Himmel,
--                  Einschlag mit Lichtring, danach markieren eine Lichtsäule und ein Schein am
--                  Boden die Stelle, bis jemand sie einsammelt
--   "StarClaimed"  jemand hat sie gefangen: Funken, Hinweis mit dem Namen (bzw. der Belohnung)
--   "StarGone"     niemand kam: sie verglüht
-- Alles besteht aus Teilen, Beams und Partikeln, die hier im Code entstehen – nichts davon
-- kollidiert oder kostet Netzwerk. Auf niedriger Grafikstufe fallen Funken und Lichtblitz weg.
-- (Die kleinen Sternschnuppen am Himmel macht Shared ShootingStarController; die hier ist
-- die eine, die wirklich landet.)

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Events = require(Shared.Config.Events)
local GraphicsPresets = require(Shared.Config.GraphicsPresets)
local Locale = require(Shared.Locale)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local EventController = require(Shared.Client.Controllers.EventController)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local ToastController = require(Shared.Client.Controllers.ToastController)

local ARC_HEIGHT = 90 -- so weit wölbt sich die Flugbahn nach oben
local PILLAR_HEIGHT = 170
local HOVER = 2.4 -- Höhe des liegenden Sterns über dem Boden (wie im ShootingStarService)
local SOUND_RANGE = 420 -- den Einschlag hört man auf der ganzen Insel

type Shown = {
	Id: string,
	Folder: Folder,
	Landing: Vector3,
	Landed: boolean,
	Flight: RBXScriptConnection?,
}

local ShootingStarEventController = {}

local container: Folder
local shown: Shown? = nil

local function preset(): GraphicsPresets.Preset
	return GraphicsController.getPreset() or GraphicsPresets.High
end

-- Hinweise nur, wenn der Spieler in der Sternwarte unterwegs ist (nicht im Title Screen)
local function inLobby(): boolean
	local phase = AppStore:get().phase
	return phase == "Lobby" or phase == "Map"
end

local function translate(key: string): string
	return Locale.get(AppStore:get().language, key)
end

local function rewardName(reward: RewardCore.Reward): string
	if reward.Kind == "Capsule" and reward.Id then
		return translate("capsule." .. reward.Id .. ".name")
	elseif reward.Kind == "Creature" and reward.Id then
		return translate("creature." .. reward.Id .. ".name")
	end
	return RewardCore.text(reward, translate)
end

local function effectPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function fading(from: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(1, 1) })
end

local function sparkles(parent: Instance, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_sparkle or ""
	emitter.Color = ColorSequence.new(Theme.Colors.StarWhite, Theme.Colors.Star)
	emitter.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = fading(0)
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(3, 10)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Rate = rate
	emitter.Parent = parent
	return emitter
end

---------------------------------------------------------------------------
-- Einschlag und Markierung
---------------------------------------------------------------------------

-- Lichtring am Boden, Funken und (außer auf "Niedrig") ein kurzer Lichtblitz
local function burst(position: Vector3, scale: number)
	local quality = preset()

	local ring = effectPart("StarRing", Vector3.new(0.5, 3, 3), Theme.Colors.StarPale, container)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.25
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	TweenService:Create(ring, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.5, 44 * scale, 44 * scale),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 1)

	local holder = effectPart("StarBurst", Vector3.one, Theme.Colors.StarPale, container)
	holder.Transparency = 1
	holder.CFrame = CFrame.new(position + Vector3.new(0, HOVER, 0))
	Debris:AddItem(holder, 2.5)
	if quality.ParticleRate >= 0.5 then
		local emitter = sparkles(holder, 0)
		emitter.Speed = NumberRange.new(14, 34)
		emitter.Drag = 3
		-- (ein Frame Abstand: frisch erzeugte Emitter verschlucken Emit sonst manchmal)
		task.defer(function()
			emitter:Emit(math.ceil(36 * quality.ParticleRate * scale))
		end)
	end
	if quality.DecorLights then
		local flash = Instance.new("PointLight")
		flash.Color = Theme.Colors.StarPale
		flash.Range = 60
		flash.Brightness = 3.5 * scale
		flash.Shadows = false
		flash.Parent = holder
		TweenService:Create(flash, TweenInfo.new(0.7), { Brightness = 0 }):Play()
	end
end

-- Lichtsäule, Schein am Boden und leise Funken: so findet man die Stelle von überall
local function buildMarker(folder: Folder, landing: Vector3, radius: number)
	local anchor = effectPart("StarMarker", Vector3.one, Theme.Colors.Star, folder)
	anchor.Transparency = 1
	anchor.CFrame = CFrame.new(landing)

	local foot = Instance.new("Attachment")
	foot.Position = Vector3.new(0, 0.5, 0)
	foot.Parent = anchor
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, PILLAR_HEIGHT, 0)
	top.Parent = anchor

	local pillar = Instance.new("Beam")
	pillar.Name = "Pillar"
	pillar.Attachment0 = foot
	pillar.Attachment1 = top
	pillar.FaceCamera = true
	pillar.Segments = 1
	pillar.Width0 = 6
	pillar.Width1 = 1.5
	pillar.LightEmission = 1
	pillar.LightInfluence = 0
	pillar.Color = ColorSequence.new(Theme.Colors.StarPale, Theme.Colors.Star)
	pillar.Transparency = fading(0.45)
	pillar.Parent = anchor

	-- Schein am Boden in der Größe des Bereichs, in dem man die Sternschnuppe fängt. Etwas
	-- dick, damit er auch dort aus der Wiese schaut, wo ihr Mesh höher liegt als der Boden.
	local glow = effectPart("Glow", Vector3.new(0.7, radius * 2, radius * 2), Theme.Colors.Star, folder)
	glow.Shape = Enum.PartType.Cylinder
	glow.Transparency = 0.62
	glow.CFrame = CFrame.new(landing + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, 0, math.rad(90))
	TweenService:Create(
		glow,
		TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.86 }
	):Play()

	local core = Instance.new("Attachment")
	core.Position = Vector3.new(0, HOVER, 0)
	core.Parent = anchor
	local emitter = sparkles(core, 7)
	emitter.Speed = NumberRange.new(1, 4)
	emitter.Acceleration = Vector3.new(0, 3, 0)
	-- über den Tag regelt der GraphicsController die Menge je Grafikstufe
	CollectionService:AddTag(emitter, "SF_Particle")
end

local function clear()
	local current = shown
	if not current then
		return
	end
	shown = nil
	if current.Flight then
		current.Flight:Disconnect()
	end
	current.Folder:Destroy()
end

local function land(current: Shown, radius: number, impact: boolean)
	if current.Landed then
		return
	end
	current.Landed = true
	if current.Flight then
		current.Flight:Disconnect()
		current.Flight = nil
	end
	local falling = current.Folder:FindFirstChild("FallingStar")
	if falling then
		falling:Destroy()
	end
	if impact then
		burst(current.Landing, 1)
		AudioController.playAt("Impact", current.Landing, 1.15, SOUND_RANGE)
	end
	buildMarker(current.Folder, current.Landing, radius)
end

---------------------------------------------------------------------------
-- Flug
---------------------------------------------------------------------------

local function makeFallingStar(folder: Folder): Part
	local quality = preset()
	local star = effectPart("FallingStar", Vector3.one * 5, Theme.Colors.StarWhite, folder)
	star.Shape = Enum.PartType.Ball

	local head = Instance.new("Attachment")
	head.Position = Vector3.new(0, 2, 0)
	head.Parent = star
	local tail = Instance.new("Attachment")
	tail.Position = Vector3.new(0, -2, 0)
	tail.Parent = star

	local trail = Instance.new("Trail")
	trail.Attachment0 = head
	trail.Attachment1 = tail
	trail.Lifetime = if quality.ParticleRate >= 0.5 then 1.4 else 0.8
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Theme.Colors.StarWhite, Theme.Colors.Star)
	trail.Transparency = fading(0)
	trail.WidthScale =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	trail.Parent = star

	if quality.ParticleRate >= 0.5 then
		sparkles(star, 40 * quality.ParticleRate)
	end

	-- weicher Schein, damit man sie schon aus der Ferne sieht
	local glowImage = AssetIds.Images.fx_glow
	if glowImage then
		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromScale(30, 30)
		billboard.LightInfluence = 0
		billboard.Parent = star
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Image = glowImage
		image.ImageColor3 = Theme.Colors.StarPale
		image.ImageTransparency = 0.25
		image.Size = UDim2.fromScale(1, 1)
		image.Parent = billboard
	end
	return star
end

local function fly(current: Shown, from: Vector3, landsAt: number, radius: number)
	local landing = current.Landing
	local control = (from + landing) / 2 + Vector3.new(0, ARC_HEIGHT, 0)
	local total = math.max(1, Events.Types.ShootingStar.Params.FlightTime)
	local star = makeFallingStar(current.Folder)

	local function at(alpha: number): Vector3
		local a = from:Lerp(control, alpha)
		local b = control:Lerp(landing, alpha)
		return a:Lerp(b, alpha)
	end

	local function step()
		local left = landsAt - workspace:GetServerTimeNow()
		local alpha = math.clamp(1 - left / total, 0, 1)
		-- wird zum Boden hin schneller
		local eased = alpha * alpha
		local position = at(eased)
		star.CFrame = CFrame.lookAt(position, at(math.min(1, eased + 0.02)) + Vector3.new(0, -0.01, 0))
		if alpha >= 1 then
			land(current, radius, true)
		end
	end
	step()
	if not current.Landed then
		current.Flight = RunService.RenderStepped:Connect(step)
	end
end

---------------------------------------------------------------------------
-- Nachrichten des Servers
---------------------------------------------------------------------------

local function onStar(payload: { [string]: any })
	local id, from, landing, landsAt = payload.Id, payload.From, payload.Landing, payload.LandsAt
	if
		type(id) ~= "string"
		or typeof(from) ~= "Vector3"
		or typeof(landing) ~= "Vector3"
		or type(landsAt) ~= "number"
	then
		return
	end
	if shown and shown.Id == id then
		return -- kennen wir schon (Stand erneut angefragt)
	end
	clear()

	local radius = if type(payload.Radius) == "number" then math.clamp(payload.Radius, 2, 30) else 8
	local folder = Instance.new("Folder")
	folder.Name = "EventStar"
	folder.Parent = container
	local current: Shown = { Id = id, Folder = folder, Landing = landing, Landed = false, Flight = nil }
	shown = current

	local left = landsAt - workspace:GetServerTimeNow()
	if left > 0.3 then
		fly(current, from, landsAt, radius)
		if inLobby() then
			ToastController.show("event.star.falling")
			AudioController.play("FallWhistle")
		end
	else
		-- schon gelandet (später dazugekommen): nur die Markierung
		land(current, radius, false)
	end

	-- Sicherung: kommt das Ende nicht an (Verbindung), räumt sich die Markierung selbst weg
	if type(payload.EndsAt) == "number" then
		task.delay(math.max(1, payload.EndsAt - EventController.now()) + 3, function()
			if shown == current then
				clear()
			end
		end)
	end
end

local function onClaimed(payload: { [string]: any })
	local current = shown
	if current and current.Id == payload.Id then
		burst(current.Landing, 0.6)
		clear()
	end
	if not inLobby() then
		return
	end
	if payload.UserId == Players.LocalPlayer.UserId then
		AudioController.play("Fanfare")
		local reward = payload.Reward
		if RewardCore.valid(reward) then
			ToastController.show("event.star.caught.you", rewardName(reward))
		else
			ToastController.show("event.star.caught.self")
		end
	elseif type(payload.Name) == "string" then
		AudioController.play("Sparkle")
		ToastController.show("event.star.caught.other", payload.Name)
	end
end

local function onGone(payload: { [string]: any })
	local current = shown
	if not current or current.Id ~= payload.Id then
		return
	end
	local landed = current.Landed
	clear()
	if landed and inLobby() then
		ToastController.show("event.star.gone")
	end
end

function ShootingStarEventController.start()
	container = Instance.new("Folder")
	container.Name = "SF_EventEffects"
	container.Parent = workspace

	EventController.start()
	EventController.Message:Connect(function(payload)
		if payload.Type == "Star" then
			onStar(payload)
		elseif payload.Type == "StarClaimed" then
			onClaimed(payload)
		elseif payload.Type == "StarGone" then
			onGone(payload)
		end
	end)
	-- liegt gerade eine Sternschnuppe? Der Server schickt sie mit dem Stand hinterher.
	EventController.sync()
end

return ShootingStarEventController
