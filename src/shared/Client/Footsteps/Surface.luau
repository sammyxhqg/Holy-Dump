--!strict
-- Untergrund unter einem Fuß -> Klangfamilie (Config.Footsteps).
--
-- Ein Strahl von knapp über dem Fuß nach unten (Figuren ausgenommen, Wasser zählt) findet den
-- Boden. Sichtbare Teile verraten ihre Familie über Name, MaterialVariant und Material.
-- In den Leveln steht man aber fast immer auf einem unsichtbaren Collider (Plastik), das
-- Mesh darüber ist nicht abfragbar (CanQuery aus). Dann wird das sichtbare Teil an dieser
-- Stelle gesucht: unter den Kindern des Colliders (an ihn geschweißte Meshes), im selben
-- Model (bewegliche Plattformen) oder im selben Ordner (Level-Grund) – dort über ein Raster,
-- das beim ersten Schritt einmal aufgebaut wird. Ergebnisse werden zwischengespeichert,
-- ein Schritt kostet danach einen Strahl und ein paar Tabellenzugriffe.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Footsteps = require(Shared.Config.Footsteps)

type Family = Footsteps.Family

local Surface = {}

local CELL = 16 -- Rastergröße (Studs) für große Ordner
local SMALL = 60 -- bis zu so vielen Teilen wird ein Behälter einfach durchsucht
local REBUILD = 10 -- frühestens nach so vielen Sekunden ein verändertes Raster neu aufbauen
-- Strahl beginnt so weit über der Sohle: der Fuß taucht beim Auftreten etwas ein, und in
-- flachem Wasser soll er über der Oberfläche starten (sonst trifft er nur den Grund darunter).
-- Höher liegt nichts Festes im Weg – da steckt die eigene Figur (ausgenommen).
local RAY_UP = 2.5
local RAY_LENGTH = 3.3 -- so weit unter die Sohle

-- Wörter, die nichts über den Untergrund sagen (Collider, Part …)
local GENERIC: { [string]: boolean } = {
	collider = true,
	part = true,
	block = true,
	union = true,
	mesh = true,
	model = true,
	hitbox = true,
	floor = true,
	base = true,
}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = false
local filterAt = -math.huge

-- Figuren aus dem Strahl nehmen (Spieler; Bots der Arena)
local function refreshFilter()
	local now = os.clock()
	if now - filterAt < 1 then
		return
	end
	filterAt = now
	local list: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(list, other.Character)
		end
	end
	local bots = workspace:FindFirstChild("ArenaBots")
	if bots then
		table.insert(list, bots)
	end
	params.FilterDescendantsInstances = list
end

---------------------------------------------------------------------------
-- Namen, Varianten, Material
---------------------------------------------------------------------------

local byName: { [string]: Family | false } = {}

-- "BzIceGlass" -> bz, ice, glass: das erste bekannte Wort entscheidet (false = keins)
local function familyOfName(name: string): Family?
	local cached = byName[name]
	if cached == false then
		return nil
	elseif cached then
		return cached
	end
	local found: Family? = nil
	local spaced = string.lower((string.gsub(name, "(%l)(%u)", "%1 %2")))
	for word in string.gmatch(spaced, "%a+") do
		if not GENERIC[word] then
			local family = Footsteps.Words[word]
			if family then
				found = family
				break
			end
		end
	end
	byName[name] = found or false
	return found
end

local function familyOfMaterial(part: BasePart): Family
	local variant = part.MaterialVariant
	if variant ~= "" then
		local family = Footsteps.MaterialVariants[variant]
		if family then
			return family
		end
	end
	return Footsteps.Materials[part.Material.Name] or "stone"
end

-- Attribut SF_Step am Teil oder am nächsten Model darüber
local function familyOfAttribute(part: Instance): Family?
	local value = part:GetAttribute("SF_Step")
	if value == nil then
		local model = part:FindFirstAncestorOfClass("Model")
		value = model and model:GetAttribute("SF_Step")
	end
	if type(value) == "string" and Footsteps.Families[value :: Family] then
		return value :: Family
	end
	return nil
end

local function familyOfVisible(part: BasePart): Family
	return familyOfName(part.Name) or familyOfMaterial(part)
end

local function invisible(part: BasePart): boolean
	return part.Transparency >= 0.95
end

---------------------------------------------------------------------------
-- Sichtbares Teil an einer Stelle finden
---------------------------------------------------------------------------

