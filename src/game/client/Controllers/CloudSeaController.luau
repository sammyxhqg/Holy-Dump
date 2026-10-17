--!strict
-- Wolkenmeer unter dem Level. Statt hunderte Wolken fest ins Level zu bauen (die
-- irgendwo aufhören), entsteht das Meer hier beim Client rund um die Kamera:
--   * Wolken stehen auf einem Raster in der Welt. Jede Zelle hat – aus ihrer Nummer
--     berechnet – immer dieselbe Wolke; verlässt eine Zelle die Reichweite, wandert
--     ihr Teil in eine neu hinzugekommene. Das Meer ist dadurch endlos.
--   * mehrere Ringe (Config.CloudSea): nah kleine Wolken, in der Ferne große Bänke,
--     an den Übergängen weich überblendet. Hinter dem Dunst endet es unsichtbar.
--   * knapp unter den Kuppen liegt eine Dunstdecke in Wolkenfarbe: sie schließt jede
--     Lücke, man sieht nie auf einen Boden.
--   * alles driftet langsam mit dem Wind. Hunderte große Teile jeden Frame zu
--     bewegen kostet aber spürbar Bildrate (gemessen ein Viertel) – darum rücken pro
--     Frame nur die Wolken nah an der Kamera nach und reihum ein Bruchteil der
--     übrigen. In der Ferne fällt das Nachrücken in kleinen Schritten nicht auf.
-- Das Level meldet sein Meer über Attribute am Level-Model (Baukasten, Kit:buildSea):
--   Sea = "Clouds", SeaHeight, SeaColor, SeaBase
-- Die Teile sind undurchsichtig (billig zu zeichnen), stoßen nicht an und werfen
-- keinen Schatten. Bei "Niedrig" stehen sie still und die Zierschichten entfallen.

local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloudSea = require(Shared.Config.CloudSea)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)

local LevelReady = require(script.Parent.Parent.LevelReady)

type Cloud = {
	part: MeshPart,
	mesh: string,
	base: Vector3, -- Mitte, im mitdriftenden Raster der Schicht
	rotation: CFrame,
	phase: number,
	slot: number, -- in welchem Frame der Runde diese Wolke nachrückt
	transparency: number, -- zuletzt gesetzter Wert
}

type LayerState = {
	layer: CloudSea.Layer,
	cells: { [number]: Cloud | false }, -- false: Zelle bleibt leer
}

local CELL_UPDATE = 0.35 -- Sekunden zwischen zwei Durchläufen des Rasters
local KEY_RANGE = 32768

local CloudSeaController = {}

local camera = workspace.CurrentCamera
local folder: Folder? = nil
local templates: { [string]: MeshPart } = {}
local free: { [string]: { MeshPart } } = {}
local layers: { LayerState } = {}
local NO_LAYERS: { LayerState } = {}
local floor: { Part } = {}

local active = false
local seaHeight = 0
local seaColor = Color3.new(1, 1, 1)
local seaBase = Color3.new(0.8, 0.8, 0.9)
local nextCellUpdate = 0
local hidden = false
local clock = 0
local floorCenter: Vector3? = nil

local FADE_STEPS = 8 -- Überblenden in Stufen: jede Änderung kostet, also wenige
local MOVE_CLOSE = 130 -- näher an der Kamera rückt eine Wolke jeden Frame nach
local MOVE_STRIDE = 16 -- die übrigen reihum: jede nur in einem von so vielen Frames
local frame = 0
local FLOOR_SNAP = 256 -- die Dunstdecke rückt nur in großen Schritten nach

-- wiederverwendete Listen für BulkMoveTo
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function reduced(): boolean
	return GraphicsController.getPreset().WorldAnimation == "Reduced"
end

local function container(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_CloudSea"
	created.Parent = workspace
	folder = created
	return created
end

local function prepare(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
end

local function loadTemplates(): boolean
	if next(templates) then
		return true
	end
	for name, id in CloudSea.Meshes do
		local ok, result = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromAssetId(id), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = Enum.RenderFidelity.Performance,
			})
		end)
		if not ok then
			warn("[CloudSea] Wolken-Mesh", name, "nicht geladen:", result)
			table.clear(templates)
			return false
		end
		local part = result :: MeshPart
		part.Name = "Cloud" .. name
		prepare(part)
		templates[name] = part
		free[name] = {}
	end
	return true
end

local function acquire(mesh: string): MeshPart
	local list = free[mesh]
	local part = table.remove(list)
	if not part then
		part = templates[mesh]:Clone()
		part.Parent = container()
	end
	return part :: MeshPart
end

local function release(cloud: Cloud)
	cloud.part.Transparency = 1
	table.insert(free[cloud.mesh], cloud.part)
