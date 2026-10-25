--!strict
-- Streaming-Fokus für die großen Lobby-Szenen (Opening, NextWorld). Die Lobby streamt; während
-- einer Szene steht die Spielfigur aber oft weit weg (auf der Weltkarte), die Kamera filmt die
-- Sternwarte. Dann lädt Roblox Teile der Insel nach Belieben aus und wieder ein – sie flackert.
-- Solange der Client meldet "Szene läuft", zeigt player.ReplicationFocus deshalb auf die Mitte
-- der Sternwarte: alles darum herum bleibt geladen. Danach (oder spätestens nach MAX_TIME)
-- wieder auf die Figur.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

local CutsceneFocusService = {}

-- Mitte der Sternwarte (Lobby-Anker) und längste Szene (Opening 124 s) mit Reserve
local CENTER = Vector3.new(0, 10, 20)
local MAX_TIME = 200

local anchor: BasePart? = nil
local tokens: { [Player]: number } = {}

local function focusPart(): BasePart
	local existing = anchor
	if existing and existing.Parent then
		return existing
	end
	local part = Instance.new("Part")
	part.Name = "SF_CutsceneFocus"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	part.Position = CENTER
	part.Parent = workspace
	anchor = part
	return part
end

local function release(player: Player)
	tokens[player] = nil
	if player.Parent and player.ReplicationFocus == anchor then
		player.ReplicationFocus = nil
	end
end

function CutsceneFocusService.start()
	Net.on(Net.Events.CutsceneFocus, function(player: Player, on: unknown)
		if on == true then
			player.ReplicationFocus = focusPart()
			local token = (tokens[player] or 0) + 1
			tokens[player] = token
			-- Sicherheitsnetz: meldet sich der Client nicht zurück, fällt der Fokus von selbst
			task.delay(MAX_TIME, function()
				if tokens[player] == token then
					release(player)
				end
			end)
		elseif on == false then
			release(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		tokens[player] = nil
	end)
end

return CutsceneFocusService
