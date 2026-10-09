--!strict
-- Zentrale Remote-Definitionen. Der Server legt sie an, der Client wartet darauf.
-- Neue Remotes für spätere Phasen werden nur hier ergänzt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local Events = table.freeze({
	-- Client -> Server: Spieler hat im Title Screen "Spielen" gedrückt
	RequestSpawn = "RequestSpawn",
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
