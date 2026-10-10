--!strict
-- Ablauf eines Levels auf dem Server:
--   Laden (Model aus ServerStorage.Levels), Spawn, Checkpoints, Sammeln,
--   Tod/Respawn, Zeitmessung, Ziel, Ergebnis speichern, Neustart/Lobby.
-- Clients melden Berührungen, der Server prüft Abstand und Zustand.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LevelTags = require(Shared.Config.LevelTags)
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Progress = require(Shared.Gameplay.Progress)
local Ragdoll = require(Shared.Gameplay.Ragdoll)
local Signal = require(Shared.Util.Signal)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local DataService = require(SharedServer.Data.DataService)
local Travel = require(SharedServer.Travel)

type Session = {
	checkpoint: CFrame,
	checkpointOrder: number,
	collected: { [string]: boolean },
	stardust: number,
	shards: { [string]: boolean },
	message: boolean,
	startTime: number,
	begun: boolean, -- Client hat das Level vollständig geladen, Zeit läuft
	finished: boolean,
	deaths: number,
	pausedAt: number?, -- Zeitpunkt der aktuellen Pause
	dying: boolean?, -- Sturz-Animation läuft, Wiedereinstieg steht bevor
}

-- Dauer der Sturz-Inszenierung bis zum Wiedereinstieg (Sekunden)
local DEATH_DELAY = 1.5
local DEATH_DELAY_VOID = 1.2

local LevelService = {}

LevelService.LevelLoaded = Signal.new() :: Signal.Signal<Model>
LevelService.PlayerRespawned = Signal.new() :: Signal.Signal<Player>
-- Neuer Lauf (Start oder Neustart): andere Services setzen ihren Zustand zurück
LevelService.RunStarted = Signal.new() :: Signal.Signal<Player>
-- Ein Spieler ist gestorben (Abgrund, Gegner, Hindernis ...), vor dem Wiedereinstieg
LevelService.Died = Signal.new() :: Signal.Signal<Player, string>

local levelId: string? = nil
local level: Model? = nil
local startCFrame = CFrame.new(0, 10, 0)
local sessions: { [Player]: Session } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.LevelState):FireClient(player, payload)
end

local function nearCharacter(player: Player, part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local reach = LevelTags.TouchTolerance + part.Size.Magnitude / 2
	return (root.Position - part.Position).Magnitude <= reach
end

local function inLevel(instance: Instance): boolean
	return level ~= nil and instance:IsDescendantOf(level)
end

local function findPickup(id: string): BasePart?
	if not level then
		return nil
	end
	for _, tag in { LevelTags.Stardust, LevelTags.Shard, LevelTags.Message } do
		for _, part in CollectionService:GetTagged(tag) do
			if
				part:IsA("BasePart")
				and inLevel(part)
				and part:GetAttribute(LevelTags.PickupIdAttribute) == id
			then
				return part
			end
		end
	end
	return nil
end

-- Spawnpunkt auf den Boden setzen: Marker liegen teils mitten in der Luft
-- (Checkpoint-Zonen), der Spieler soll aber stehen statt herunterzufallen.
local STAND_HEIGHT = 3.2

local function standCFrame(marker: CFrame): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level :: Instance }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(marker.Position + Vector3.new(0, 2, 0), Vector3.new(0, -40, 0), params)
	local position = if hit then hit.Position + Vector3.new(0, STAND_HEIGHT, 0) else marker.Position
	return CFrame.new(position) * marker.Rotation
end

