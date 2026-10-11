-- Starfall – eigene Materialien anlegen (Studio, Edit-Mode, Lobby-Place).
-- Macht aus den hochgeladenen Texturen (tools/gen_materials.py, IDs in Config.AssetIds unter
-- "mat_<name>_color/_normal/_rough/_metal") MaterialVariants in MaterialService. Die
-- handgebauten Lobby-Assets verweisen darauf (Material + MaterialVariant je Teil, siehe
-- assets/blender/build_hub.py und 02_import_meshes.luau).
--
-- Die Farbkarten sind fast weiß: die Farbe kommt von der Bemalung der Meshes, das Material
-- gibt nur die Struktur (Pinselstriche, Maserung, Relief, Glanz).
-- Idempotent: vorhandene Varianten gleichen Namens werden ersetzt.
--
-- Nutzung:  return require(<dieses Modul>:Clone())()

local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Name der Variante -> Textur, Grundmaterial, Kachelgröße in Studs
local VARIANTS = {
	{ Name = "SF_Wood", Texture = "wood", Base = Enum.Material.Wood, Studs = 7 },
	{ Name = "SF_Stone", Texture = "stone", Base = Enum.Material.Slate, Studs = 9 },
	{ Name = "SF_Rock", Texture = "rock", Base = Enum.Material.Rock, Studs = 22 },
	{ Name = "SF_Plaster", Texture = "plaster", Base = Enum.Material.Plaster, Studs = 12 },
	{ Name = "SF_Roof", Texture = "roof", Base = Enum.Material.CeramicTiles, Studs = 6 },
	{ Name = "SF_Brass", Texture = "brass", Base = Enum.Material.Metal, Studs = 4 },
	{ Name = "SF_Iron", Texture = "iron", Base = Enum.Material.Metal, Studs = 4 },
	{ Name = "SF_Cloth", Texture = "cloth", Base = Enum.Material.Fabric, Studs = 5 },
	{ Name = "SF_Grass", Texture = "grass", Base = Enum.Material.Grass, Studs = 18 },
	{ Name = "SF_Path", Texture = "path", Base = Enum.Material.Sand, Studs = 14 },
	{ Name = "SF_Leaf", Texture = "leaf", Base = Enum.Material.LeafyGrass, Studs = 8 },
	-- Figuren und Sternwesen, Schattenwesen, Blüten, Wolken
	{ Name = "SF_Soft", Texture = "soft", Base = Enum.Material.Plastic, Studs = 6 },
	{ Name = "SF_Shadow", Texture = "shadow", Base = Enum.Material.Basalt, Studs = 8 },
	{ Name = "SF_Petal", Texture = "petal", Base = Enum.Material.Sandstone, Studs = 5 },
	{ Name = "SF_Fluff", Texture = "fluff", Base = Enum.Material.Snow, Studs = 9 },
}

return function(): string
	local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds:Clone())
	local images = AssetIds.Images
	local built, missing = 0, {}
	for _, def in VARIANTS do
		local color = images["mat_" .. def.Texture .. "_color"]
		if not color then
			table.insert(missing, def.Name)
			continue
		end
		local old = MaterialService:FindFirstChild(def.Name)
		if old then
			old:Destroy()
		end
		local variant = Instance.new("MaterialVariant")
		variant.Name = def.Name
		variant.BaseMaterial = def.Base
		variant.StudsPerTile = def.Studs
		variant.MaterialPattern = Enum.MaterialPattern.Organic
		variant.ColorMap = color
		variant.NormalMap = images["mat_" .. def.Texture .. "_normal"] or ""
		variant.RoughnessMap = images["mat_" .. def.Texture .. "_rough"] or ""
		variant.MetalnessMap = images["mat_" .. def.Texture .. "_metal"] or ""
		variant.Parent = MaterialService
		built += 1
	end
	return `Materialien angelegt: {built}`
		.. (if #missing > 0 then ", Texturen fehlen für: " .. table.concat(missing, ", ") else "")
end
