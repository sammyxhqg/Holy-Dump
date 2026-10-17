--!strict
-- Saison-Stimmung der Sternwarte auf dem Client. Der Server stellt während der Kürbisnacht
-- die Halloween-Deko auf und setzt das Attribut SF_SeasonLook = "Halloween" an workspace
-- (SeasonLookService); hier kommt dazu, was nur fürs Auge ist:
--   * violettes, etwas gedämpftes Licht und ein orangefarbener Mond – eigene Schichten des
--     WorldFx (Farbkorrektur "Season", Mond "Season"), die weich ein- und ausblenden und
--     danach gelöscht sind. An Lighting selbst ändert sich nichts.
--   * leichter Bodennebel: ein paar Partikel-Felder in einem eigenen Ordner
--   * Fledermaus-Schwärme (Tag SF_HwBats, Attribute Phase / Radius / Speed) kreisen gemächlich
--   * das Glühen der Kürbisse und Kerzen (Tag SF_HwGlow) flackert leicht
-- Ohne das Attribut ist nichts davon da: die Lobby sieht exakt aus wie immer.
-- Grafikstufe: auf "Niedrig" kein Nebel und kein Flackern, die Fledermäuse bewegen sich nur
-- jeden dritten Frame; bewegt wird ohnehin nur, was in der Nähe der Kamera ist.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local Config = require(Shared.Config.Halloween)

local WorldFx = require(script.Parent.Parent.WorldFx)

local ATTRIBUTE = "SF_SeasonLook"
local LAYER = "Season"
local FOLDER_NAME = "SF_SeasonLook"
local BATS_TAG = "SF_HwBats"
local GLOW_TAG = "SF_HwGlow"
local FADE = 3 -- Sekunden für das Ein- und Ausblenden der Stimmung
local BATS_RANGE = 280 -- Studs um die Kamera, in denen sich Schwärme bewegen
local GLOW_RANGE = 170
local GLOW_INTERVAL = 1 / 15 -- das Flackern braucht keine 60 Bilder pro Sekunde
local FOG_RADIUS = 76 -- die Nebelfelder liegen auf einem Ring über der Wiese
local FOG_SIZE = Vector3.new(44, 0.5, 44)

type Bats = { model: Model, base: CFrame, phase: number, radius: number, speed: number }
type Glow = { part: BasePart, base: number, seed: number }

local SeasonLookController = {}

local started = false
local current: string? = nil
local fog: Folder? = nil
local connection: RBXScriptConnection? = nil
local bats: { [Instance]: Bats } = {}
local glows: { [Instance]: Glow } = {}
local frame = 0
local glowClock = 0