local function loadLevel(id: string): boolean
	local folder = ServerStorage:FindFirstChild("Levels")
	local template = folder and folder:FindFirstChild(id)
	if not template or not template:IsA("Model") then
		warn(`[LevelService] Level-Model fehlt: ServerStorage.Levels.{id}`)
		return false
	end
	local clone = template:Clone()
	clone.Name = "Level"
	clone:SetAttribute("LevelId", id)

	-- Eindeutige Ids für Sammelobjekte vergeben
	local counter = 0
	for _, part in clone:GetDescendants() do
		if
			CollectionService:HasTag(part, LevelTags.Stardust)
			or CollectionService:HasTag(part, LevelTags.Shard)
			or CollectionService:HasTag(part, LevelTags.Message)
		then
			counter += 1
			part:SetAttribute(LevelTags.PickupIdAttribute, tostring(counter))
		end
		if CollectionService:HasTag(part, LevelTags.Start) and part:IsA("BasePart") then
			startCFrame = part.CFrame
		end
	end

	-- Der Client wartet, bis so viele Teile angekommen sind (siehe client/LevelReady)
	clone:SetAttribute("DescendantCount", #clone:GetDescendants())
	clone.Parent = workspace
	level = clone
	levelId = id
	startCFrame = standCFrame(startCFrame)
	LevelService.LevelLoaded:Fire(clone)
	return true
end

local function newSession(): Session
	return {
		checkpoint = startCFrame,
		checkpointOrder = 0,
		collected = {},
		stardust = 0,
		shards = {},
		message = false,
		startTime = now(),
		begun = false,
		finished = false,
		deaths = 0,
	}
end

local function sendStart(player: Player, session: Session)
	local data = DataService.get(player)
	local progress = data and data.Levels[levelId :: string]
	send(player, {
		Type = "Start",
		LevelId = levelId,
		StartTime = session.startTime,
		Spawn = session.checkpoint,
		-- schon früher gefundene Scherben/Botschaft (werden als "Geist" angezeigt)
		KnownShards = progress and progress.Shards or {},
		KnownMessage = progress and progress.Message or false,
		BestTime = progress and progress.BestTime,
	})
end

local function placeCharacter(player: Player, cframe: CFrame)
	local character = player.Character
	if character then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
		character:PivotTo(cframe)
	end
end

local function spawnPlayer(player: Player, cframe: CFrame)
	if not player.Character or not player.Character:FindFirstChildOfClass("Humanoid") then
		player:LoadCharacter()
	end
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		player:LoadCharacter()
	end
	-- nach der Todes-Animation: Gelenke wieder fassen, bevor die Figur versetzt wird
	local current = player.Character
	if current and Ragdoll.isLimp(current) then
		Ragdoll.set(current, false)
	end
	placeCharacter(player, cframe)
	-- Der Client besitzt die Physik seiner Figur: er setzt Position, Blickrichtung
	-- und Geschwindigkeit selbst (sonst fällt er mit altem Schwung weiter)
	send(player, { Type = "Respawn", Spawn = cframe })
	LevelService.PlayerRespawned:Fire(player)
end

local function startRun(player: Player)
	local session = newSession()
	sessions[player] = session
	-- Merken, wo der Spieler auf der Weltkarte wieder auftaucht (auch bei Abbruch)
	if levelId and Levels.ById[levelId] then
		local id = levelId
		DataService.update(player, function(data)
			data.LastLevel = id
		end)
	end
	LevelService.RunStarted:Fire(player)
	spawnPlayer(player, session.checkpoint)
	sendStart(player, session)
end

-- Tod: zurück zum letzten Checkpoint (Client blendet kurz ab)
function LevelService.kill(player: Player, reason: string)
	local session = sessions[player]
	if not session or session.finished or session.dying then
		return
	end
	session.dying = true
	session.deaths += 1
	-- so lange zeigt der Client den Sturz (Kamera bleibt stehen, Figur fällt)
	local delay = if reason == "Void" then DEATH_DELAY_VOID else DEATH_DELAY
	-- die Figur fällt schlaff (für alle sichtbar; der Client macht es bei sich sofort)
	local character = player.Character
	if character then
		Ragdoll.set(character, true)
	end
	send(player, { Type = "Died", Reason = reason, Delay = delay })
	LevelService.Died:Fire(player, reason)
	task.delay(delay, function()
		if sessions[player] == session then
			session.dying = false
			spawnPlayer(player, session.checkpoint)
		end
	end)
end

local function onCollect(player: Player, id: unknown)
	local session = sessions[player]
	if not session or session.finished or type(id) ~= "string" or session.collected[id] then
		return
	end
	local part = findPickup(id)
	if not part or not nearCharacter(player, part) then
		return
	end
	session.collected[id] = true

	local kind: string
	if CollectionService:HasTag(part, LevelTags.Shard) then
		kind = "Shard"
		local shardId = part:GetAttribute("ShardId")
		session.shards[if type(shardId) == "string" then shardId else id] = true
	elseif CollectionService:HasTag(part, LevelTags.Message) then
		kind = "Message"
		session.message = true
	else
		kind = "Stardust"
		local value = part:GetAttribute("Value")
		session.stardust += if type(value) == "number" then value else 1
	end
	Net.event(Net.Events.Collected):FireClient(player, id, kind, session.stardust)
end

local function onCheckpoint(player: Player, order: unknown)
	local session = sessions[player]
	if not session or session.finished or type(order) ~= "number" or order <= session.checkpointOrder then
		return
	end
	for _, part in CollectionService:GetTagged(LevelTags.Checkpoint) do
		if part:IsA("BasePart") and inLevel(part) and part:GetAttribute("Order") == order then
			if nearCharacter(player, part) then
				session.checkpointOrder = order
				session.checkpoint = standCFrame(part.CFrame)
				send(player, { Type = "Checkpoint", Order = order })
			end
			return
		end
	end
end

local function nextLevelId(id: string): string?
	local current = Levels.ById[id]
	if not current then
		return nil
	end
	for _, def in Levels.List do
		if def.World == current.World and def.Order == current.Order + 1 then
			return def.Id
		end
	end
	return nil
end

local finish: (player: Player, session: Session, secretExit: boolean) -> ()

local function onGoal(player: Player)
	local session = sessions[player]
	if not session or session.finished or not levelId then
		return
	end
	-- Ein Level kann mehrere Ziele haben (normales Tor + geheimer Ausgang):
	-- es zählt das, an dem der Spieler steht.
	local goalPart: BasePart? = nil
	for _, part in CollectionService:GetTagged(LevelTags.Goal) do
		if part:IsA("BasePart") and inLevel(part) and nearCharacter(player, part) then
			goalPart = part
			break
		end
	end
	if not goalPart then
		return
	end
	finish(player, session, goalPart:GetAttribute("Secret") == true)
end

function finish(player: Player, session: Session, secretExit: boolean)
	session.finished = true
	local time = now() - session.startTime
	local id = levelId :: string
	local def = Levels.ById[id]

	local result = {
		Type = "Result",
		LevelId = id,
		Time = time,
		BestTime = time,
		NewBest = true,
		Stardust = session.stardust,
		Shards = session.shards,
		ShardsTotal = def and def.Shards or 3,
		Message = session.message,
		MessageKey = def and def.MessageKey,
		Deaths = session.deaths,
		NextLevel = nextLevelId(id),
		SecretExit = secretExit,
		Unlocked = {} :: { string }, -- durch diesen Abschluss neu freigeschaltete Level
	}

	DataService.update(player, function(data)
		local before = Progress.unlockedSet(DataService.snapshot(data))
		local progress = DataService.levelProgress(data, id)
		if secretExit then
			data.Secrets[id] = true
		end
		progress.Completed = true
		for shardId in session.shards do
			progress.Shards[shardId] = true
		end
		progress.Message = progress.Message or session.message
		if progress.BestTime == nil or time < progress.BestTime then
			progress.BestTime = time
		else
			result.NewBest = false
		end
		result.BestTime = progress.BestTime
		data.Stardust += session.stardust
		data.Stats.Deaths += session.deaths
		for unlockedId in Progress.unlockedSet(DataService.snapshot(data)) do
			if not before[unlockedId] then
				table.insert(result.Unlocked, unlockedId)
			end
		end
	end)
	send(player, result)
end

local function unloadLevel()
	if level then
		level:Destroy()
		level = nil
	end
end

local function onAction(player: Player, action: unknown)
	local session = sessions[player]
	if action == "Restart" then
		startRun(player)
	elseif action == "Begin" and session and not session.begun then
		-- Level ist beim Client vollständig geladen: erst jetzt läuft die Zeit
		session.begun = true
		session.startTime = now()
		send(player, { Type = "Resumed", StartTime = session.startTime })
	elseif action == "Pause" and session and not session.finished then
		session.pausedAt = session.pausedAt or now()
	elseif action == "Resume" and session and session.pausedAt then
		-- Pausenzeit zählt nicht zur Levelzeit
		session.startTime += now() - session.pausedAt
		session.pausedAt = nil
		send(player, { Type = "Resumed", StartTime = session.startTime })
	elseif action == "Next" and levelId then
		local nextId = nextLevelId(levelId)
		local data = DataService.get(player)
		if not nextId or not data or not DataService.isUnlocked(data, nextId) then
			return
		end
		if RunService:IsStudio() then
			-- Studio: kein Teleport möglich, nächstes Level direkt hier laden
			unloadLevel()
			if loadLevel(nextId) then
				startRun(player)
			end
		else
			Travel.toLevel(player, nextId)
		end
	elseif action == "Lobby" then
		local ok, err = Travel.toLobby(player, levelId, session ~= nil and session.finished)
		if not ok then
			warn(`[LevelService] Zurück zur Lobby nicht möglich: {err}`)
			send(player, {
				Type = "TravelFailed",
				Reason = if RunService:IsStudio() then "travel.studio" else "travel.error.failed",
			})
		end
	end
end

local function resolveLevelFor(player: Player): string?
	if RunService:IsStudio() then
		local arrival = Travel.arrivalData(player)
		return arrival and arrival.LevelId or Places.StudioTestLevel
	end
	local arrival = Travel.arrivalData(player)
	return arrival and arrival.LevelId
end

local function onPlayerAdded(player: Player)
	local id = resolveLevelFor(player)
	-- In Studio dürfen auch reine Test-Level (ohne Config-Eintrag) geladen werden
	if not id or (not Levels.ById[id] and not RunService:IsStudio()) then
		Travel.toLobby(player)
		return
	end
	local data = DataService.waitFor(player, 20)
	if not data then
		return
	end
	-- Freischaltung prüfen (im Studio-Testmodus dürfen alle Level getestet werden)
	if not RunService:IsStudio() and not DataService.isUnlocked(data, id) then
		Travel.toLobby(player)
		return
	end
	if not level then
		if not loadLevel(id) then
			Travel.toLobby(player)
			return
		end
	end
	startRun(player)
end

-- Fall ins Leere
local function watchVoid()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.25 or not level then
			return
		end
		elapsed = 0
		local void = level:GetAttribute("VoidHeight")
		local height = if type(void) == "number" then void else LevelTags.DefaultVoidHeight
		for player, session in sessions do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and root.Position.Y < height and not session.finished then
				LevelService.kill(player, "Void")
			end
		end
	end)
