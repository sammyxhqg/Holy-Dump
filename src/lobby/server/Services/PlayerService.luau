--!strict
-- Spieler-Lebenszyklus in der Lobby:
--  * kein automatischer Spawn – der Avatar erscheint erst nach "Spielen"
--  * Streaming um die Lobby, solange der Spieler im Title Screen ist
--  * Respawn nach Tod und sanftes Zurücksetzen beim Fall ins Leere
--  * Sternenstaub & Fortschritt kommen aus dem DataService (Spieler-Attribute)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyConfig = require(Shared.Config.Lobby)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)

local SharedServer = game:GetService("ServerScriptService"):WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local DataService = require(SharedServer.Data.DataService)
local Travel = require(SharedServer.Travel)

local SPAWN_COOLDOWN = 2
local VOID_CHECK_INTERVAL = 0.5
-- Einstiegs-Funnel: nach diesem Level zählt die Sternwarte als "erreicht"
local FIRST_LEVEL = "1-1"
-- Rückkehr aus einem Level: so lange wartet der Spawn höchstens auf den Spielstand (er
-- entscheidet, ob es auf die Weltkarte oder – beim allerersten Mal – in die Sternwarte geht).
-- Deutlich unter der Frist, nach der der Client den Spawn aufgibt.
local RETURN_DATA_WAIT = 6

local PlayerService = {}

-- (Spieler) steht in der begehbaren Sternwarte und hat das erste Level geschafft –
-- hier beginnt z. B. die Runde mit Pip (OnboardingService)
PlayerService.LobbyReached = Signal.new() :: Signal.Signal<Player>

local lastSpawnRequest: { [Player]: number } = {}

-- Andere Services (Weltkarte, Riss-Portal, Himmelsinsel) können den Spawnpunkt eines
-- Spielers bestimmen: der erste Resolver, der etwas liefert, gewinnt. Liefern alle nil,
-- gilt der normale Lobby-Spawn.
local spawnResolvers: { (player: Player) -> CFrame? } = {}

function PlayerService.addSpawnResolver(resolver: (player: Player) -> CFrame?)
	table.insert(spawnResolvers, resolver)
end

-- (alter Name, von der Weltkarte benutzt)
PlayerService.setSpawnResolver = PlayerService.addSpawnResolver

local function getLobbySpawn(): CFrame?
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

-- (zweiter Wert: true = ein anderer Service hat den Ort bestimmt, also nicht der Lobby-Spawn)
local function getSpawnCFrame(player: Player): (CFrame?, boolean)
	for _, resolver in spawnResolvers do
		local custom = resolver(player)
		if custom then
			return custom, true
		end
	end
	return getLobbySpawn(), false
end

-- Kommt der Spieler gerade aus einem Level zurück? (dann gibt es keinen Title Screen)
local function isReturning(player: Player): boolean
	local arrival = Travel.arrivalData(player)
	return arrival ~= nil and arrival.ReturnFrom ~= nil
end

-- Einstiegs-Funnel: der Spieler steht in der begehbaren Sternwarte. Zählt erst, wenn das
-- erste Level geschafft ist (auch von der Weltkarte aus gemeldet, siehe MapService).
function PlayerService.reachedLobby(player: Player)
	local data = DataService.get(player)
	local first = data and data.Levels[FIRST_LEVEL]
	if first and first.Completed then
		Analytics.funnel(player, "LobbyReached")
		PlayerService.LobbyReached:Fire(player)
	end
end

-- Normaler Lobby-Spawn (z. B. für die Rückkehr von der Weltkarte)
function PlayerService.lobbySpawn(): CFrame?
	return getLobbySpawn()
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

	local spawnCFrame, elsewhere = getSpawnCFrame(player)
	if spawnCFrame then
		-- Ziel kann weit weg liegen (Weltkarte): erst die Umgebung streamen
		pcall(player.RequestStreamAroundAsync, player, spawnCFrame.Position, 5)
		character:PivotTo(spawnCFrame)
	end
	if not elsewhere then
		PlayerService.reachedLobby(player)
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
	-- Einstiegs-Funnel: "Spielen" im Title Screen (wer aus einem Level kommt, hat keinen)
	if not isReturning(player) then
		Analytics.funnel(player, "PlayPressed")
	elseif not DataService.get(player) then
		-- der Ladebildschirm steht noch: kurz auf den Spielstand warten, damit der
		-- Landeplatz feststeht, bevor die Figur erscheint (MapService)
		DataService.waitFor(player, RETURN_DATA_WAIT)
	end
	if player.Character == nil then
		spawnCharacter(player)
	end
end

-- Einstiegs-Funnel: Spielstand geladen, der Title Screen steht
local function onProfileLoaded(player: Player)
	if not isReturning(player) then
		Analytics.funnel(player, "TitleScreen")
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
				local spawnCFrame = getSpawnCFrame(player)
				if spawnCFrame then
					root.AssemblyLinearVelocity = Vector3.zero
					character:PivotTo(spawnCFrame)
				end
			end
		end
	end)
end

function PlayerService.start()
	-- Fokus-Position für den Ladebildschirm (JoinPreload streamt sofort darum)
	local focus = workspace:FindFirstChild(LobbyConfig.StreamingFocusName, true)
	if focus and focus:IsA("BasePart") then
		workspace:SetAttribute(LobbyConfig.StreamingFocusAttribute, focus.Position)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastSpawnRequest[player] = nil
	end)

	Net.on(Net.Events.RequestSpawn, onSpawnRequested)
	startVoidWatch()

	DataService.ProfileLoaded:Connect(onProfileLoaded)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			onProfileLoaded(player)
		end
	end
end

return PlayerService