local function number(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else default
end

---------------------------------------------------------------------------
-- Fledermäuse und Glühen
---------------------------------------------------------------------------

local function addBats(instance: Instance)
	if instance:IsA("Model") and instance:IsDescendantOf(workspace) then
		bats[instance] = {
			model = instance,
			base = instance:GetPivot(),
			phase = number(instance, "Phase", math.random()) * math.pi * 2,
			radius = number(instance, "Radius", 7),
			speed = number(instance, "Speed", 0.3),
		}
	end
end

local function addGlow(instance: Instance)
	if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
		glows[instance] = { part = instance, base = instance.Transparency, seed = math.random() * 100 }
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local low = AppStore:get().quality == "Low"
	local clock = os.clock()
	frame += 1

	if not low or frame % 3 == 0 then
		for _, entry in bats do
			local centre = entry.base.Position
			if (centre - eye).Magnitude <= BATS_RANGE then
				-- gemächlicher Kreis um den Platz des Schwarms, dabei sacht auf und ab
				local angle = clock * entry.speed + entry.phase
				local position = centre
					+ Vector3.new(
						math.cos(angle) * entry.radius,
						math.sin(angle * 2.3 + entry.phase) * 1.2,
						math.sin(angle) * entry.radius
					)
				local heading = Vector3.new(-math.sin(angle), 0, math.cos(angle))
				-- (die Vorderseite der Modelle zeigt nach +Z: der Blick geht entgegen der Flugrichtung)
				entry.model:PivotTo(
					CFrame.lookAt(position, position - heading)
						* CFrame.Angles(0, 0, math.sin(angle * 3) * 0.12)
				)
			end
		end
	end

	glowClock += dt
	if low or glowClock < GLOW_INTERVAL then
		return
	end
	glowClock = 0
	for _, entry in glows do
		if (entry.part.Position - eye).Magnitude <= GLOW_RANGE then
			-- unruhig wie eine Kerze, aber nur ein wenig: das Glühen bleibt immer gut sichtbar
			local flicker = math.clamp(0.5 + math.noise(clock * 3.1, entry.seed), 0, 1)
			entry.part.Transparency = math.clamp(entry.base + flicker * 0.2, 0, 1)
		end
	end
end

-- Alles zurück in die Ausgangslage (falls die Deko länger steht als die Stimmung)
local function rest()
	for _, entry in bats do
		if entry.model.Parent then
			entry.model:PivotTo(entry.base)
		end
	end
	for _, entry in glows do
		if entry.part.Parent then
			entry.part.Transparency = entry.base
		end
	end
end

---------------------------------------------------------------------------
-- Bodennebel
---------------------------------------------------------------------------

local function clearFog()
	if fog then
		fog:Destroy()
		fog = nil
	end
end

local function buildFog()
	clearFog()
	local look = Config.Look
	if AppStore:get().quality == "Low" or look.FogZones <= 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for index = 1, look.FogZones do
		local angle = (index - 0.5) / look.FogZones * math.pi * 2
		local zone = Instance.new("Part")
		zone.Name = "Fog"
		zone.Anchored = true
		zone.CanCollide = false
		zone.CanQuery = false
		zone.CanTouch = false
		zone.Transparency = 1
		zone.Size = FOG_SIZE
		zone.CFrame = CFrame.new(math.sin(angle) * FOG_RADIUS, 1.6, math.cos(angle) * FOG_RADIUS)
		zone.Parent = folder

		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = AssetIds.Images.fx_puff or AssetIds.Images.fx_glow or ""
		emitter.Color = ColorSequence.new(look.FogColor)
		emitter.LightEmission = 0.25
		emitter.LightInfluence = 0.4
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 10),
			NumberSequenceKeypoint.new(1, 18),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.9),
			NumberSequenceKeypoint.new(0.75, 0.9),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(8, 11)
		emitter.Speed = NumberRange.new(0.3, 0.9)
		emitter.SpreadAngle = Vector2.new(80, 80)
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-6, 6)
		emitter.Rate = look.FogRate
		emitter.Parent = zone
		-- (die Menge folgt der Grafikstufe: GraphicsController)
		CollectionService:AddTag(emitter, "SF_Particle")
	end
	folder.Parent = workspace
	fog = folder
end

---------------------------------------------------------------------------

local function apply(look: string?)
	if look == current then
		return
	end
	current = look
	if look == "Halloween" then
		local tone = Config.Look
		WorldFx.setTint(LAYER, {
			Tint = tone.Tint,
			Brightness = tone.Brightness,
			Contrast = tone.Contrast,
			Saturation = tone.Saturation,
		}, FADE)
		WorldFx.setMoon(LAYER, tone.Moon, tone.MoonSize, FADE)
		buildFog()
		if not connection then
			connection = RunService.RenderStepped:Connect(step)
		end
	else
		WorldFx.setTint(LAYER, nil, FADE)
		WorldFx.setMoon(LAYER, nil, nil, FADE)
		clearFog()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		rest()
	end
end

local function read()
	local look = workspace:GetAttribute(ATTRIBUTE)
	apply(if type(look) == "string" then look else nil)
end

function SeasonLookController.start()
	if started then
		return
	end
	started = true

	-- Reste eines früheren Laufs (z. B. nach einem Neustart der Skripte im Studio)
	WorldFx.setTint(LAYER, nil, 0)
	local stale = workspace:FindFirstChild(FOLDER_NAME)
	if stale then
		stale:Destroy()
	end

	for _, instance in CollectionService:GetTagged(BATS_TAG) do
		addBats(instance)
	end
	CollectionService:GetInstanceAddedSignal(BATS_TAG):Connect(addBats)
	CollectionService:GetInstanceRemovedSignal(BATS_TAG):Connect(function(instance)
		bats[instance] = nil
	end)
	for _, instance in CollectionService:GetTagged(GLOW_TAG) do
		addGlow(instance)
	end
	CollectionService:GetInstanceAddedSignal(GLOW_TAG):Connect(addGlow)
	CollectionService:GetInstanceRemovedSignal(GLOW_TAG):Connect(function(instance)
		glows[instance] = nil
	end)

	workspace:GetAttributeChangedSignal(ATTRIBUTE):Connect(read)
	-- Grafikstufe gewechselt: Nebel gibt es nur über "Niedrig"
	AppStore.Changed:Connect(function(state, old)
		if current and state.quality ~= old.quality then
			buildFog()
		end
	end)
	read()
end

return SeasonLookController
