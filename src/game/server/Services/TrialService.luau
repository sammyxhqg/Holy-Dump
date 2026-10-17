--!strict
-- Zeitjagd: die Story-Level im Ranked-Modus (Kennung "trial:<Level>"). Ein Sonderlauf des
-- LevelService für einen Spieler:
--   * ohne Sternwesen-Boni (alle laufen mit denselben Fähigkeiten)
--   * Checkpoints zählen nur der Reihe nach, die Zeit misst der Server; die Bewegung wird auf
--     Plausibilität geprüft – auffällige Läufe werden nicht gewertet und geloggt
--   * Bestzeit im Spielstand, Weltrangliste pro Level (ArenaBoard)
--   * Geister: der Client zeichnet seinen Lauf auf; bei neuer Bestzeit nimmt der Server die
--     Aufzeichnung an (Dauer muss zur gemessenen Zeit passen) und speichert sie getrennt vom
--     Spielstand. Beim Start bekommt der Client den Geist, gegen den er läuft – den eigenen
--     oder den eines Spielers aus der Rangliste.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaPlace = require(Shared.Util.ArenaPlace)
local Config = require(Shared.Config.Arena)
local GhostCodec = require(Shared.Gameplay.GhostCodec)
local Levels = require(Shared.Config.Levels)
local Movement = require(Shared.Config.Movement)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local ArenaBoard = require(SharedServer.ArenaBoard)
local AuditLog = require(SharedServer.AuditLog)
local DataService = require(SharedServer.Data.DataService)
local Progress = require(SharedServer.Progress)
local Travel = require(SharedServer.Travel)

local LevelService = require(script.Parent.LevelService)

type Stored = { Time: number, Name: string, Data: buffer }

local GHOST_STORE = "SF_Ghosts"
local Trial = Config.Trial

local TrialService = {}

local mock = RunService:IsStudio() and Places.StudioMockData
local memory: { [string]: Stored } = {}
-- Läufe, deren Aufzeichnung der Server noch erwartet (Spieler -> Level und gemessene Zeit)
local awaiting: { [Player]: { Level: string, Time: number } } = {}
-- Bewegungsprüfung des laufenden Laufs
local watch: { [Player]: { Last: Vector3?, Fast: boolean, Strikes: number, Excused: number } } = {}

