--!strict
-- Spieler-Lebenszyklus in der Lobby:
--  * kein automatischer Spawn – der Avatar erscheint erst nach "Spielen"
--  * Streaming um die Lobby, solange der Spieler im Title Screen ist
--  * Respawn nach Tod und sanftes Zurücksetzen beim Fall ins Leere
--  * Platzhalter-Sternenstaub als Attribut (Phase 2: echte Daten)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared.Config.Lobby)
local Net = require(Shared.Net)

local SPAWN_COOLDOWN = 2
local VOID_CHECK_INTERVAL = 0.5

local PlayerService = {}

local lastSpawnRequest: { [Player]: number } = {}

local function getSpawnCFrame(): CFrame?
	local spawns = CollectionService:GetTagged(LobbyConfig.SpawnTag)
	if #spawns == 0 then
		return nil
	end
	local spawn = spawns[math.random(1, #spawns)]
	if spawn:IsA("BasePart") then
		return spawn.CFrame + Vector3.new(0, spawn.Size.Y / 2 + 3, 0)
	end
	return nil
end

local function setStreamingFocus(player: Player)
	local focus = workspace:FindFirstChild(LobbyConfig.StreamingFocusName, true)
	if focus and focus:IsA("BasePart") then
		player.ReplicationFocus = focus
	end
end

local function spawnCharacter(player: Player)
	if not player.Parent then
		return
	end
	player:LoadCharacter()
end

local function onCharacterAdded(player: Player, character: Model)
	player.ReplicationFocus = nil

	local spawnCFrame = getSpawnCFrame()
	if spawnCFrame then
		character:PivotTo(spawnCFrame)
	end

	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.Died:Once(function()
			task.delay(Players.RespawnTime, function()
				if player.Parent and player.Character == character then
					spawnCharacter(player)
				end
			end)
		end)
	end
end

local function onPlayerAdded(player: Player)
	player:SetAttribute("Stardust", LobbyConfig.PlaceholderStardust)
	setStreamingFocus(player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
end

local function onSpawnRequested(player: Player)
	local now = os.clock()
	if now - (lastSpawnRequest[player] or 0) < SPAWN_COOLDOWN then
		return
	end
	lastSpawnRequest[player] = now
	if player.Character == nil then
		spawnCharacter(player)
	end
end

-- Spieler, die von der Insel fallen, werden ohne Tod zurückgesetzt.
local function startVoidWatch()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < VOID_CHECK_INTERVAL then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if character and root and root.Position.Y < LobbyConfig.VoidHeight then
				local spawnCFrame = getSpawnCFrame()
				if spawnCFrame then
					root.AssemblyLinearVelocity = Vector3.zero
					character:PivotTo(spawnCFrame)
				end
			end
		end
	end)
end

function PlayerService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastSpawnRequest[player] = nil
	end)

	Net.event(Net.Events.RequestSpawn).OnServerEvent:Connect(onSpawnRequested)
	startVoidWatch()
end

return PlayerService
