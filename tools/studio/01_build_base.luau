-- Starfall Lobby – Grundgerüst (wird per Studio-MCP in Edit-Mode ausgeführt).
-- Erzeugt workspace.Lobby.Base: begehbare Fläche, Plateau der Sternwarte mit Treppen,
-- unsichtbare Kollisionsteile der Gebäude, Spawn-Plaza, Bereichs-Anker, Kamerapfad und
-- Streaming-Fokus. Idempotent: ersetzt "Base" und "CameraPath".
--
-- Layout (Studs, Y oben, Inselmitte = Ursprung, Wiese = Y 0):
--   Ankunftsplatz vorne (+Z), davor die Marktgasse mit Kapsel-Maschine und Sternschmiede,
--   in der Mitte das Plateau (Y 6) mit der Sternwarte, außen herum der Ringweg und die
--   vier Bereiche. Dieselben Maße stehen in assets/blender/build_hub.py (Meshes) und
--   03_dress_lobby.luau (Einrichtung).
--
-- Die sichtbaren Meshes der Insel kollidieren nicht selbst: hier stehen einfache,
-- unsichtbare Teile, damit sich das Laufen vorhersehbar anfühlt.

local CollectionService = game:GetService("CollectionService")

local ISLAND_RADIUS = 118
local PLATEAU_RADIUS = 34
local PLATEAU_HEIGHT = 6
local STAIR_RUN = 12
-- Treppen aufs Plateau: Winkel ab +Z, Breite
local STAIRS = { { Angle = 0, Width = 14 }, { Angle = 140, Width = 9 }, { Angle = -140, Width = 9 } }
local SPAWN_DISTANCE = 94

-- Bereiche: Winkel ab +Z (Spawn-Richtung), Abstand zur Mitte
local AREAS = {
	{ Id = "Story", Angle = -68, Distance = 84 },
	{ Id = "Arena", Angle = 68, Distance = 84 },
	{ Id = "Trading", Angle = 140, Distance = 84 },
	{ Id = "Rift", Angle = -140, Distance = 84 },
}

local lobby = workspace:FindFirstChild("Lobby")
if not lobby then
	lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	lobby.Parent = workspace
end
for _, name in { "Base", "CameraPath" } do
	local old = lobby:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

local base = Instance.new("Folder")
base.Name = "Base"

local function part(props: { [string]: any }): BasePart
	local p = Instance.new(props.ClassName or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		if key ~= "ClassName" and key ~= "Parent" then
			(p :: any)[key] = value
		end
	end
	p.Parent = props.Parent or base
	return p
end

local function polar(angleDeg: number, distance: number, y: number?): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * distance, y or 0, math.cos(a) * distance)
end

-- Unsichtbares Kollisionsteil
local function blocker(
	name: string,
	size: Vector3,
	cframe: CFrame,
	parent: Instance,
	material: Enum.Material?
): BasePart
	return part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Transparency = 1,
		CanCollide = true,
		CanQuery = true,
		CanTouch = false,
		Material = material or Enum.Material.Slate,
		Parent = parent,
	})
end

-- Liegender Zylinder mit senkrechter Achse (Oberkante bei top)
local function drum(
	name: string,
	radius: number,
	height: number,
	center: Vector3,
	top: number,
	parent: Instance,
	material: Enum.Material?
)
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(center.X, top - height / 2, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 1,
		CanCollide = true,
		CanTouch = false,
		Material = material or Enum.Material.Slate,
		Parent = parent,
	})
end

-- Rampe von foot (unten) nach head (oben): die Oberseite geht durch beide Punkte
local function ramp(name: string, foot: Vector3, head: Vector3, width: number, parent: Instance)
	local length = (head - foot).Magnitude
	local frame = CFrame.lookAt((foot + head) / 2, head)
	return blocker(name, Vector3.new(width, 0.8, length + 0.4), frame * CFrame.new(0, -0.4, 0), parent)
end

-- Begehbare Wiese (unsichtbar, Gras-Fußschritte)
drum("WalkableFloor", ISLAND_RADIUS - 2, 4, Vector3.zero, 0, base, Enum.Material.Grass)

-- Unsichtbare Kante, damit man nicht versehentlich herunterläuft
local walls = Instance.new("Folder")
walls.Name = "EdgeGuard"
walls.Parent = base
for i = 0, 47 do
	local a = i * 7.5
	part({
		Name = "Guard",
		Size = Vector3.new(16, 9, 1),
		CFrame = CFrame.new(polar(a, ISLAND_RADIUS - 3.5, 4.5)) * CFrame.Angles(0, math.rad(a), 0),
		Transparency = 1,
		CanCollide = true,
		CanQuery = false,
		Parent = walls,
	})
end

-- Plateau der Sternwarte mit Treppen und Brüstung
local plateau = Instance.new("Folder")
plateau.Name = "Plateau"
plateau.Parent = base
drum("PlateauFloor", PLATEAU_RADIUS + 1.2, PLATEAU_HEIGHT, Vector3.zero, PLATEAU_HEIGHT, plateau)

local function onStair(angleDeg: number, margin: number): boolean
	for _, stair in STAIRS do
		local delta = (angleDeg - stair.Angle + 180) % 360 - 180
		if math.abs(math.rad(delta)) * PLATEAU_RADIUS < stair.Width / 2 + margin then
			return true
		end
	end
	return false
end

