-- Starfall – Level-Baukasten (Studio, Edit-Mode, Gameplay-Place).
-- Setzt Assets aus ServerStorage.StarfallAssets und legt dazu exakte,
-- unsichtbare Kollisionsteile sowie alle Gameplay-Tags (Config.LevelTags) an.
--
-- Nutzung (über den Rojo-Transferordner, siehe tools/studio/levels/README):
--   local Kit = require(<Kit>)
--   local b = Kit.new("1-1", { VoidHeight = -40 })
--   b:start(Vector3.new(0, 0, 12), 180)
--   b:islet("L", Vector3.new(0, 0, 0))
--   ...
--   return b:finish()
--
-- Konventionen: Positionen sind Laufflächen-Höhen (Oberkante), rotY in Grad,
-- 0 = Blick nach -Z (Roblox-Vorwärts).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds:Clone())

local Kit = {}
Kit.__index = Kit

local ISLET_RADIUS = { S = 8, M = 13, L = 20 }
local ISLET_ASSET = { S = "MeadowIsletS", M = "MeadowIsletM", L = "MeadowIsletL" }

local LANTERN_OFF = Color3.fromRGB(92, 70, 40)
-- Tönung für bemalte Meshes (multipliziert die Vertex-Farben): das Wiesengras
-- wirkt unter dem blauen Dämmerlicht sonst türkis
local TINT = {
	MeadowGrass = Color3.fromRGB(255, 255, 190),
}
local MOTE_COLOR = Color3.fromRGB(150, 128, 78)

local function rot(deg: number?): CFrame
	return CFrame.Angles(0, math.rad(deg or 0), 0)
end

local function tag(instance: Instance, name: string, attributes: { [string]: any }?)
	CollectionService:AddTag(instance, name)
	for key, value in attributes or {} do
		instance:SetAttribute(key, value)
	end
end

function Kit.new(levelId: string, options: { [string]: any }?)
	local self = setmetatable({}, Kit)
	self.levelId = levelId
	self.library = ServerStorage:WaitForChild("StarfallAssets")
	-- Vorlagen nach Namen. Nur Modelle: Mesh-Teile heißen wie ihr Token und damit manchmal
	-- genauso wie ein Asset (z. B. "Pebble", "Crystal").
	self.templates = {}
	for _, item in self.library:GetDescendants() do
		if item:IsA("Model") and not self.templates[item.Name] then
			self.templates[item.Name] = item
		end
	end
	self.model = Instance.new("Model")
	self.model.Name = levelId
	self.model:SetAttribute("VoidHeight", (options and options.VoidHeight) or -60)
	self.folders = {}
	for _, name in { "Ground", "Gameplay", "Pickups", "Shadows", "Deco" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = self.model
		self.folders[name] = folder
	end
	self.counts = {}
	-- Level-eigene Tönung einzelner Mesh-Teile (Name des Teils -> Farbe), z. B. dunkleres Gras
	self.tint = (options and options.Tint) or {}
	-- Grund des Levels und Stützen (siehe "Grund und Stützen")
	self.ground = options and options.Ground
	-- Laternental (Welt 10): Kometenscherben sind Irrlichter, Lumis Botschaft ist eine Seite
	-- aus Grusellas Tagebuch (siehe shard / messageTrail). Von selbst für H-Level.
	local hollow = options and options.Hollow
	self.hollow = if hollow ~= nil then hollow == true else string.sub(levelId, 1, 2) == "H-"
	return self
end

function Kit:count(kind: string)
	self.counts[kind] = (self.counts[kind] or 0) + 1
end

-- Asset klonen und an cframe setzen (Pivot = Blender-Ursprung)
function Kit:asset(name: string, cframe: CFrame, parent: Instance?, scale: number?): Model
	local template = self.templates[name]
	assert(template, `Asset fehlt in ServerStorage.StarfallAssets: {name}`)
	local model = template:Clone()
	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:PivotTo(cframe)
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") then
			local tint = self.tint[part.Name] or TINT[part.Name]
			if tint then
				part.Color = tint
			end
		end
	end
	model.Parent = parent or self.folders.Deco
	return model
end

-- Unsichtbares Kollisionsteil
function Kit:collider(shape: Enum.PartType, size: Vector3, cframe: CFrame, parent: Instance?): Part
	local part = Instance.new("Part")
	part.Name = "Collider"
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = true
	part.Transparency = 1
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent or self.folders.Ground
	return part
end

-- Liegender Zylinder (Roblox-Zylinder liegen entlang X)
local function flatCylinder(top: Vector3, radius: number, height: number): (Vector3, CFrame)
	return Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(top - Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
end

-- Mesh-Teile eines Modells an einen (verankerten) Teil hängen
local function attachVisual(model: Model, holder: BasePart, weld: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			if weld then
				part.Anchored = false
				part.Massless = true
				local w = Instance.new("WeldConstraint")
				w.Part0 = holder
				w.Part1 = part
				w.Parent = part
			end
			part.Parent = holder
		end
	end
	model:Destroy()
end

---------------------------------------------------------------------------
-- Grund und Stützen: nichts Festes hängt ohne Halt in der Luft
---------------------------------------------------------------------------
-- Kit.new(id, { Ground = { ... } }) beschreibt den Grund des Levels:
--   Height        Höhe der Oberfläche (Standard: VoidHeight + 6 – wer hineinfällt, ist weg)
--   Sea           "Clouds" (Wolkenmeer/Nebel) | "Canyon" (Schluchtboden mit Fluss) | "None"
--   SeaColor      Farbe der Wolken, SeaBase Farbe der Fläche darunter
--   Support       Standard-Stütze: "SupportRock" | "SupportStalk" | "SupportTrunk" | "SupportColumn"
--   SupportColor  Tönung der Stützen (sie sind neutral bemalt), PostColor für Gerüste
-- Inseln und feste Plattformen bekommen ihre Stütze von selbst; Schwebendes
-- (Bewegliches, Bröckelndes, Blinkendes) bekommt stattdessen einen Sternenschimmer.

local SUPPORT_HEIGHT = 40 -- Höhe der Stütz-Meshes (assets/blender/build_supports.py)
local SUPPORT_RADIUS = 4

-- Modell ungleichmäßig um seinen Pivot strecken (Teile sind zum Pivot nicht verdreht)
local function stretch(model: Model, factor: Vector3)
	local pivot = model:GetPivot()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local offset = pivot:PointToObjectSpace(part.Position)
			part.Size = part.Size * factor
			part.CFrame = pivot * CFrame.new(offset * factor) * pivot:ToObjectSpace(part.CFrame).Rotation
		end
	end
end
Kit.stretch = stretch

local function shade(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(0, 0, 0), amount)
end

function Kit:groundHeight(): number
	local ground = self.ground
	return (ground and ground.Height) or (self.model:GetAttribute("VoidHeight") + 6)
end

-- So tief reichen Stützen in den Grund: fester Boden nur ein Stück, im Wolkenmeer
-- bis unter die Fläche in den Lücken zwischen den Wolken (Config.CloudSea.FloorDepth)
function Kit:sink(): number
	local ground = self.ground
	return if ground and ground.Sea == "Clouds" then 64 else 12
end

-- Stütze von top hinunter bis in den Grund; radius = Breite an der Oberkante
function Kit:support(top: Vector3, radius: number, kind: string?, color: Color3?): Model?
	local ground = self.ground
	local name = kind or (ground and ground.Support)
	if not ground or not name then
		return nil
	end
	local depth = top.Y - (self:groundHeight() - self:sink())
	if depth < 5 then
		return nil
	end
	-- Drehung aus der Position: jedes Mal gleich, aber nicht überall dieselbe
	local yaw = (top.X * 37 + top.Z * 91) % 360
	local model = self:asset(name, CFrame.new(top) * rot(yaw), self.folders.Deco)
	stretch(model, Vector3.new(radius / SUPPORT_RADIUS, depth / SUPPORT_HEIGHT, radius / SUPPORT_RADIUS))
	local tint: Color3 = color or ground.SupportColor or Color3.new(1, 1, 1)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local accent = part.Name == "SupportBand"
				or part.Name == "SupportTrim"
				or part.Name == "SupportLeaf"
			part.Color = if accent then shade(tint, 0.25) else tint
			part.CastShadow = false
		end
	end
	return model
end

-- Gerüst über dem Weg: zwei Pfosten links und rechts, Balken auf Höhe von pivot.
-- Daran hängen Pendel und die oberen Seilsterne. halfWidth = Abstand der Pfosten zur Mitte.
function Kit:gantry(pivot: Vector3, halfWidth: number?, postRadius: number?, rotY: number?)
	local ground = self.ground
	if not ground then
		return
	end
	local half = halfWidth or 12
	local color: Color3 = ground.PostColor or ground.SupportColor or Color3.fromRGB(150, 110, 80)
	local kind = ground.Post or "SupportTrunk"
	local frame = CFrame.new(pivot) * rot(rotY)
	for _, side in { -1, 1 } do
		self:support((frame * CFrame.new(side * half, 1.2, 0)).Position, postRadius or 1.5, kind, color)
	end
	local beam = Instance.new("Part")
	beam.Name = "GantryBeam"
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(half * 2 + 3, 1.3, 1.3)
	beam.CFrame = frame * CFrame.new(0, 0.9, 0)
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.SmoothPlastic
	beam.Color = shade(color, 0.15)
	beam.Parent = self.folders.Deco
end

-- Sternenschimmer unter schwebenden Teilen: zeigt, dass Sternenlicht sie trägt
function Kit:floatGlow(holder: Instance, radius: number?)
	local part: BasePart? = if holder:IsA("BasePart")
		then holder
		elseif holder:IsA("Model") then holder.PrimaryPart or holder:FindFirstChildWhichIsA(
			"BasePart",
			true
		)
		else nil
	if not part then
		return
	end
	local r = radius or 3
	local anchor = Instance.new("Attachment")
	anchor.Name = "FloatGlow"
	anchor.WorldPosition = (if holder:IsA("Model") then holder:GetPivot().Position else part.Position)
		- Vector3.new(0, 1.2, 0)
	anchor.Parent = part
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_sparkle or AssetIds.Images.fx_glow or ""
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), Color3.fromRGB(170, 220, 255))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, 0.55),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.15, 1)
	emitter.Lifetime = NumberRange.new(0.9, 1.6)
	emitter.Speed = NumberRange.new(2.5, 5)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Shape = Enum.ParticleEmitterShape.Disc
	emitter.Rate = math.clamp(r * 2.2, 5, 16)
	emitter.Parent = anchor
end

-- Deko, die auf dem Grund steht und hoch hinausragt (Stämme, Felswände, Halme):
-- wird so gestreckt, dass ihr Fuß im Grund steckt und ihre Spitze bei topY liegt.
-- height = Höhe des Assets bei Maßstab 1.
function Kit:tall(
	name: string,
	position: Vector3,
	topY: number,
	height: number,
	rotY: number?,
	width: number?
): Model
	local base = self:groundHeight() - self:sink() - 2
	local model = self:asset(name, CFrame.new(position.X, base, position.Z) * rot(rotY), self.folders.Deco)
	local w = width or 1
	stretch(model, Vector3.new(w, math.max(1, (topY - base) / height), w))
	return model
end

-- Insel in der Ferne (nur Kulisse), ebenfalls mit Stütze. radius bei Maßstab 1.
function Kit:backdrop(name: string, position: Vector3, rotY: number?, scale: number?, radius: number?): Model
	local k = scale or 1
	local model = self:deco(name, position, rotY, k)
	self:support(position - Vector3.new(0, 2.6 * k, 0), (radius or 20) * k * 0.5)
	return model
end

-- Sternpunkt als Lehrstück markieren: beim ersten Mal erklärt das Spiel hier die Form
-- (TutorialController). ids = Sternpunkte in Zeichenreihenfolge.
function Kit:teach(pointId: string, shape: string, ids: { string })
	local star = self.model:FindFirstChild("StarPoint_" .. pointId, true)
	if star then
		star:SetAttribute("Teach", shape)
		star:SetAttribute("TeachIds", table.concat(ids, ","))
	end
end

-- Der Grund selbst. Wolkenmeer: das Level merkt sich nur Höhe und Farben – die Wolken
-- baut der Client rund um die Kamera (CloudSeaController), endlos bis in den Dunst.
-- Schlucht: fester Boden mit Fluss und Dunstbänken, hier gebaut.
function Kit:buildSea()
	local ground = self.ground
	if not ground or ground.Sea == "None" then
		return
	end
	local height = self:groundHeight()
	self.model:SetAttribute("Sea", ground.Sea)
	self.model:SetAttribute("SeaHeight", height)
	if ground.Sea == "Clouds" then
		local color: Color3 = ground.SeaColor or Color3.fromRGB(255, 240, 246)
		self.model:SetAttribute("SeaColor", color)
		self.model:SetAttribute("SeaBase", ground.SeaBase or shade(color, 0.2))
		return
	end
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, folderName in { "Ground", "Gameplay" } do
		for _, part in self.folders[folderName]:GetDescendants() do
			if part:IsA("BasePart") then
				local p = part.Position
				minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
				minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
			end
		end
	end
	if minX > maxX then
		return
	end
	local sea = Instance.new("Folder")
	sea.Name = "Sea"
	sea.Parent = self.folders.Deco
	local center = Vector3.new((minX + maxX) / 2, height, (minZ + maxZ) / 2)
	local seaColor: Color3 = ground.SeaColor or Color3.fromRGB(255, 240, 246)
	local baseColor: Color3 = ground.SeaBase or shade(seaColor, 0.2)

	local floor = Instance.new("Part")
	floor.Name = "SeaFloor"
	floor.Size = Vector3.new(2048, 4, 2048)
	floor.Anchored = true
	floor.CanCollide = false
	floor.CanQuery = false
	floor.CanTouch = false
	floor.CastShadow = false
	floor.Material = Enum.Material.SmoothPlastic
	floor.Color = baseColor
	-- vier Platten bis weit hinter den Dunst
	for _, offset in
		{
			Vector3.new(-1024, 0, -1024),
			Vector3.new(1024, 0, -1024),
			Vector3.new(-1024, 0, 1024),
			Vector3.new(1024, 0, 1024),
		}
	do
		local tile = floor:Clone()
		tile.Position = center + offset - Vector3.new(0, 16, 0)
		tile.Parent = sea
	end
	floor:Destroy()

	local random = Random.new(math.floor(math.abs(center.Z) + #self.levelId * 13))
	if ground.Sea == "Canyon" then
		-- Fluss tief unten, der dem Weg folgt, und Dunstbänke an den Wänden
		local river = Instance.new("Part")
		river.Name = "River"
		river.Size = Vector3.new(70, 1, (maxZ - minZ) + 700)
		river.Position = center - Vector3.new(0, 2.6, 0)
		river.Anchored = true
		river.CanCollide = false
		river.CanQuery = false
		river.CanTouch = false
		river.CastShadow = false
		river.Material = Enum.Material.Neon
		river.Color = ground.RiverColor or Color3.fromRGB(40, 110, 120)
		river.Parent = sea
	end
	local spacing: number = ground.SeaSpacing or 62
	local margin = 230
	local count = 0
	for x = minX - margin, maxX + margin, spacing do
		for z = minZ - margin, maxZ + margin, spacing do
			local scale = random:NextNumber(8, 12.5)
			local position = Vector3.new(
				x + random:NextNumber(-22, 22),
				height + random:NextNumber(-3, 2.5),
				z + random:NextNumber(-22, 22)
			)
			local cloud =
				self:asset("FluffCloud", CFrame.new(position) * rot(random:NextNumber(0, 360)), sea, scale)
			for _, part in cloud:GetDescendants() do
				if part:IsA("BasePart") then
					part.Color = seaColor:Lerp(baseColor, random:NextNumber(0, 0.35))
					part.Transparency = ground.SeaTransparency or 0.32
					part.CastShadow = false
				end
			end
			count += 1
			if count % 60 == 0 then
				task.wait()
			end
		end
	end
	self.counts.SeaClouds = count
end

---------------------------------------------------------------------------
-- Gelände
---------------------------------------------------------------------------

function Kit:start(position: Vector3, rotY: number?)
	local part = Instance.new("Part")
	part.Name = "Start"
	part.Size = Vector3.new(4, 1, 4)
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)) * rot(rotY)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Parent = self.folders.Gameplay
	tag(part, "SF_LevelStart")
end

-- Wiesen-Insel; position = Mitte der Lauffläche
function Kit:islet(size: "S" | "M" | "L", position: Vector3, rotY: number?): Vector3
	local radius = ISLET_RADIUS[size]
	self:asset(ISLET_ASSET[size], CFrame.new(position) * rot(rotY), self.folders.Ground)
	local s, cf = flatCylinder(position + Vector3.new(0, 0.2, 0), radius * 0.94, 3)
	self:collider(Enum.PartType.Cylinder, s, cf)
	self:support(position - Vector3.new(0, 2.6, 0), radius * 0.5)
	self:count("Islet")
	return position