-- Halbe Ausdehnung eines (gedrehten) Teils entlang der Weltachsen
local function extents(part: BasePart): Vector3
	local cf = part.CFrame
	local size = part.Size
	local right, up, look = cf.RightVector, cf.UpVector, cf.LookVector
	return Vector3.new(
		math.abs(right.X) * size.X + math.abs(up.X) * size.Y + math.abs(look.X) * size.Z,
		math.abs(right.Y) * size.X + math.abs(up.Y) * size.Y + math.abs(look.Y) * size.Z,
		math.abs(right.Z) * size.X + math.abs(up.Z) * size.Y + math.abs(look.Z) * size.Z
	) / 2
end

-- Was oben aufliegt: Gras, Laub, Weg, Sand, Schnee, Holz, Stoff, Blüten, Wolken – oder ein
-- flaches Teil (Platte, Brett). Hohe Felsen und Stein darunter sind der Körper der Insel.
local LAYERS: { [string]: boolean } = {
	Grass = true,
	LeafyGrass = true,
	Sand = true,
	Ground = true,
	Mud = true,
	Snow = true,
	Wood = true,
	WoodPlanks = true,
	Fabric = true,
	Carpet = true,
	Sandstone = true, -- SF_Petal (Blüten, Pilzhüte)
	Glass = true,
	Water = true,
}
local LAYER_HEIGHT = 3 -- flacher als das (Studs) zählt auch als Auflage

-- Bestes sichtbares Teil unter dem Punkt: reicht bis an die Oberfläche heran und nicht weit
-- darüber. Auflagen schlagen Körper (Gras-Kappe statt Felsen darunter), sonst gewinnt das
-- Teil, dessen Oberkante am nächsten über dem Punkt liegt (Brett statt Zierleiste daneben).
-- Leuchtteile (Neon) nur, wenn sonst nichts da ist – sie sitzen meist als Schimmer am Rand.
local function visualAt(parts: { BasePart }, point: Vector3): BasePart?
	local best: BasePart? = nil
	local bestRank, bestTop = 0, math.huge
	local glow: BasePart? = nil
	for _, part in parts do
		if part.Parent == nil or invisible(part) then
			continue
		end
		local center = part.Position
		local half = extents(part)
		if math.abs(point.X - center.X) > half.X + 0.4 or math.abs(point.Z - center.Z) > half.Z + 0.4 then
			continue
		end
		local top = center.Y + half.Y - point.Y
		if top < -0.8 or top > 2 or center.Y - half.Y > point.Y + 0.3 then
			continue
		end
		if part.Material == Enum.Material.Neon then
			glow = glow or part
			continue
		end
		local rank = if LAYERS[part.Material.Name] or half.Y * 2 <= LAYER_HEIGHT then 2 else 1
		if rank > bestRank or (rank == bestRank and top < bestTop) then
			best, bestRank, bestTop = part, rank, top
		end
	end
	return best or glow
end

type Grid = {
	cells: { [number]: { BasePart } },
	wide: { BasePart }, -- zu groß fürs Raster: immer prüfen
	builtAt: number,
	dirty: boolean,
	connection: RBXScriptConnection?,
}

local grids: { [Instance]: Grid } = setmetatable({}, { __mode = "k" }) :: any
local smallLists: { [Instance]: { parts: { BasePart }, builtAt: number } } = setmetatable(
	{},
	{ __mode = "k" }
) :: any

local function cellKey(x: number, z: number): number
	return (x + 32768) * 65536 + (z + 32768)
end

local function buildGrid(container: Instance, grid: Grid)
	table.clear(grid.cells)
	table.clear(grid.wide)
	for _, part in container:GetDescendants() do
		if not part:IsA("BasePart") or invisible(part) then
			continue
		end
		local center = part.Position
		local half = extents(part)
		local x0, x1 = math.floor((center.X - half.X) / CELL), math.floor((center.X + half.X) / CELL)
		local z0, z1 = math.floor((center.Z - half.Z) / CELL), math.floor((center.Z + half.Z) / CELL)
		if (x1 - x0 + 1) * (z1 - z0 + 1) > 64 then
			table.insert(grid.wide, part)
			continue
		end
		for x = x0, x1 do
			for z = z0, z1 do
				local key = cellKey(x, z)
				local cell = grid.cells[key]
				if not cell then
					cell = {}
					grid.cells[key] = cell
				end
				table.insert(cell, part)
			end
		end
	end
	grid.builtAt = os.clock()
	grid.dirty = false
end

