-- Starfall – Mesh-Import über Studio (ohne Open-Cloud-Key).
-- Liest die JSON-Mesh-Daten (aus assets/blender/export_meshdata.py), baut daraus
-- EditableMeshes, lädt sie per AssetService:CreateAssetAsync als Mesh-Assets hoch
-- und legt fertige Vorlagen in ServerStorage.StarfallAssets ab.
--
-- Nutzung (Studio-MCP, Edit-Mode):
--   local Importer = require(<dieses Modul>)
--   Importer.import(<Mesh-Daten eines Assets>)  --> { [Teilname] = assetId }
--   Importer.import(data, knownIds)  -- knownIds: schon hochgeladene Teile wiederverwenden
--                                       (z. B. Lobby-Bäume im Gameplay-Place)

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
	-- Welt 1 – Glühwiesen
	MeadowGrass = { "#5FCB8C" },
	Stem = { "#4CAF74" },
	BloomPetal = { "#FF9CC6" },
	BloomCenter = { "#7E6026", Enum.Material.Neon },
	PetalPink = { "#FFB3D1" },
	LeafPad = { "#4FC58A" },
	Fluff = { "#F2EEFF" },
	GlowTip = { "#4FA87C", Enum.Material.Neon },
	Shard = { "#1F6E94", Enum.Material.Neon, 0.05 },
	Shadow = { "#3A2466" },
	ShadowDark = { "#1E1238" },
	ShadowEye = { "#8A3462", Enum.Material.Neon },
	ShadowCrystal = { "#5A3A9A" },
	PortalGlow = { "#6E5420", Enum.Material.Neon, 0.45 },
	-- Figuren
	PipBody = { "#FFCB45" },
	LumiBody = { "#FFD9EA" },
	LumiHalo = { "#8A7A40", Enum.Material.Neon },
	LumiRibbon = { "#7FCBF5" },
	StarKid = { "#FFFFFF" },
	NoxCloak = { "#3A2070" },
	NoxCape = { "#1E1040" },
	NoxLining = { "#C0326E" },
	NoxHood = { "#472885" },
	NoxVoid = { "#0B0616" },
	NoxRim = { "#E4B44C" },
	NoxBrooch = { "#E4B44C" },
	NoxHorn = { "#DCD0EE" },
	NoxSpike = { "#DCD0EE" },
	NoxHandL = { "#4B2D86" },
	NoxHandR = { "#4B2D86" },
	NoxGem = { "#8A3462", Enum.Material.Neon },
	PipHandL = { "#FFCB45" },
	PipHandR = { "#FFCB45" },
	LumiHandL = { "#FFD9EA" },
	LumiHandR = { "#FFD9EA" },
	UmbraShadow = { "#1A1034" },
	UmbraArmor = { "#36334F" },
	UmbraTrim = { "#A594D8" },
	UmbraCape = { "#2E1548" },
	UmbraHelm = { "#403D60" },
	UmbraVoid = { "#07050C" },
	UmbraCrest = { "#C0B2EA" },
	UmbraPlume = { "#5B2AB0", Enum.Material.Neon },
	UmbraHandL = { "#3A3760" },
	UmbraHandR = { "#3A3760" },
	UmbraSword = { "#8078B0" },
	UmbraLanternFrame = { "#A07A32" },
	UmbraLanternLight = { "#A8842E", Enum.Material.Neon },
	BlinkCrystal = { "#3E8FB0", Enum.Material.Glass, 0.25 },
	Rope = { "#8A6440" },
}

-- Welt-Assets kollidieren nie selbst: Level-Skripte setzen einfache, exakte
-- Kollisionsteile (Plattformen sollen sich vorhersehbar anfühlen).
local WORLD_ASSETS = {
	MeadowIsletS = true,
	MeadowIsletM = true,
	MeadowIsletL = true,
	BloomPlatform = true,
	LilyPad = true,
	PetalPlatform = true,
	BounceMushroom = true,
	Dandelion = true,
	CheckpointLantern = true,
	GoalGate = true,
	CometShard = true,
	StarPedestal = true,
	Stardust = true,
	ShadowCreature = true,
	ShadowSpitter = true,
	ShadowBarrier = true,
	GlowFlowerA = true,
	GlowFlowerB = true,
	GiantBloom = true,
	GlowGrass = true,
	SpinBloom = true,
	ThornSweeper = true,
	BlinkLeaf = true,
	PollenFlower = true,
	SwingPlatform = true,
	ThornBush = true,
	StoneArch = true,
	Pip = true,
	Lumi = true,
	StarKid = true,
	Nox = true,
	Umbra = true,
}

-- Diese Assets sind reine Deko (keine Kollision, keine Schatten bei Kleinkram)
local NO_COLLISION_ASSETS = {
	IslandSmall = true,
	IslandTiny = true,
	StarFlower = true,
	DecoStar = true,
	Bush = true,
	CrystalCluster = true,
	Mushroom = true,
	StarLamp = true,
}
local SMALL_ASSETS = { StarFlower = true, Mushroom = true, StarLamp = true, CrystalCluster = true }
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
	-- Äste in der Krone, Moospolster, Pilzlamellen (Lobby-Natur): nichts, woran man hängen bleiben soll
	LobbyBranch = true,
	LobbyMoss = true,
	LobbyGill = true,
}