end

local function releaseAll()
	for _, state in layers do
		for key, cloud in state.cells do
			if cloud then
				release(cloud)
			end
			state.cells[key] = nil
		end
	end
end

local function drift(layer: CloudSea.Layer): Vector3
	if layer.Wind == 0 or reduced() then
		return Vector3.zero
	end
	return CloudSea.Wind * (layer.Wind * clock)
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Reichweite: nicht weiter als der Dunst (dahinter sähe man die Wolken ohnehin nicht)
local function reach(layer: CloudSea.Layer): number
	return math.min(layer.Outer, Lighting.FogEnd + CloudSea.FogMargin)
end

local function makeCloud(layer: CloudSea.Layer, i: number, j: number): Cloud | false
	local random = Random.new((i * 73856093 + j * 19349663 + layer.Seed * 83492791) % 2147483647)
	if random:NextNumber() > layer.Chance then
		return false
	end
	local mesh = layer.Meshes[random:NextInteger(1, #layer.Meshes)]
	local template = templates[mesh]
	local scale = random:NextNumber(layer.Scale.Min, layer.Scale.Max)
	local size =
		Vector3.new(template.Size.X * scale, template.Size.Y * scale * layer.Height, template.Size.Z * scale)
	local jitter = layer.Cell * 0.28
	local top = seaHeight + random:NextNumber(layer.Rise.Min, layer.Rise.Max)
	local shift = 0.5 + (layer.Shift or 0)
	local base = Vector3.new(
		(i + shift) * layer.Cell + random:NextNumber(-jitter, jitter),
		top - size.Y * 0.5,
		(j + shift) * layer.Cell + random:NextNumber(-jitter, jitter)
	)
	local part = acquire(mesh)
	part.Size = size
	part.Color = seaColor:Lerp(seaBase, random:NextNumber(0, 0.14))
	part.Transparency = 1
	local rotation = CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	part.CFrame = CFrame.new(base + drift(layer)) * rotation
	return {
		part = part,
		mesh = mesh,
		base = base,
		rotation = rotation,
		phase = random:NextNumber(0, math.pi * 2),
		slot = random:NextInteger(0, MOVE_STRIDE - 1),
		transparency = 1,
	}
end

-- Raster einer Schicht durchgehen: Zellen außer Reichweite freigeben, neue besetzen
local function updateCells(state: LayerState, focus: Vector3)
	local layer = state.layer
	local cells = state.cells
	if layer.Detail and reduced() then
		for key, cloud in cells do
			if cloud then
				release(cloud)
			end
			cells[key] = nil
		end
		return
	end
	local cell = layer.Cell
	local limit = reach(layer)
	local inner = layer.Inner - cell
	local offset = drift(layer)
	local cx, cz = focus.X - offset.X, focus.Z - offset.Z
	local shift = 0.5 + (layer.Shift or 0)
	local function inRange(i: number, j: number): boolean
		local dx, dz = (i + shift) * cell - cx, (j + shift) * cell - cz
		local distance = math.sqrt(dx * dx + dz * dz)
		return distance < limit + cell * 0.5 and distance > inner
	end
	-- erst freigeben, dann neu besetzen: die freien Teile wandern gleich weiter
	for key, cloud in cells do
		local i = math.floor(key / (KEY_RANGE * 2)) - KEY_RANGE
		local j = key % (KEY_RANGE * 2) - KEY_RANGE
		if not inRange(i, j) then
			if cloud then
				release(cloud)
			end
			cells[key] = nil
		end
	end
	local span = math.ceil((limit + cell) / cell)
	local ci, cj = math.floor(cx / cell), math.floor(cz / cell)
	for i = ci - span, ci + span do
		for j = cj - span, cj + span do
			local key = (i + KEY_RANGE) * (KEY_RANGE * 2) + (j + KEY_RANGE)
			if cells[key] == nil and inRange(i, j) then
				cells[key] = makeCloud(layer, i, j)
			end
		end
	end
end

local function buildFloor()
	if #floor > 0 then
		return
	end
	for _ = 1, 4 do
		local part = Instance.new("Part")
		part.Name = "SeaFloor"
		part.Size = Vector3.new(2048, 4, 2048)
		prepare(part)
		part.Parent = container()
		table.insert(floor, part)
	end
end

local FLOOR_OFFSETS = {
	Vector3.new(-1024, 0, -1024),
	Vector3.new(1024, 0, -1024),
	Vector3.new(-1024, 0, 1024),
	Vector3.new(1024, 0, 1024),
}

local function setHidden(value: boolean)
	if hidden == value then
		return
	end
	hidden = value
	for _, part in floor do
		part.Transparency = if value then 1 else 0
	end
	if value then
		for _, state in layers do
			for _, cloud in state.cells do
				if cloud then
					cloud.part.Transparency = 1
					cloud.transparency = 1
				end
			end
		end
	end
end

local function step(dt: number)
	if not active then
		return
	end
	clock += dt
	local focus = camera.CFrame.Position
	-- unter den Wolken (z. B. Kulisse einer Cutscene tief unten): nichts zeigen
	setHidden(focus.Y < seaHeight + 2)
	if hidden then
		return
	end
	local now = os.clock()
	if now >= nextCellUpdate then
		nextCellUpdate = now + CELL_UPDATE
		for _, state in layers do
			updateCells(state, focus)
		end
	end

	table.clear(moveParts)
	table.clear(moveFrames)
	frame += 1
	-- bei niedriger Bildrate doppelt so oft nachrücken, damit die Schritte klein bleiben
	local stride = if dt > 1 / 80 then MOVE_STRIDE / 2 else MOVE_STRIDE
	local turn = frame % stride
	local still = reduced()
	-- stehen die Wolken ("Niedrig"), bleibt nur das Überblenden – das reicht jedes dritte Bild
	for _, state in if still and frame % 3 ~= 0 then NO_LAYERS else layers do
		local layer = state.layer
		local offset = drift(layer)
		local drifting = layer.Wind ~= 0 and not still
		-- die schnellen Fetzen immer, das Meer nah an der Kamera immer, sonst reihum
		local always = layer.Wind > 1
		local limit = reach(layer)
		local cx, cz = focus.X - offset.X, focus.Z - offset.Z
		for _, cloud in state.cells do
			if not cloud then
				continue
			end
			local base = cloud.base
			local dx, dz = base.X - cx, base.Z - cz
			local distance = math.sqrt(dx * dx + dz * dz)
			local alpha = smooth((limit - distance) / layer.FadeOut)
			if layer.FadeIn > 0 then
				alpha *= smooth((distance - layer.Inner) / layer.FadeIn)
			end
			alpha = math.round(alpha * FADE_STEPS) / FADE_STEPS
			local transparency = 1 - alpha * (1 - layer.Transparency)
			if transparency ~= cloud.transparency then
				cloud.transparency = transparency
				cloud.part.Transparency = transparency
			end
			if drifting and (always or distance < MOVE_CLOSE or cloud.slot % stride == turn) then
				local bob = math.sin(clock * 0.35 + cloud.phase) * CloudSea.Bob
				table.insert(moveParts, cloud.part)
				table.insert(
					moveFrames,
					CFrame.new(base.X + offset.X, base.Y + bob, base.Z + offset.Z) * cloud.rotation
				)
			end
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	-- Dunstdecke: einfarbig und riesig, darum reicht es, sie selten nachzurücken
	local snapped = Vector3.new(
		math.round(focus.X / FLOOR_SNAP) * FLOOR_SNAP,
		seaHeight - CloudSea.FloorDepth - 2,
		math.round(focus.Z / FLOOR_SNAP) * FLOOR_SNAP
	)
	if snapped ~= floorCenter then
		floorCenter = snapped
		for index, part in floor do
			part.Position = snapped + FLOOR_OFFSETS[index]
		end
	end
end

local function configure(level: Model)
	releaseAll()
	local kind = level:GetAttribute("Sea")
	local height = level:GetAttribute("SeaHeight")
	if kind ~= "Clouds" or type(height) ~= "number" then
		active = false
		setHidden(true)
		return
	end
	if not loadTemplates() then
		active = false
		return
	end
	local color = level:GetAttribute("SeaColor")
	local base = level:GetAttribute("SeaBase")
	seaHeight = height
	seaColor = if typeof(color) == "Color3" then color else Color3.fromRGB(255, 240, 246)
	seaBase = if typeof(base) == "Color3" then base else seaColor:Lerp(Color3.new(0, 0, 0), 0.25)
	buildFloor()
	for _, part in floor do
		part.Color = seaColor:Lerp(seaBase, CloudSea.FloorShade)
	end
	hidden = true -- erzwingt das Einblenden im nächsten Schritt
	nextCellUpdate = 0
	floorCenter = nil
	active = true
end

function CloudSeaController.start()
	for _, layer in CloudSea.Layers do
		table.insert(layers, { layer = layer, cells = {} })
	end
	LevelReady.onReady(function(level)
		configure(level)
	end)
	-- nach der Spielkamera: die Wolken richten sich nach dem fertigen Bild
	RunService:BindToRenderStep("SF_CloudSea", Enum.RenderPriority.Camera.Value + 30, step)
end

return CloudSeaController