local function gridOf(container: Instance): Grid
	local grid = grids[container]
	if not grid then
		local created: Grid = { cells = {}, wide = {}, builtAt = 0, dirty = true, connection = nil }
		created.connection = container.DescendantAdded:Connect(function(descendant)
			if descendant:IsA("BasePart") then
				created.dirty = true
			end
		end)
		-- (der Ordner geht mit dem Level: Verbindung lösen, damit er freigegeben wird)
		container.Destroying:Once(function()
			if created.connection then
				created.connection:Disconnect()
			end
		end)
		grids[container] = created
		grid = created
	end
	if grid.dirty and (grid.builtAt == 0 or os.clock() - grid.builtAt > REBUILD) then
		buildGrid(container, grid)
	end
	return grid
end

local function searchGrid(container: Instance, point: Vector3): BasePart?
	local grid = gridOf(container)
	local cell = grid.cells[cellKey(math.floor(point.X / CELL), math.floor(point.Z / CELL))]
	local found = if cell then visualAt(cell, point) else nil
	return found or visualAt(grid.wide, point)
end

-- Kleiner Behälter (Model einer Plattform, Collider mit angeschweißten Meshes): alle Teile
local function smallParts(container: Instance): { BasePart }?
	local entry = smallLists[container]
	local now = os.clock()
	if entry and now - entry.builtAt < 5 then
		return entry.parts
	end
	local parts: { BasePart } = {}
	for _, descendant in container:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			if #parts > SMALL then
				smallLists[container] = nil
				return nil
			end
		end
	end
	smallLists[container] = { parts = parts, builtAt = now }
	return parts
end

-- Unsichtbarer Plastik-Collider: Familie des sichtbaren Teils an dieser Stelle
local function familyOfCollider(part: BasePart, point: Vector3): Family?
	-- 1. Meshes hängen direkt am Collider (an ihn geschweißt)
	if part:FindFirstChildWhichIsA("BasePart") then
		local parts = smallParts(part)
		local visual = parts and visualAt(parts, point)
		if visual then
			return familyOfVisible(visual)
		end
	end
	-- 2. Collider und Meshes in einem Model (bewegliche Plattform) bzw. 3. im Level-Ordner
	local container = part.Parent
	if container and container ~= workspace then
		local parts = if container:IsA("Model") then smallParts(container) else nil
		local visual = if parts then visualAt(parts, point) else searchGrid(container, point)
		-- 4. das Mesh liegt woanders im Level (Säulen und Türme: Collider im Grund, Mesh bei der Deko)
		local level = container.Parent
		if not visual and not parts and level and level ~= workspace and level ~= game then
			visual = searchGrid(level, point)
		end
		if visual then
			return familyOfVisible(visual)
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Öffentlich
---------------------------------------------------------------------------

-- Familie des getroffenen Teils an einem Punkt (auch für Tests ohne Strahl)
function Surface.familyOf(hit: Instance, material: Enum.Material, point: Vector3): Family
	if hit:IsA("Terrain") then
		return Footsteps.Materials[material.Name] or "stone"
	end
	if not hit:IsA("BasePart") then
		return Footsteps.Default
	end
	local part = hit :: BasePart
	local attribute = familyOfAttribute(part)
	if attribute then
		return attribute
	end
	if not invisible(part) then
		return familyOfVisible(part)
	end
	-- unsichtbar, aber mit gesetztem Material (Sternwarte): das zählt
	local plain = part.Material == Enum.Material.SmoothPlastic or part.Material == Enum.Material.Plastic
	if not plain or part.MaterialVariant ~= "" then
		return familyOfName(part.Name) or familyOfMaterial(part)
	end
	local named = familyOfName(part.Name)
	if named then
		return named
	end
	local visual = familyOfCollider(part, point)
	if visual then
		return visual
	end
	local model = part:FindFirstAncestorOfClass("Model")
	return (model and familyOfName(model.Name)) or Footsteps.Default
end

-- Boden unter einem Fuß: Familie und Trefferpunkt (nil = nichts darunter, z. B. Kante)
function Surface.under(position: Vector3): (Family?, Vector3?)
	refreshFilter()
	local result = workspace:Raycast(
		position + Vector3.new(0, RAY_UP, 0),
		Vector3.new(0, -(RAY_UP + RAY_LENGTH), 0),
		params
	)
	if not result then
		return nil, nil
	end
	return Surface.familyOf(result.Instance, result.Material, result.Position), result.Position
end

return Surface