end

-- Riesenblüte; base = Fußpunkt, Lauffläche 10.25 darüber
function Kit:bloom(base: Vector3, rotY: number?): Vector3
	self:asset("BloomPlatform", CFrame.new(base) * rot(rotY), self.folders.Ground)
	local top = base + Vector3.new(0, 10.25, 0)
	local s, cf = flatCylinder(top, 5.3, 1.2)
	self:collider(Enum.PartType.Cylinder, s, cf)
	local ss, scf = flatCylinder(base + Vector3.new(0, 9.2, 0), 0.9, 9.2)
	self:collider(Enum.PartType.Cylinder, ss, scf)
	self:support(base + Vector3.new(0, 0.6, 0), 1.3, "SupportStalk", self.ground and self.ground.StalkColor)
	self:count("Bloom")
	return top
end

-- Seerosenblatt, pendelt zwischen position und position + offset
function Kit:lilyPad(position: Vector3, offset: Vector3, period: number?, phase: number?)
	local holder = Instance.new("Model")
	holder.Name = "LilyPad"
	local s, cf = flatCylinder(position, 4.8, 1.2)
	local collider = self:collider(Enum.PartType.Cylinder, s, cf, holder)
	holder.PrimaryPart = collider
	local visual = self:asset("LilyPad", CFrame.new(position) * rot(math.random(0, 359)), holder)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Parent = holder
		end
	end
	visual:Destroy()
	tag(holder, "SF_MovingPlatform", { Offset = offset, Period = period or 4, Phase = phase or 0 })
	holder.Parent = self.folders.Gameplay
	self:floatGlow(holder, 4)
	self:count("Mover")
end

-- Fallendes Blütenblatt (lang entlang der Blickrichtung)
function Kit:petal(position: Vector3, rotY: number?, delay: number?, respawn: number?)
	local cf = CFrame.new(position - Vector3.new(0, 0.45, 0)) * rot((rotY or 0) + 90)
	local collider = self:collider(Enum.PartType.Block, Vector3.new(7.8, 0.9, 5.6), cf, self.folders.Gameplay)
	collider.Name = "Petal"
	attachVisual(self:asset("PetalPlatform", CFrame.new(position) * rot((rotY or 0) + 90)), collider, true)
	tag(collider, "SF_FallingPlatform", { Delay = delay or 0.6, Respawn = respawn or 3 })
	self:floatGlow(collider, 3)
	self:count("Faller")
end

-- Sprungpilz
function Kit:mushroom(position: Vector3, height: number?, rotY: number?)
	local top = position + Vector3.new(0, 4.75, 0)
	local s, cf = flatCylinder(top, 3.4, 1.2)
	local pad = self:collider(Enum.PartType.Cylinder, s, cf, self.folders.Gameplay)
	pad.Name = "Bouncer"
	attachVisual(self:asset("BounceMushroom", CFrame.new(position) * rot(rotY)), pad, false)
	tag(pad, "SF_Bouncer", { Height = height or 22 })
	local ss, scf = flatCylinder(position + Vector3.new(0, 3.6, 0), 1.1, 3.6)
	self:collider(Enum.PartType.Cylinder, ss, scf)
	self:count("Bouncer")
end

-- Pusteblume: Samenkopf ist die Sprungfläche
function Kit:dandelion(position: Vector3, height: number?, rotY: number?)
	local frame = CFrame.new(position) * rot(rotY)
	local head = frame * CFrame.new(0.6, 7.0, 0)
	local ball = self:collider(Enum.PartType.Ball, Vector3.one * 4.8, head, self.folders.Gameplay)
	ball.Name = "Dandelion"
	attachVisual(self:asset("Dandelion", frame), ball, false)
	tag(ball, "SF_Dandelion", { Height = height or 34 })
	self:count("Dandelion")
end

---------------------------------------------------------------------------
-- Hindernisse (Logik: game/client/Controllers/ObstacleController)
---------------------------------------------------------------------------

-- Unsichtbares, tödliches Teil (pro Frame gegen den Spieler geprüft)
function Kit:hazard(size: Vector3, cframe: CFrame, parent: Instance, shape: Enum.PartType?): Part
	local part = self:collider(shape or Enum.PartType.Block, size, cframe, parent)
	part.Name = "Hazard"
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	tag(part, "SF_Hazard")
	return part
end

-- Drehende Riesenblüte; position = Mitte der Lauffläche, speed in Grad/s (negativ = andersrum)
function Kit:spinBloom(position: Vector3, speed: number)
	local holder = Instance.new("Model")
	holder.Name = "SpinBloom"
	local s, cf = flatCylinder(position + Vector3.new(0, 0.1, 0), 6.6, 1.2)
	self:collider(Enum.PartType.Cylinder, s, cf, holder)
	local visual = self:asset("SpinBloom", CFrame.new(position), holder)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Parent = holder
		end
	end
	visual:Destroy()
	-- aufrechter Drehpunkt (nicht der liegende Zylinder als PrimaryPart)
	holder.WorldPivot = CFrame.new(position)
	tag(holder, "SF_Rotator", { Speed = speed })
	holder.Parent = self.folders.Gameplay
	self:support(
		position - Vector3.new(0, 1.4, 0),
		1.6,
		"SupportStalk",
		self.ground and self.ground.StalkColor
	)
	self:count("Rotator")
end

-- Rotierender Dornenarm (zwei Arme, je ~13.5 lang, 1.6 über dem Boden) – drüberspringen
function Kit:sweeper(ground: Vector3, speed: number, rotY: number?)
	local frame = CFrame.new(ground) * rot(rotY)
	local model = self:asset("ThornSweeper", frame, self.folders.Shadows)
	self:hazard(Vector3.new(27.5, 1.5, 1.6), frame * CFrame.new(0, 1.6, 0), model)
	local hub = self:collider(
		Enum.PartType.Cylinder,
		Vector3.new(3.2, 3, 3),
		frame * CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		model
	)
	hub.Name = "Hub"
	model.WorldPivot = frame
	tag(model, "SF_Sweeper", { Speed = speed })
	self:count("Sweeper")
end

-- Kristallblatt, das im Takt erscheint; position = Mitte der Lauffläche
function Kit:blinkLeaf(position: Vector3, period: number, phase: number, onTime: number?, rotY: number?)
	local holder = Instance.new("Model")
	holder.Name = "BlinkLeaf"
	local frame = CFrame.new(position) * rot(rotY)
	self:collider(Enum.PartType.Block, Vector3.new(8.6, 0.8, 5.8), frame * CFrame.new(0, -0.4, 0), holder)
	local visual = self:asset("BlinkLeaf", frame, holder)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Parent = holder
		end
	end
	visual:Destroy()
	tag(holder, "SF_Blinker", { Period = period, Phase = phase, OnTime = onTime or 0.6 })
	holder.Parent = self.folders.Gameplay
	self:floatGlow(holder, 3)
	self:count("Blinker")
end

-- Pollenblume mit aufsteigendem Pollenstrom (hebt bis height über den Boden)
function Kit:updraft(ground: Vector3, height: number, speed: number?)
	self:asset("PollenFlower", CFrame.new(ground), self.folders.Gameplay)
	local zone = Instance.new("Part")
	zone.Name = "Updraft"
	zone.Size = Vector3.new(7, height, 7)
	zone.CFrame = CFrame.new(ground + Vector3.new(0, 1 + height / 2, 0))
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.Parent = self.folders.Gameplay
	local pollen = Instance.new("ParticleEmitter")
	pollen.Texture = AssetIds.Images.fx_glow or ""
	pollen.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), Color3.fromRGB(255, 190, 220))
	pollen.LightEmission = 1
	pollen.LightInfluence = 0
	pollen.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.15, 0.55),
		NumberSequenceKeypoint.new(1, 0),
	})
	pollen.Shape = Enum.ParticleEmitterShape.Box
	pollen.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	pollen.EmissionDirection = Enum.NormalId.Top
	pollen.Speed = NumberRange.new(8, 16)
	pollen.Lifetime = NumberRange.new(1.2, 2.2)
	pollen.Rate = 45
	pollen.SpreadAngle = Vector2.new(8, 8)
	pollen.Parent = zone
	tag(zone, "SF_Updraft", { Speed = speed or 30 })
	self:count("Updraft")
end

-- Lichtstrom: begehbares Band, das in Richtung from -> to trägt
function Kit:conveyor(from: Vector3, to: Vector3, width: number, speed: number)
	local length = (to - from).Magnitude
	local stream = Instance.new("Part")
	stream.Name = "LightStream"
	stream.Size = Vector3.new(width, 1, length)
	stream.CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, -0.5, 0)
	stream.Anchored = true
	stream.Material = Enum.Material.SmoothPlastic
	stream.Color = Color3.fromRGB(120, 196, 220)
	stream.Transparency = 0.15
	stream.CastShadow = false
	stream.Parent = self.folders.Gameplay
	local flow = Instance.new("Texture")
	flow.Face = Enum.NormalId.Top
	flow.Texture = AssetIds.Images.fx_sparkle or ""
	flow.Color3 = Color3.fromRGB(255, 244, 200)
	flow.Transparency = 0.3
	flow.StudsPerTileU = 4
	flow.StudsPerTileV = 4
	flow.Parent = stream
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Top
	light.Color = Color3.fromRGB(150, 220, 255)
	light.Brightness = 1.2
	light.Range = 10
	light.Parent = stream
	tag(stream, "SF_Conveyor", { Speed = speed })
	self:count("Conveyor")
end

-- Pendel-Plattform an einer Ranke; position = Ruhelage (Mitte der Lauffläche)
function Kit:swing(
	position: Vector3,
	ropeLength: number,
	amplitude: number,
	period: number,
	phase: number?,
	rotY: number?
)
	local frame = CFrame.new(position) * rot(rotY)
	local holder = Instance.new("Model")
	holder.Name = "Swing"
	local s, cf = flatCylinder(position + Vector3.new(0, 0.1, 0), 3.5, 1)
	self:collider(Enum.PartType.Cylinder, s, cf, holder)
	local visual = self:asset("SwingPlatform", frame, holder)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Parent = holder
		end
	end
	visual:Destroy()
	-- Ranke vom Haken zum Aufhängepunkt (Beam zwischen zwei Anhängepunkten)
	local hook = Instance.new("Part")
	hook.Name = "Hook"
	hook.Size = Vector3.one * 0.2
	hook.CFrame = frame * CFrame.new(0, 5.1, 0)
	hook.Anchored = true
	hook.CanCollide = false
	hook.CanQuery = false
	hook.CanTouch = false
	hook.Transparency = 1
	hook.Parent = holder
	local a0 = Instance.new("Attachment")
	a0.Parent = hook
	local pivot = position + Vector3.new(0, ropeLength, 0)
	local anchor = Instance.new("Part")
	anchor.Name = "SwingPivot"
	anchor.Size = Vector3.one * 0.6
	anchor.Position = pivot
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = self.folders.Gameplay
	local a1 = Instance.new("Attachment")
	a1.Parent = anchor
	local vine = Instance.new("Beam")
	vine.Attachment0 = a0
	vine.Attachment1 = a1
	vine.Width0 = 0.4
	vine.Width1 = 0.4
	vine.Color = ColorSequence.new(Color3.fromRGB(70, 140, 90))
	vine.LightInfluence = 1
	vine.Segments = 1
	vine.FaceCamera = true
	vine.Parent = hook
	-- leuchtende Knospe am Aufhängepunkt
	local bud = Instance.new("Part")
	bud.Name = "Bud"
	bud.Shape = Enum.PartType.Ball
	bud.Size = Vector3.one * 1.6
	bud.Position = pivot
	bud.Anchored = true
	bud.CanCollide = false
	bud.CanQuery = false
	bud.CanTouch = false
	bud.Material = Enum.Material.Neon
	bud.Color = Color3.fromRGB(96, 150, 104)
	bud.Parent = anchor
	holder.WorldPivot = frame
	tag(holder, "SF_Swing", { Pivot = pivot, Amplitude = amplitude, Period = period, Phase = phase or 0 })
	holder.Parent = self.folders.Gameplay
	-- Pfosten stehen seitlich außerhalb des Schwungs
	local reach = math.sin(math.rad(amplitude)) * ropeLength
	self:gantry(pivot, reach + 7, nil, rotY)
	self:count("Swing")
end

-- Dornenbusch: tödlich bei Berührung (drüberspringen oder ausweichen)
function Kit:thorns(ground: Vector3, rotY: number?, scale: number?)
	local k = scale or 1
	local frame = CFrame.new(ground) * rot(rotY)
	local model = self:asset("ThornBush", frame, self.folders.Shadows, k)
	self:hazard(Vector3.new(5.6 * k, 2.6 * k, 3.8 * k), frame * CFrame.new(0, 1.3 * k, 0), model)
	self:count("Thorns")
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

function Kit:checkpoint(position: Vector3, rotY: number?, order: number)
	local trigger = Instance.new("Part")
	trigger.Name = "Checkpoint" .. order
	trigger.Size = Vector3.new(12, 10, 12)
	trigger.CFrame = CFrame.new(position + Vector3.new(0, 5, 0))
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.Transparency = 1
	trigger.Parent = self.folders.Gameplay
	local lantern = self:asset("CheckpointLantern", CFrame.new(position) * rot(rotY), trigger)
	-- Laterne ist aus, bis der Checkpoint erreicht ist (Client schaltet sie an)
	for _, part in lantern:GetDescendants() do
		if part:IsA("MeshPart") and part.Name == "Glow" then
			part.Color = LANTERN_OFF
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 200, 120)
			light.Brightness = 0.45
			light.Range = 11
			light.Enabled = false
			light.Parent = part
		end
	end
	tag(trigger, "SF_Checkpoint", { Order = order })
	self:count("Checkpoint")
end

function Kit:goal(position: Vector3, rotY: number?)
	local frame = CFrame.new(position) * rot(rotY)
	self:asset("GoalGate", frame, self.folders.Gameplay)
	local s, cf = flatCylinder(position + Vector3.new(0, 1.1, 0), 6.4, 1.2)
	self:collider(Enum.PartType.Cylinder, s, cf)
	local trigger = Instance.new("Part")
	trigger.Name = "Goal"
	trigger.Size = Vector3.new(7, 11, 3)
	trigger.CFrame = frame * CFrame.new(0, 6.5, 0)
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.Transparency = 1
	trigger.Parent = self.folders.Gameplay
	tag(trigger, "SF_Goal")
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 220, 140)
	light.Brightness = 0.9
	light.Range = 16
	light.Parent = trigger
end

---------------------------------------------------------------------------
-- Sammelobjekte
---------------------------------------------------------------------------

local function pickupTrigger(name: string, radius: number, position: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * radius * 2
	part.CFrame = CFrame.new(position)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = true
	part.Transparency = 1
	part.Parent = parent
	return part
end

function Kit:stardust(position: Vector3, value: number?)
	local trigger = pickupTrigger("Stardust", 1.8, position, self.folders.Pickups)
	local visual = self:asset("Stardust", CFrame.new(position), nil, 1.3)
	-- leuchtet golden: Neon mit neutralem Grau lässt den gemalten Verlauf durch
	for _, part in visual:GetDescendants() do
		if part:IsA("MeshPart") then
			part.Material = Enum.Material.Neon
			part.Color = Color3.fromRGB(165, 165, 150)
		end
	end
	attachVisual(visual, trigger, true)
	local halo = Instance.new("BillboardGui")
	halo.Name = "Halo"
	halo.Size = UDim2.fromScale(4.5, 4.5)
	halo.LightInfluence = 0
	halo.MaxDistance = 250
	halo.Adornee = trigger
	halo.Parent = trigger
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = AssetIds.Images.fx_glow or ""
	image.ImageColor3 = Color3.fromRGB(255, 205, 90)
	image.ImageTransparency = 0.25
	image.Parent = halo
	tag(trigger, "SF_Stardust", if value then { Value = value } else nil)
	self:count("Stardust")
end

function Kit:dustLine(from: Vector3, to: Vector3, count: number)
	for i = 0, count - 1 do
		self:stardust(from:Lerp(to, if count == 1 then 0 else i / (count - 1)))
	end
end

-- Bogen (z. B. über einer Lücke): Höhe in der Mitte
function Kit:dustArc(from: Vector3, to: Vector3, height: number, count: number)
	for i = 0, count - 1 do
		local t = if count == 1 then 0.5 else i / (count - 1)
		self:stardust(from:Lerp(to, t) + Vector3.new(0, math.sin(t * math.pi) * height, 0))
	end
end

function Kit:dustRing(center: Vector3, radius: number, count: number)
	for i = 1, count do
		local a = i / count * math.pi * 2
		self:stardust(center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius))
	end
