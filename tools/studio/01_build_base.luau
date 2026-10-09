-- Starfall Lobby – Grundgerüst (wird per Studio-MCP in Edit-Mode ausgeführt).
-- Erzeugt workspace.Lobby mit begehbarer Fläche, Wegen, Spawn-Plaza,
-- Bereichs-Ankern, Kamerapfad und Streaming-Fokus. Idempotent: ersetzt "Base".
--
-- Layout (Studs, Y oben, Inselmitte = Ursprung, Grasoberfläche = Y 0):
--   Spawn-Plaza vorne (+Z), Sternwarte in der Mitte, vier Bereiche im Kreis.

local CollectionService = game:GetService("CollectionService")

local PATH_COLOR = Color3.fromHex("#F3D9A4")
local PATH_EDGE = Color3.fromHex("#E2B979")
local STONE = Color3.fromHex("#C9C3F0")
local GOLD = Color3.fromHex("#FFC23D")

local ISLAND_RADIUS = 70
local RING_RADIUS = 31

-- Bereiche: Winkel ab +Z (Spawn-Richtung), Abstand zur Mitte
local AREAS = {
	{ Id = "Story", Angle = -68, Distance = 47 },
	{ Id = "Arena", Angle = 68, Distance = 47 },
	{ Id = "Trading", Angle = 140, Distance = 46 },
	{ Id = "Rift", Angle = -140, Distance = 48 },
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

local function disc(radius: number, height: number, position: Vector3, color: Color3, parent: Instance, name: string?)
	return part({
		Name = name or "Disc",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		CanCollide = false,
		CastShadow = false,
		Parent = parent,
	})
end

local function polar(angleDeg: number, distance: number, y: number?): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * distance, y or 0, math.cos(a) * distance)
end

-- Begehbare Fläche (unsichtbar, Gras-Fußschritte)
part({
	Name = "WalkableFloor",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(4, ISLAND_RADIUS * 2 - 4, ISLAND_RADIUS * 2 - 4),
	CFrame = CFrame.new(0, -2, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Material = Enum.Material.Grass,
	Transparency = 1,
	CanCollide = true,
})

-- Unsichtbare Kante, damit man nicht versehentlich herunterläuft
local walls = Instance.new("Folder")
walls.Name = "EdgeGuard"
walls.Parent = base
for i = 0, 35 do
	local a = i * 10
	part({
		Name = "Guard",
		Size = Vector3.new(13, 8, 1),
		CFrame = CFrame.new(polar(a, ISLAND_RADIUS - 3, 4)) * CFrame.Angles(0, math.rad(a), 0),
		Transparency = 1,
		CanCollide = true,
		CanQuery = false,
		Parent = walls,
	})
end

-- Wege: überlappende flache Scheiben (weicher, verspielter Rand)
local paths = Instance.new("Folder")
paths.Name = "Paths"
paths.Parent = base

local function pathLine(from: Vector3, to: Vector3, width: number)
	local distance = (to - from).Magnitude
	local steps = math.max(1, math.floor(distance / (width * 0.42)))
	for i = 0, steps do
		local p = from:Lerp(to, i / steps)
		disc(width / 2 + 0.6, 0.2, Vector3.new(p.X, 0.04, p.Z), PATH_EDGE, paths, "PathEdge")
		disc(width / 2, 0.2, Vector3.new(p.X, 0.1, p.Z), PATH_COLOR, paths, "Path")
	end
end

-- Ring um die Sternwarte
local ringSteps = 44
for i = 0, ringSteps - 1 do
	local a = i * 360 / ringSteps
	local p = polar(a, RING_RADIUS)
	disc(4.4, 0.2, Vector3.new(p.X, 0.04, p.Z), PATH_EDGE, paths, "PathEdge")
	disc(3.8, 0.2, Vector3.new(p.X, 0.1, p.Z), PATH_COLOR, paths, "Path")
end

-- Spawn-Plaza vorne
local plazaCenter = Vector3.new(0, 0, 50)
local plaza = Instance.new("Folder")
plaza.Name = "SpawnPlaza"
plaza.Parent = base
disc(11.5, 0.3, plazaCenter + Vector3.new(0, 0.05, 0), PATH_EDGE, plaza, "PlazaEdge")
disc(10.5, 0.3, plazaCenter + Vector3.new(0, 0.12, 0), STONE, plaza, "Plaza")
disc(6.2, 0.3, plazaCenter + Vector3.new(0, 0.18, 0), GOLD, plaza, "PlazaRing")
disc(5.4, 0.3, plazaCenter + Vector3.new(0, 0.24, 0), STONE, plaza, "PlazaInner")
pathLine(plazaCenter + Vector3.new(0, 0, -10), polar(0, RING_RADIUS), 7)

for i, offset in { Vector3.new(-3, 0, 1), Vector3.new(3, 0, 1), Vector3.new(0, 0, 4) } do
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

-- Bereiche: Weg vom Ring + Plaza + Anker
local areas = Instance.new("Folder")
areas.Name = "Areas"
areas.Parent = base
for _, def in AREAS do
	local center = polar(def.Angle, def.Distance)
	pathLine(polar(def.Angle, RING_RADIUS + 3), polar(def.Angle, def.Distance - 9), 6.5)
	disc(10.5, 0.3, center + Vector3.new(0, 0.05, 0), PATH_EDGE, paths, "AreaPlazaEdge")
	disc(9.6, 0.3, center + Vector3.new(0, 0.12, 0), STONE, paths, "AreaPlaza")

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
	CFrame = CFrame.new(0, 20, 0),
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
})

-- Kamerapfad (Title Screen): Punkte im Kreis, Blick zur Sternwarte
local cameraPath = Instance.new("Folder")
cameraPath.Name = "CameraPath"
local keys = {
	{ 0, 120, 55, 30 },
	{ 50, 95, 42, 22 },
	{ 110, 85, 30, 20 },
	{ 170, 110, 48, 26 },
	{ 230, 90, 34, 18 },
	{ 290, 100, 26, 16 },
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
