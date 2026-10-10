-- Starfall – Asset-Bibliothek ordnen (Studio, Edit-Mode, beide Places).
-- Sortiert alle Vorlagen in ServerStorage.StarfallAssets in Ordner nach
-- assets/catalog.json:  Gruppe/Bereich/Kategorie, z. B.
--   World1/Shared/Platforms/MeadowIsletS
--   World1/Level_1-3/Nature/HollowLog
--   Characters/Pip
-- Assets ohne Eintrag landen in "Unsorted" (und werden gemeldet).
-- Asset-Namen bleiben eindeutig; gesucht wird überall rekursiv nach dem Namen.
--
-- Nutzung (Transferordner, siehe levels/README):
--   local catalog = require(<Catalog.json als ModuleScript>:Clone())
--   return require(<dieses Modul>:Clone())(catalog)

local ServerStorage = game:GetService("ServerStorage")

return function(catalog: { [string]: string }): string
	local library = ServerStorage:WaitForChild("StarfallAssets")

	local function folderFor(path: string): Instance
		local current: Instance = library
		for segment in string.gmatch(path, "[^/]+") do
			local nextFolder = current:FindFirstChild(segment)
			if not nextFolder or not nextFolder:IsA("Folder") then
				nextFolder = Instance.new("Folder")
				nextFolder.Name = segment
				nextFolder.Parent = current
			end
			current = nextFolder :: Instance
		end
		return current
	end

	local models = {}
	for _, descendant in library:GetDescendants() do
		if descendant:IsA("Model") and descendant.Parent and descendant.Parent:IsA("Folder") then
			table.insert(models, descendant)
		end
	end

	local moved, unsorted = 0, {}
	for _, model in models do
		local path = catalog[model.Name]
		if type(path) ~= "string" then
			path = "Unsorted"
			table.insert(unsorted, model.Name)
		end
		local target = folderFor(path)
		if model.Parent ~= target then
			model.Parent = target
			moved += 1
		end
	end

	-- leere Ordner wegräumen
	for _ = 1, 4 do
		for _, descendant in library:GetDescendants() do
			if descendant:IsA("Folder") and #descendant:GetChildren() == 0 then
				descendant:Destroy()
			end
		end
	end

	table.sort(unsorted)
	return string.format(
		"%d Vorlagen, %d verschoben%s",
		#models,
		moved,
		if #unsorted > 0 then "; ohne Katalog-Eintrag: " .. table.concat(unsorted, ", ") else ""
	)
end
