-- Starfall – geänderte Quellen nach Studio schieben, wenn das Rojo-Plugin nicht verbunden ist
-- (Studio, Edit-Mode, per Studio-MCP). Notbehelf zum Testen – verbunden macht Rojo das selbst.
--
-- Vorher im Repo:  python tools/changed_sources.py <projekt>   (lobby | game | arena)
-- und der Dateiserver muss laufen (python -m http.server 8765 --bind 127.0.0.1).
--
-- Nutzung:  return require(<dieses Modul>)("http://127.0.0.1:8765/", "lobby")
-- Legt fehlende Ordner und Skripte an und ersetzt den Quelltext der übrigen. Der Projektname
-- muss zur Liste passen: Lobby, Spiel und Arena legen verschiedene Dateien an dieselben Orte.

local HttpService = game:GetService("HttpService")

return function(base: string, project: string): string
	local file = HttpService:JSONDecode(HttpService:GetAsync(base .. "assets/export/_changed.json", true))
	assert(
		file.Project == project,
		`Die Liste gehört zum Projekt "{file.Project}", nicht zu "{project}" – erst changed_sources.py {project}`
	)
	local list = file.Sources
	local created, updated, same = 0, 0, 0
	for index, entry in list do
		local parent: Instance = game
		local parts = entry.To
		for depth = 1, #parts - 1 do
			local name = parts[depth]
			local child = parent:FindFirstChild(name)
			if not child then
				if depth == 1 then
					child = game:GetService(name)
				else
					child = Instance.new("Folder")
					child.Name = name
					child.Parent = parent
				end
			end
			parent = child :: Instance
		end
		local name = parts[#parts]
		local source = HttpService:GetAsync(base .. entry.Path, true)
		local existing = parent:FindFirstChild(name)
		if existing and existing:IsA("LuaSourceContainer") then
			if (existing :: any).Source == source then
				same += 1
			else
				(existing :: any).Source = source
				updated += 1
			end
		else
			local script = Instance.new(entry.Class) :: any
			script.Name = name
			script.Source = source
			-- ein Ordner gleichen Namens wird zum Modul (init.luau): seine Kinder ziehen um
			if existing then
				for _, child in existing:GetChildren() do
					child.Parent = script
				end
				existing:Destroy()
			end
			script.Parent = parent
			created += 1
		end
		if index % 20 == 0 then
			task.wait()
		end
	end
	return `Quellen: {created} neu, {updated} geändert, {same} unverändert`
end