end

function Kit:shard(position: Vector3, shardId: string)
	local trigger = pickupTrigger("Shard" .. shardId, 2.2, position, self.folders.Pickups)
	if self.hollow then
		-- Irrlicht: kleines Flackerlicht (HollowWisp), sonst die Scherbe in Kürbislicht
		local wisp = self.templates.HollowWisp ~= nil
		local visual = self:asset(
			if wisp then "HollowWisp" else "CometShard",
			CFrame.new(position + Vector3.new(0, if wisp then 0 else 0.8, 0)),
			nil,
			if wisp then 1 else 1.4
		)
		if not wisp then
			for _, part in visual:GetDescendants() do
				if part:IsA("MeshPart") then
					part.Color = Color3.fromRGB(255, 196, 120)
				end
			end
		end
		attachVisual(visual, trigger, true)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Brightness = 1.6
		light.Range = 14
		light.Parent = trigger
		local flicker = Instance.new("ParticleEmitter")
		flicker.Texture = AssetIds.Images.fx_glow or ""
		flicker.Color = ColorSequence.new(Color3.fromRGB(255, 190, 110), Color3.fromRGB(190, 140, 255))
		flicker.LightEmission = 1
		flicker.LightInfluence = 0
		flicker.Size = NumberSequence.new(0.9, 0)
		flicker.Lifetime = NumberRange.new(0.6, 1.1)
		flicker.Speed = NumberRange.new(0.5, 1.5)
		flicker.Rate = 8
		flicker.Parent = trigger
		tag(flicker, "SF_Particle")
		tag(trigger, "SF_Shard", { ShardId = shardId })
		self:count("Wisp")
		return
	end
	attachVisual(
		self:asset("CometShard", CFrame.new(position + Vector3.new(0, 0.8, 0)), nil, 1.4),
		trigger,
		true
	)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 220, 255)
	light.Brightness = 1.5
	light.Range = 14
	light.Parent = trigger
	tag(trigger, "SF_Shard", { ShardId = shardId })
	self:count("Shard")
end

-- Lumis Botschaft: Spur aus Lichtpunkten bis zum Botschafts-Licht
function Kit:messageTrail(points: { Vector3 }, final: Vector3)
	for i, position in points do
		local mote = Instance.new("Part")
		mote.Name = "Mote" .. i
		mote.Shape = Enum.PartType.Ball
		mote.Size = Vector3.one * 0.6
		mote.Position = position
		mote.Anchored = true
		mote.CanCollide = false
		mote.CanQuery = false
		mote.CanTouch = false
		mote.CastShadow = false
		mote.Material = Enum.Material.Neon
		mote.Color = MOTE_COLOR
		mote.Parent = self.folders.Deco
		if i % 3 == 0 then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 226, 160)
			light.Brightness = 0.8
			light.Range = 8
			light.Parent = mote
		end
	end
	local orb = pickupTrigger("LumiMessage", 2.4, final, self.folders.Pickups)
	if self.hollow then
		-- Tagebuchseite (HollowDiaryPage), sonst ein Blatt aus Papier
		orb.Name = "DiaryPage"
		orb.Size = Vector3.one * 2.6
		if self.templates.HollowDiaryPage then
			attachVisual(self:asset("HollowDiaryPage", CFrame.new(final)), orb, true)
		else
			local page = Instance.new("Part")
			page.Name = "Page"
			page.Size = Vector3.new(1.6, 2.1, 0.1)
			page.CFrame = CFrame.new(final) * CFrame.Angles(0.15, 0, 0.12)
			page.Color = Color3.fromRGB(236, 222, 190)
			page.Material = Enum.Material.Fabric
			page.Anchored = false
			page.Massless = true
			page.CanCollide = false
			page.CanQuery = false
			page.CanTouch = false
			page.Parent = orb
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = orb
			weld.Part1 = page
			weld.Parent = page
		end
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(200, 150, 255)
		glow.Brightness = 1.6
		glow.Range = 14
		glow.Parent = orb
		for _, child in self.folders.Deco:GetChildren() do
			-- die Lichtspur dazu leuchtet violett statt golden
			if
				child:IsA("BasePart")
				and string.sub(child.Name, 1, 4) == "Mote"
				and child.Color == MOTE_COLOR
			then
				child.Color = Color3.fromRGB(150, 110, 200)
			end
		end
		tag(orb, "SF_Message")
		self:count("DiaryPage")
		return
	end
	orb.Transparency = 0.15
	orb.Material = Enum.Material.Neon
	orb.Color = Color3.fromRGB(176, 158, 112)
	orb.Size = Vector3.one * 2.2
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 230, 170)
	light.Brightness = 2
	light.Range = 16
	light.Parent = orb
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = AssetIds.Images.fx_sparkle or ""
	sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 236, 180))
	sparkles.LightEmission = 1
	sparkles.Size = NumberSequence.new(0.6, 0)
	sparkles.Lifetime = NumberRange.new(1, 1.8)
	sparkles.Rate = 6
	sparkles.Speed = NumberRange.new(1, 2.5)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Parent = orb
	tag(orb, "SF_Message")
	self:count("Message")
end

---------------------------------------------------------------------------
-- Sternbilder
---------------------------------------------------------------------------

-- Sternpunkt auf Sockel; position = Stern (Sockelfuß 4.5 darunter)
function Kit:starPoint(position: Vector3, pointId: string, hintTo: string?)
	self:asset("StarPedestal", CFrame.new(position - Vector3.new(0, 4.5, 0)), self.folders.Gameplay)
	local star = Instance.new("Part")
	star.Name = "StarPoint_" .. pointId
	star.Shape = Enum.PartType.Ball
	star.Size = Vector3.one * 1.3
	star.Position = position
	star.Anchored = true
	star.CanCollide = false
	star.CanQuery = false
	star.CanTouch = false
	star.CastShadow = false
	star.Material = Enum.Material.SmoothPlastic
	star.Color = Color3.fromRGB(255, 233, 168)
	star.Parent = self.folders.Gameplay
	tag(star, "SF_StarPoint", { PointId = pointId, HintTo = hintTo })
	self:count("StarPoint")
end

---------------------------------------------------------------------------
-- Nox' Schatten
---------------------------------------------------------------------------

function Kit:enemy(ground: Vector3, rotY: number?, patrol: number?, speed: number?)
	local model = self:asset(
		"ShadowCreature",
		CFrame.new(ground + Vector3.new(0, 1.96, 0)) * rot(rotY),
		self.folders.Shadows
	)
	-- Trefferfläche für den Sternenschuss (Meshes selbst sind nicht abfragbar)
	local hitbox = self:collider(
		Enum.PartType.Ball,
		Vector3.one * 4.2,
		CFrame.new(ground + Vector3.new(0, 2.1, 0)),
		model
	)
	hitbox.Name = "Hitbox"
	hitbox.CanCollide = false
	tag(model, "SF_Enemy", { Patrol = patrol, Speed = speed })
	self:count("Enemy")
end

function Kit:spitter(ground: Vector3, rotY: number?, interval: number?, phase: number?)
	local model = self:asset(
		"ShadowSpitter",
		CFrame.new(ground + Vector3.new(0, 4.45, 0)) * rot(rotY),
		self.folders.Shadows
	)
	local s, cf = flatCylinder(ground + Vector3.new(0, 6.4, 0), 1.7, 6.4)
	self:collider(Enum.PartType.Cylinder, s, cf, model)
	tag(model, "SF_ShadowSpitter", { Interval = interval, Phase = phase })
	self:count("Spitter")
	return model
end

function Kit:barrier(ground: Vector3, rotY: number?, scale: number?)
	local model = self:asset(
		"ShadowBarrier",
		CFrame.new(ground + Vector3.new(0, 0.6, 0)) * rot(rotY),
		self.folders.Shadows
	)
	local k = scale or 1
	if k ~= 1 then
		model:ScaleTo(k)
		model:PivotTo(CFrame.new(ground + Vector3.new(0, 0.6 * k, 0)) * rot(rotY))
	end
	self:collider(
		Enum.PartType.Block,
		Vector3.new(9.6 * k, 9 * k, 2.6 * k),
		CFrame.new(ground + Vector3.new(0, 4.5 * k, 0)) * rot(rotY),
		model
	)
	tag(model, "SF_ShadowBarrier")
	self:count("Barrier")
end

---------------------------------------------------------------------------
-- Deko & Stimmung
---------------------------------------------------------------------------

function Kit:deco(name: string, position: Vector3, rotY: number?, scale: number?)
	return self:asset(name, CFrame.new(position) * rot(rotY), self.folders.Deco, scale)
end

