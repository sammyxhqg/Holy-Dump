--!strict
-- Saison-Aussehen der Sternwarte. Solange die Kürbisnacht läuft (HalloweenService.active),
-- steht die Halloween-Deko in der Lobby: eine Kopie von ServerStorage.LobbyEvents.Halloween
-- (gebaut mit tools/studio/03_dress_lobby.luau, Dresser.halloween()) hängt als "Halloween"
-- unter workspace.Lobby, und workspace trägt das Attribut SF_SeasonLook = "Halloween" – daran
-- erkennt der Client (SeasonLookController), dass er Licht, Nebel und Fledermäuse dazugibt.
-- Endet das Event, verschwindet beides wieder: die Lobby ist exakt wie vorher, denn an der
-- festen Einrichtung (workspace.Lobby.Dressing) wird nie etwas verändert.
--
-- Fehlt die Vorlage (Deko noch nicht gebaut), gibt es nur die Lichtstimmung – kein Fehler.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Halloween)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local HalloweenService = require(SharedServer.HalloweenService)

local ATTRIBUTE = "SF_SeasonLook"
local TEMPLATES = "LobbyEvents" -- Ordner in ServerStorage: je Aussehen ein Folder gleichen Namens
local LOOK = "Halloween"

local SeasonLookService = {}

local started = false
local current: string? = nil
local warned = false

-- Deko dieses Aussehens aus der Lobby nehmen (auch eine, die versehentlich im Place liegt)
local function clear(look: string)
	local lobby = workspace:FindFirstChild("Lobby")
	local old = lobby and lobby:FindFirstChild(look)
	while old do
		old:Destroy()
		old = lobby and lobby:FindFirstChild(look)
	end
end

local function apply(look: string?)
	if look == current then
		return
	end
	if current then
		clear(current)
	end
	current = look
	if look then
		clear(look)
		local store = ServerStorage:FindFirstChild(TEMPLATES)
		local template = store and store:FindFirstChild(look)
		local lobby = workspace:FindFirstChild("Lobby")
		if template and lobby then
			local copy = template:Clone()
			copy.Name = look
			copy.Parent = lobby
		elseif not warned then
			warned = true
			warn(
				`[SeasonLookService] ServerStorage.{TEMPLATES}.{look} fehlt – die Sternwarte bekommt nur die Lichtstimmung`
			)
		end
	end
	workspace:SetAttribute(ATTRIBUTE, look)
end

-- Welches Aussehen gilt gerade? (nil = das normale)
function SeasonLookService.current(): string?
	return current
end

function SeasonLookService.start()
	if started then
		return
	end
	started = true
	-- Reste aus dem Place-File oder einem früheren Lauf: ohne Event sieht die Lobby normal aus
	clear(LOOK)
	workspace:SetAttribute(ATTRIBUTE, nil)
	if not Config.Enabled then
		return
	end

	-- (meldet Beginn und Ende; mehrfaches Starten schadet nicht)
	HalloweenService.start()
	HalloweenService.Changed:Connect(function(active: boolean)
		apply(if active then LOOK else nil)
	end)
	apply(if HalloweenService.active() then LOOK else nil)
end

return SeasonLookService
