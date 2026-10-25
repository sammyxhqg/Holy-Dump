--!strict
-- Saison-Stimmung der Sternwarte auf dem Client. Der Server stellt während der Kürbisnacht
-- die Halloween-Deko auf und setzt das Attribut SF_SeasonLook = "Halloween" an workspace
-- (SeasonLookService); hier kommt dazu, was nur fürs Auge und fürs Ohr ist:
--   * violettes, etwas gedämpftes Licht und ein orangefarbener Mond – eigene Schichten des
--     WorldFx (Farbkorrektur "Season", Mond "Season"), die weich ein- und ausblenden und
--     danach gelöscht sind. An Lighting selbst ändert sich nichts.
--   * der Nachthimmel des Laternentals (Config.Halloween.Look.Sky, tools/gen_sky.py "hollow":
--     violette Nacht, Kürbismond an derselben Stelle wie der Mond der Sternwarte). Weltkarte
--     und Cutscenes setzen ihren eigenen Himmel und stellen danach den vorigen wieder her –
--     getauscht wird darum nur auf dem Titelbild und in der Sternwarte (syncSky)
--   * Bodennebel und aufsteigende Glut: ein paar Partikel-Felder in einem eigenen Ordner
--   * Nachtfarben: violett-blaues Laub, gedämpfte Wiese, kürbisorange Sternblumen, und die
--     Laternen der Sternwarte leuchten abwechselnd kürbisorange und violett
--   * Fledermaus-Schwärme (Tag SF_HwBats, Attribute Phase / Radius / Speed) kreisen gemächlich
--   * das Glühen der Kürbisse und Kerzen (Tag SF_HwGlow) flackert leicht
--   * ab und zu zieht ein Geisterlicht mit Schweif über den Himmel, und alle paar Minuten
--     dreht Grusella auf ihrem Besen eine Runde um die Sternwarte (Funkenschweif, Zauberklang)
--   * Geräusche: leiser Wind, ab und zu eine Eule in der Ferne, Gekicher bei den Gespenstern
--     (Tag SF_HwGhost), Blubbern an den Kesseln (Tag SF_HwCauldron)
--   * die Musik der Sternwarte (Spielphase "Lobby") wird das Halloween-Stück
--     (Config.Sounds.LobbyThemeHalloween) – weich übergeblendet; eine laufende Cutscene behält
--     ihre Musik, danach kommt das passende Stück
-- Ohne das Attribut ist nichts davon da: die Lobby sieht und klingt exakt wie immer.
-- Grafikstufe: auf "Niedrig" kein Nebel, keine Glut, kein Flackern, keine Geisterlichter und
-- kein Rundflug; die Fledermäuse bewegen sich nur jeden dritten Frame. Bewegt wird ohnehin nur,
-- was in der Nähe der Kamera ist.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Config = require(Shared.Config.Halloween)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Music = require(Shared.Config.Music)

local MomentController = require(script.Parent.MomentController)
local WorldFx = require(script.Parent.Parent.WorldFx)

local ATTRIBUTE = "SF_SeasonLook"
local LAYER = "Season"
local FOLDER_NAME = "SF_SeasonLook"
local BATS_TAG = "SF_HwBats"
local GLOW_TAG = "SF_HwGlow"
local GHOST_TAG = "SF_HwGhost"
local CAULDRON_TAG = "SF_HwCauldron"
local FADE = 3 -- Sekunden für das Ein- und Ausblenden der Stimmung
local BATS_RANGE = 280 -- Studs um die Kamera, in denen sich Schwärme bewegen
local GLOW_RANGE = 170
local GLOW_INTERVAL = 1 / 15 -- das Flackern braucht keine 60 Bilder pro Sekunde
local FOG_RADIUS = 76 -- die Nebelfelder liegen auf einem Ring über der Wiese
local FOG_SIZE = Vector3.new(44, 0.5, 44)
local EMBER_RADIUS = 66 -- die Glut steigt auf einem Ring zwischen Ringweg und Inselrand auf
local EMBER_SIZE = Vector3.new(40, 1, 40)
local HALLOWEEN_MUSIC = "LobbyThemeHalloween" -- Config.Sounds
local MUSIC_FADE = 2.5 -- Sekunden für den Wechsel der Lobby-Musik
local WIND = "HwLobbyWind" -- Config.Sounds: leiser Wind (Schleife)
local SKY_FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }
local FX_GROUP = "SeasonLook" -- WorldFx-Gruppe der Geisterlichter und des Rundflugs
local LAMP_MODELS = { HubLamp = true } -- Laternen der Sternwarte (03_dress_lobby.luau, Teil "Glow")

