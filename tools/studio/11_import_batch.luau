-- Starfall – viele Assets am Stück importieren (Studio, Edit-Mode, per Studio-MCP).
-- Holt die Mesh-Daten (assets/export/meshdata/<Asset>.json) über einen lokalen Dateiserver
-- (im Repo: python -m http.server 8765 --bind 127.0.0.1) und importiert sie nacheinander im
-- Hintergrund mit 02_import_meshes.luau. Der Stand steht als Attribute am Ordner
-- ServerStorage.SF_ImportBatch: Done, Total, Current, Errors, Finished; die neuen Mesh-IDs
-- als JSON im StringValue "Ids" darunter.
--
-- Nutzung:
--   local Batch = require(<dieses Modul>)
--   Batch.start({
--       Base = "http://127.0.0.1:8765/",
--       Assets = { "Pip", "Lumi" },
--       KnownFile = "assets/export/known_ids.json", -- optional: schon hochgeladene Teile wiederverwenden
--       PostTo = "http://127.0.0.1:8766/ids.json",  -- optional: IDs am Ende dorthin schicken
--   })
--
-- Im zweiten Place mit KnownFile importieren: dann wird nichts erneut hochgeladen.

local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

export type Options = {
	Base: string,
	Assets: { string },
	KnownFile: string?,
	PostTo: string?,
}

local Batch = {}

function Batch.start(options: Options): string
	local old = ServerStorage:FindFirstChild("SF_ImportBatch")
	if old then
		old:Destroy()
	end
	local holder = Instance.new("Folder")
	holder.Name = "SF_ImportBatch"
	holder.Parent = ServerStorage

	local source = Instance.new("ModuleScript")
	source.Name = "Importer"
	source.Source = HttpService:GetAsync(options.Base .. "tools/studio/02_import_meshes.luau", true)
	source.Parent = holder
	local Importer = require(source) :: any

	local known: { [string]: number }? = nil
	if options.KnownFile then
		known = HttpService:JSONDecode(HttpService:GetAsync(options.Base .. options.KnownFile, true))
	end

	local store = Instance.new("StringValue")
	store.Name = "Ids"
	store.Value = "{}"
	store.Parent = holder

	holder:SetAttribute("Done", 0)
	holder:SetAttribute("Total", #options.Assets)
	holder:SetAttribute("Errors", "")

	task.spawn(function()
		local ids: { [string]: number } = {}
		local errors = {}
		for index, name in options.Assets do
			holder:SetAttribute("Current", name)
			-- ein Upload kann einmal scheitern (Netz, Drosselung): bis zu drei Versuche je Asset
			local ok, err = false, nil
			for attempt = 1, 3 do
				ok, err = pcall(function()
					local raw = HttpService:GetAsync(
						options.Base .. "assets/export/meshdata/" .. name .. ".json",
						true
					)
					for part, id in Importer.import(HttpService:JSONDecode(raw), known) do
						ids[part] = id
					end
				end)
				if ok then
					break
				end
				task.wait(4 * attempt)
			end
			if not ok then
				table.insert(errors, name .. ": " .. tostring(err))
			end
			store.Value = HttpService:JSONEncode(ids)
			holder:SetAttribute("Done", index)
			holder:SetAttribute("Errors", table.concat(errors, " | "))
			task.wait(0.1)
		end
		if options.PostTo then
			pcall(function()
				HttpService:PostAsync(
					options.PostTo :: string,
					store.Value,
					Enum.HttpContentType.ApplicationJson
				)
			end)
		end
		holder:SetAttribute("Finished", true)
	end)
	return `Import gestartet: {#options.Assets} Assets`
end

-- Kurzer Stand für die Abfrage zwischendurch
function Batch.status(): string
	local holder = ServerStorage:FindFirstChild("SF_ImportBatch")
	if not holder then
		return "kein Import"
	end
	return `{holder:GetAttribute("Done")}/{holder:GetAttribute("Total")} `
		.. `(zuletzt {holder:GetAttribute("Current")}) fertig={holder:GetAttribute("Finished") == true} `
		.. `Fehler: {holder:GetAttribute("Errors")}`
end

return Batch
