--!strict
-- Die eigentliche Ladearbeit hinter dem Beitritts-Ladebildschirm (ReplicatedFirst, Skript
-- "Loading"): wichtige Inhalte mit ContentProvider:PreloadAsync in Paketen vorladen, damit
-- nach dem Ausblenden nichts mehr nachploppt. Fortschritt zählt nach erledigten Paketen.
--
--   1. UI-Bilder aus AssetIds.Images (Icons, Effekte, Gesichter, Mond)
--   2. Himmel (Sky in Lighting) und die eigenen Materialien (MaterialService)
--   3. die Welt: in der Lobby (der einzige Place mit StreamingEnabled) erst die Umgebung des
--      Lobby-Fokus streamen, dann die angekommenen Teile von workspace.Lobby; im Gameplay-
--      und Arena-Place warten, bis workspace.Level vollständig da ist (wie LevelReady), und
--      dessen Teile vorladen
--   4. wichtige Klänge (UI-Klick, Öffnen, Hinweis, Übergang) und die erste Musik
--
-- Alle Pakete laden GLEICHZEITIG (früher eins nach dem anderen: jedes Paket wartete auf das
-- vorige, live summierte sich das auf bis zur Frist von 20 s). Die Welt kommt dazu, sobald sie
-- da ist. Alles mit fester Frist (options.Deadline, os.clock): was bis dahin nicht fertig ist,
-- lädt im Hintergrund weiter, der Bildschirm wartet nicht länger.

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = script.Parent.Parent
local AssetIds = require(Shared.Config.AssetIds)
local Levels = require(Shared.Config.Levels)
local LobbyConfig = require(Shared.Config.Lobby)
local Music = require(Shared.Config.Music)
local Sounds = require(Shared.Config.Sounds)

local IMAGE_BATCH = 14
local WORLD_BATCHES = 8 -- Welt-Teile in so viele Pakete aufteilen
local LEVEL_WAIT = 12 -- so lange höchstens auf workspace.Level warten
local FOCUS_WAIT = 6 -- so lange höchstens auf den Lobby-Fokus warten
local STREAM_TIMEOUT = 4

-- Anteile der Schritte am Balken (zusammen 1)
local WEIGHT_IMAGES = 0.3
local WEIGHT_SKY = 0.12
local WEIGHT_WORLD = 0.43
local WEIGHT_SOUNDS = 0.15

local UI_SOUNDS = { "Click", "Open", "Notice", "Whoosh", "Sparkle" }

-- Klassen, deren Inhalte (Meshes, Texturen) sich vorzuladen lohnen
local CONTENT_CLASSES = {
	MeshPart = true,
	SpecialMesh = true,
	SurfaceAppearance = true,
	Decal = true,
	Texture = true,
	ParticleEmitter = true,
	Beam = true,
}

export type Options = {
	Deadline: number, -- os.clock(), danach wird nicht mehr gewartet
	Slow: number?, -- Studio-Test: so viele Sekunden zusätzlich je Paket
	OnProgress: (fraction: number) -> (), -- 0 … 1
}

local JoinPreload = {}

-- Die Lobby ist der einzige Place mit StreamingEnabled (siehe *.project.json)
function JoinPreload.isLobby(): boolean
	return workspace.StreamingEnabled
end

local function soundId(key: string): string?
	local def = (Sounds :: any)[key]
	local id = def and def.Id
	if type(id) == "string" and id ~= "" then
		return id
	end
	return nil
end

-- Klang zum Vorladen: IMMER als Sound-Instanz – reine Id-Texte behandelt PreloadAsync als
-- Bilder ("Asset type does not match requested type"), dann wird nichts geladen. Die Instanz
-- hängt nirgends und wird nicht zerstört (nach der Frist lädt PreloadAsync weiter).
local function audioItem(id: string): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	return sound
end

local function uiImages(): { string }
	local images = {}
	for name, id in AssetIds.Images do
		local prefix = string.match(name, "^(%a+)_")
		if prefix == "icon" or prefix == "fx" or prefix == "face" or name == "moon" then
			table.insert(images, id)
		end
	end
	table.sort(images) -- feste Reihenfolge, gleich große Pakete
	return images
end

local function contentOf(root: Instance): { Instance }
	local items = {}
	for _, descendant in root:GetDescendants() do
		if CONTENT_CLASSES[descendant.ClassName] then
			table.insert(items, descendant)
		end
	end
	return items
end

local function waitUntil(check: () -> boolean, seconds: number, options: Options): boolean
	local deadline = math.min(os.clock() + seconds, options.Deadline)
	while not check() do
		if os.clock() >= deadline then
			return false
		end
		task.wait(0.1)
	end
	return true
end

-- Lobby: Umgebung des Fokus streamen (dort steht der Title-Kameraflug / der Spawn)
local function streamLobby(options: Options): string
	local began = os.clock()
	local player = Players.LocalPlayer
	-- Position: als Workspace-Attribut (PlayerService, kommt gleich mit dem Beitritt) oder
	-- vom Fokus-Part selbst, sobald er hergestreamt ist – was zuerst da ist
	local position: Vector3? = nil
	waitUntil(function()
		local known = workspace:GetAttribute(LobbyConfig.StreamingFocusAttribute)
		if typeof(known) == "Vector3" then
			position = known
			return true
		end
		local found = workspace:FindFirstChild(LobbyConfig.StreamingFocusName, true)
		if found and found:IsA("BasePart") then
			position = found.Position
			return true
		end
		return false
	end, FOCUS_WAIT, options)
	if not position then
		local target = player.ReplicationFocus
		position = if target and target:IsA("BasePart") then target.Position else nil
	end
	local focusAt = os.clock()
	if position then
		-- (vom Client aus erlaubt; schlägt es fehl, streamt der Server ohnehin um den Fokus)
		pcall(player.RequestStreamAroundAsync, player, position, STREAM_TIMEOUT)
	end
	local streamedAt = os.clock()
	-- solange Roblox die Spielwelt wegen fehlender Teile anhält, weiter warten
	waitUntil(function()
		local ok, paused = pcall(function()
			return (player :: any).GameplayPaused
		end)
		return not (ok and paused == true)
	end, STREAM_TIMEOUT, options)
	return string.format(
		" (Fokus %.2f s, Streamen %.2f s, Pause %.2f s)",
		focusAt - began,
		streamedAt - focusAt,
		os.clock() - streamedAt
	)