type Bats = { model: Model, base: CFrame, phase: number, radius: number, speed: number }
type Glow = { part: BasePart, base: number, seed: number }
type Lamp = { color: Color3, light: Light?, lightColor: Color3? }

local SeasonLookController = {}

local started = false
local current: string? = nil
local fog: Folder? = nil
local connection: RBXScriptConnection? = nil
local lampWatch: RBXScriptConnection? = nil
local bats: { [Instance]: Bats } = {}
local glows: { [Instance]: Glow } = {}
local ghosts: { [Instance]: true } = {}
local cauldrons: { [Instance]: true } = {}
local lamps: { [BasePart]: Lamp } = {}
local frame = 0
local glowClock = 0
local lampIndex = 0
-- nächste Zeitpunkte (os.clock) für Geisterlicht, Rundflug, Eule und Gekicher
local nextWisp = 0
local nextFlyby = 0
local nextOwl = 0
local nextGiggle = 0
local flying = false
local windOn = false

local function number(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function within(range: { number }): number
	return range[1] + math.random() * (range[2] - range[1])
end

local function low(): boolean
	return AppStore:get().quality == "Low"
end

---------------------------------------------------------------------------
-- Himmel
---------------------------------------------------------------------------

-- Himmel aus Config.AssetIds (prefix "" = der Nachthimmel der Sternwarte, SkyController)
local function skyFaces(prefix: string): { [string]: string }?
	local images = AssetIds.Images :: { [string]: string }
	local faces = {}
	for _, face in SKY_FACES do
		local image = images[prefix .. face]
		if not image then
			return nil
		end
		faces[face] = image
	end
	return faces
end

local function seasonSky(): { [string]: string }?
	local name = Config.Look.Sky
	return if name then skyFaces(`sky_{name}_`) else nil
end

-- Den passenden Himmel setzen – nur auf dem Titelbild und in der Sternwarte, und nicht während
-- einer Cutscene: Weltkarte und Cutscenes merken sich den Himmel vorher und stellen ihn danach
-- wieder her. Ohne Saison wird nur zurückgesetzt, was die Saison gesetzt hat.
local function syncSky()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local phase = AppStore:get().phase
	if not sky or (phase ~= "Lobby" and phase ~= "Title") or CutsceneStore:get().active then
		return
	end
	local season = seasonSky()
	local want = if current == "Halloween" then season else nil
	if not want and season and sky.SkyboxBk == season.SkyboxBk then
		want = skyFaces("")
	end
	if want then
		for face, image in want do
			if (sky :: any)[face] ~= image then
				(sky :: any)[face] = image
			end
		end
	end
end

---------------------------------------------------------------------------
-- Nachtfarben der festen Einrichtung: Laub violett-blau, Wiese gedämpft, Sternblumen
-- kürbisorange (Config.Halloween.Look.Recolor), die Laternen abwechselnd orange und violett.
-- Die alten Farben werden gemerkt und am Ende zurückgesetzt; mit Streaming ankommende Teile
-- werden nachgefärbt.
---------------------------------------------------------------------------

local function recolor(item: Instance)
	if current ~= "Halloween" or not item:IsA("BasePart") then
		return
	end
	local part = item :: BasePart
	local model = part.Parent
	if lamps[part] or not model then
		return
	end
	local look = Config.Look
	local color: Color3? = nil
	if part.Name == "Glow" and LAMP_MODELS[model.Name] then
		lampIndex += 1
		color = look.LampColors[(lampIndex - 1) % #look.LampColors + 1]
	else
		color = look.Recolor[`{model.Name}/{part.Name}`] or look.Recolor[part.Name]
	end
	if not color then
		return
	end
	local light = part:FindFirstChildWhichIsA("Light")
	local lamp = part.Name == "Glow"
	lamps[part] = {
		color = part.Color,
		light = if lamp then light else nil,
		lightColor = if lamp and light then light.Color else nil,
	}
	part.Color = color
	if lamp and light then
		light.Color = color
	end
end

local function recolorAll(on: boolean)
	if lampWatch then
		lampWatch:Disconnect()
		lampWatch = nil
	end
	if not on then
		for part, saved in lamps do
			if part.Parent then
				part.Color = saved.color
				if saved.light and saved.lightColor then
					saved.light.Color = saved.lightColor
				end
			end
		end
		table.clear(lamps)
		lampIndex = 0
		return
	end
	local lobby = workspace:FindFirstChild("Lobby")
	local dressing = lobby and lobby:FindFirstChild("Dressing")
	if not dressing then
		return
	end
	for _, item in dressing:GetDescendants() do
		recolor(item)
	end
	-- (mit Streaming kommen Teile später an oder kehren zurück)
	lampWatch = dressing.DescendantAdded:Connect(function(item)
		task.defer(recolor, item)
	end)
end

---------------------------------------------------------------------------
-- Fledermäuse, Glühen, Gespenster, Kessel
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

local function addCauldron(instance: Instance)
	if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
		cauldrons[instance] = true
		if current == "Halloween" then
			AudioController.loopAt("HwCauldron", instance, 45)
		end
	end
end

local function cauldronSounds(on: boolean)
	for part in cauldrons do
		if on then
			AudioController.loopAt("HwCauldron", part, 45)
		else
			local sound = part:FindFirstChild("SF_Loop_HwCauldron")
			if sound then
				sound:Destroy()
			end
		end
	end
end

---------------------------------------------------------------------------
-- Geisterlichter und Grusellas Rundflug
---------------------------------------------------------------------------

-- Punkt und Richtung auf einer Catmull-Rom-Bahn durch points (t = 0..1)
local function sample(points: { Vector3 }, t: number): (Vector3, Vector3)
	local count = #points
	local u = math.clamp(t, 0, 1) * (count - 1)
	local index = math.min(count - 1, math.floor(u) + 1)
	local s = u - (index - 1)
	local p1, p2 = points[index], points[index + 1]
	local p0 = points[index - 1] or p1 + (p1 - p2)
	local p3 = points[index + 2] or p2 + (p2 - p1)
	local s2, s3 = s * s, s * s * s
	local position = 0.5
		* (2 * p1 + (p2 - p0) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s2 + (3 * p1 - p0 - 3 * p2 + p3) * s3)
	local tangent = 0.5
		* ((p2 - p0) + 2 * (2 * p0 - 5 * p1 + 4 * p2 - p3) * s + 3 * (3 * p1 - p0 - 3 * p2 + p3) * s2)
	return position, tangent
end

local function onIsland(): boolean
	local phase = AppStore:get().phase
	return (phase == "Lobby" or phase == "Title") and not CutsceneStore:get().active
end

-- Ein Geisterlicht zieht in einem flachen Bogen hoch über die Insel (mit leuchtendem Schweif)
local function launchWisp()
	local a = math.random() * math.pi * 2
	local b = a + math.pi + (math.random() - 0.5) * 1.6
	local height = 34 + math.random() * 26
	local from = Vector3.new(math.cos(a) * 190, height, math.sin(a) * 190)
	local to = Vector3.new(math.cos(b) * 190, height + (math.random() - 0.5) * 16, math.sin(b) * 190)
	local lift = Vector3.new(0, 10 + math.random() * 10, 0)
	local duration = 5 + math.random() * 2.5
	local colors = Config.Look.WispColors
	local color = colors[math.random(1, #colors)]

	local wisp = Instance.new("Part")
	wisp.Name = "SF_SeasonWisp"
	wisp.Shape = Enum.PartType.Ball
	wisp.Size = Vector3.one * 1.1
	wisp.Material = Enum.Material.Neon
	wisp.Color = color
	wisp.Anchored = true
	wisp.CanCollide = false
	wisp.CanQuery = false
	wisp.CanTouch = false
	wisp.CastShadow = false
	wisp.CFrame = CFrame.new(from)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 0.45, 0)
	top.Parent = wisp
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -0.45, 0)
	bottom.Parent = wisp
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(color)
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Lifetime = 0.9
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = wisp
	wisp.Parent = WorldFx.folder()

	local start = os.clock()
	WorldFx.run(FX_GROUP, function(clock)
		local t = (clock - start) / duration
		if t >= 1 or not wisp.Parent then
			return false
		end
		-- Bogen mit sachtem Schlingern
		local position = from:Lerp(to, t)
			+ lift * math.sin(t * math.pi)
			+ Vector3.new(0, math.sin(t * 14) * 1.2, 0)
		wisp.CFrame = CFrame.new(position)
		wisp.Transparency = if t < 0.1 then 1 - t * 10 elseif t > 0.85 then (t - 0.85) / 0.15 else 0
		return true
	end, function()
		wisp:Destroy()
	end)
end

-- Grusella fliegt von weit draußen heran, dreht gut eine Runde um die Sternwarte und
-- verschwindet wieder in der Nacht. Nur lokal (Actor), alle sehen es zu verschiedenen Zeiten.
local function launchFlyby()
	if flying or not Actor.exists("Grusella") then
		return
	end
	local fly = Config.Look.Flyby
	local turn = if math.random() < 0.5 then 1 else -1
	local enter = math.random() * math.pi * 2
	local points: { Vector3 } = {
		Vector3.new(math.cos(enter) * 320, fly.Height + 40, math.sin(enter) * 320),
		Vector3.new(math.cos(enter) * 170, fly.Height + 16, math.sin(enter) * 170),
	}
	-- gut eine Runde (in Achtelschritten), leicht auf und ab
	for k = 1, 11 do
		local angle = enter + turn * k * math.pi / 4
		local radius = fly.Radius + math.sin(k * 1.3) * 8
		table.insert(
			points,
			Vector3.new(
				math.cos(angle) * radius,
				fly.Height + math.sin(k * 0.9) * 5,
				math.sin(angle) * radius
			)
		)
	end
	local leave = enter + turn * 12 * math.pi / 4
	table.insert(points, Vector3.new(math.cos(leave) * 190, fly.Height + 22, math.sin(leave) * 190))
	table.insert(points, Vector3.new(math.cos(leave) * 340, fly.Height + 55, math.sin(leave) * 340))

	local witch = Actor.new("Grusella", points[1], 0)
	if not witch then
		return
	end
	flying = true
	witch:setScale(fly.Scale)
	witch:pose("Fly")
	witch:setExpression("happy")
	witch:setEffect("Sparkle", true)
	local root = witch.model.PrimaryPart or witch.model:FindFirstChildWhichIsA("BasePart", true)
	if root then
		AudioController.loopAt("HwBroomWhoosh", root, 120)
	end
	local start = os.clock()
	local laughed = false
	WorldFx.run(FX_GROUP, function(clock)
		local t = (clock - start) / fly.Time
		if t >= 1 or witch.destroyed or current ~= "Halloween" then
			return false
		end
		local position, tangent = sample(points, t)
		witch.position = position
		if Vector3.new(tangent.X, 0, tangent.Z).Magnitude > 0.05 then
			witch:lookAt(position + tangent)
		end
		-- mitten in der Runde ein Zauber mit Funkenregen
		if not laughed and t > 0.45 then
			laughed = true
			witch:pose("RideCackle")
			witch:burst(14, Color3.fromRGB(255, 170, 70))
			AudioController.playAt("HwWitchMagic", position, 1, 200)
			task.delay(1.6, function()
				if not witch.destroyed then
					witch:pose("Fly")
				end
			end)
		end
		return true
	end, function()
		flying = false
		witch:destroy()
	end)
end

---------------------------------------------------------------------------
-- Jedes Bild
---------------------------------------------------------------------------

local function ambience(clock: number, eye: Vector3, reduced: boolean)
	local look = Config.Look
	-- Wind, Eule und Gekicher gibt es nur auf der Insel (nicht auf der Weltkarte, nicht in
	-- Cutscenes)
	local island = onIsland()
	if island ~= windOn then
		windOn = island
		AudioController.setLoop(WIND, island, FADE)
	end
	if not island then
		return
	end
	if clock >= nextOwl then
		nextOwl = clock + within(look.Owl)
		-- eine Eule irgendwo in der Ferne, nie direkt neben einem
		local angle = math.random() * math.pi * 2
		local distance = 45 + math.random() * 45
		local at = eye + Vector3.new(math.cos(angle) * distance, 10, math.sin(angle) * distance)
		AudioController.playAt("HwOwl", at, 0.92 + math.random() * 0.16, 170)
	end
	if clock >= nextGiggle then
		nextGiggle = clock + within(look.Giggle)
		local best: Vector3? = nil
		local bestDistance = 70
		for ghost in ghosts do
			if ghost:IsA("PVInstance") then
				local at = ghost:GetPivot().Position
				local distance = (at - eye).Magnitude
				if distance < bestDistance then
					best, bestDistance = at, distance
				end
			end
		end
		if best then
			AudioController.playAt("HwGhostGiggle", best, 1.05 + math.random() * 0.2, 70)
		end
	end
	if reduced then
		return
	end
	if clock >= nextWisp then
		nextWisp = clock + within(look.Wisps)
		launchWisp()
	end
	if clock >= nextFlyby then
		nextFlyby = clock + within(look.Flyby.Every)
		if not MomentController.running() then
			launchFlyby()
		end
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local reduced = low()
	local clock = os.clock()
	frame += 1

	ambience(clock, eye, reduced)

	if not reduced or frame % 3 == 0 then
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
	if reduced or glowClock < GLOW_INTERVAL then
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
-- Bodennebel und Glut
---------------------------------------------------------------------------

local function clearFog()
	if fog then
		fog:Destroy()
		fog = nil
	end
end

local function zone(folder: Folder, name: string, position: Vector3, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = CFrame.new(position)
	part.Parent = folder
	return part
end

local function buildFog()
	clearFog()
	local look = Config.Look
	if low() then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for index = 1, look.FogZones do
		local angle = (index - 0.5) / look.FogZones * math.pi * 2
		local part = zone(
			folder,
			"Fog",
			Vector3.new(math.sin(angle) * FOG_RADIUS, 1.6, math.cos(angle) * FOG_RADIUS),
			FOG_SIZE
		)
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
			NumberSequenceKeypoint.new(0.25, 0.88),
			NumberSequenceKeypoint.new(0.75, 0.88),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(8, 11)
		emitter.Speed = NumberRange.new(0.3, 0.9)
		emitter.SpreadAngle = Vector2.new(80, 80)
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-6, 6)
		emitter.Rate = look.FogRate
		emitter.Parent = part
		-- (die Menge folgt der Grafikstufe: GraphicsController)
		CollectionService:AddTag(emitter, "SF_Particle")
	end
	-- Glut: kleine orange Funken, die langsam aus der Wiese aufsteigen und verglimmen
	for index = 1, look.Embers do
		local angle = (index - 0.25) / look.Embers * math.pi * 2
		local part = zone(
			folder,
			"Embers",
			Vector3.new(math.sin(angle) * EMBER_RADIUS, 2, math.cos(angle) * EMBER_RADIUS),
			EMBER_SIZE
		)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = AssetIds.Images.fx_glow or ""
		emitter.Color = ColorSequence.new(look.EmberColor, Color3.fromRGB(255, 90, 40))
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0),
			NumberSequenceKeypoint.new(0.7, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(4, 7)
		emitter.Speed = NumberRange.new(0.8, 2)
		emitter.SpreadAngle = Vector2.new(25, 25)
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.Acceleration = Vector3.new(0.3, 0.4, 0.2)
		emitter.Rate = look.EmberRate
		emitter.Parent = part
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
		recolorAll(true)
		cauldronSounds(true)
		local clock = os.clock()
		nextWisp = clock + within(tone.Wisps) * 0.5
		nextFlyby = clock + tone.Flyby.First
		nextOwl = clock + within(tone.Owl) * 0.5
		nextGiggle = clock + within(tone.Giggle) * 0.5
		if not connection then
			connection = RunService.RenderStepped:Connect(step)
		end
	else
		WorldFx.setTint(LAYER, nil, FADE)
		WorldFx.setMoon(LAYER, nil, nil, FADE)
		WorldFx.clear(FX_GROUP)
		clearFog()
		recolorAll(false)
		cauldronSounds(false)
		windOn = false
		AudioController.setLoop(WIND, false, FADE)
		if connection then
			connection:Disconnect()
			connection = nil
		end
		rest()
	end
	syncSky()
	AudioController.setPhaseMusic(
		{ "Lobby" },
		if look == "Halloween" then HALLOWEEN_MUSIC else Music.Lobby.Lobby,
		MUSIC_FADE
	)
end

local function read()
	local look = workspace:GetAttribute(ATTRIBUTE)
	apply(if type(look) == "string" then look else nil)
end

local function watch(tag: string, add: (Instance) -> (), registry: { [Instance]: any })
	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		registry[instance] = nil
	end)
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

	watch(BATS_TAG, addBats, bats)
	watch(GLOW_TAG, addGlow, glows)
	watch(GHOST_TAG, function(instance)
		if instance:IsDescendantOf(workspace) then
			ghosts[instance] = true
		end
	end, ghosts)
	watch(CAULDRON_TAG, addCauldron, cauldrons)

	workspace:GetAttributeChangedSignal(ATTRIBUTE):Connect(read)
	AppStore.Changed:Connect(function(state, old)
		-- Grafikstufe gewechselt: Nebel und Glut gibt es nur über "Niedrig"
		if current and state.quality ~= old.quality then
			buildFog()
		end
		-- zurück von der Weltkarte: Himmel prüfen (die Karte stellt ihren eigenen zurück)
		if state.phase ~= old.phase then
			syncSky()
		end
	end)
	CutsceneStore.Changed:Connect(function(state, old)
		if state.active ~= old.active then
			syncSky()
		end
	end)
	read()
end

return SeasonLookController