-- Verstreute Deko auf einer Insel (Ring zwischen inner und outer)
function Kit:scatter(
	center: Vector3,
	inner: number,
	outer: number,
	names: { string },
	count: number,
	seed: number,
	avoid: Vector3?, -- um diesen Punkt bleibt es frei (z. B. Startpunkt: nichts vor der Kamera)
	avoidRadius: number?
)
	local random = Random.new(seed)
	for _ = 1, count do
		local a = random:NextNumber(0, math.pi * 2)
		local r = random:NextNumber(inner, outer)
		local name = names[random:NextInteger(1, #names)]
		local position = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local yaw, scale = random:NextNumber(0, 360), random:NextNumber(0.8, 1.25)
		if not avoid or (position - avoid).Magnitude > (avoidRadius or 10) then
			self:deco(name, position, yaw, scale)
		end
	end
end

-- Glühwürmchen über einem Bereich
function Kit:fireflies(center: Vector3, size: Vector3, rate: number?)
	local part = Instance.new("Part")
	part.Name = "Fireflies"
	part.Size = size
	part.Position = center
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Parent = self.folders.Deco
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_glow or ""
	emitter.Color = ColorSequence.new(Color3.fromRGB(190, 255, 170), Color3.fromRGB(255, 230, 150))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.5),
		NumberSequenceKeypoint.new(0.8, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(4, 7)
	emitter.Rate = rate or 6
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, 0.3, 0)
	emitter.Parent = part
end

---------------------------------------------------------------------------
-- Level-Sets (assets/blender/build_levels_a.py / _b.py)
---------------------------------------------------------------------------

-- Kollisionsform der Plattform-Assets: Radius (Scheibe) oder Size (Quader:
-- Breite X, Dicke, Tiefe Z). Der Ursprung der Assets ist die Mitte der Lauffläche.
local PLATFORMS: { [string]: { Radius: number?, Size: Vector3?, Thickness: number? } } = {
	-- Glühwiesen, gemeinsame Bausteine
	LilyPad = { Radius = 4.8, Thickness = 1.2 },
	PetalPlatform = { Size = Vector3.new(7.8, 0.9, 5.6) },
	BlinkLeaf = { Size = Vector3.new(8.6, 0.8, 5.8) },
	SpinBloom = { Radius = 6.6, Thickness = 1.2 },
	-- 1-1 Morgenwiese
	CloverPlatform = { Radius = 4.6, Thickness = 1 },
	DaisyStepS = { Radius = 2.9, Thickness = 1 },
	DaisyStepL = { Radius = 4.4, Thickness = 1 },
	MossStump = { Radius = 2.9, Thickness = 5 },
	-- 1-2 Ruinen
	ColumnStumpS = { Radius = 2.5, Thickness = 3 },
	ColumnStumpM = { Radius = 2.5, Thickness = 6 },
	ColumnStumpL = { Radius = 2.5, Thickness = 10 },
	RunePlatform = { Radius = 5.9, Thickness = 2.6 },
	BridgePier = { Radius = 3.5, Thickness = 9 },
	-- 1-3 Wald
	HollowLog = { Size = Vector3.new(5.2, 2, 16) },
	GlowShroomS = { Radius = 2.5, Thickness = 1 },
	GlowShroomM = { Radius = 4.0, Thickness = 1.6 },
	GlowShroomL = { Radius = 5.9, Thickness = 2.4 },
	RootBridge = { Size = Vector3.new(4.4, 1.4, 20) },
	StumpPlatform = { Radius = 4.9, Thickness = 8 },
	-- 1-4 Pustelblumen
	SeedFloat = { Radius = 2.9, Thickness = 0.8 },
	PetalPad = { Size = Vector3.new(5.6, 0.9, 9.2) },
	GrassPillar = { Radius = 3.3, Thickness = 24 },
	BloomCup = { Radius = 4.2, Thickness = 0.8 },
	LeafSlide = { Size = Vector3.new(4.6, 0.6, 14) },
	FluffCloud = { Radius = 4.8, Thickness = 1.6 },
	-- 1-5 Schlucht
	CanyonPillarS = { Radius = 4.8, Thickness = 40 },
	CanyonPillarM = { Radius = 7.7, Thickness = 40 },
	CanyonPillarL = { Radius = 12.5, Thickness = 40 },
	BrokenBridge = { Size = Vector3.new(4.2, 0.6, 12) },
	FloatRock = { Radius = 3.8, Thickness = 5 },
	HangingPlank = { Size = Vector3.new(6.6, 0.7, 4.8) },
	-- 1-6 Schattenfelder
	AshIsletS = { Radius = 7.6, Thickness = 3 },
	AshIsletM = { Radius = 12.4, Thickness = 3 },
	AshIsletL = { Radius = 19, Thickness = 3 },
	-- 1-7 Windmühlenhügel
	GearPlatformS = { Radius = 5.2, Thickness = 1.2 },
	SailRotor = { Radius = 9.1, Thickness = 1 }, -- nur Maße für den Streckenbau (Kit:sailRotor baut die Arme)
	GearPlatformL = { Radius = 8.2, Thickness = 1.2 },
	WoodDeck = { Size = Vector3.new(10, 0.8, 8) },
	WoodWalkway = { Size = Vector3.new(4, 0.7, 16) },
	HayBale = { Radius = 2.9, Thickness = 3.2 },
	HillIsletM = { Radius = 12.4, Thickness = 3 },
	HillIsletL = { Radius = 19, Thickness = 3 },
	-- 1-8 Die lange Nacht
	NightIsletM = { Radius = 12.4, Thickness = 3 },
	NightIsletL = { Radius = 19, Thickness = 3 },
	StarFragment = { Radius = 3.4, Thickness = 1 },
	ToppledColumn = { Size = Vector3.new(4.0, 1.6, 14) },
	-- Schattenturm
	TowerBlockS = { Size = Vector3.new(8, 6, 8) },
	TowerBlockM = { Size = Vector3.new(12, 8, 12) },
	TowerBlockL = { Size = Vector3.new(20, 9, 14) },
	TowerLedge = { Size = Vector3.new(8, 1.2, 5) },
	ArenaFloor = { Radius = 35.5, Thickness = 5 },
	ArenaShard = { Radius = 8, Thickness = 4 },
	-- Geheimlevel
	CloudPlatformS = { Radius = 4.6, Thickness = 2 },
	CloudPlatformL = { Radius = 8.4, Thickness = 2.4 },
	-- Himmelsrisse: Zwischenhimmel (assets/blender/build_between.py)
	GlassStep = { Radius = 3.0, Thickness = 1.2 },
	ShardStep = { Radius = 2.6, Thickness = 3 },
	StarTile = { Radius = 3.6, Thickness = 1 },
	PrismBlock = { Size = Vector3.new(6, 1, 6) },
	OrbitDisc = { Radius = 4.4, Thickness = 1.2 },
	FractureSlab = { Size = Vector3.new(7, 0.8, 5.4) },
	PhaseTile = { Size = Vector3.new(8.2, 0.8, 5.6) },
	RingWheel = { Radius = 6.4, Thickness = 1.2 },
	GlassBridge = { Size = Vector3.new(5, 0.8, 24) },
	WardenArena = { Radius = 34, Thickness = 6 },
	DevourerArena = { Radius = 34, Thickness = 6 },
	NovaBud = { Radius = 2.3, Thickness = 1.2 }, -- Sprunghilfe: die leuchtende Kuppel
	-- Arena: Letzter Stern und Sternraub (die drei Rennstrecken-Sätze stehen unten)
	DishTile = { Radius = 4.9, Thickness = 1 }, -- Wabe: Inkreis (DishTileA / DishTileB)
	DishCore = { Radius = 9, Thickness = 4 },
	ClockGearS = { Radius = 5, Thickness = 1.2 },
	ClockGearL = { Radius = 8, Thickness = 1.2 },
	ClockCore = { Radius = 10, Thickness = 4 },
	KeepBase = { Radius = 19, Thickness = 4 },
	KeepIslet = { Radius = 9, Thickness = 3 },
	KeepStep = { Radius = 3.2, Thickness = 0.9 },
	KeepBridge = { Size = Vector3.new(24, 1.1, 5.2) },
	ArborBase = { Radius = 19, Thickness = 4 },
	ArborIslet = { Radius = 9, Thickness = 3 },
	ArborStep = { Radius = 3.2, Thickness = 0.8 },
	ArborBridge = { Size = Vector3.new(24, 1, 5.2) },
}

-- Arena-Rennstrecken: Sonnenbahn, Mondbahn, Kometenbahn haben dieselben Maße
-- (assets/blender/build_arena_sol.py, _luna.py, _blaze.py); nur der dritte Tritt heißt anders.
-- Das Riss-Set "Kürbisnacht" (build_halloween_rift.py, Präfix Pumpkin) ist nach denselben
-- Maßen gebaut.
for prefix, third in { Sol = "StepRay", Luna = "StepCrescent", Blaze = "StepShard", Pumpkin = "StepStump" } do
	PLATFORMS[prefix .. "IsletS"] = { Radius = 7.6, Thickness = 3 }
	PLATFORMS[prefix .. "IsletM"] = { Radius = 12.3, Thickness = 3 }
	PLATFORMS[prefix .. "IsletL"] = { Radius = 18.9, Thickness = 3 }
	PLATFORMS[prefix .. "StepDisc"] = { Radius = 3, Thickness = 0.8 }
	PLATFORMS[prefix .. third] = { Radius = 3.6, Thickness = 1 }
	PLATFORMS[prefix .. "StepBlock"] = { Size = Vector3.new(6, 1, 6) }
	PLATFORMS[prefix .. "Mover"] = { Radius = 4.4, Thickness = 1.2 }
	PLATFORMS[prefix .. "Faller"] = { Size = Vector3.new(7.1, 0.9, 5.5) }
	PLATFORMS[prefix .. "Blinker"] = { Size = Vector3.new(8.2, 0.85, 5.6) }
	PLATFORMS[prefix .. "Rotor"] = { Radius = 6.4, Thickness = 1.2 }
	PLATFORMS[prefix .. "Bouncer"] = { Radius = 2.25, Thickness = 3.2 }
end

-- Laternental (Halloween-Welt, assets/blender/build_hollow_*.py): Inseln wie oben, dazu die
-- Plattformen der fünf Sets und die Mechanik-Requisiten (Maße in den Kopfkommentaren der Bauskripte)
for _, set in { "Field", "Wood", "Bog", "Roof", "Castle" } do
	PLATFORMS["Hollow" .. set .. "IsletS"] = { Radius = 7.6, Thickness = 3 }
	PLATFORMS["Hollow" .. set .. "IsletM"] = { Radius = 12.3, Thickness = 3 }
	PLATFORMS["Hollow" .. set .. "IsletL"] = { Radius = 18.9, Thickness = 3 }
end
local HOLLOW_PLATFORMS: { [string]: { Radius: number?, Size: Vector3?, Thickness: number? } } = {
	-- H-1 Kürbisfelder
	HollowHayStep = { Size = Vector3.new(6, 3, 4.4) },
	HollowHayRoll = { Radius = 3.2, Thickness = 3.6 },
	HollowHayWagon = { Size = Vector3.new(8.2, 1.2, 5.6) },
	HollowHayRaft = { Size = Vector3.new(7.1, 0.9, 5.5) },
	-- H-2 Wisperwald
	HollowRootStep = { Radius = 3, Thickness = 1.2 },
	HollowShroomStep = { Radius = 3.4, Thickness = 1 },
	HollowWoodMover = { Radius = 4.4, Thickness = 1.2 },
	HollowWoodFaller = { Size = Vector3.new(7.1, 0.9, 5.5) },
	-- H-3 Kerzensumpf
	HollowLilyStep = { Radius = 3.4, Thickness = 0.6 },
	HollowCandleStack = { Radius = 2.6, Thickness = 6 },
	HollowBogRaft = { Radius = 4.4, Thickness = 1 },
	HollowBogFaller = { Size = Vector3.new(7.1, 0.9, 5.5) },
	-- H-4 Hexenhimmel
	HollowChimneyStep = { Size = Vector3.new(4.4, 6, 4.4) },
	HollowDormerStep = { Size = Vector3.new(6, 3, 6) },
	HollowRoofMover = { Size = Vector3.new(8.2, 1, 5.6) },
	HollowRoofFaller = { Size = Vector3.new(7.1, 0.9, 5.5) },
	-- H-5 Kürbisschloss
	HollowCastleStep = { Size = Vector3.new(6, 2, 6) },
	HollowTowerStep = { Radius = 3.6, Thickness = 4 },
	HollowCastleMover = { Radius = 4.4, Thickness = 1.2 },
	HollowCastleFaller = { Size = Vector3.new(7.1, 0.9, 5.5) },
	HollowArenaCore = { Radius = 12, Thickness = 6 },
	HollowBossArena = { Radius = 34, Thickness = 6 },
	-- Mechanik-Requisiten
	HollowGhostGlassS = { Size = Vector3.new(6, 0.8, 6) },
	HollowGhostGlassM = { Size = Vector3.new(8.2, 0.8, 5.6) },
	HollowGhostGlassL = { Size = Vector3.new(5.2, 0.8, 16) },
	HollowBellBlockOrange = { Size = Vector3.new(6, 2, 6) },
	HollowBellBlockViolet = { Size = Vector3.new(6, 2, 6) },
	HollowMeltCandle = { Radius = 3, Thickness = 7 },
	HollowBroomPad = { Radius = 4.4, Thickness = 1.2 },
}
for name, shape in HOLLOW_PLATFORMS do
	PLATFORMS[name] = shape
end

Kit.PLATFORMS = PLATFORMS

type PlatformOptions = {
	RotY: number?,
	Tilt: number?,
	Scale: number?,
	Parent: Instance?,
	Float: boolean?, -- keine Stütze (z. B. Wolken)
	Support: string?, -- andere Stütze als die des Levels
	SupportColor: Color3?,
}

local function platformFrame(position: Vector3, options: PlatformOptions?): CFrame
	local frame = CFrame.new(position) * rot(options and options.RotY)
	if options and options.Tilt then
		frame *= CFrame.Angles(math.rad(options.Tilt), 0, 0)
	end
	return frame
end

-- Kollisionsteil(e) einer Plattform an ihrem Rahmen
function Kit:platformCollider(name: string, frame: CFrame, scale: number, parent: Instance?): Part
	local shape = PLATFORMS[name]
	assert(shape, `Kit: {name} ist nicht als Plattform eingetragen (PLATFORMS)`)
	if shape.Radius then
		local thickness = (shape.Thickness or 3) * scale
		return self:collider(
			Enum.PartType.Cylinder,
			Vector3.new(thickness, shape.Radius * 2 * scale, shape.Radius * 2 * scale),
			frame * CFrame.new(0, -thickness / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			parent
		)
	end
	local size = (shape.Size :: Vector3) * scale
	return self:collider(Enum.PartType.Block, size, frame * CFrame.new(0, -size.Y / 2, 0), parent)
end

-- Feste Plattform aus der Bibliothek; position = Mitte der Lauffläche
function Kit:platform(name: string, position: Vector3, options: PlatformOptions?): Vector3
	local scale = (options and options.Scale) or 1
	local frame = platformFrame(position, options)
	self:asset(name, frame, self.folders.Ground, scale)
	self:platformCollider(name, frame, scale)
	if not (options and options.Float) then
		-- Stütze beginnt unter dem Asset und ist etwas schmaler als die Lauffläche
		local shape = PLATFORMS[name]
		local radius = if shape.Radius then shape.Radius else math.min(shape.Size.X, shape.Size.Z) / 2
		local thickness = if shape.Radius then shape.Thickness or 3 else shape.Size.Y
		self:support(
			position - Vector3.new(0, math.min(thickness, 38) * scale * 0.85, 0),
			math.clamp(radius * scale * 0.6, 1.2, 9),
			options and options.Support,
			options and options.SupportColor
		)
	end
	self:count("Platform")
	return position
end

-- Hält Kollision und Aussehen in einem Model zusammen (für alles, was sich bewegt)
function Kit:platformModel(name: string, position: Vector3, options: PlatformOptions?): Model
	local scale = (options and options.Scale) or 1
	local frame = platformFrame(position, options)
	local holder = Instance.new("Model")
	holder.Name = name
	local collider = self:platformCollider(name, frame, scale, holder)
	holder.PrimaryPart = collider
	local visual = self:asset(name, frame, holder, scale)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Parent = holder
		end
	end
	visual:Destroy()
	holder.WorldPivot = frame
	return holder
end

-- Pendelt zwischen position und position + offset
function Kit:mover(
	name: string,
	position: Vector3,
	offset: Vector3,
	period: number?,
	phase: number?,
	options: PlatformOptions?
)
	local holder = self:platformModel(name, position, options)
	tag(holder, "SF_MovingPlatform", { Offset = offset, Period = period or 4, Phase = phase or 0 })
	holder.Parent = self.folders.Gameplay
	self:floatGlow(holder, 4)
	self:count("Mover")
end

-- Dreht sich um die Hochachse (speed in Grad/s)
function Kit:rotor(name: string, position: Vector3, speed: number, options: PlatformOptions?)
	local holder = self:platformModel(name, position, options)
	holder.WorldPivot = CFrame.new(position)
	tag(holder, "SF_Rotator", { Speed = speed })
	holder.Parent = self.folders.Gameplay
	self:support(
		position - Vector3.new(0, 1, 0),
		1.6,
		self.ground and self.ground.Post,
		self.ground and self.ground.PostColor
	)
	self:count("Rotator")
end

-- Flügelkreuz: Nabe plus vier Arme als Lauffläche, dreht sich
function Kit:sailRotor(position: Vector3, speed: number)
	local holder = Instance.new("Model")
	holder.Name = "SailRotor"
	local s, cf = flatCylinder(position, 2.4, 1)
	self:collider(Enum.PartType.Cylinder, s, cf, holder)
	for k = 0, 3 do
		local frame = CFrame.new(position) * rot(k * 90)
		self:collider(
			Enum.PartType.Block,
			Vector3.new(7, 0.5, 3.2),
			frame * CFrame.new(5.6, -0.25, 0),
			holder
		)
	end
	local visual = self:asset("SailRotor", CFrame.new(position), holder)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Parent = holder
		end
	end
	visual:Destroy()
	holder.WorldPivot = CFrame.new(position)
	tag(holder, "SF_Rotator", { Speed = speed })
	holder.Parent = self.folders.Gameplay
	self:support(
		position - Vector3.new(0, 1, 0),
		1.8,
		self.ground and self.ground.Post,
		self.ground and self.ground.PostColor
	)
	self:count("Rotator")
end

-- Fällt kurz nach dem Betreten und kommt wieder
function Kit:faller(
	name: string,
	position: Vector3,
	delay: number?,
	respawn: number?,
	options: PlatformOptions?
)
	local scale = (options and options.Scale) or 1
	local frame = platformFrame(position, options)
	local collider = self:platformCollider(name, frame, scale, self.folders.Gameplay)
	collider.Name = name
	attachVisual(self:asset(name, frame, nil, scale), collider, true)
	tag(collider, "SF_FallingPlatform", { Delay = delay or 0.6, Respawn = respawn or 3 })
	self:floatGlow(collider, 3)
	self:count("Faller")
end

-- Erscheint im Takt
function Kit:blinker(
	name: string,
	position: Vector3,
	period: number,
	phase: number,
	onTime: number?,
	options: PlatformOptions?
)
	local holder = self:platformModel(name, position, options)
	tag(holder, "SF_Blinker", { Period = period, Phase = phase, OnTime = onTime or 0.6 })
	holder.Parent = self.folders.Gameplay
	self:floatGlow(holder, 3)
	self:count("Blinker")
end

-- Pendel-Plattform an Seilen (Planke); position = Ruhelage
function Kit:plankSwing(
	position: Vector3,
	ropeLength: number,
	amplitude: number,
	period: number,
	phase: number?,
	rotY: number?
)
	-- die Planke liegt quer (ihre Seile laufen zum Balken), geschwungen wird längs:
	-- darum ist das Modell um 90° gegen seine Schwungachse gedreht
	local holder = self:platformModel("HangingPlank", position, { RotY = (rotY or 0) + 90 })
	local swingFrame = CFrame.new(position) * rot(rotY)
	holder.WorldPivot = swingFrame
	local pivot = position + Vector3.new(0, ropeLength, 0)
	tag(holder, "SF_Swing", { Pivot = pivot, Amplitude = amplitude, Period = period, Phase = phase or 0 })
	holder.Parent = self.folders.Gameplay
	-- Balken quer zur Schwungrichtung, Pfosten links und rechts vom Weg
	self:gantry(pivot, 10, nil, (rotY or 0) - 90)
	-- zwei Seile von den Enden der Planke hinauf zum Balken
	for _, side in { -1, 1 } do
		local rope = Instance.new("Part")
		rope.Name = "Rope"
		rope.Size = Vector3.new(0.35, ropeLength, 0.35)
		rope.CFrame = swingFrame * CFrame.new(0, ropeLength / 2, side * 2.9)
		rope.Anchored = true
		rope.CanCollide = false
		rope.CanQuery = false
		rope.CanTouch = false
		rope.CastShadow = false
		rope.Color = Color3.fromRGB(196, 160, 104)
		rope.Material = Enum.Material.SmoothPlastic
		rope.Parent = holder
	end
	self:count("Swing")
end

-- Riesen-Pusteblume (höher, größerer Kopf); ground = Fußpunkt
function Kit:dandelionTall(ground: Vector3, height: number?, rotY: number?, scale: number?)
	local k = scale or 1
	local frame = CFrame.new(ground) * rot(rotY)
	local head = frame * CFrame.new(0.4 * k, 11.0 * k, 0)
	local ball = self:collider(Enum.PartType.Ball, Vector3.one * 6.8 * k, head, self.folders.Gameplay)
	ball.Name = "Dandelion"
	attachVisual(self:asset("DandelionTall", frame, nil, k), ball, false)
	tag(ball, "SF_Dandelion", { Height = height or 40 })
	self:count("Dandelion")
end

-- Windzone: schiebt in Blickrichtung (rotY, 0 = nach -Z). period macht daraus Böen.
function Kit:wind(
	center: Vector3,
	size: Vector3,
	rotY: number,
	speed: number,
	period: number?,
	onTime: number?,
	phase: number?
)
	local zone = Instance.new("Part")
	zone.Name = "Wind"
	zone.Size = size
	zone.CFrame = CFrame.new(center) * rot(rotY)
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.Parent = self.folders.Gameplay
	-- Windstreifen: fliegen vom hinteren Ende durch die Zone
	local source = Instance.new("Attachment")
	source.Position = Vector3.new(0, 0, size.Z / 2)
	source.Parent = zone
	local streaks = Instance.new("ParticleEmitter")
	streaks.Texture = AssetIds.Images.fx_glow or ""
	streaks.Color = ColorSequence.new(Color3.fromRGB(255, 252, 235))
	streaks.LightEmission = 0.6
	streaks.LightInfluence = 0
	streaks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.55),
		NumberSequenceKeypoint.new(0.8, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	streaks.Size = NumberSequence.new(0.5)
	streaks.Squash = NumberSequence.new(2.4)
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Shape = Enum.ParticleEmitterShape.Box
	streaks.EmissionDirection = Enum.NormalId.Front
	streaks.Speed = NumberRange.new(speed * 1.4, speed * 1.9)
	streaks.Lifetime = NumberRange.new(size.Z / (speed * 1.6))
	streaks.Rate = math.clamp(size.X * size.Y / 6, 8, 60)
	streaks.SpreadAngle = Vector2.new(2, 2)
	streaks.Parent = zone
	tag(zone, "SF_Wind", { Speed = speed, Period = period, OnTime = onTime, Phase = phase })
	self:count("Wind")
end

-- Windmühle: Turm mit drehendem Flügelrad (nur Kulisse; ground = Fuß, Blick rotY)
function Kit:windmill(ground: Vector3, rotY: number?, speed: number?, scale: number?)
	local k = scale or 1
	local frame = CFrame.new(ground) * rot(rotY)
	local tower = self:asset("WindmillTower", frame, self.folders.Deco, k)
	for _, part in tower:GetDescendants() do
		if part:IsA("MeshPart") then
			part.DoubleSided = true
		end
	end
	local ts, tcf = flatCylinder(ground + Vector3.new(0, 24 * k, 0), 4.6 * k, 24 * k)
	self:collider(Enum.PartType.Cylinder, ts, tcf)
	local hub = frame * CFrame.new(0, 19.5 * k, -5.2 * k)
	local sails = self:asset("WindmillSails", hub, self.folders.Gameplay, k)
	sails.WorldPivot = hub
	for _, part in sails:GetDescendants() do
		if part:IsA("MeshPart") then
			part.DoubleSided = true
		end
	end
	-- dreht um die eigene Blickachse (Z des Models)
	tag(sails, "SF_Rotator", { Speed = speed or 40, Axis = Vector3.new(0, 0, 1) })
	self:count("Windmill")
end

-- Seilstern: zwei davon ergeben ein Sternenseil. Der höhere ist der Aufhängepunkt;
-- der Sitz schwingt vom tieferen Stern spiegelbildlich auf die andere Seite.
function Kit:ropeStar(
	position: Vector3,
	pointId: string,
	hintTo: string?,
	post: boolean?,
	hang: boolean?,
	rotY: number?
)
	if post then
		self:asset(
			"RopePost",
			CFrame.new(position - Vector3.new(0, 4.5, 0)) * rot(rotY),
			self.folders.Gameplay
		)
	end
	if hang then
		-- Aufhängepunkt mitten über dem Abgrund: hängt an einem Gerüst
		self:gantry(position + Vector3.new(0, 2.4, 0), 15, nil, rotY)
		local cord = Instance.new("Part")
		cord.Name = "Cord"
		cord.Size = Vector3.new(0.3, 2.6, 0.3)
		cord.CFrame = CFrame.new(position + Vector3.new(0, 1.9, 0))
		cord.Anchored = true
		cord.CanCollide = false
		cord.CanQuery = false
		cord.CanTouch = false
		cord.CastShadow = false
		cord.Color = Color3.fromRGB(196, 160, 104)
		cord.Parent = self.folders.Deco
	end
	local star = Instance.new("Part")
	star.Name = "StarPoint_" .. pointId
	star.Shape = Enum.PartType.Ball
	star.Size = Vector3.one * 1.5
	star.Position = position
	star.Anchored = true
	star.CanCollide = false
	star.CanQuery = false
	star.CanTouch = false
	star.CastShadow = false
	star.Material = Enum.Material.Neon
	star.Color = Color3.fromRGB(70, 150, 138)
	star.Parent = self.folders.Gameplay
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 240, 220)
	light.Brightness = 1.4
	light.Range = 12
	light.Parent = star
	tag(star, "SF_StarPoint", { PointId = pointId, HintTo = hintTo, Rope = true })
	self:count("RopeStar")
end

-- Schattenschütze: zielt auf den Spieler und kündigt jeden Schuss an
function Kit:archer(ground: Vector3, rotY: number?, interval: number?, phase: number?, range: number?)
	local model = self:asset(
		"ShadowArcher",
		CFrame.new(ground + Vector3.new(0, 4.3, 0)) * rot(rotY),
		self.folders.Shadows
	)
	local s, cf = flatCylinder(ground + Vector3.new(0, 7.4, 0), 1.6, 7.4)
	self:collider(Enum.PartType.Cylinder, s, cf, model)
	-- range: ab dieser Entfernung nimmt er die Figur ins Visier (Standard 70)
	tag(model, "SF_ShadowSpitter", { Aimed = true, Interval = interval, Phase = phase, Range = range or 70 })
	self:count("Archer")
end

-- Lichtquelle an einer Stelle (unsichtbarer Träger)
function Kit:light(position: Vector3, color: Color3, range: number?, brightness: number?)
	local holder = Instance.new("Part")
	holder.Name = "Light"
	holder.Size = Vector3.one * 0.4
	holder.Position = position
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Parent = self.folders.Deco
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 18
	light.Brightness = brightness or 1.4
	light.Parent = holder
end

-- Deko mit eigenem Licht (Laternenblume, Nest, Fackel ...): das Licht sitzt im
-- größten leuchtenden Teil des Assets
function Kit:lamp(
	name: string,
	position: Vector3,
	rotY: number?,
	color: Color3,
	range: number?,
	brightness: number?,
	scale: number?
): Model
	local model = self:asset(name, CFrame.new(position) * rot(rotY), self.folders.Deco, scale)
	local best: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
			if not best or part.Size.Magnitude > best.Size.Magnitude then
				best = part
			end
		end
	end
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 18
	light.Brightness = brightness or 1.4
	light.Parent = best or model:FindFirstChildWhichIsA("BasePart", true)
	return model
end

-- Federndes Asset (Heuballen, Wolke ...): top = Mitte der Sprungfläche
function Kit:bouncer(name: string, top: Vector3, height: number?, options: PlatformOptions?)
	local scale = (options and options.Scale) or 1
	local frame = platformFrame(top, options)
	local pad = self:platformCollider(name, frame, scale, self.folders.Gameplay)
	pad.Name = "Bouncer"
	attachVisual(self:asset(name, frame, nil, scale), pad, false)
	tag(pad, "SF_Bouncer", { Height = height or 22 })
	if options and options.Float then
		self:floatGlow(pad, 3)
	end
	self:count("Bouncer")
end

-- Dornenzaun (10 lang quer zur Blickrichtung): tödlich, drüberspringen oder umgehen
function Kit:thornFence(ground: Vector3, rotY: number?)
	local frame = CFrame.new(ground) * rot(rotY)
	local model = self:asset("ThornFence", frame, self.folders.Shadows)
	self:hazard(Vector3.new(9.6, 2.8, 1.5), frame * CFrame.new(0, 1.4, 0), model)
	self:count("Thorns")
end

-- Treppe aus Ruinenstein: 4 Stufen, steigt in Blickrichtung (rotY) an; foot = Fuß der ersten Stufe
function Kit:stairs(foot: Vector3, rotY: number?)
	local frame = CFrame.new(foot) * rot(rotY)
	self:asset("RuinStairs", frame, self.folders.Ground)
	for i = 0, 3 do
		local height = 2 + i * 2
		self:collider(
			Enum.PartType.Block,
			Vector3.new(6, height, 3),
			frame * CFrame.new(0, height / 2, -(1.5 + i * 3))
		)
	end
	self:count("Stairs")
end

-- Geheimer Ausgang: zweites Ziel, das den Geheimweg freischaltet
function Kit:secretGoal(position: Vector3, rotY: number?)
	local frame = CFrame.new(position) * rot(rotY)
	local gate = self:asset("GoalGate", frame, self.folders.Gameplay)
	for _, part in gate:GetDescendants() do
		if part:IsA("MeshPart") and part.Material == Enum.Material.Neon then
			part.Color = Color3.fromRGB(110, 70, 160)
		end
	end
	local s, cf = flatCylinder(position + Vector3.new(0, 1.1, 0), 6.4, 1.2)
	self:collider(Enum.PartType.Cylinder, s, cf)
	local trigger = Instance.new("Part")
	trigger.Name = "SecretGoal"
	trigger.Size = Vector3.new(7, 11, 3)
	trigger.CFrame = frame * CFrame.new(0, 6.5, 0)
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.Transparency = 1
	trigger.Parent = self.folders.Gameplay
	tag(trigger, "SF_Goal", { Secret = true })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(190, 140, 255)
	light.Brightness = 0.9
	light.Range = 16
	light.Parent = trigger
end

-- Einfacher farbiger Block direkt aus Studio (Wände, Böden, Kleinteile)
function Kit:block(
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	collide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = "Block"
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = collide ~= false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = self.folders.Ground
	return part
end

-- Verstreute Deko auf einem Rechteck (z. B. entlang eines Wegs)
function Kit:scatterBox(
	center: Vector3,
	size: Vector3,
	names: { string },
	count: number,
	seed: number,
	minScale: number?,
	maxScale: number?
)
	local random = Random.new(seed)
	for _ = 1, count do
		local offset = Vector3.new(
			random:NextNumber(-size.X / 2, size.X / 2),
			0,
			random:NextNumber(-size.Z / 2, size.Z / 2)
		)
		self:deco(
			names[random:NextInteger(1, #names)],
			center + offset,
			random:NextNumber(0, 360),
			random:NextNumber(minScale or 0.8, maxScale or 1.25)
		)
	end
end

---------------------------------------------------------------------------
-- Gefangene Sterne (Sternwesen, Config.Creatures): Schattenkäfig auf eigener Insel
---------------------------------------------------------------------------

-- Insel eines Käfigs (begehbar: Radius 7.5 um center, Oberkante bei center.Y). Jedes Level
-- hat seine eigene (assets/blender/build_friends.py, Bibliothek World1/Friends).
function Kit:cageIsle(name: string, center: Vector3, rotY: number?, float: boolean?)
	local model = self:asset(name, CFrame.new(center) * rot(rotY), self.folders.Ground)
	local size, cframe = flatCylinder(center, 7.5, 3)
	self:collider(Enum.PartType.Cylinder, size, cframe)
	if float then
		self:floatGlow(model, 6)
	else
		self:support(center - Vector3.new(0, 8, 0), 3.2)
	end
	self:count("CageIsle")
end

-- Schattenkäfig mit einem gefangenen Stern (creatureId = Id in Config.Creatures). ground =
-- Boden unter dem Käfig, das Schloss zeigt in Richtung rotY. Links und rechts stehen zwei
-- Käfigsterne: wer sie verbindet, sprengt den Käfig (CageService).
function Kit:starCage(ground: Vector3, rotY: number?, creatureId: string)
	local frame = CFrame.new(ground) * rot(rotY)
	local model = self:asset("ShadowCage", frame, self.folders.Gameplay)
	local size, cframe = flatCylinder(ground + Vector3.new(0, 5.4, 0), 2.5, 5.4)
	local wall = self:collider(Enum.PartType.Cylinder, size, cframe, model)
	wall.Name = "CageWall"
	-- der gefangene Stern schwebt in der Mitte
	local captive = self:asset(creatureId, frame * CFrame.new(0, 2.7, 0), model, 0.85)
	captive.Name = "Captive"
	local glow = Instance.new("Part")
	glow.Name = "CageLight"
	glow.Size = Vector3.one
	glow.CFrame = frame * CFrame.new(0, 2.7, 0)
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanQuery = false
	glow.CanTouch = false
	glow.Transparency = 1
	glow.Parent = model
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 226, 150)
	light.Brightness = 1.1
	light.Range = 14
	light.Parent = glow
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = AssetIds.Images.fx_sparkle or AssetIds.Images.fx_star or ""
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new(0.1, 1)
	sparks.Lifetime = NumberRange.new(0.8, 1.4)
	sparks.Speed = NumberRange.new(1, 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 9
	sparks.Parent = glow
	tag(sparks, "SF_Particle")
	tag(model, "SF_StarCage", { Creature = creatureId })

	-- zwei Käfigsterne (violett statt golden: sie tragen kein Sternbild, sie öffnen den Käfig)
	local ids = { "CageA", "CageB" }
	for index, side in { -1, 1 } do
		local position = (frame * CFrame.new(side * 5.2, 5.0, 1.2)).Position
		self:starPoint(position, ids[index], ids[3 - index])
		local star = self.model:FindFirstChild("StarPoint_" .. ids[index], true)
		if star and star:IsA("BasePart") then
			star:SetAttribute("Cage", true)
			star.Color = Color3.fromRGB(214, 170, 255)
		end
	end
	self:teach("CageA", "Cage", ids)
	self:count("StarCage")
end

---------------------------------------------------------------------------
-- Flug als Sternbild-Drache (Speziallevel 1-D, Config.DragonFlight)
---------------------------------------------------------------------------

local function zonePart(name: string, size: Vector3, cframe: CFrame, parent: Instance): Part
	local zone = Instance.new("Part")
	zone.Name = name
	zone.Size = size
	zone.CFrame = cframe
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.Parent = parent
	return zone
end

-- Drachentor: wer hindurchgeht, wird zum Sternbild-Drachen und fliegt in Richtung rotY.
-- position = Bodenmitte. to = Landeplatz dieser Strecke (seitliche Grenze des Flugs);
-- options: Radius (so weit darf man von der Strecke abkommen), Ceiling.
function Kit:dragonGate(
	position: Vector3,
	rotY: number?,
	gateId: string,
	to: Vector3,
	options: { [string]: any }?
)
	local o = options or {}
	local frame = CFrame.new(position) * rot(rotY)
	local model = self:asset("DragonGate", frame, self.folders.Gameplay)
	local s, cf = flatCylinder(position + Vector3.new(0, 0.3, 0), 6.3, 1.1)
	self:collider(Enum.PartType.Cylinder, s, cf)
	local zone =
		zonePart("DragonGate_" .. gateId, Vector3.new(8.6, 9, 4.6), frame * CFrame.new(0, 5, 0), model)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(140, 230, 245)
	light.Brightness = 1.4
	light.Range = 26
	light.Parent = zone
	-- Sternenfunken steigen aus dem Tor
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = AssetIds.Images.fx_star or AssetIds.Images.fx_sparkle or ""
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), Color3.fromRGB(150, 235, 255))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new(0.1, 1)
	sparks.Lifetime = NumberRange.new(1.2, 2.2)
	sparks.Speed = NumberRange.new(2, 6)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 14
	sparks.Shape = Enum.ParticleEmitterShape.Box
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	sparks.Parent = zone
	tag(sparks, "SF_Particle")
	tag(zone, "SF_DragonGate", { GateId = gateId, To = to, Radius = o.Radius, Ceiling = o.Ceiling })
	self:count("DragonGate")
end

-- Landeplatz am Ende der Strecke von Tor gateId: Steinscheibe mit dem Sternbild des
-- Drachen (center = Oberkante des Bodens darunter). Eine Lichtsäule zeigt ihn von weitem.
function Kit:dragonLanding(center: Vector3, rotY: number?, gateId: string)
	local top = center + Vector3.new(0, 0.3, 0)
	self:asset("DragonPad", CFrame.new(top) * rot(rotY), self.folders.Ground)
	local s, cf = flatCylinder(top, 7.3, 1.1)
	self:collider(Enum.PartType.Cylinder, s, cf)
	local zone = zonePart(
		"DragonLanding_" .. gateId,
		Vector3.new(64, 96, 64),
		CFrame.new(center + Vector3.new(0, 44, 0)),
		self.folders.Gameplay
	)
	tag(zone, "SF_DragonLanding", { GateId = gateId, Spot = top })
	local beam = Instance.new("Part")
	beam.Name = "LandingBeam"
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(150, 6, 6)
	beam.CFrame = CFrame.new(center + Vector3.new(0, 76, 0)) * CFrame.Angles(0, 0, math.rad(90))
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 226, 150)
	beam.Transparency = 0.8
	beam.Parent = self.folders.Deco
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 220, 150)
	light.Brightness = 1.2
	light.Range = 30
	light.Parent = zone
	self:count("DragonLanding")