-- Durchsicht für Glas-Tokens der Level-Sets, die keine eigene Transparenz mitbringen
local GLASS = {
	Default = 0.4,
	IsJarGlass = 0.65, -- Sternenstaub-Glas der Himmelsinsel: die Füllung muss gut zu sehen sein
	IsWaterGlass = 0.3,
	DnWaterGlass = 0.3,
	HsClearGlass = 0.7, -- Glashaus der Schwebenden Gärten: man soll hineinsehen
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

local function style(
	meshPart: MeshPart,
	assetName: string,
	token: string,
	painted: boolean,
	part: any,
	data: any
)
	local look = PALETTE[token] or { "#FFFFFF" }
	-- Bemalte Meshes tragen ihre Farbe selbst; Weiß lässt die Vertex-Farben unverändert
	meshPart.Color = if painted then Color3.new(1, 1, 1) else Color3.fromHex(look[1])
	meshPart.Material = look[2] or Enum.Material.SmoothPlastic
	meshPart.Transparency = look[3] or 0
	-- Level-Sets bringen ihr Aussehen in den Mesh-Daten mit (assets/blender/shapes.py)
	local own = part.look
	if own then
		if own.neon then
			meshPart.Material = Enum.Material.Neon
			meshPart.Color = Color3.fromHex(own.neon)
		elseif own.color then
			meshPart.Color = Color3.fromHex(own.color)
		end
		if own.transparency then
			meshPart.Transparency = own.transparency
		elseif own.material == "Glass" and string.sub(token, -5) == "Glass" then
			-- Glas-Token (Name endet auf "Glass") ohne eigene Angabe: durchscheinend
			-- (Wasser, Einmachglas, gläserne Stege)
			meshPart.Transparency = GLASS[token] or GLASS.Default
		end
		-- eigenes Material: MaterialVariant aus MaterialService (10_build_materials.luau).
		-- Fehlt die Variante, zeigt Roblox das Grundmaterial.
		if own.material then
			local ok, material = pcall(function()
				return (Enum.Material :: any)[own.material]
			end)
			if ok and material then
				meshPart.Material = material
				meshPart.MaterialVariant = own.variant or ""
			end
		end
	end
	meshPart.Anchored = true
	local collide = not NO_COLLISION_ASSETS[assetName]
		and not NO_COLLISION_TOKENS[token]
		and not WORLD_ASSETS[assetName]
		and data.collide ~= false
	meshPart.CanCollide = collide
	meshPart.CanTouch = false
	meshPart.CanQuery = collide
	meshPart.CastShadow = not SMALL_ASSETS[assetName] and meshPart.Material ~= Enum.Material.Neon
	meshPart.CollisionFidelity = Enum.CollisionFidelity.Hull
	meshPart.RenderFidelity = Enum.RenderFidelity.Automatic
	meshPart:SetAttribute("Token", token)
end

function Importer.import(data, knownIds: { [string]: number }?): { [string]: number }
	local library = ServerStorage:FindFirstChild("StarfallAssets")
	if not library then
		library = Instance.new("Folder")
		library.Name = "StarfallAssets"
		library.Parent = ServerStorage
	end
	-- alte Vorlagen gleichen Namens ersetzen, egal in welchem Ordner sie liegen. Nur Modelle:
	-- Mesh-Teile heißen wie ihr Token und damit manchmal genauso wie ein Asset ("Pebble").
	for _, item in library:GetDescendants() do
		if item.Name == data.asset and item:IsA("Model") then
			item:Destroy()
		end
	end
	-- Zielordner aus assets/catalog.json (kommt mit den Mesh-Daten), z. B.
	-- "World1/Level_1-3/Nature"
	local folder: Instance = library
	for segment in string.gmatch(data.path or "Unsorted", "[^/]+") do
		local nextFolder = folder:FindFirstChild(segment)
		if not nextFolder then
			nextFolder = Instance.new("Folder")
			nextFolder.Name = segment
			nextFolder.Parent = folder
		end
		folder = nextFolder
	end

	local model = Instance.new("Model")
	model.Name = data.asset
	local ids = {}
	for _, part in data.parts do
		local assetId = knownIds and knownIds[part.name]
		if not assetId then
			local mesh = buildMesh(part)
			local result, newId = AssetService:CreateAssetAsync(mesh, Enum.AssetType.Mesh, {
				Name = "Starfall_" .. part.name,
				Description = "Starfall asset",
			})
			mesh:Destroy()
			assert(
				result == Enum.CreateAssetResult.Success,
				`Upload fehlgeschlagen für {part.name}: {result}`
			)
			assetId = newId
		end
		local meshPart = AssetService:CreateMeshPartAsync(Content.fromAssetId(assetId))
		meshPart.Name = part.token
		meshPart.CFrame = CFrame.new(part.offset[1], part.offset[2], part.offset[3])
		style(meshPart, data.asset, part.token, part.colors ~= nil, part, data)
		meshPart.Parent = model
		ids[part.name] = assetId
	end
	-- Pivot = Asset-Ursprung (Blender-Origin, unten Mitte bzw. Gelenkpunkt)
	model.WorldPivot = CFrame.new()
	model.Parent = folder
	return ids
end

return Importer