local function levelOf(id: string): string?
	if string.sub(id, 1, #Trial.Prefix) ~= Trial.Prefix then
		return nil
	end
	local level = string.sub(id, #Trial.Prefix + 1)
	return if Levels.ById[level] then level else nil
end

local function ghostKey(level: string, userId: number): string
	return `{level}:{userId}`
end

local function readGhost(level: string, userId: number): Stored?
	local key = ghostKey(level, userId)
	if mock then
		return memory[key]
	end
	local ok, value = pcall(function()
		return DataStoreService:GetDataStore(GHOST_STORE):GetAsync(key)
	end)
	if ok and type(value) == "table" and typeof(value.Data) == "buffer" and type(value.Time) == "number" then
		return value :: any
	end
	return nil
end

local function writeGhost(level: string, userId: number, stored: Stored)
	local key = ghostKey(level, userId)
	if mock then
		memory[key] = stored
		return
	end
	local ok, err = pcall(function()
		DataStoreService:GetDataStore(GHOST_STORE):SetAsync(key, stored)
	end)
	if not ok then
		warn(`[TrialService] Geist nicht gespeichert ({key}): {err}`)
	end
end

local function build(id: string): Model?
	local level = levelOf(id)
	local folder = ServerStorage:FindFirstChild("Levels")
	local template = level and folder and folder:FindFirstChild(level)
	if not template or not template:IsA("Model") then
		warn(`[TrialService] Level fehlt für {id}`)
		return nil
	end
	local model = template:Clone()
	model:SetAttribute("Trial", true)
	model:SetAttribute("TrialLevel", level)
	model:SetAttribute("StrictCheckpoints", true)
	return model
end

-- Geist für diesen Lauf an den Client: der gewünschte Gegner, sonst die eigene Bestzeit
local function sendGhost(player: Player, level: string)
	local arrival = Travel.arrivalData(player)
	local wanted = arrival and arrival.Ghost
	local userId = if type(wanted) == "number" and wanted > 0 then wanted else player.UserId
	local stored = readGhost(level, userId)
	if not stored and userId ~= player.UserId then
		userId = player.UserId
		stored = readGhost(level, userId)
	end
	if player.Parent ~= Players then
		return
	end
	Net.event(Net.Events.TrialState):FireClient(player, {
		Type = "Trial",
		Level = level,
		Rate = Trial.GhostRate,
		Ghost = if stored
			then { UserId = userId, Name = stored.Name, Time = stored.Time, Data = stored.Data }
			else nil,
	})
end

local function finish(context): { [Player]: { [string]: any } }
	local level = levelOf(context.Id)
	local extras: { [Player]: { [string]: any } } = {}
	if not level then
		return extras
	end
	local board = ArenaBoard.trialName(level)
	for player in context.Sessions do
		local guard = watch[player]
		local valid = guard == nil or guard.Strikes < Config.AntiCheat.Strikes
		local time = context.Time
		local result: { [string]: any } = { Trial = true, TrialLevel = level, Valid = valid }
		if not valid then
			AuditLog.write(player.UserId, "TrialInvalid", { Level = level, Time = time })
		else
			local best = time
			local newBest = false
			local saved = DataService.update(player, function(data)
				local old = data.Arena.Trials[level]
				if old == nil or time < old then
					data.Arena.Trials[level] = time
					newBest = true
				else
					best = old
				end
			end)
			result.BestTime = best
			result.NewBest = newBest
			if newBest then
				ArenaBoard.submit(board, player.UserId, time * 1000, true)
				-- die Aufzeichnung dieses Laufs wird der neue Geist
				awaiting[player] = { Level = level, Time = time }
				result.GhostWanted = true
			end
			result.TrialRank = ArenaBoard.rank(board, player.UserId, Trial.BoardSize, true)
			AuditLog.write(player.UserId, "Trial", { Level = level, Time = time, Best = newBest })
			if saved then
				Progress.report(player, "TrialDone", 1, level)
				if newBest then
					Progress.report(player, "TrialBest", 1, level)
				end
			end
		end
		extras[player] = result
	end
	return extras
end

-- Der Client liefert die Aufzeichnung seines Bestzeit-Laufs
local function onGhost(player: Player, action: unknown, data: unknown)
	local expected = awaiting[player]
	if action ~= "Ghost" or not expected or typeof(data) ~= "buffer" then
		return
	end
	awaiting[player] = nil
	local ghost = GhostCodec.decode(data :: buffer, Trial.GhostMax * Trial.GhostRate + 20)
	if not ghost or ghost.Rate ~= Trial.GhostRate then
		return
	end
	-- die Aufzeichnung muss so lang sein wie die Zeit, die der Server gemessen hat
	if math.abs(GhostCodec.duration(ghost) - expected.Time) > 2 then
		AuditLog.write(player.UserId, "GhostRejected", {
			Level = expected.Level,
			Time = expected.Time,
			Length = GhostCodec.duration(ghost),
		})
		return
	end
	writeGhost(expected.Level, player.UserId, {
		Time = expected.Time,
		Name = player.DisplayName,
		Data = data :: buffer,
	})
	Net.event(Net.Events.TrialState):FireClient(player, { Type = "Saved" })
end

-- Bewegungsprüfung: Tempo und Positionssprünge während eines Laufs
local function guardStep(interval: number)
	local level = LevelService.getLevel()
	if not level or level:GetAttribute("Trial") ~= true then
		return
	end
	local limit = math.max(Movement.SprintSpeed, Movement.LongJumpSpeed) * Config.AntiCheat.SpeedSlack
		+ Config.AntiCheat.BoostSlack * 0.25
	local clock = os.clock()
	for _, player in LevelService.players() do
		local guard = watch[player]
		if not guard then
			guard = { Last = nil, Fast = false, Strikes = 0, Excused = clock + 2 }
			watch[player] = guard
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			guard.Last = nil
			continue
		end
		local last = guard.Last
		guard.Last = root.Position
		if not last or clock < guard.Excused or LevelService.isBubbled(player) then
			guard.Fast = false
			continue
		end
		local delta = root.Position - last
		local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
		if flat > Config.AntiCheat.Teleport then
			guard.Strikes += 1
		elseif flat / interval > limit then
			-- erst zwei zu schnelle Messungen hintereinander zählen
			if guard.Fast then
				guard.Strikes += 1
				guard.Fast = false
			else
				guard.Fast = true
			end
		else
			guard.Fast = false
		end
	end
end

local Special: LevelService.Special = {
	owns = function(id: string): boolean
		return string.sub(id, 1, #Trial.Prefix) == Trial.Prefix
	end,
	build = build,
	allowed = function(_player: Player, data: any, id: string, _withParty: boolean): boolean
		-- nur Level, die man im Abenteuer schon geschafft hat
		local level = levelOf(id)
		local progress = level and data.Levels[level]
		return progress ~= nil and progress.Completed == true
	end,
	finish = finish,
	again = function(id: string): string?
		return id
	end,
	studio = function(): string?
		local level = Places.StudioArena.Trial
		return if level and Levels.ById[level] then Trial.Prefix .. level else nil
	end,
	-- Analytics: Pfad "Trial", Kennung = Level
	track = function(id: string)
		local level = levelOf(id)
		return if level then { Path = "Trial", Id = level } else nil
	end,
}

function TrialService.start()
	LevelService.setSpecial(Special)
	-- in der Zeitjagd wirken keine Sternwesen-Boni (im Arena-Place gilt das immer)
	LevelService.LevelLoaded:Connect(function(level)
		if not ArenaPlace.active() then
			workspace:SetAttribute("SF_NoBonuses", if level:GetAttribute("Trial") == true then true else nil)
		end
	end)
	LevelService.RunStarted:Connect(function(player)
		watch[player] = nil
		awaiting[player] = nil
		local level = LevelService.getLevel()
		local id = level and level:GetAttribute("TrialLevel")
		if type(id) == "string" then
			task.spawn(sendGhost, player, id)
		end
	end)
	-- nach einem Wiedereinstieg gilt kurz eine Schonfrist
	LevelService.PlayerRespawned:Connect(function(player)
		local guard = watch[player]
		if guard then
			guard.Excused = os.clock() + 1.6
			guard.Last = nil
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		watch[player] = nil
		awaiting[player] = nil
	end)
	Net.on(Net.Events.TrialAction, onGhost)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= Config.AntiCheat.Interval then
			guardStep(elapsed)
			elapsed = 0
		end
	end)
end

return TrialService
