-- Starfall – Vorlagen für Himmelsinsel und Riss-Wächter bereitstellen (Studio, Edit-Mode,
-- beide Places; nach dem Mesh-Import ausführen). Jeder Place bekommt nur, was dort importiert
-- ist: die Lobby die Insel-Deko, der Gameplay-Place die Riss-Wächter.
--   * ReplicatedStorage.IslandDeco: jedes Deko-Objekt aus Config.IslandDeco als Model
--     (der Client braucht sie für die Vorschau im Katalog und den Schatten beim Bauen, der
--     Server stellt Kopien auf die Inseln)
--   * ReplicatedStorage.Characters: die Riss-Wächter (Config.RiftGuardians). Sie haben kein
--     Skelett: der Client bewegt das ganze Modell (RiftGuardianController).
-- Idempotent: vorhandene Vorlagen werden ersetzt.
--
-- Nutzung:  return require(<dieses Modul>:Clone())()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Vorlage (Model) mit diesem Namen suchen. Mesh-Teile heißen wie ihr Token und damit manchmal
-- genauso wie ein Asset – darum zählen hier nur Modelle.
local function findModel(root: Instance, name: string): Model?
	for _, item in root:GetDescendants() do
		if item.Name == name and item:IsA("Model") then
			return item
		end
	end
	return nil
end

local function plain(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
end

return function(): string
	local library = ServerStorage:WaitForChild("StarfallAssets")
	local Deco = require(ReplicatedStorage.Shared.Config.IslandDeco:Clone())
	local Guardians = require(ReplicatedStorage.Shared.Config.RiftGuardians:Clone())

	local folder = ReplicatedStorage:FindFirstChild("IslandDeco")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "IslandDeco"
		folder.Parent = ReplicatedStorage
	end
	folder:ClearAllChildren()

	local built, missing = 0, {}
	for _, def in Deco.List do
		local template = findModel(library, def.Id)
		if not template then
			table.insert(missing, def.Id)
			continue
		end
		local model = template:Clone()
		plain(model)
		model:PivotTo(CFrame.new())
		model.Parent = folder
		built += 1
	end

	local characters = ReplicatedStorage:FindFirstChild("Characters")
	if not characters then
		characters = Instance.new("Folder")
		characters.Name = "Characters"
		characters.Parent = ReplicatedStorage
	end
	local guardians = 0
	for _, def in Guardians.List do
		local template = findModel(library, def.Model)
		if not template then
			table.insert(missing, def.Model)
			continue
		end
		local old = characters:FindFirstChild(def.Model)
		if old then
			old:Destroy()
		end
		local model = template:Clone()
		plain(model)
		model:PivotTo(CFrame.new())
		model.Parent = characters
		guardians += 1
	end

	-- ein Teil fehlt ganz: der gehört in den anderen Place (keine leeren Ordner hinterlassen)
	local notes = {}
	if built == 0 then
		folder:Destroy()
		table.insert(notes, "Insel-Deko: nicht in diesem Place")
	else
		table.insert(notes, `Insel-Deko: {built} bereitgestellt`)
	end
	table.insert(
		notes,
		if guardians == 0 then "Riss-Wächter: nicht in diesem Place" else `Riss-Wächter: {guardians}`
	)
	local lacking = {}
	for _, name in missing do
		local isDeco = Deco.ById[name] ~= nil
		if (isDeco and built > 0) or (not isDeco and guardians > 0) then
			table.insert(lacking, name)
		end
	end
	return table.concat(notes, ", ")
		.. (if #lacking > 0 then " | FEHLT: " .. table.concat(lacking, ", ") else "")
end