end

-- Sternenring zum Hindurchfliegen (Radius 9 × scale), darin eine Reihe Sternenstaub
function Kit:starRing(center: Vector3, rotY: number?, scale: number?, dust: number?)
	local frame = CFrame.new(center) * rot(rotY)
	self:asset("StarRing", frame, self.folders.Deco, scale)
	local count = dust or 3
	for index = 1, count do
		self:stardust(center + frame.LookVector * ((index - (count + 1) / 2) * 7))
	end
	self:count("StarRing")
end

-- Himmelstor: Checkpoint im Flug (Radius 14). Wer hier wieder einsteigt, fliegt als
-- Drache weiter (Strecke von Tor gateId). Die vier Laternen gehen an, sobald es erreicht ist.
function Kit:skyGate(center: Vector3, rotY: number?, order: number, gateId: string)
	local frame = CFrame.new(center) * rot(rotY)
	local trigger = zonePart("Checkpoint" .. order, Vector3.new(30, 30, 9), frame, self.folders.Gameplay)
	local model = self:asset("SkyGate", frame, trigger)
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") and part.Name == "GateGlow" then
			-- so findet der LevelController die Laternen (wie bei der Checkpoint-Laterne)
			part.Name = "Glow"
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 200, 120)
			light.Brightness = 1.2
			light.Range = 30
			light.Enabled = false
			light.Parent = part
		end
	end
	tag(trigger, "SF_Checkpoint", { Order = order, Flight = gateId })
	self:count("Checkpoint")
end

-- Felsnadel, die aus dem Wolkenmeer ragt (Hindernis im Flug): top = Spitze
function Kit:spire(top: Vector3, radius: number, color: Color3?): Model?
	local model = self:support(top, radius, "SupportRock", color)
	local bottom = self:groundHeight() - self:sink()
	local height = top.Y - bottom
	if height < 5 then
		return model
	end
	-- oben schlank, unten breit: zwei Zylinder treffen die Form gut genug
	for index, width in { 1.15, 1.7 } do
		local from = top.Y - (index - 1) * height / 2
		self:collider(
			Enum.PartType.Cylinder,
			Vector3.new(height / 2, radius * 2 * width, radius * 2 * width),
			CFrame.new(top.X, from - height / 4, top.Z) * CFrame.Angles(0, 0, math.rad(90))
		)
	end
	self:count("Spire")
	return model
end

