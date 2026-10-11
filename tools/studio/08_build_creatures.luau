-- Starfall – Sternwesen zusammenbauen (Studio, Edit-Mode, beide Places).
-- Nimmt die importierten Meshes aus ServerStorage.StarfallAssets (Ordner "Creatures",
-- assets/blender/build_creatures.py) und legt fertige Begleiter in
-- ReplicatedStorage.Creatures ab – dort holen sie sich die Clients (FollowerController,
-- 3D-Vorschau im Inventar). Name des Models = Id in Config.Creatures; dazu "StarCapsule".
--   Root   unsichtbarer Anker (PrimaryPart); bewegt wird das Wesen per PivotTo
--   alle Teile verankert, ohne Kollision und ohne Schatten
--
-- Nutzung:  return require(<dieses Modul>:Clone())()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Vorlage (Model) mit diesem Namen suchen. Mesh-Teile heißen wie ihr Token und damit manchmal
-- genauso wie ein Asset (z. B. "Pebble", "Crystal") – darum zählen hier nur Modelle.
local function findModel(root: Instance, name: string): Model?
	for _, item in root:GetDescendants() do
		if item.Name == name and item:IsA("Model") then
			return item
		end
	end
	return nil
end

return function(): string
	local library = ServerStorage:WaitForChild("StarfallAssets")
	local source = library:FindFirstChild("Creatures", true)
	assert(source, "ServerStorage.StarfallAssets hat keinen Ordner Creatures (erst die Meshes importieren)")

	local target = ReplicatedStorage:FindFirstChild("Creatures")
	if not target then
		target = Instance.new("Folder")
		target.Name = "Creatures"
		target.Parent = ReplicatedStorage
	end
	target:ClearAllChildren()

	local Config = require(ReplicatedStorage.Shared.Config.Creatures:Clone())
	local built, missing = 0, {}
	-- dazu die Sternkapsel (Vorschau in der Kapsel-Maschine und bei der Öffnung)
	local ids = { "StarCapsule" }
	for _, def in Config.List do
		table.insert(ids, def.Id)
	end
	for _, id in ids do
		local def = { Id = id }
		local template = findModel(source, def.Id) or findModel(library, def.Id)
		if not template then
			table.insert(missing, def.Id)
			continue
		end
		local model = template:Clone()
		local root = Instance.new("Part")
		root.Name = "Root"
		root.Size = Vector3.one
		root.Transparency = 1
		root.Anchored = true
		root.CanCollide = false
		root.CanQuery = false
		root.CanTouch = false
		root.CastShadow = false
		root.CFrame = model:GetPivot()
		root.Parent = model
		model.PrimaryPart = root
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
				part.Massless = true
			end
		end
		model.Parent = target
		built += 1
	end
	return `Sternwesen gebaut: {built}`
		.. (if #missing > 0 then ", fehlen: " .. table.concat(missing, ", ") else "")
end