for _, stair in STAIRS do
	local out = polar(stair.Angle, 1)
	local side = Vector3.new(out.Z, 0, -out.X)
	ramp(
		"Stair",
		out * (PLATEAU_RADIUS + STAIR_RUN) + Vector3.new(0, 0.05, 0),
		out * (PLATEAU_RADIUS + 0.2) + Vector3.new(0, PLATEAU_HEIGHT + 0.05, 0),
		stair.Width + 0.4,
		plateau
	)
	-- Wangen der Treppe
	for _, sign in { -1, 1 } do
		local center = out * (PLATEAU_RADIUS + STAIR_RUN / 2 + 0.6) + side * sign * (stair.Width / 2 + 0.85)
		blocker(
			"StairCheek",
			Vector3.new(1.5, PLATEAU_HEIGHT + 3, STAIR_RUN + 2.4),
			CFrame.lookAt(
				center + Vector3.new(0, (PLATEAU_HEIGHT + 3) / 2, 0),
				center + Vector3.new(0, (PLATEAU_HEIGHT + 3) / 2, 0) + out
			),
			plateau
		)
	end
end
-- Brüstung rund ums Plateau (an den Treppen offen)
for i = 0, 71 do
	local a = i * 5
	if not onStair(a, 0.3) then
		part({
			Name = "Balustrade",
			Size = Vector3.new(3.4, 2.6, 0.9),
			CFrame = CFrame.new(polar(a, PLATEAU_RADIUS + 0.35, PLATEAU_HEIGHT + 1.3))
				* CFrame.Angles(0, math.rad(a), 0),
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			Parent = plateau,
		})
	end
end

-- Sternwarte (Maße wie in build_hub.py; Blender (x, y) = Studio (x, -z))
local observatory = Instance.new("Folder")
observatory.Name = "ObservatoryCollision"
observatory.Parent = base
local ground = PLATEAU_HEIGHT
drum("Plinth", 14.9, 2.4, Vector3.zero, ground + 2.4, observatory)
drum("Wall", 12.7, 13, Vector3.zero, ground + 15.2, observatory)
drum("Gallery", 15.4, 0.6, Vector3.zero, ground + 15.2, observatory, Enum.Material.WoodPlanks)
drum("Tower", 5.2, 23, Vector3.new(-16.2, 0, -2.5), ground + 23, observatory)
blocker("Workshop", Vector3.new(8.4, 7, 9.6), CFrame.new(14.6, ground + 3.5, -0.2), observatory)
blocker(
	"WorkshopStock",
	Vector3.new(2.6, 3.4, 5),
	CFrame.new(19.6, ground + 1.7, 1.2),
	observatory,
	Enum.Material.WoodPlanks
)
-- Vortreppe zur Tür mit Wangen
ramp("FrontSteps", Vector3.new(0, ground + 0.05, 20.4), Vector3.new(0, ground + 2.45, 14.7), 7.4, observatory)
for _, sign in { -1, 1 } do
	blocker("FrontCheek", Vector3.new(1.4, 2.6, 7.6), CFrame.new(sign * 4.5, ground + 1.3, 17.6), observatory)
end

-- Ankunftsplatz vorne
local plazaCenter = Vector3.new(0, 0, SPAWN_DISTANCE)
local plaza = Instance.new("Folder")
plaza.Name = "SpawnPlaza"
plaza.Parent = base
for i, offset in { Vector3.new(-4, 0, 1), Vector3.new(4, 0, 1), Vector3.new(0, 0, 5) } do
	local spawn = part({
		Name = "Spawn" .. i,
		Size = Vector3.new(4, 1, 4),
		CFrame = CFrame.lookAt(plazaCenter + offset + Vector3.new(0, 0.5, 0), Vector3.new(0, 0.5, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = plaza,
	})
	CollectionService:AddTag(spawn, "SF_Spawn")
end

-- Bereiche: Anker für Hinweis und Schild (die Plätze selbst sind Teil des Meshes "HubPaths")
local areas = Instance.new("Folder")
areas.Name = "Areas"
areas.Parent = base
for _, def in AREAS do
	local center = polar(def.Angle, def.Distance)

	local model = Instance.new("Model")
	model.Name = "Area_" .. def.Id
	model:SetAttribute("AreaId", def.Id)
	local facing = CFrame.lookAt(center, Vector3.new(0, 0, 0))
	local anchor = part({
		Name = "PromptAnchor",
		Size = Vector3.new(2, 2, 2),
		CFrame = facing * CFrame.new(0, 3, -4),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	model.PrimaryPart = anchor
	part({
		Name = "LabelAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = facing * CFrame.new(0, 26, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	model.Parent = areas
	CollectionService:AddTag(model, "SF_Area")
end

-- Streaming-Fokus für den Title Screen
part({
	Name = "LobbyFocus",
	Size = Vector3.new(1, 1, 1),
	CFrame = CFrame.new(0, 26, 0),
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
})

-- Kamerapfad (Title Screen): Punkte im Kreis, Blick zur Sternwarte
local cameraPath = Instance.new("Folder")
cameraPath.Name = "CameraPath"
local keys = {
	{ 0, 178, 72, 30 },
	{ 50, 150, 56, 26 },
	{ 110, 132, 44, 24 },
	{ 170, 168, 64, 30 },
	{ 230, 140, 48, 24 },
	{ 290, 152, 40, 22 },
}
for i, key in keys do
	local position = polar(key[1], key[2], key[3])
	local target = Vector3.new(0, key[4], 0)
	part({
		Name = tostring(i),
		Size = Vector3.new(1, 1, 2),
		CFrame = CFrame.lookAt(position, target),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = cameraPath,
	})
end
cameraPath.Parent = lobby

base.Parent = lobby

-- Alte Platzhalter aus dem Template entfernen
for _, name in { "Baseplate", "SpawnLocation" } do
	local inst = workspace:FindFirstChild(name)
	if inst then
		inst:Destroy()
	end
end

return "Base gebaut: " .. #base:GetDescendants() .. " Instanzen"
