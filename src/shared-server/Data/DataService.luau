--!strict
-- Spielerdaten über ProfileStore (Session-Lock, Auto-Save, Reconcile).
-- Läuft in beiden Places. Wichtige Werte werden als Spieler-Attribute
-- gespiegelt, damit Clients sie ohne eigene Remotes anzeigen können.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService:WaitForChild("ServerPackages").ProfileStore)
local Levels = require(ReplicatedStorage:WaitForChild("Shared").Config.Levels)
local Cutscenes = require(ReplicatedStorage:WaitForChild("Shared").Config.Cutscenes)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Progress = require(ReplicatedStorage.Shared.Gameplay.Progress)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local Schema = require(script.Parent.Schema)

local STORE_NAME = "StarfallPlayerData"
local KEY_PREFIX = "Player_"
-- So lange wartet release() höchstens auf das Schreiben des letzten Stands
local RELEASE_TIMEOUT = 8

type Profile = any

local DataService = {}

-- Feuert, sobald ein Profil geladen und bereit ist: (player, data)
DataService.ProfileLoaded = Signal.new()
-- Feuert, wenn ein Spielstand zurückgesetzt wurde: (player, data)
DataService.ProfileReset = Signal.new()

local store = ProfileStore.New(STORE_NAME, Schema.Template)
if RunService:IsStudio() and Places.StudioMockData then
	-- Wegwerf-Spielstand für Tests: liest und schreibt nicht in den echten Store
	store = store.Mock
end
local profiles: { [Player]: Profile } = {}
-- Wächter: laufen (und dürfen warten), bevor ein Spielstand freigegeben wird – z. B.
-- bis ein gerade laufender Tausch gebucht ist (TradeService)
local releaseGuards: { (player: Player) -> () } = {}
-- Spielstände, deren Sitzung beendet ist, deren letzter Stand aber noch geschrieben wird
-- (DataService.releaseAll wartet beim Herunterfahren darauf)
local unsaved = 0
local closing = false -- der Server fährt herunter (releaseAll lief)

local function runGuards(player: Player)
	for _, guard in releaseGuards do
		local ok, err = pcall(guard, player)
		if not ok then
			warn(`[DataService] Wächter vor der Freigabe von {player.Name}: {err}`)
		end
	end
end

-- Sicht der Daten für die Fortschritts-Regeln (Gameplay.Progress)
local function snapshotOf(data: Schema.PlayerData): Progress.Snapshot
	return {
		Levels = data.Levels,
		Secrets = data.Secrets,
		Cutscenes = data.Cutscenes,
		MapRevealed = data.MapRevealed,
	}
end

local worlds: { [number]: boolean } = {}
for _, def in Levels.List do
	worlds[def.World] = true
end

-- Spiegelt öffentliche Werte als Attribute (z. B. Sternenstaub im HUD) und
-- hält den abgeleiteten Weltfortschritt aktuell.
local function syncAttributes(player: Player, data: Schema.PlayerData)
	local snapshot = snapshotOf(data)
	for world in worlds do
		data.World[tostring(world)] = { Percent = Progress.worldPercent(snapshot, world) }
	end
	player:SetAttribute("Stardust", data.Stardust)
	-- Kompletter Fortschritt für Weltkarte und Menüs (ein JSON-Attribut)
	player:SetAttribute("Progress", HttpService:JSONEncode(snapshot))
end

-- Studio-Test: Wegwerf-Spielstand, in dem schon alles geschafft ist
local function fillComplete(data: Schema.PlayerData)
	local shardIds = { "A", "B", "C" }
	for _, def in Levels.List do
		local progress = data.Levels[def.Id]
		if not progress then
			progress = Schema.newLevelProgress()
			data.Levels[def.Id] = progress
		end
		progress.Completed = true
		progress.BestTime = progress.BestTime or 180
		progress.Message = def.HasMessage
		for index = 1, def.Shards do
			progress.Shards[shardIds[index]] = true
		end
		data.MapRevealed[def.Id] = true
		if def.RequiresSecret then
			data.Secrets[def.RequiresSecret] = true
		end
	end
	for _, def in Cutscenes.List do
		-- die Geheim-Szene bleibt offen: sie spielt beim Betreten der Karte
		data.Cutscenes[def.Id] = def.Id ~= "BlackStars"
	end