-- Schwebendes Schattenwesen im Flugweg: pendelt quer (entlang rotY) hin und her
function Kit:skyEnemy(center: Vector3, rotY: number?, patrol: number?, speed: number?, scale: number?)
	local k = scale or 2.4
	local frame = CFrame.new(center) * rot(rotY)
	local model = self:asset("ShadowCreature", frame, self.folders.Shadows, k)
	local hitbox = self:collider(Enum.PartType.Ball, Vector3.one * 4.2 * k, frame, model)
	hitbox.Name = "Hitbox"
	hitbox.CanCollide = false
	tag(model, "SF_Enemy", { Patrol = patrol, Speed = speed })
	self:count("Enemy")
end

-- Schattenfront: breite Wand aus Sturmwolken quer zur Flugrichtung. Hindurch kommt nur,
-- wer einen Schild trägt (Tag ShadowStorm). center = Mitte der Wand.
function Kit:stormFront(center: Vector3, rotY: number?, width: number, height: number, depth: number)
	local frame = CFrame.new(center) * rot(rotY)
	local zone = zonePart("ShadowStorm", Vector3.new(width, height, depth), frame, self.folders.Gameplay)
	tag(zone, "SF_ShadowStorm")
	local random = Random.new(math.floor(center.X * 7 + center.Z * 13))
	local names = { "SeaCloudA", "SeaCloudB", "SeaCloudC" }
	local columns = math.max(2, math.floor(width / 70))
	local rows = math.max(2, math.floor(height / 56))
	for column = 1, columns do
		for row = 1, rows do
			local x = ((column - 0.5) / columns - 0.5) * width + random:NextNumber(-10, 10)
			local y = ((row - 0.5) / rows - 0.5) * height + random:NextNumber(-8, 8)
			local cloud = self:asset(
				names[random:NextInteger(1, #names)],
				frame
					* CFrame.new(x, y, random:NextNumber(-depth * 0.2, depth * 0.2))
					* CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0),
				self.folders.Shadows,
				random:NextNumber(3.2, 4.1)
			)
			for _, part in cloud:GetDescendants() do
				if part:IsA("BasePart") then
					part.Color = Color3.fromRGB(86, 58, 140)
						:Lerp(Color3.fromRGB(34, 22, 66), random:NextNumber())
					part.Transparency = 0
					part.CastShadow = false
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
				end
			end
		end
	end
	-- violette Blitze flackern in der Wand
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = AssetIds.Images.fx_sparkle or AssetIds.Images.fx_star or ""
	sparks.Color = ColorSequence.new(Color3.fromRGB(205, 140, 255))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.4, 0.9)
	sparks.Speed = NumberRange.new(12, 40)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 26
	sparks.Shape = Enum.ParticleEmitterShape.Box
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	sparks.Parent = zone
	tag(sparks, "SF_Particle")
	for _, side in { -0.3, 0.3 } do
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(150, 90, 230)
		glow.Brightness = 2
		glow.Range = 60
		local holder = zonePart("StormGlow", Vector3.one, frame * CFrame.new(side * width, 0, 0), zone)
		glow.Parent = holder
	end
	self:count("StormFront")
end

