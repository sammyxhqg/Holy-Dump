-- Starfall – Mesh-Import über Studio (ohne Open-Cloud-Key).
-- Liest die JSON-Mesh-Daten (aus assets/blender/export_meshdata.py), baut daraus
-- EditableMeshes, lädt sie per AssetService:CreateAssetAsync als Mesh-Assets hoch
-- und legt fertige Vorlagen in ServerStorage.StarfallAssets ab.
--
-- Nutzung (Studio-MCP, Edit-Mode):
--   local Importer = require(<dieses Modul>)
--   Importer.import(require(<MeshData>.IslandMain))  --> { [Teilname] = assetId }

local AssetService = game:GetService("AssetService")
local ServerStorage = game:GetService("ServerStorage")

-- Aussehen pro Token: Farbe, Material, Transparenz
local PALETTE: { [string]: { any } } = {
	Grass = { "#5BD07A" },
	GrassDark = { "#2E9C6A" },
	Rock = { "#6153B0" },
	RockDark = { "#3E3283" },
	Stone = { "#CFC9F2" },
	Wall = { "#FFF3DD" },
	Dome = { "#4D6CFF" },
	DomeDark = { "#1D1A5C" },
	Brass = { "#FFC23D" },
	Wood = { "#B5703F" },
	Window = { "#B8691F", Enum.Material.Neon },
	Lens = { "#2A4E8C", Enum.Material.Glass, 0.1 },
	TubeWhite = { "#F4F2FF" },
	Leaf = { "#4CC96E" },
	LeafTeal = { "#2DBFA8" },
	Trunk = { "#8E5A36" },
	Petal = { "#EDB12E", Enum.Material.Neon },
	Glow = { "#F0A848", Enum.Material.Neon },
	Crystal = { "#3A9FCF", Enum.Material.Neon, 0.1 },
	CrystalPink = { "#C2508F", Enum.Material.Neon, 0.1 },
	MushroomCap = { "#FF5C8A" },
	MushroomStem = { "#FFF2DC" },
	Spots = { "#FFFFFF" },
	Star = { "#FFD23F" },
	PortalStory = { "#FFE07A" },
	PortalRift = { "#B48CFF", Enum.Material.Neon },
	PortalArena = { "#FF7A59" },
	PortalTrade = { "#6BF2B4" },
	Banner = { "#FF5A6E" },
	AwningA = { "#FF6FB5" },
	AwningB = { "#FFF8F0" },
	Metal = { "#8D88B8" },
}

-- Diese Assets sind reine Deko (keine Kollision, keine Schatten bei Kleinkram)
local NO_COLLISION_ASSETS = {
	IslandMain = true,
	IslandSmall = true,
	IslandTiny = true,
	TelescopeTurret = true,
	TelescopeTube = true,
	StarFlower = true,
	DecoStar = true,
	Bush = true,
	CrystalCluster = true,
	Mushroom = true,
	StarLamp = true,
	Paths = true,
}
local SMALL_ASSETS = { StarFlower = true, Mushroom = true, StarLamp = true, CrystalCluster = true, Paths = true }
-- Tokens, die nie kollidieren (Laub, Leuchtflächen, Stoff)
local NO_COLLISION_TOKENS = {
	Leaf = true,
	LeafTeal = true,
	Glow = true,
	Window = true,
	Lens = true,
	Banner = true,
	AwningA = true,
	AwningB = true,
	PortalRift = true,
	Petal = true,
	Spots = true,
}

local Importer = {}

local function buildMesh(part): EditableMesh
	local mesh = AssetService:CreateEditableMesh()
	local verts, normals, tris, colors = part.verts, part.normals, part.tris, part.colors
	local vertexIds = table.create(#verts // 3)
	local normalIds = table.create(#verts // 3)
	local colorIds = table.create(#verts // 3)
	for i = 1, #verts, 3 do
		table.insert(vertexIds, mesh:AddVertex(Vector3.new(verts[i], verts[i + 1], verts[i + 2])))
		table.insert(normalIds, mesh:AddNormal(Vector3.new(normals[i], normals[i + 1], normals[i + 2])))
		if colors then
			-- Gemalter Farbverlauf aus Blender (Vertex-Farben)
			table.insert(colorIds, mesh:AddColor(Color3.new(colors[i], colors[i + 1], colors[i + 2]), 1))
		end
	end
	for i = 1, #tris, 3 do
		local a, b, c = tris[i] + 1, tris[i + 1] + 1, tris[i + 2] + 1
		local face = mesh:AddTriangle(vertexIds[a], vertexIds[b], vertexIds[c])
		mesh:SetFaceNormals(face, { normalIds[a], normalIds[b], normalIds[c] })
		if colors then
			mesh:SetFaceColors(face, { colorIds[a], colorIds[b], colorIds[c] })
		end
	end
	return mesh
end

local function style(meshPart: MeshPart, assetName: string, token: string, painted: boolean)
	local look = PALETTE[token] or { "#FFFFFF" }
	-- Bemalte Meshes tragen ihre Farbe selbst; Weiß lässt die Vertex-Farben unverändert
	meshPart.Color = if painted then Color3.new(1, 1, 1) else Color3.fromHex(look[1])
	meshPart.Material = look[2] or Enum.Material.SmoothPlastic
	meshPart.Transparency = look[3] or 0
	meshPart.Anchored = true
	local collide = not NO_COLLISION_ASSETS[assetName] and not NO_COLLISION_TOKENS[token]
	meshPart.CanCollide = collide
	meshPart.CanTouch = false
	meshPart.CanQuery = collide
	meshPart.CastShadow = not SMALL_ASSETS[assetName] and meshPart.Material ~= Enum.Material.Neon
	meshPart.CollisionFidelity = Enum.CollisionFidelity.Hull
	meshPart.RenderFidelity = Enum.RenderFidelity.Automatic
	meshPart:SetAttribute("Token", token)
end

function Importer.import(data): { [string]: number }
	local library = ServerStorage:FindFirstChild("StarfallAssets")
	if not library then
		library = Instance.new("Folder")
		library.Name = "StarfallAssets"
		library.Parent = ServerStorage
	end
	local old = library:FindFirstChild(data.asset)
	if old then
		old:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = data.asset
	local ids = {}
	for _, part in data.parts do
		local mesh = buildMesh(part)
		local result, assetId = AssetService:CreateAssetAsync(mesh, Enum.AssetType.Mesh, {
			Name = "Starfall_" .. part.name,
			Description = "Starfall lobby asset",
		})
		assert(result == Enum.CreateAssetResult.Success, `Upload fehlgeschlagen für {part.name}: {result}`)
		local meshPart = AssetService:CreateMeshPartAsync(Content.fromAssetId(assetId))
		meshPart.Name = part.token
		meshPart.CFrame = CFrame.new(part.offset[1], part.offset[2], part.offset[3])
		style(meshPart, data.asset, part.token, part.colors ~= nil)
		meshPart.Parent = model
		mesh:Destroy()
		ids[part.name] = assetId
	end
	-- Pivot = Asset-Ursprung (Blender-Origin, unten Mitte bzw. Gelenkpunkt)
	model.WorldPivot = CFrame.new()
	model.Parent = library
	return ids
end

return Importer