end

local function loadProfile(player: Player)
	local profile = store:StartSessionAsync(KEY_PREFIX .. player.UserId, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if not profile then
		player:Kick("Your data could not be loaded. Please rejoin.")
		return
	end

	profile:AddUserId(player.UserId)
	-- Ein Fehler beim Aufbereiten (kaputter alter Spielstand) darf die Sitzung nicht halten,
	-- ohne dass der Spieler je Daten bekommt: freigeben (der Stand ist nur ergänzt, nichts
	-- gelöscht) und den Spieler neu verbinden lassen
	local prepared, prepareError = pcall(function()
		profile:Reconcile()
		Schema.migrate(profile.Data)
	end)
	if not prepared then
		warn(`[DataService] Spielstand von {player.Name} nicht aufbereitet: {prepareError}`)
		profile:EndSession()
		if player.Parent == Players then
			player:Kick("Your data could not be loaded. Please rejoin.")
		end
		return
	end
	if RunService:IsStudio() and Places.StudioMockData and Places.StudioMockComplete then
		fillComplete(profile.Data)
	end

	local ending = 0 -- 0 = Sitzung läuft, 1 = letzter Stand unterwegs, 2 = geschrieben
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		if ending == 0 then
			ending = 1
			unsaved += 1
		end
		-- fährt der Server herunter, kümmert sich Shared.Shutdown um die Spieler
		if
			player.Parent == Players
			and not player:GetAttribute("Teleporting")
			and not closing
			and not ProfileStore.IsClosing
		then
			player:Kick("Your data session ended. Please rejoin.")
		end
	end)
	profile.OnAfterSave:Connect(function()
		if ending == 1 then
			ending = 2
			unsaved -= 1
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	profiles[player] = profile
	syncAttributes(player, profile.Data)
	DataService.ProfileLoaded:Fire(player, profile.Data)
end

function DataService.get(player: Player): Schema.PlayerData?
	local profile = profiles[player]
	return profile and profile.Data
end

-- Wartet (max. timeout Sekunden) auf das geladene Profil.
function DataService.waitFor(player: Player, timeout: number?): Schema.PlayerData?
	local deadline = os.clock() + (timeout or 15)
	while not profiles[player] and player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	return DataService.get(player)
end

-- Ändert Daten über eine Funktion und spiegelt danach die Attribute.
function DataService.update(player: Player, mutate: (data: Schema.PlayerData) -> ()): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	mutate(profile.Data)
	syncAttributes(player, profile.Data)
	return true
end

function DataService.levelProgress(data: Schema.PlayerData, levelId: string): Schema.LevelProgress
	local progress = data.Levels[levelId]
	if not progress then
		progress = Schema.newLevelProgress()
		data.Levels[levelId] = progress
	end
	return progress
end

function DataService.snapshot(data: Schema.PlayerData): Progress.Snapshot
	return snapshotOf(data)
end

-- Gespeicherten Stand eines Spielers nur lesen – er muss nicht online sein, und sein Profil
-- wird dabei nicht gesperrt (für den Besuch der Insel eines Freundes). Wartet auf den
-- DataStore; liefert nil, wenn es nichts gibt oder das Lesen scheitert.
function DataService.peek(userId: number): Schema.PlayerData?
	local ok, profile = pcall(function()
		return store:GetAsync(KEY_PREFIX .. userId)
	end)
	if ok and profile and type(profile.Data) == "table" then
		return profile.Data
	end
	return nil
end

function DataService.isUnlocked(data: Schema.PlayerData, levelId: string): boolean
	local def = Levels.ById[levelId]
	return def ~= nil and Progress.isUnlocked(snapshotOf(data), levelId)
end

-- Setzt den Spielstand auf den Anfang zurück (Entwickler-Werkzeug, DevService).
-- Die Tabelle selbst bleibt dieselbe, damit ProfileStore sie weiter speichert.
function DataService.reset(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	local data = profile.Data
	table.clear(data)
	for key, value in Schema.fresh() :: any do
		data[key] = value
	end
	syncAttributes(player, data)
	DataService.ProfileReset:Fire(player, data)
	return true
end

-- Speichert und gibt das Profil frei (vor einem Teleport). Wartet, bis der
-- letzte Stand wirklich geschrieben ist – sonst fragt der Ziel-Place das Profil
-- an, während dieser Server es noch hält, und muss viele Sekunden warten
-- (in der Lobby stand dann z. B. "Gesperrt", weil noch kein Fortschritt da war).
function DataService.release(player: Player)
	if not profiles[player] then
		return
	end
	runGuards(player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profiles[player] = nil
	local saved = false
	local connection = profile.OnAfterSave:Connect(function()
		saved = true
	end)
	profile:EndSession()
	local deadline = os.clock() + RELEASE_TIMEOUT
	while not saved and os.clock() < deadline do
		task.wait(0.05)
	end
	connection:Disconnect()
	if not saved then
		warn(`[DataService] Letzter Stand von {player.Name} nach {RELEASE_TIMEOUT}s noch nicht bestätigt`)
	end
end

-- Der Server fährt herunter (Shared.Shutdown): alle Spielstände speichern und freigeben.
-- Wartet höchstens timeout Sekunden, bis jeder letzte Stand geschrieben ist – auch die,
-- die ProfileStore beim Herunterfahren schon selbst freigegeben hat. true: alles bestätigt.
function DataService.releaseAll(timeout: number): boolean
	closing = true
	local deadline = os.clock() + timeout
	local loaded = {}
	for player in profiles do
		table.insert(loaded, player)
	end
	for _, player in loaded do
		task.spawn(function()
			runGuards(player)
			local profile = profiles[player]
			if profile then
				profiles[player] = nil
				profile:EndSession()
			end
		end)
	end
	while (unsaved > 0 or next(profiles) ~= nil) and os.clock() < deadline do
		task.wait(0.05)
	end
	return unsaved == 0 and next(profiles) == nil
end

-- Vor jeder Freigabe eines Spielstands aufrufen lassen (darf warten)
function DataService.addReleaseGuard(guard: (player: Player) -> ())
	table.insert(releaseGuards, guard)
end

-- Sofort speichern und warten, bis der Stand geschrieben ist (nach einem Tausch).
-- Liefert false, wenn das nicht innerhalb der Frist bestätigt wurde.
function DataService.saveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	local saved = false
	local connection = profile.OnAfterSave:Connect(function()
		saved = true
	end)
	profile:Save()
	local deadline = os.clock() + RELEASE_TIMEOUT
	while not saved and profiles[player] == profile and os.clock() < deadline do
		task.wait(0.05)
	end
	connection:Disconnect()
	return saved
end

-- Der zuletzt wirklich in den DataStore geschriebene Stand (nur lesen!). Für Prüfungen der
-- Art "ist dieser Kauf schon gespeichert?" (ShopService).
function DataService.lastSaved(player: Player): Schema.PlayerData?
	local profile = profiles[player]
	return profile and profile.LastSavedData
end

-- Speichern und warten, bis ein geschriebener Stand die Prüfung besteht. Anders als saveNow
-- lässt sich das nicht von einem Speichern täuschen, das schon unterwegs war, bevor die
-- Änderung gemacht wurde: geprüft wird, was wirklich im DataStore steht (LastSavedData).
function DataService.saveChecked(
	player: Player,
	check: (saved: Schema.PlayerData) -> boolean,
	timeout: number?
): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	local saved = false
	local connection = profile.OnAfterSave:Connect(function(written)
		if type(written) == "table" and check(written) then
			saved = true
		end
	end)
	profile:Save()
	local deadline = os.clock() + (timeout or RELEASE_TIMEOUT)
	while not saved and profiles[player] == profile and os.clock() < deadline do
		task.wait(0.05)
	end
	connection:Disconnect()
	return saved
end

-- Lädt das Profil erneut (z. B. wenn ein Teleport fehlgeschlagen ist).
function DataService.reload(player: Player)
	if not profiles[player] and player.Parent == Players then
		task.spawn(loadProfile, player)
	end
end

function DataService.start()
	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end
	Players.PlayerAdded:Connect(loadProfile)
	Players.PlayerRemoving:Connect(function(player)
		if profiles[player] then
			runGuards(player)
		end
		local profile = profiles[player]
		if profile then
			profiles[player] = nil
			profile:EndSession()
		end
	end)
end

return DataService