end

-- Wiedereinstiegspunkt setzen (z. B. zwischen den Phasen eines Bosskampfs)
function LevelService.setCheckpoint(player: Player, cframe: CFrame)
	local session = sessions[player]
	if session then
		session.checkpoint = cframe
	end
end

-- Belohnung außerhalb von Sammelobjekten (z. B. Sternenregen nach dem Boss)
function LevelService.award(player: Player, stardust: number, shardId: string?)
	local session = sessions[player]
	if not session or session.finished then
		return
	end
	session.stardust += stardust
	if shardId then
		session.shards[shardId] = true
	end
	send(player, { Type = "Award", Stardust = session.stardust, Shard = shardId })
end

-- Level ohne Sternentor abschließen (Bosskampf gewonnen)
function LevelService.complete(player: Player)
	local session = sessions[player]
	if session and not session.finished and levelId then
		finish(player, session, false)
	end
end

function LevelService.players(): { Player }
	local list = {}
	for player, session in sessions do
		if not session.finished then
			table.insert(list, player)
		end
	end
	return list
end

function LevelService.getLevel(): Model?
	return level
end

function LevelService.getSession(player: Player): Session?
	return sessions[player]
end

function LevelService.start()
	Net.event(Net.Events.Collect).OnServerEvent:Connect(onCollect)
	Net.event(Net.Events.Checkpoint).OnServerEvent:Connect(onCheckpoint)
	Net.event(Net.Events.ReachGoal).OnServerEvent:Connect(onGoal)
	Net.event(Net.Events.LevelAction).OnServerEvent:Connect(onAction)
	Net.event(Net.Events.Died).OnServerEvent:Connect(function(player, reason)
		LevelService.kill(player, if type(reason) == "string" then reason else "Hazard")
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
	watchVoid()
end

return LevelService