---------------------------------------------------------------------------
-- Laternental (Welt 10): Mechaniken (Logik: game/client/Hollow/*, HollowService; Werte
-- in Config.HollowMechanics, Tags in Config.LevelTags)
---------------------------------------------------------------------------
-- Die Assets kommen aus assets/blender/build_hollow_levels.py (Präfix Hollow) und
-- build_hollow_characters.py. Fehlt eines in ServerStorage.StarfallAssets, baut der Kit einen
-- groben Platzhalter mit derselben Kollision – die Bauskripte brechen nie ab.

local HOLLOW = {
	Orange = Color3.fromRGB(255, 150, 50),
	Violet = Color3.fromRGB(170, 110, 255),
	Wood = Color3.fromRGB(110, 74, 52),
	Wax = Color3.fromRGB(240, 226, 196),
	Glass = Color3.fromRGB(214, 206, 255),
	Flame = Color3.fromRGB(255, 196, 100),
	Stone = Color3.fromRGB(104, 94, 140),
}
-- Größen der Mechanik-Bausteine (Lauffläche X × Z, Dicke)
local GLASS_SIZE = {
	S = Vector3.new(6, 0.8, 6),
	M = Vector3.new(8.2, 0.8, 5.6),
	L = Vector3.new(5.2, 0.8, 16),
}
local BELL_BLOCK = Vector3.new(6, 2, 6)
local CANDLE_RADIUS, CANDLE_HEIGHT = 3, 7
local ROLL_RADIUS = 2.5
local PAD_RADIUS = 4.4

-- für den Streckenbau (track.luau rechnet Abstände über PLATFORMS)
PLATFORMS.HollowGhostGlassS = PLATFORMS.HollowGhostGlassS or { Size = GLASS_SIZE.S }
PLATFORMS.HollowGhostGlassM = PLATFORMS.HollowGhostGlassM or { Size = GLASS_SIZE.M }
PLATFORMS.HollowGhostGlassL = PLATFORMS.HollowGhostGlassL or { Size = GLASS_SIZE.L }
PLATFORMS.HollowBellBlockOrange = PLATFORMS.HollowBellBlockOrange or { Size = BELL_BLOCK }
PLATFORMS.HollowBellBlockViolet = PLATFORMS.HollowBellBlockViolet or { Size = BELL_BLOCK }
PLATFORMS.HollowMeltCandle = PLATFORMS.HollowMeltCandle
	or { Radius = CANDLE_RADIUS, Thickness = CANDLE_HEIGHT }
PLATFORMS.HollowBroomPad = PLATFORMS.HollowBroomPad or { Radius = PAD_RADIUS, Thickness = 1.2 }

-- Gibt es das Asset? (Bauskripte wählen damit zwischen neuem Set und Ersatz)
function Kit:has(name: string): boolean
	return self.templates[name] ~= nil
end

-- Das erste vorhandene Asset aus der Liste (nil = keins)
function Kit:pick(names: { string }): string?
	for _, name in names do
		if self.templates[name] then
			return name
		end
	end
	return nil
end

-- Wie pick, aber nur Plattformen mit eingetragener Kollision (PLATFORMS)
function Kit:pickPlatform(names: { string }): string?
	for _, name in names do
		if self.templates[name] and PLATFORMS[name] then
			return name
		end
	end
	return nil
end

-- Asset setzen oder, falls es fehlt, den Platzhalter build(model, frame) bauen lassen
function Kit:assetOr(
	name: string,
	cframe: CFrame,
	parent: Instance?,
	scale: number?,
	build: (Model, CFrame) -> ()
): Model
	if self.templates[name] then
		return self:asset(name, cframe, parent, scale)
	end
	local model = Instance.new("Model")
	model.Name = name
	build(model, cframe)
	model.WorldPivot = cframe
	model.Parent = parent or self.folders.Deco
	self:count("Placeholder")
	self.missing = self.missing or {}
	self.missing[name] = true
	return model
end

-- Ein sichtbares Teil eines Platzhalters
local function piece(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Shape = shape or Enum.PartType.Block
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- Vorlage im Level (z. B. der Kürbis einer Rutsche): unsichtbar, ihre Transparenz steht als
-- Attribut ShownTransparency daneben – der Client klont sie und blendet die Kopie ein
local function hideAsTemplate(model: Instance)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part:SetAttribute("ShownTransparency", part.Transparency)
			part.Transparency = 1
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		elseif part:IsA("Light") or part:IsA("ParticleEmitter") then
			(part :: any).Enabled = false
		end
	end
end

local function pointLight(
	parent: Instance,
	color: Color3,
	range: number,
	brightness: number,
	enabled: boolean?
)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Enabled = enabled ~= false
	light.Parent = parent
	return light
end

-- Weiche Kurve durch Punkte (wie HollowCore.smooth), alle step Studs ein Punkt
local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (p1 * 3 - p0 - p2 * 3 + p3) * t3)
		* 0.5
end

local function smoothPath(points: { Vector3 }, step: number): { Vector3 }
	if #points < 3 then
		return points
	end
	local samples = { points[1] }
	for index = 1, #points - 1 do
		local p0 = points[math.max(1, index - 1)]
		local p1, p2 = points[index], points[index + 1]
		local p3 = points[math.min(#points, index + 2)]
		local pieces = math.max(1, math.ceil((p2 - p1).Magnitude / step))
		for k = 1, pieces do
			table.insert(samples, catmull(p0, p1, p2, p3, k / pieces))
		end
	end
	return samples
end
Kit.smoothPath = smoothPath

local function setPoints(instance: Instance, points: { Vector3 })
	instance:SetAttribute("Points", #points)
	for index, point in points do
		instance:SetAttribute("P" .. index, point)
	end
end

-- 1. Laternenpfosten: ground = Fuß, die Laterne hängt zur Blickrichtung hin
function Kit:lanternPost(ground: Vector3, rotY: number?, duration: number?)
	local frame = CFrame.new(ground) * rot(rotY)
	local trigger = Instance.new("Part")
	trigger.Name = "LanternPost"
	trigger.Size = Vector3.new(5.5, 8, 5.5)
	trigger.CFrame = frame * CFrame.new(0, 4, 0)
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.CanTouch = false
	trigger.Transparency = 1
	trigger.Parent = self.folders.Gameplay
	local name = self:pick({ "HollowLanternPost", "HwLanternPost" }) or "HollowLanternPost"
	-- (HollowLanternPost hängt seine Laterne nach +Z, der Platzhalter nach -Z)
	local model = self:assetOr(
		name,
		if name == "HollowLanternPost" and self.templates[name] then frame * rot(180) else frame,
		trigger,
		nil,
		function(holder, at)
			piece(
				holder,
				"Post",
				Vector3.new(0.7, 7, 0.7),
				at * CFrame.new(0, 3.5, 0),
				HOLLOW.Wood,
				Enum.Material.Wood
			)
			piece(
				holder,
				"Arm",
				Vector3.new(0.5, 0.5, 2.6),
				at * CFrame.new(0, 6.8, -1.1),
				HOLLOW.Wood,
				Enum.Material.Wood
			)
			piece(
				holder,
				"Glow",
				Vector3.new(1.6, 1.4, 1.6),
				at * CFrame.new(0, 5.6, -2.2),
				HOLLOW.Orange,
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
		end
	)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	-- Licht in der Laterne (größtes leuchtendes Teil)
	local best: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
			if not best or part.Size.Magnitude > best.Size.Magnitude then
				best = part
			end
		end
	end
	if best then
		pointLight(best, HOLLOW.Orange, 16, 1.2)
	end
	-- Pfosten: man läuft nicht hindurch
	local s, cf = flatCylinder(ground + Vector3.new(0, 7, 0), 0.5, 7)
	self:collider(Enum.PartType.Cylinder, s, cf, trigger)
	-- kleine Kürbislaterne, die Pip trägt (eine Vorlage je Level genügt)
	if not self.pipLantern then
		self.pipLantern = true
		local lantern = Instance.new("Model")
		lantern.Name = "PipLantern"
		local small = self:pick({ "HollowRollPumpkin", "HwPumpkinS" })
		if small then
			local copy =
				self:asset(small, CFrame.identity, lantern, if small == "HwPumpkinS" then 0.5 else 0.22)
			for _, part in copy:GetDescendants() do
				if part:IsA("BasePart") then
					part.Parent = lantern
				end
			end
			copy:Destroy()
		else
			piece(
				lantern,
				"Shell",
				Vector3.one * 1,
				CFrame.identity,
				HOLLOW.Orange,
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			piece(
				lantern,
				"Stem",
				Vector3.new(0.18, 0.35, 0.18),
				CFrame.new(0, 0.55, 0),
				Color3.fromRGB(70, 110, 50)
			)
		end
		lantern:PivotTo(trigger.CFrame)
		hideAsTemplate(lantern)
		lantern.Parent = trigger
	end
	tag(trigger, "SF_LanternPost", if duration then { Duration = duration } else nil)
	self:count("LanternPost")
	return trigger
end

-- 1b. Geisterglas: position = Mitte der Lauffläche. Fest nur im eigenen Laternenlicht.
-- size: "S" | "M" | "L" (Assets HollowGhostGlassS/M/L) oder eigene Maße (Vector3, Platzhalter)
function Kit:ghostGlass(size: any, position: Vector3, rotY: number?, parent: Instance?): Part
	local custom = typeof(size) == "Vector3"
	local dims: Vector3 = if custom then size else (GLASS_SIZE[size] or GLASS_SIZE.M)
	local frame = CFrame.new(position) * rot(rotY)
	local collider = self:collider(
		Enum.PartType.Block,
		dims,
		frame * CFrame.new(0, -dims.Y / 2, 0),
		parent or self.folders.Gameplay
	)
	collider.Name = "GhostGlass"
	-- nicht fest, bis das Licht einer Laterne darauf fällt (der Client schaltet um)
	collider.CanCollide = false
	local visual = self:assetOr(
		if custom then "SF_GhostGlassPiece" else "HollowGhostGlass" .. size,
		frame,
		nil,
		nil,
		function(holder, at)
			local slab = piece(
				holder,
				"HlGhostGlass",
				dims - Vector3.new(0.1, 0.1, 0.1),
				at * CFrame.new(0, -dims.Y / 2, 0),
				HOLLOW.Glass,
				Enum.Material.Glass
			)
			slab.Transparency = 0.45
			for _, side in { -1, 1 } do
				local vein = piece(
					holder,
					"HlGhostVein",
					Vector3.new(0.18, 0.12, dims.Z * 0.85),
					at * CFrame.new(side * dims.X * 0.3, 0.02, 0) * CFrame.Angles(0, side * 0.12, 0),
					Color3.fromRGB(190, 170, 255),
					Enum.Material.Neon
				)
				vein.Transparency = 0.35
			end
		end
	)
	attachVisual(visual, collider, false)
	pointLight(collider, Color3.fromRGB(255, 214, 160), 12, 0.9, false)
	tag(collider, "SF_GhostGlass")
	self:count("GhostGlass")
	return collider
end

-- 2. Spukglocke: ground = Fuß des Glockengestells; group = Glocken-Gruppe (Standard "Main"),
-- start = Phase, mit der die Gruppe beginnt
function Kit:spookBell(ground: Vector3, rotY: number?, group: string?, start: string?)
	local frame = CFrame.new(ground) * rot(rotY)
	local holder = Instance.new("Model")
	holder.Name = "SpookBell"
	local model = self:assetOr("HollowBell", frame, holder, nil, function(bell, at)
		for _, side in { -1, 1 } do
			piece(
				bell,
				"Post",
				Vector3.new(0.6, 8, 0.6),
				at * CFrame.new(side * 2.6, 4, 0),
				HOLLOW.Wood,
				Enum.Material.Wood
			)
		end
		piece(
			bell,
			"Beam",
			Vector3.new(6, 0.7, 0.7),
			at * CFrame.new(0, 8.2, 0),
			HOLLOW.Wood,
			Enum.Material.Wood
		)
		piece(
			bell,
			"BellBody",
			Vector3.new(2.6, 3, 2.6),
			at * CFrame.new(0, 6.2, 0),
			Color3.fromRGB(196, 150, 70),
			Enum.Material.Metal
		)
		piece(
			bell,
			"Button",
			Vector3.new(2.4, 0.4, 2.4),
			at * CFrame.new(0, 0.2, 0),
			HOLLOW.Orange,
			Enum.Material.Neon
		)
	end)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	-- Pfosten links und rechts fest
	for _, side in { -1, 1 } do
		local s, cf = flatCylinder((frame * CFrame.new(side * 2.6, 8, 0)).Position, 0.45, 8)
		self:collider(Enum.PartType.Cylinder, s, cf, holder)
	end
	-- Kugel um den Glockenkörper: hineinspringen, berühren oder darunter stampfen läutet
	local trigger = Instance.new("Part")
	trigger.Name = "BellTrigger"
	trigger.Shape = Enum.PartType.Ball
	trigger.Size = Vector3.one * 4.8
	trigger.CFrame = frame * CFrame.new(0, 5.6, 0)
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.CanTouch = false
	trigger.Transparency = 1
	trigger.Parent = holder
	tag(trigger, "SF_SpookBell", { Group = group, Start = start })
	holder.Parent = self.folders.Gameplay
	self:count("SpookBell")
end

-- 2b. Glockenblock: position = Mitte der Oberkante; fest nur in seiner Phase
function Kit:bellBlock(
	position: Vector3,
	phase: "Orange" | "Violet",
	group: string?,
	rotY: number?,
	parent: Instance?
): Part
	local frame = CFrame.new(position) * rot(rotY)
	local collider = self:collider(
		Enum.PartType.Block,
		BELL_BLOCK,
		frame * CFrame.new(0, -BELL_BLOCK.Y / 2, 0),
		parent or self.folders.Gameplay
	)
	collider.Name = "BellBlock" .. phase
	local color = HOLLOW[phase] or HOLLOW.Orange
	local visual = self:assetOr("HollowBellBlock" .. phase, frame, nil, nil, function(block, at)
		piece(
			block,
			"Body",
			BELL_BLOCK - Vector3.new(0.2, 0.2, 0.2),
			at * CFrame.new(0, -1, 0),
			color:Lerp(Color3.new(0, 0, 0), 0.25)
		)
		local inset = piece(
			block,
			"Glow",
			Vector3.new(3.4, 0.12, 3.4),
			at * CFrame.new(0, 0.02, 0),
			color,
			Enum.Material.Neon
		)
		inset.Transparency = 0.15
	end)
	attachVisual(visual, collider, false)
	pointLight(collider, color, 10, 0.7)
	tag(collider, "SF_BellBlock", { Phase = phase, Group = group })
	self:floatGlow(collider, 3)
	self:count("BellBlock")
	return collider
end

-- 3. Schmelzkerze: top = Mitte der Oberkante (sinkt um bis zu MaxSink)
function Kit:meltCandle(top: Vector3, rotY: number?, maxSink: number?, support: boolean?): Model
	local frame = CFrame.new(top) * rot(rotY)
	local holder = Instance.new("Model")
	holder.Name = "MeltCandle"
	local s, cf = flatCylinder(top, CANDLE_RADIUS, CANDLE_HEIGHT)
	local collider = self:collider(Enum.PartType.Cylinder, s, cf, holder)
	holder.PrimaryPart = collider
	local visual = self:assetOr("HollowMeltCandle", frame, holder, nil, function(candle, at)
		piece(
			candle,
			"Wax",
			Vector3.new(CANDLE_HEIGHT, CANDLE_RADIUS * 2, CANDLE_RADIUS * 2),
			at * CFrame.new(0, -CANDLE_HEIGHT / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			HOLLOW.Wax,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		piece(
			candle,
			"Wick",
			Vector3.new(0.2, 0.7, 0.2),
			at * CFrame.new(2.1, 0.35, 0),
			Color3.fromRGB(40, 30, 30)
		)
		piece(
			candle,
			"Flame",
			Vector3.new(0.7, 1.2, 0.7),
			at * CFrame.new(2.1, 1.1, 0),
			HOLLOW.Flame,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
	end)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Parent = holder
		end
	end
	visual:Destroy()
	local flame = holder:FindFirstChild("HlMeltFlame") or holder:FindFirstChild("Flame")
	if not flame then
		for _, part in holder:GetChildren() do
			if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
				flame = part
			end
		end
	end
	if flame then
		pointLight(flame, HOLLOW.Flame, 14, 1.1)
	end
	-- Wachstropfen am Rand (der Client schaltet sie ein, solange sie sinkt)
	local rim = Instance.new("Attachment")
	rim.Name = "DripRim"
	rim.WorldPosition = top - Vector3.new(0, 0.3, 0)
	rim.Parent = collider
	local drips = Instance.new("ParticleEmitter")
	drips.Name = "Drips"
	drips.Color = ColorSequence.new(HOLLOW.Wax)
	drips.LightInfluence = 1
	drips.Size = NumberSequence.new(0.35, 0.15)
	drips.Lifetime = NumberRange.new(0.7, 1.2)
	drips.Speed = NumberRange.new(0.5, 1.5)
	drips.Acceleration = Vector3.new(0, -18, 0)
	drips.Shape = Enum.ParticleEmitterShape.Cylinder
	drips.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	drips.Rate = 10
	drips.Enabled = false
	drips.Parent = rim
	holder.WorldPivot = frame
	tag(holder, "SF_MeltCandle", if maxSink then { MaxSink = maxSink } else nil)
	holder.Parent = self.folders.Gameplay
	if support ~= false then
		-- der Wachssockel darunter bleibt stehen (die Kerze sinkt in ihn hinein)
		self:support(top - Vector3.new(0, CANDLE_HEIGHT + 5.5, 0), CANDLE_RADIUS * 0.75)
	end
	self:count("MeltCandle")
	return holder
end

-- Kürbis-Vorlage (Mitte = Pivot) für Rutschen und den Boss
function Kit:pumpkinTemplate(name: string, parent: Instance): Model
	local template = Instance.new("Model")
	template.Name = name
	local center = piece(template, "Center", Vector3.one * 0.4, CFrame.identity, HOLLOW.Orange)
	center.Transparency = 1
	template.PrimaryPart = center
	local asset = self:pick({ "HollowRollPumpkin", "HwPumpkinM" })
	if asset == "HollowRollPumpkin" then
		local copy = self:asset(asset, CFrame.identity, template)
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				part.Parent = template
			end
		end
		copy:Destroy()
	elseif asset then
		-- Deko-Kürbis (Ursprung unten): liegend und mittig, etwa 5 groß
		local copy = self:asset(
			asset,
			CFrame.new(0, -ROLL_RADIUS, 0) * CFrame.Angles(0, 0, math.rad(90)),
			template,
			1.5
		)
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				part.Parent = template
			end
		end
		copy:Destroy()
	else
		piece(
			template,
			"Pumpkin",
			Vector3.one * ROLL_RADIUS * 2,
			CFrame.identity,
			HOLLOW.Orange,
			nil,
			Enum.PartType.Ball
		)
		piece(
			template,
			"Stem",
			Vector3.new(1.4, 0.5, 0.5),
			CFrame.new(ROLL_RADIUS + 0.2, 0, 0),
			Color3.fromRGB(80, 110, 50)
		)
	end
	template.WorldPivot = CFrame.identity
	hideAsTemplate(template)
	template.Parent = parent
	return template
end

-- 4. Rollkürbis-Rutsche: lane = Bodenpunkte der Bahn (vom Rutschen-Mund bis zum Ende).
-- options: Interval, Speed, Phase (0 .. Interval)
function Kit:pumpkinRoller(lane: { Vector3 }, options: { [string]: any }?): Model
	local o = options or {}
	local holder = Instance.new("Model")
	holder.Name = "PumpkinRoller"
	local points = {}
	for _, point in lane do
		table.insert(points, point + Vector3.new(0, ROLL_RADIUS, 0))
	end
	setPoints(holder, points)
	holder:SetAttribute("Interval", o.Interval)
	holder:SetAttribute("Speed", o.Speed)
	holder:SetAttribute("Phase", o.Phase)
	-- Rutsche hinter dem ersten Punkt, Mund zur Bahn
	local first, second = lane[1], lane[2] or (lane[1] + Vector3.new(0, 0, -1))
	local direction = Vector3.new(second.X - first.X, 0, second.Z - first.Z)
	direction = if direction.Magnitude > 0.01 then direction.Unit else Vector3.new(0, 0, -1)
	local mouth = CFrame.lookAt(first - direction * 3, first - direction * 3 + direction)
	if self.templates.HollowPumpkinChute then
		-- Asset: Mund zeigt nach +Z, Kürbis startet bei (0, 5.5, -1.2) und kommt bei (0, 3.2, 4.6)
		-- heraus – den Weg durch die Rutsche vor die Bahn setzen
		mouth = CFrame.lookAt(first - direction * 4.6, first - direction * 4.6 + direction)
		local inside = (mouth * CFrame.new(0, 5.5, 1.2)).Position
		local exit = (mouth * CFrame.new(0, math.max(3.2, ROLL_RADIUS), -4.6)).Position
		table.insert(points, 1, exit)
		table.insert(points, 1, inside)
		setPoints(holder, points)
	end
	local chute = self:assetOr("HollowPumpkinChute", mouth * rot(180), holder, nil, function(model, at)
		piece(
			model,
			"Back",
			Vector3.new(6, 6, 1),
			at * CFrame.new(0, 3, -2.5),
			HOLLOW.Wood,
			Enum.Material.Wood
		)
		for _, side in { -1, 1 } do
			piece(
				model,
				"Side",
				Vector3.new(0.8, 4, 5),
				at * CFrame.new(side * 3, 2, 0),
				HOLLOW.Wood,
				Enum.Material.Wood
			)
		end
		piece(
			model,
			"Pile",
			Vector3.new(4.5, 3, 3),
			at * CFrame.new(0, 4.5, -2.2),
			HOLLOW.Orange,
			nil,
			Enum.PartType.Ball
		)
	end)
	for _, part in chute:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanQuery = false
			part.CanTouch = false
			part.CanCollide = false
		end
	end
	-- die Rutsche selbst ist fest (man klettert nicht hinein)
	self:collider(Enum.PartType.Block, Vector3.new(6.4, 6, 4), mouth * CFrame.new(0, 3, 1.4), holder)
	self:pumpkinTemplate("Template", holder)
	holder.WorldPivot = mouth
	tag(holder, "SF_PumpkinRoller")
	holder.Parent = self.folders.Shadows
	self:count("PumpkinRoller")
	return holder
end

-- 5. Schüchterling: ground = Boden unter seinem Platz (er schwebt darüber)
function Kit:shyGhost(ground: Vector3, rotY: number?, range: number?): Model
	-- (Ursprung des Shyling = Körpermitte, er ist ≈3.2 hoch: so schwebt er knapp über dem Boden)
	local frame = CFrame.new(ground + Vector3.new(0, 2.6, 0)) * rot(rotY)
	local model = self:assetOr("Shyling", frame, self.folders.Shadows, nil, function(ghost, at)
		local body = piece(
			ghost,
			"ShylingBody",
			Vector3.new(2.6, 3.2, 2.6),
			at,
			Color3.fromRGB(236, 232, 255),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		body.Transparency = 0.15
		for _, side in { -1, 1 } do
			piece(
				ghost,
				"Eye",
				Vector3.new(0.4, 0.6, 0.2),
				at * CFrame.new(side * 0.5, 0.5, -1.25),
				Color3.fromRGB(40, 30, 70),
				Enum.Material.SmoothPlastic
			)
		end
		piece(
			ghost,
			"ShylingHands",
			Vector3.new(2.2, 0.6, 0.6),
			at * CFrame.new(0, -0.5, -0.9),
			Color3.fromRGB(236, 232, 255),
			Enum.Material.SmoothPlastic
		)
	end)
	model.WorldPivot = frame
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	if not model:GetAttribute("Cover") and not self.templates.Shyling then
		-- Hände vors Gesicht (Platzhalter: vor die Augen)
		model:SetAttribute("Cover", Vector3.new(0, 0.5, -1.4))
	end
	local glow = model:FindFirstChildWhichIsA("BasePart", true)
	if glow then
		pointLight(glow, Color3.fromRGB(200, 190, 255), 10, 0.6)
	end
	tag(model, "SF_ShyGhost", if range then { Range = range } else nil)
	self:count("ShyGhost")
	return model
end

-- 6. Besenflug, Startplatz: top = Mitte der Lauffläche; dort steht ein Besen am Gestell
function Kit:broomStart(top: Vector3, rotY: number?, railId: string)
	local frame = CFrame.new(top) * rot(rotY)
	local pad = self:assetOr("HollowBroomPad", frame, self.folders.Ground, nil, function(model, at)
		piece(
			model,
			"Pad",
			Vector3.new(1.2, PAD_RADIUS * 2, PAD_RADIUS * 2),
			at * CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			HOLLOW.Wood,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		piece(
			model,
			"Rune",
			Vector3.new(0.1, 5, 5),
			at * CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)),
			HOLLOW.Violet,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
	end)
	pad.Name = "BroomPad"
	self:platformCollider("HollowBroomPad", frame, 1)
	self:support(top - Vector3.new(0, 1.2, 0), 2.6)
	local zone = Instance.new("Part")
	zone.Name = "BroomStart"
	zone.Size = Vector3.new(6, 7, 6)
	zone.CFrame = frame * CFrame.new(0, 3.5, 0)
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.Parent = self.folders.Gameplay
	-- der Besen lehnt aufrecht vorn auf dem Platz (zugleich die Vorlage für den Flug); das
	-- Asset HollowBroomPad hat sein eigenes Gestell (hinter dem Platz, -Z) – dann ist der
	-- Besen hier nur unsichtbare Vorlage
	local padAsset = self.templates.HollowBroomPad ~= nil
	local broomFrame = frame * CFrame.new(0, 3.2, -2.6) * CFrame.Angles(math.rad(75), 0, 0)
	local broom = self:assetOr("GrusellaBroom", broomFrame, zone, nil, function(model, at)
		piece(
			model,
			"Stick",
			Vector3.new(0.35, 0.35, 6.2),
			at,
			Color3.fromRGB(120, 78, 44),
			Enum.Material.Wood
		)
		piece(
			model,
			"Straw",
			Vector3.new(1.1, 1.1, 1.8),
			at * CFrame.new(0, 0, 3.6),
			Color3.fromRGB(220, 170, 80),
			Enum.Material.Fabric
		)
	end)
	broom.Name = "Broom"
	if not broom.PrimaryPart then
		broom.PrimaryPart = broom:FindFirstChildWhichIsA("BasePart", true)
	end
	for _, part in broom:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	if padAsset then
		hideAsTemplate(broom)
	end
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = AssetIds.Images.fx_sparkle or ""
	sparkle.Color = ColorSequence.new(HOLLOW.Violet, HOLLOW.Orange)
	sparkle.LightEmission = 1
	sparkle.LightInfluence = 0
	sparkle.Size = NumberSequence.new(0.5, 0)
	sparkle.Lifetime = NumberRange.new(0.8, 1.4)
	sparkle.Speed = NumberRange.new(0.5, 2)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Rate = 10
	sparkle.Parent = zone
	tag(sparkle, "SF_Particle")
	pointLight(zone, HOLLOW.Violet, 14, 1)
	tag(zone, "SF_BroomStart", { Rail = railId })
	self:count("BroomStart")
end

-- 6b. Besenschiene: points = Mittellinie des Flugs (weich geglättet), finish = Landeplatz
-- (Mitte der Lauffläche, dort steht ein Platz wie am Start). options: Speed, Tube
function Kit:broomRail(railId: string, points: { Vector3 }, finish: Vector3, options: { [string]: any }?)
	local o = options or {}
	local holder = Instance.new("Model")
	holder.Name = "BroomRail_" .. railId
	setPoints(holder, points)
	holder:SetAttribute("RailId", railId)
	holder:SetAttribute("Finish", finish)
	holder:SetAttribute("Speed", o.Speed)
	holder:SetAttribute("Tube", o.Tube)
	-- Wegweiser: kleine Irrlichter alle 26 Studs entlang der Schiene
	local smooth = smoothPath(points, 3)
	local travelled, nextAt = 0, 12
	for index = 2, #smooth do
		travelled += (smooth[index] - smooth[index - 1]).Magnitude
		if travelled >= nextAt then
			nextAt = travelled + 26
			local mote = piece(
				holder,
				"Guide",
				Vector3.one * 0.7,
				CFrame.new(smooth[index] + Vector3.new(0, 4.5, 0)),
				Color3.fromRGB(200, 160, 255),
				Enum.Material.Neon,
				Enum.PartType.Ball
			)
			mote.Transparency = 0.25
		end
	end
	tag(holder, "SF_BroomRail")
	holder.Parent = self.folders.Gameplay
	-- Landeplatz
	local frame = CFrame.new(finish)
	self:assetOr("HollowBroomPad", frame, self.folders.Ground, nil, function(model, at)
		piece(
			model,
			"Pad",
			Vector3.new(1.2, PAD_RADIUS * 2, PAD_RADIUS * 2),
			at * CFrame.new(0, -0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			HOLLOW.Wood,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end)
	self:platformCollider("HollowBroomPad", frame, 1)
	self:support(finish - Vector3.new(0, 1.2, 0), 2.6)
	self:count("BroomRail")
	return holder
end

-- 7. Fledermausschwarm: path = Punkte (hin und zurück) oder options.Center + Radius (Kreis).
-- options: Mode ("Path" | "Circle"), Speed, Phase (0..1), Count, Spread, Radius, Center
function Kit:batSwarm(path: { Vector3 }?, options: { [string]: any }?): Model
	local o = options or {}
	local holder = Instance.new("Model")
	holder.Name = "BatSwarm"
	local mode = o.Mode or (if path and #path >= 2 then "Path" else "Circle")
	holder:SetAttribute("Mode", mode)
	if path then
		setPoints(holder, path)
	end
	local center: Vector3 = o.Center or (path and path[1]) or Vector3.zero
	holder:SetAttribute("Center", center)
	holder:SetAttribute("Radius", o.Radius)
	holder:SetAttribute("Speed", o.Speed)
	holder:SetAttribute("Phase", o.Phase)
	holder:SetAttribute("Spread", o.Spread)
	local start = if mode == "Circle" then center + Vector3.new(o.Radius or 12, 0, 0) else center
	for index = 1, o.Count or 7 do
		local frame =
			CFrame.new(start + Vector3.new(math.cos(index) * 2, math.sin(index * 2), math.sin(index) * 2))
		local bat = self:assetOr("HollowBat", frame, holder, nil, function(model, at)
			piece(
				model,
				"HollowBatBody",
				Vector3.new(0.9, 0.9, 1.1),
				at,
				Color3.fromRGB(40, 28, 64),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
			for _, side in { -1, 1 } do
				local wing = piece(
					model,
					if side < 0 then "HollowBatWingL" else "HollowBatWingR",
					Vector3.new(1.4, 0.1, 0.8),
					at * CFrame.new(side * 1.05, 0.1, 0),
					Color3.fromRGB(70, 46, 110)
				)
				wing:SetAttribute("Hinge", Vector3.new(side * 0.35, 0.1, 0))
			end
			for _, side in { -1, 1 } do
				piece(
					model,
					"Eye",
					Vector3.new(0.15, 0.15, 0.1),
					at * CFrame.new(side * 0.2, 0.15, -0.5),
					Color3.fromRGB(255, 200, 90),
					Enum.Material.Neon
				)
			end
		end)
		bat.Name = "Bat" .. index
		for _, part in bat:GetDescendants() do
			if part:IsA("BasePart") then
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
			end
		end
	end
	holder.WorldPivot = CFrame.new(center)
	tag(holder, "SF_BatSwarm")
	holder.Parent = self.folders.Shadows
	self:count("BatSwarm")
	return holder
end

-- 8. Hexenkessel: ground = Boden unter dem Kessel; der Aufwind hebt bis height darüber
function Kit:cauldron(ground: Vector3, height: number, speed: number?)
	local frame = CFrame.new(ground)
	local name = self:pick({ "HollowCauldron", "HwCauldron" }) or "HollowCauldron"
	local model = self:assetOr(name, frame, self.folders.Gameplay, nil, function(pot, at)
		piece(
			pot,
			"Pot",
			Vector3.new(3, 4.8, 4.8),
			at * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(36, 30, 52),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		piece(
			pot,
			"Brew",
			Vector3.new(0.3, 4.2, 4.2),
			at * CFrame.new(0, 2.9, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(140, 255, 90),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
	end)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	-- der Kessel selbst ist fest (man steht auf dem Sud und wird gehoben)
	-- HollowCauldron: Sud bei 4.26 (Rand 2.41, bis 4.82); HwCauldron und Platzhalter bei 3
	local brew = if name == "HollowCauldron" and self.templates[name] then 4.26 else 3
	local s, cf = flatCylinder(ground + Vector3.new(0, brew, 0), 2.3, brew)
	self:collider(Enum.PartType.Cylinder, s, cf)
	local zone = Instance.new("Part")
	zone.Name = "Cauldron"
	zone.Size = Vector3.new(6.5, height, 6.5)
	zone.CFrame = CFrame.new(ground + Vector3.new(0, brew + height / 2, 0))
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.Parent = self.folders.Gameplay
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = AssetIds.Images.fx_glow or ""
	bubbles.Color = ColorSequence.new(Color3.fromRGB(150, 255, 110), Color3.fromRGB(190, 140, 255))
	bubbles.LightEmission = 1
	bubbles.LightInfluence = 0
	bubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.15, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	bubbles.Shape = Enum.ParticleEmitterShape.Box
	bubbles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.Speed = NumberRange.new(8, 16)
	bubbles.Lifetime = NumberRange.new(1.2, 2.2)
	bubbles.Rate = 30
	bubbles.SpreadAngle = Vector2.new(8, 8)
	bubbles.Parent = zone
	tag(bubbles, "SF_Particle")
	pointLight(zone, Color3.fromRGB(150, 255, 110), 14, 1)
	-- Aufwind wie der Pollenstrom (ObstacleController), dazu Kessel-Optik/-Klang
	tag(zone, "SF_Updraft", { Speed = speed or 30 })
	tag(zone, "SF_Cauldron")
	self:count("Cauldron")
end

---------------------------------------------------------------------------
-- Boss-Arena Kürbert (Config.Boss.Kuerbert): Burgdach, Steinring über Geisterglas,
-- Laternenpfosten, Glockentreppen, Fackeln
---------------------------------------------------------------------------

-- Stein-Ring aus Keilen (Kollision + Optik, falls es das Asset nicht gibt).
-- Liefert die Kollisionsteile.
function Kit:stoneRing(
	center: Vector3,
	inner: number,
	outer: number,
	thickness: number,
	parent: Instance,
	visible: boolean
)
	local pieces = math.max(8, math.floor(outer * 0.9))
	local middle = (inner + outer) / 2
	local width = 2 * math.pi * outer / pieces + 0.6
	local list = {}
	for index = 1, pieces do
		local angle = index / pieces * math.pi * 2
		local frame = CFrame.new(center) * CFrame.Angles(0, angle, 0) * CFrame.new(0, -thickness / 2, -middle)
		local part =
			self:collider(Enum.PartType.Block, Vector3.new(width, thickness, outer - inner), frame, parent)
		if visible then
			part.Transparency = 0
			part.Material = Enum.Material.Slate
			part.Color = HOLLOW.Stone:Lerp(Color3.fromRGB(70, 60, 100), (index % 3) * 0.2)
		end
		table.insert(list, part)
	end
	return list
end

-- center = Mitte des Bodens, rotY = Blickrichtung "Norden" (dort steht Kürbert in Phase 1;
-- man kommt also am besten von Süden, aus Richtung rotY + 180)
function Kit:hollowBossArena(center: Vector3, rotY: number?)
	local Boss = require(ReplicatedStorage.Shared.Config.Boss:Clone()).Kuerbert
	local layout = Boss.Layout
	local tags = Boss.Tags
	local gameplay = self.folders.Gameplay
	local group = Boss.BellGroup
	local frame0 = CFrame.new(center) * rot(rotY)
	local yaw0 = rotY or 0
	local function place(offset: Vector3): Vector3
		return frame0:PointToWorldSpace(offset)
	end

	local anchor = Instance.new("Part")
	anchor.Name = "BossAnchor"
	anchor.Size = Vector3.one
	anchor.CFrame = frame0
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = gameplay
	tag(anchor, tags.Anchor, { BossId = "Kuerbert" })
	-- Kürbis-Vorlage für die rollenden Kürbisse des Bosses
	self:pumpkinTemplate("RollTemplate", anchor)

	-- Boden: Mitte und Rand bleiben, der Ring dazwischen bricht in Phase 3 weg
	local split = self:has("HollowArenaCore") and self:has("HollowArenaRing") and self:has("HollowArenaRim")
	local core = self:collider(
		Enum.PartType.Cylinder,
		Vector3.new(6, layout.InnerRadius * 2, layout.InnerRadius * 2),
		CFrame.new(center - Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		self.folders.Ground
	)
	core.Name = "ArenaCore"
	self:stoneRing(center, layout.RingRadius, layout.FloorRadius, 6, self.folders.Ground, not split)
	local ring = Instance.new("Model")
	ring.Name = "ArenaRing"
	self:stoneRing(center, layout.InnerRadius, layout.RingRadius, 2, ring, not split)
	if split then
		self:asset("HollowArenaCore", frame0, self.folders.Ground)
		self:asset("HollowArenaRing", frame0, ring)
		-- (die Lücke in den Zinnen liegt beim Asset im Norden: gedreht zeigt sie zum Eingang im Süden)
		self:asset("HollowArenaRim", frame0 * rot(180), self.folders.Ground)
	else
		core.Transparency = 0
		core.Material = Enum.Material.Slate
		core.Color = HOLLOW.Stone
	end
	-- Zinnen am Rand halten im Kampf auf dem Dach (sichtbar nur ohne Asset); im Süden der Eingang
	for index = 1, 24 do
		local angle = index / 24 * math.pi * 2
		if math.abs(angle - math.pi) > 0.3 then
			local frame = frame0
				* CFrame.Angles(0, angle, 0)
				* CFrame.new(0, 1.6, -(layout.FloorRadius + 1.2))
			local merlon = self:collider(Enum.PartType.Block, Vector3.new(4.6, 3.2, 2.4), frame)
			if not split then
				merlon.Transparency = 0
				merlon.Size = Vector3.new(4.5, 3 + (index % 2) * 1.5, 2.4)
				merlon.Material = Enum.Material.Slate
				merlon.Color = HOLLOW.Stone:Lerp(Color3.new(0, 0, 0), 0.15)
			end
		end
	end
	ring.Parent = gameplay
	tag(ring, tags.Ring)
	-- der Burgturm darunter (steht auf dem Grund)
	self:support(center - Vector3.new(0, 6, 0), layout.FloorRadius * 0.55, "SupportColumn")

	-- Geisterglas unter dem Ring (knapp tiefer: bis Phase 3 liegt der Stein darüber)
	local glassFolder = Instance.new("Folder")
	glassFolder.Name = "ArenaGlass"
	glassFolder.Parent = gameplay
	local pieces = 16
	local middle = (layout.InnerRadius + layout.RingRadius) / 2
	for index = 1, pieces do
		local angle = (index + 0.5) / pieces * 360
		local position = (CFrame.new(center) * CFrame.Angles(0, math.rad(angle), 0) * CFrame.new(
			0,
			-0.35,
			-middle
		)).Position
		local dims = Vector3.new(
			2 * math.pi * layout.RingRadius / pieces + 0.4,
			0.8,
			layout.RingRadius - layout.InnerRadius + 1
		)
		local pane = self:ghostGlass(dims, position, angle, glassFolder)
		tag(pane, tags.Glass)
	end

	-- Laternenpfosten am Rand
	for _, offset in layout.Posts do
		local flat = Vector3.new(offset.X, 0, offset.Z)
		-- die Laterne hängt zur Mitte hin
		self:lanternPost(place(offset), math.deg(math.atan2(flat.X, flat.Z)) + yaw0)
	end

	-- Glockentreppen West und Ost (Ost gespiegelt)
	local stairs = layout.Stairs
	for _, side in { 1, -1 } do
		local function at(offset: Vector3): Vector3
			return place(Vector3.new(offset.X * side, offset.Y, offset.Z))
		end
		self:spookBell(at(stairs.Bell) - Vector3.new(0, 3.5, 0), yaw0 + side * 90, group, "Orange")
		for _, block in stairs.Blocks do
			self:bellBlock(at(block.Position), block.Phase, group, yaw0)
		end
		self:block(
			Vector3.new(6, 1.4, 6),
			CFrame.new(at(stairs.Ledge) - Vector3.new(0, 0.7, 0)) * rot(yaw0),
			HOLLOW.Stone,
			Enum.Material.Slate
		)
		self:support(at(stairs.Ledge) - Vector3.new(0, 1.4, 0), 1.2, "SupportColumn")
		self:spookBell(at(stairs.LedgeBell) - Vector3.new(0, 3.5, 0), yaw0, group, "Orange")
		for _, block in stairs.Upper do
			self:bellBlock(at(block.Position), block.Phase, group, yaw0)
		end
		self:block(
			Vector3.new(6, 1.4, 6),
			CFrame.new(at(stairs.Perch) - Vector3.new(0, 0.7, 0)) * rot(yaw0),
			HOLLOW.Stone,
			Enum.Material.Slate
		)
		self:support(at(stairs.Perch) - Vector3.new(0, 1.4, 0), 1.2, "SupportColumn")
	end

	-- Fackeln (gehen in Phase 3 aus)
	local lampName = self:pick({ "HollowCastleTorch", "PumpkinLamp", "HwLanternPost" })
	for index, offset in layout.Torches do
		local torch: Model
		if lampName then
			torch = self:lamp(lampName, place(offset), index * 60, HOLLOW.Orange, 26, 1.4)
		else
			torch = self:assetOr("ArenaTorch", CFrame.new(place(offset)), nil, nil, function(model, at)
				piece(
					model,
					"Post",
					Vector3.new(0.8, 5, 0.8),
					at * CFrame.new(0, 2.5, 0),
					HOLLOW.Wood,
					Enum.Material.Wood
				)
				local flame = piece(
					model,
					"Flame",
					Vector3.new(1.2, 1.6, 1.2),
					at * CFrame.new(0, 5.6, 0),
					HOLLOW.Flame,
					Enum.Material.Neon,
					Enum.PartType.Ball
				)
				pointLight(flame, HOLLOW.Orange, 26, 1.4)
			end)
		end
		torch.Parent = gameplay
		tag(torch, tags.Torch)
	end
	self:count("BossArena")
end

---------------------------------------------------------------------------
-- Boss-Arena (Config.Boss): Boden, Bruchstücke, Sterne, Fackeln, Aufstieg
---------------------------------------------------------------------------

-- Baut die Arena von Umbra um center (Mitte des Bodens). Alle Maße kommen aus
-- Config.Boss.Umbra.Layout – der BossService findet die Teile über ihre Tags.
function Kit:bossArena(center: Vector3)
	local Boss = require(ReplicatedStorage.Shared.Config.Boss:Clone()).Umbra
	local layout = Boss.Layout
	local tags = Boss.Tags
	local gameplay = self.folders.Gameplay

	local anchor = Instance.new("Part")
	anchor.Name = "BossAnchor"
	anchor.Size = Vector3.one
	anchor.Position = center
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = gameplay
	tag(anchor, tags.Anchor)

	-- Boden (verschwindet in Phase 2)
	local floor = Instance.new("Model")
	floor.Name = "ArenaFloor"
	self:platformCollider("ArenaFloor", CFrame.new(center), 1, floor)
	local floorVisual = self:asset("ArenaFloor", CFrame.new(center), floor)
	floorVisual.Name = "Visual"
	floor.Parent = gameplay
	tag(floor, tags.Floor)

	-- Bruchstücke und Landeplätze (bis Phase 2 unsichtbar)
	local function shard(piece: string, offset: Vector3, scale: number, rotY: number)
		local model = Instance.new("Model")
		model.Name = "Shard" .. piece
		local frame = CFrame.new(center + offset) * rot(rotY)
		self:platformCollider("ArenaShard", frame, scale, model)
		self:asset("ArenaShard", frame, model, scale)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part:SetAttribute("ShownTransparency", part.Transparency)
			end
		end
		model.Parent = gameplay
		tag(model, tags.Shard, { Piece = piece })
	end
	shard("N", layout.Shards.N, 1, 0)
	shard("S", layout.Shards.S, 1, 180)
	shard("W", layout.Shards.W, 1, 90)
	shard("E", layout.Shards.E, 1, 270)
	shard("PerchN", layout.Perches.N, 0.7, 40)
	shard("PerchS", layout.Perches.S, 0.7, 220)

	-- Sternpunkte als Raute: Schild (drei davon), Pfeil nach Norden oder Süden, Brücken
	self:starPoint(center + layout.Stars.S1, "S1", "S2")
	self:starPoint(center + layout.Stars.S2, "S2", "S3")
	self:starPoint(center + layout.Stars.S3, "S3", "S1")
	self:starPoint(center + layout.Stars.S4, "S4")

	-- violette Fackeln (erlöschen in Phase 2)
	for index, offset in layout.Torches do
		local torch =
			self:lamp("VioletTorch", center + offset, index * 60, Color3.fromRGB(190, 120, 255), 34, 1.8)
		torch.Parent = gameplay
		tag(torch, tags.Torch)
	end

	-- Aufstieg für Phase 3 (der Server blendet ihn erst dann ein)
	local climb = Instance.new("Folder")
	climb.Name = "Climb"
	climb.Parent = gameplay
	tag(climb, tags.Climb)
	local saved = self.folders
	self.folders = { Ground = climb, Gameplay = climb, Deco = climb, Pickups = climb, Shadows = climb }
	for index, piece in layout.Climb do
		self:platform(piece.Asset, center + piece.Position, { RotY = (index % 2) * 180 })
		self:lamp(
			"ShadowBrazier",
			center + piece.Position + Vector3.new(piece.Size.X / 2 - 1, 0, 0),
			0,
			Color3.fromRGB(190, 120, 255),
			22,
			1.4
		)
	end
	for _, star in layout.ClimbStars do
		self:starPoint(center + star.Position, star.Id, star.HintTo)
	end
	self.folders = saved
	self:count("BossArena")
end

function Kit:finish(): string
	local levels = ServerStorage:FindFirstChild("Levels") or Instance.new("Folder")
	levels.Name = "Levels"
	levels.Parent = ServerStorage
	local old = levels:FindFirstChild(self.levelId)
	if old then
		old:Destroy()
	end
	self:buildSea()
	self.model.Parent = levels
	local parts = {}
	for kind, n in self.counts do
		table.insert(parts, `{kind}={n}`)
	end
	table.sort(parts)
	-- fehlende Assets (Platzhalter gebaut) am Ende nennen
	local missing = {}
	for name in self.missing or {} do
		if string.sub(name, 1, 3) ~= "SF_" then
			table.insert(missing, name)
		end
	end
	table.sort(missing)
	local note = if #missing > 0 then " | Platzhalter für: " .. table.concat(missing, ", ") else ""
	return `{self.levelId} gebaut: ` .. table.concat(parts, ", ") .. note
end

return Kit
