--!strict
-- Zentrale Remote-Definitionen. Der Server legt sie an, der Client wartet darauf.
-- Neue Remotes für spätere Phasen werden nur hier ergänzt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local Events = table.freeze({
	-- Lobby
	RequestSpawn = "RequestSpawn", -- C->S: "Spielen" im Title Screen gedrückt
	RequestPlayLevel = "RequestPlayLevel", -- C->S: Level starten (levelId)
	TravelFailed = "TravelFailed", -- S->C: Teleport ging schief (Grund)
	CutsceneSeen = "CutsceneSeen", -- C->S: Cutscene wurde angesehen (id)
	MapAction = "MapAction", -- C->S: Weltkarte (Enter | Leave | AtNode id | Revealed id)
	DevAction = "DevAction", -- C->S: Entwickler-Werkzeug (ResetData), Server prüft die Berechtigung
	DevResult = "DevResult", -- S->C: Ergebnis eines Entwickler-Werkzeugs (Aktion, ok)

	-- Gameplay
	LevelState = "LevelState", -- S->C: Level-Zustand (Start, Checkpoint, Ziel, Ergebnis)
	Collect = "Collect", -- C->S: Sammelobjekt berührt (id)
	Collected = "Collected", -- S->C: Sammelobjekt bestätigt (id, art)
	Checkpoint = "Checkpoint", -- C->S: Checkpoint berührt (id)
	ReachGoal = "ReachGoal", -- C->S: Ziel berührt
	Died = "Died", -- C->S: Abgrund/Gegner (Grund)
	LevelAction = "LevelAction", -- C->S: Pause-Menü (Restart | Lobby)
	Stomp = "Stomp", -- C->S: Gegner von oben getroffen (enemyId)
	Constellation = "Constellation", -- C->S: gezeichnete Form (Punkt-Ids)
	ConstellationCast = "ConstellationCast", -- S->C: Form wurde erzeugt (für Effekte)
	Boss = "Boss", -- S->C: Bosskampf (Angriffe mit Startzeit, Phasenwechsel, Treffer)
	BossAction = "BossAction", -- C->S: Bosskampf (IntroDone)
})

local Net = {}

Net.Events = Events

-- Nur auf dem Server: legt alle Remotes einmalig an.
function Net.setupServer()
	assert(RunService:IsServer(), "Net.setupServer darf nur auf dem Server laufen")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) or Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, name in Events do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

function Net.event(name: string): RemoteEvent
	assert(Events[name] ~= nil, `Unbekanntes Remote: {name}`)
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteEvent
end

return table.freeze(Net)