end

local function levelComplete(level: Instance): boolean
	local expected = level:GetAttribute("DescendantCount")
	return type(expected) == "number" and #level:GetDescendants() >= expected
end

-- Gameplay-/Arena-Place: das vollständig angekommene Level (nil nach Frist)
local function waitLevel(options: Options): Instance?
	local level: Instance? = nil
	waitUntil(function()
		local found = workspace:FindFirstChild("Level")
		if found and found:IsA("Model") and levelComplete(found) then
			level = found
			return true
		end
		return false
	end, LEVEL_WAIT, options)
	return level
end

-- Erste Musik dieses Places: Title in der Lobby, sonst die des Levels
local function firstMusic(level: Instance?): string?
	if JoinPreload.isLobby() then
		return soundId(Music.Lobby.Title)
	end
	local levelId = level and level:GetAttribute("LevelId")
	local def = type(levelId) == "string" and Levels.ById[levelId] or nil
	return soundId(def and def.Music or Music.Game.Playing)
end

-- Liste in Pakete zu je size Einträgen teilen
local function split(items: { any }, size: number): { { any } }
	local batches = {}
	local current = {}
	for _, item in items do
		table.insert(current, item)
		if #current >= size then
			table.insert(batches, current)
			current = {}
		end
	end
	if #current > 0 then
		table.insert(batches, current)
	end
	return batches
end

function JoinPreload.run(options: Options)
	-- Anteil je Schritt (0 … 1) und wie viele Pakete noch laden
	local weights = {
		Images = WEIGHT_IMAGES,
		Sky = WEIGHT_SKY,
		World = WEIGHT_WORLD,
		Sounds = WEIGHT_SOUNDS * 0.6,
		Music = WEIGHT_SOUNDS * 0.4,
	}
	local parts: { [string]: number } = { Images = 0, Sky = 0, World = 0, Sounds = 0, Music = 0 }
	local loading = 0
	local launched = 0 -- (nur für SF_LoadingSlow: Pakete nacheinander fertig melden)

	local function report()
		local sum = 0
		for name, weight in weights do
			sum += weight * parts[name]
		end
		options.OnProgress(math.clamp(sum, 0, 1))
	end

	-- Alle Pakete eines Schritts sofort losschicken; base: Anteil, der schon erreicht ist
	local function launch(name: string, batches: { { any } }, base: number?)
		local start = base or 0
		if #batches == 0 then
			parts[name] = 1
			report()
			return
		end
		local done = 0
		for _, batch in batches do
			loading += 1
			launched += 1
			local order = launched
			task.spawn(function()
				local ok, err = pcall(ContentProvider.PreloadAsync, ContentProvider, batch)
				if not ok then
					warn("[JoinPreload] PreloadAsync fehlgeschlagen:", err)
				end
				if options.Slow and options.Slow > 0 then
					-- Studio-Test: wie früher je Paket etwas länger, damit der Balken sichtbar läuft
					task.wait(options.Slow * order)
				end
				done += 1
				loading -= 1
				parts[name] = start + (1 - start) * done / #batches
				report()
			end)
		end
	end

	-- 1., 2. und Klänge: sofort und gleichzeitig
	launch("Images", split(uiImages(), IMAGE_BATCH))
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local skyBatches: { { any } } = { { MaterialService } }
	if sky then
		table.insert(skyBatches, 1, { sky })
	end
	launch("Sky", skyBatches)
	local audio = {}
	for _, key in UI_SOUNDS do
		local id = soundId(key)
		if id then
			table.insert(audio, audioItem(id))
		end
	end
	launch("Sounds", { audio })
	local lobby = JoinPreload.isLobby()
	if lobby then
		local music = firstMusic(nil)
		launch("Music", if music then { { audioItem(music) } } else {})
	end

	-- 3. Welt (wartet aufs Streamen bzw. aufs Level, die übrigen Pakete laden derweil)
	local began = os.clock()
	local world: Instance? = nil
	local detail = ""
	if lobby then
		detail = streamLobby(options)
		world = workspace:FindFirstChild("Lobby")
	else
		world = waitLevel(options)
		local music = firstMusic(world)
		launch("Music", if music then { { audioItem(music) } } else {})
	end
	local worldAt = os.clock()
	parts.World = 0.15
	report()
	if world then
		local items = contentOf(world)
		local size = math.max(1, math.ceil(#items / WORLD_BATCHES))
		launch("World", split(items, size), 0.15)
	else
		parts.World = 1
		report()
	end

	-- bis alles fertig ist oder die Frist abläuft (Rest lädt im Hintergrund weiter)
	while loading > 0 and os.clock() < options.Deadline do
		task.wait(0.05)
	end
	if RunService:IsStudio() then
		print(
			string.format(
				"[JoinPreload] %d Pakete, Welt da nach %.2f s%s, fertig nach %.2f s%s",
				launched,
				worldAt - began,
				detail,
				os.clock() - began,
				if loading > 0 then " (Frist abgelaufen)" else ""
			)
		)
	end
end

return JoinPreload
