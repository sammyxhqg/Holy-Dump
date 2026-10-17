--!strict
-- Ersatzfiguren für Cutscenes und Server-Momente: fehlt eine Figur in
-- ReplicatedStorage.Characters (noch nicht gebaut oder nicht importiert), baut der Client eine
-- einfache Fassung aus Teilen und legt sie dort lokal ab – Shared.Client.Actor findet sie dann
-- wie jede andere Figur. So läuft eine Szene auch ohne fertiges Modell durch, statt dass die
-- Hauptfigur fehlt. Die Ersatzfiguren folgen den Konventionen der echten (Maßstab 1, Ursprung
-- am Boden, Blick -Z, Gruppen per Attribut "RigPart" wie in Config.ActorRigs).
--
--   StandIns.ensure(name)   Figur bereitstellen (true = es gibt sie jetzt)
--
-- Bekannt: Grusella (kleine Hexe, ~6.5 Studs mit Hut, Beutel mit Attachment "Bag"),
-- Kuerbert (Kürbis-Vogelscheuche, ~22 Studs).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StandIns = {}

local V = Vector3.new
local rgb = Color3.fromRGB

type Builder = (model: Model, root: Part) -> ()

local function piece(
	model: Model,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	group: string?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if group then
		part:SetAttribute("RigPart", group)
	end
	part.Parent = model
	return part
end

local function wedge(
	model: Model,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	group: string?
): WedgePart
	local part = Instance.new("WedgePart")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	if group then
		part:SetAttribute("RigPart", group)
	end
	part.Parent = model
	return part
end

-- Gesichtsplatte wie im Bauskript (tools/studio/05_build_characters.luau)
local function face(model: Model, size: number, cframe: CFrame, group: string?)
	local plate =
		piece(model, "Face", Enum.PartType.Block, V(size, size, 0.05), cframe, rgb(0, 0, 0), nil, group)
	plate.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FaceGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(256, 256)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Parent = plate
	local image = Instance.new("ImageLabel")
	image.Name = "Image"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Parent = gui
end

local CF = CFrame.new
local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local BUILDERS: { [string]: Builder } = {}

-- Grusella: kleine Hexe mit riesigem krummem Hut, geflicktem violettem Umhang, Besen und
-- Laternenbeutel. Freundlich-schräg, nicht gruselig.
BUILDERS.Grusella = function(model, root)
	local base = root.CFrame
	local cape = rgb(112, 64, 170)
	local patch = rgb(255, 150, 60)
	local dark = rgb(46, 30, 70)
	local skin = rgb(206, 236, 190)
	local hair = rgb(255, 120, 60)
	-- Stiefel und Kleid
	for _, side in { -1, 1 } do
		piece(
			model,
			"Boot",
			Enum.PartType.Block,
			V(0.42, 0.45, 0.7),
			base * CF(side * 0.32, 0.22, -0.1),
			dark
		)
	end
	piece(model, "Dress", Enum.PartType.Block, V(1.3, 1.6, 0.95), base * CF(0, 1.25, 0), cape)
	wedge(model, "Skirt", V(1.5, 0.8, 0.6), base * CF(0, 0.8, -0.65) * turn(0, 180, 0), cape)
	wedge(model, "Cape", V(1.6, 2.2, 0.5), base * CF(0, 1.4, 0.6), rgb(90, 48, 140))
	piece(
		model,
		"Patch",
		Enum.PartType.Block,
		V(0.4, 0.4, 0.06),
		base * CF(0.3, 1.0, -0.49) * turn(0, 0, 12),
		patch
	)
	piece(model, "Belt", Enum.PartType.Block, V(1.34, 0.18, 1.0), base * CF(0, 1.6, 0), patch)
	-- Kopf mit Haaren, Hut und Gesicht
	piece(model, "HeadBall", Enum.PartType.Ball, V(1.3, 1.3, 1.3), base * CF(0, 2.7, 0), skin, nil, "Head")
	for index, x in { -0.55, 0.55, -0.35, 0.4 } do
		piece(
			model,
			"Hair",
			Enum.PartType.Block,
			V(0.25, 0.8, 0.25),
			base * CF(x, 2.45, 0.15 + index * 0.05) * turn(0, 0, x * 30),
			hair,
			nil,
			"Head"
		)
	end
	local brim = base * CF(0, 3.25, 0)
	piece(
		model,
		"HatBrim",
		Enum.PartType.Cylinder,
		V(0.16, 3.2, 3.2),
		brim * turn(0, 0, 90),
		dark,
		nil,
		"Head"
	)
	local cone = brim
	for index, radius in { 1.25, 0.95, 0.7, 0.45, 0.25 } do
		cone = cone * CF(0, 0.55, 0) * turn(index * 3, 0, -index * 4)
		piece(
			model,
			"HatCone",
			Enum.PartType.Cylinder,
			V(0.6, radius * 2, radius * 2),
			cone * turn(0, 0, 90),
			dark,
			nil,
			"Head"
		)
	end
	piece(
		model,
		"HatBand",
		Enum.PartType.Cylinder,
		V(0.22, 2.58, 2.58),
		brim * CF(0, 0.2, 0) * turn(0, 0, 90),
		patch,
		nil,
		"Head"
	)
	piece(
		model,
		"HatStar",
		Enum.PartType.Ball,
		V(0.3, 0.3, 0.3),
		cone * CF(0, 0.4, 0),
		rgb(255, 214, 110),
		Enum.Material.Neon,
		"Head"
	)
	face(model, 1.05, base * CF(0, 2.7, -0.66), "Head")
	-- Arme: links der Beutel, rechts der Besen
	piece(
		model,
		"ArmL",
		Enum.PartType.Block,
		V(0.3, 1.0, 0.3),
		base * CF(0.75, 1.75, -0.1) * turn(0, 0, 18),
		cape,
		nil,
		"HandL"
	)
	piece(
		model,
		"HandL",
		Enum.PartType.Ball,
		V(0.32, 0.32, 0.32),
		base * CF(0.92, 1.25, -0.15),
		skin,
		nil,
		"HandL"
	)
	piece(
		model,
		"ArmR",
		Enum.PartType.Block,
		V(0.3, 1.0, 0.3),
		base * CF(-0.75, 1.75, -0.1) * turn(0, 0, -18),
		cape,
		nil,
		"HandR"
	)
	piece(
		model,
		"HandR",
		Enum.PartType.Ball,
		V(0.32, 0.32, 0.32),
		base * CF(-0.92, 1.25, -0.15),
		skin,
		nil,
		"HandR"
	)
	local stick = base * CF(-1.0, 1.6, -0.2)
	piece(
		model,
		"BroomStick",
		Enum.PartType.Cylinder,
		V(3.6, 0.16, 0.16),
		stick * turn(0, 0, 90),
		rgb(120, 78, 44),
		nil,
		"Broom"
	)
	for index = 0, 4 do
		wedge(
			model,
			"Bristle",
			V(0.24, 0.9, 0.3),
			stick * CF(0, -2.05, 0) * turn(0, index * 72, 180),
			rgb(214, 160, 70),
			"Broom"
		)
	end
	local bag = piece(
		model,
		"BagSack",
		Enum.PartType.Ball,
		V(0.9, 1.0, 0.9),
		base * CF(1.0, 0.95, 0.1),
		rgb(150, 90, 70),
		nil,
		"Bag"
	)
	piece(
		model,
		"BagGlow",
		Enum.PartType.Ball,
		V(0.5, 0.3, 0.5),
		base * CF(1.0, 1.42, 0.1),
		patch,
		Enum.Material.Neon,
		"Bag"
	)
	local mouth = Instance.new("Attachment")
	mouth.Name = "Bag"
	mouth.Position = V(0, 0.5, 0)
	mouth.Parent = bag
	local light = Instance.new("PointLight")
	light.Color = patch
	light.Brightness = 1.2
	light.Range = 10
	light.Parent = bag
	model:SetAttribute("FaceSet", "face_grusella_")
	model:SetAttribute("Expression", "smug")
end

-- Kürbert: Wächter aus Heu, Ranken und einem großen geschnitzten Kürbiskopf; in der Brust
-- leuchten die gestohlenen Lichter (Core).
BUILDERS.Kuerbert = function(model, root)
	local base = root.CFrame
	local hay = rgb(222, 178, 92)
	local cloth = rgb(110, 70, 140)
	local vine = rgb(70, 130, 60)
	local pumpkin = rgb(255, 136, 40)
	local carved = rgb(255, 214, 110)
	for _, side in { -1, 1 } do
		local group = if side < 0 then "LegR" else "LegL"
		piece(
			model,
			"Leg",
			Enum.PartType.Block,
			V(1.8, 7, 1.8),
			base * CF(side * 1.8, 3.5, 0),
			hay,
			nil,
			group
		)
		piece(
			model,
			"Boot",
			Enum.PartType.Block,
			V(2.4, 1.2, 3),
			base * CF(side * 1.8, 0.6, -0.3),
			cloth,
			nil,
			group
		)
	end
	piece(model, "Body", Enum.PartType.Block, V(6.5, 6.5, 3.6), base * CF(0, 10, 0), cloth)
	piece(model, "Straw", Enum.PartType.Block, V(7, 1.2, 4), base * CF(0, 7, 0), hay)
	piece(
		model,
		"Core",
		Enum.PartType.Ball,
		V(2.4, 2.4, 2.4),
		base * CF(0, 10.5, -1.6),
		carved,
		Enum.Material.Neon,
		"Core"
	)
	for _, side in { -1, 1 } do
		local group = if side < 0 then "ArmR" else "ArmL"
		piece(
			model,
			"Arm",
			Enum.PartType.Block,
			V(1.6, 7, 1.6),
			base * CF(side * 4.6, 10, 0) * turn(0, 0, side * 14),
			hay,
			nil,
			group
		)
		piece(
			model,
			"Hand",
			Enum.PartType.Ball,
			V(2.2, 2.2, 2.2),
			base * CF(side * 5.6, 6.4, -0.3),
			hay,
			nil,
			group
		)
	end
	for index = 1, 4 do
		piece(
			model,
			"Vine",
			Enum.PartType.Block,
			V(0.4, 4, 0.4),
			base * CF(-2.5 + index * 1.2, 11, -1.85) * turn(0, 0, index * 20 - 50),
			vine
		)
	end
	local head = base * CF(0, 17, 0)
	piece(model, "HeadPumpkin", Enum.PartType.Ball, V(9, 7.4, 8), head, pumpkin, nil, "Head")
	for _, x in { -2, 2 } do
		wedge(model, "Eye", V(1.6, 1.6, 0.3), head * CF(x, 1, -3.85) * turn(0, 180, 0), carved, "Head").Material =
			Enum.Material.Neon
	end
	piece(
		model,
		"Mouth",
		Enum.PartType.Block,
		V(4.6, 0.9, 0.3),
		head * CF(0, -1.6, -3.8),
		carved,
		Enum.Material.Neon,
		"Head"
	)
	piece(
		model,
		"Lid",
		Enum.PartType.Cylinder,
		V(1.6, 1.4, 1.4),
		head * CF(0, 4.2, 0) * turn(0, 0, 80),
		vine,
		nil,
		"Lid"
	)
	local light = Instance.new("PointLight")
	light.Color = carved
	light.Brightness = 2
	light.Range = 26
	light.Parent = model:FindFirstChild("Core")
	model:SetAttribute("FaceSet", "face_kuerbert_")
	model:SetAttribute("Expression", "angry")
end

local function charactersFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild("Characters")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "Characters"
	created.Parent = ReplicatedStorage
	return created
end

function StandIns.ensure(name: string): boolean
	local folder = ReplicatedStorage:FindFirstChild("Characters")
	if folder and folder:FindFirstChild(name) then
		return true
	end
	local builder = BUILDERS[name]
	if not builder then
		return false
	end
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.4
	root.CFrame = CFrame.new()
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Transparency = 1
	root.Parent = model
	model.PrimaryPart = root
	local ok, err = pcall(builder, model, root)
	if not ok then
		warn(`[StandIns] {name}: {err}`)
		model:Destroy()
		return false
	end
	model:SetAttribute("StandIn", true)
	model.Parent = charactersFolder()
	return true
end

return StandIns
