--!strict
-- Arena-Tor in der Lobby: alles rund um Rang und Saison, was nicht Matchmaking ist
-- (das macht QueueService; beide teilen sich das Remote QueueAction).
--   * Saisonwechsel beim Laden: Belohnungen der abgelaufenen Saison, sanfter Reset
--   * nachträglicher Abzug für Spieler, die ein gewertetes Match durch Verbindungsabbruch
--     verlassen haben (der Arena-Server hat es im MemoryStore vermerkt)
--   * Stand fürs Arena-Menü: Ränge je Modus, Saison und ihre Belohnungen, Kosmetik, Zeitjagd
--   * Kosmetik anlegen; Rang, Titel, Namensfarbe und Aura stehen als Attribute am Spieler –
--     daraus machen die Clients das Abzeichen über dem Kopf (BadgeController), der Rang steht
--     zusätzlich in der Spielerliste
--   * Ranglisten: Galaxie-Top-100 je Modus, Zeitjagd je Level; Tafeln am Tor
--   * Zeitjagd starten (Teleport in den Gameplay-Place, optional gegen einen Geist)
--   * Rückkehr aus der Arena: vor das Tor, bei "Nochmal" gleich wieder anstellen

local CollectionService = game:GetService("CollectionService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaCore = require(Shared.Gameplay.ArenaCore)
local Config = require(Shared.Config.Arena)
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local RankCore = require(Shared.Gameplay.RankCore)
local Ranks = require(Shared.Config.Ranks)
local Seasons = require(Shared.Config.Seasons)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local ArenaBoard = require(SharedServer.ArenaBoard)
local AuditLog = require(SharedServer.AuditLog)
local Cosmetics = require(SharedServer.Cosmetics)
local DataService = require(SharedServer.Data.DataService)
local Travel = require(SharedServer.Travel)

local PlayerService = require(script.Parent.PlayerService)
local QueueService = require(script.Parent.QueueService)

local AREA_TAG = "SF_Area"
local BOARD_SECONDS = 60
local ROMAN = { "I", "II", "III" }
-- Überschriften der Rangtafel am Tor (eine Tafel für alle Sprachen)
local BOARD_TITLES = {
	ConstellationWar = "CONSTELLATION WAR",
	CometChase = "COMET CHASE",
	Skyquake = "SKYQUAKE",
	MoonBall = "MOON BALL",
}

local ArenaGateService = {}

local names: { [number]: string } = {}
local returning: { [Player]: boolean } = {}
local lastBoard: { [Player]: number } = {}
local departing: { [Player]: boolean } = {} -- Zeitjagd gestartet, Reise läuft

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.QueueState):FireClient(player, payload)
end

local function resolveName(userId: number): string
	local cached = names[userId]
	if cached then
		return cached
	end
	local online = Players:GetPlayerByUserId(userId)
	local name = if online then online.DisplayName else nil
	if not name then
		local ok, result = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		if not ok or type(result) ~= "string" then
			return "?" -- (nicht merken: eine kurze Störung soll den Namen nicht für immer verdecken)
		end
		name = result
	end
	names[userId] = name :: string
	return name :: string
end

---------------------------------------------------------------------------
-- Abzeichen: Attribute am Spieler und Spielerliste
---------------------------------------------------------------------------

local function publish(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local arena = data.Arena
	local best = ArenaCore.bestStanding(arena)
	local attributes = Config.Attributes
	player:SetAttribute(attributes.Rank, if best then `{best.Rank}:{best.Division}` else nil)

	Cosmetics.publish(player, data)

	-- Spielerliste: Rang als Text
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end
	local value = stats:FindFirstChild("Rank")
	if not value then
		value = Instance.new("StringValue")
		value.Name = "Rank"
		value.Parent = stats
	end
	if value:IsA("StringValue") then
		value.Value = if best
			then (if best.Division > 0 then `{best.Rank} {ROMAN[best.Division]}` else best.Rank)
			else "–"
	end
end

---------------------------------------------------------------------------
-- Stand fürs Menü
---------------------------------------------------------------------------

local function seasonPayload(arena: ArenaCore.Data): { [string]: any }?
	local now = os.time()
	local season = Seasons.current(now) or Seasons.latest(now)
	if not season then
		return nil
	end
	local rewards = {}
	for _, rank in Ranks.List do
		local items = {}
		for _, id in season.Rewards[rank.Id] or {} do
			local cosmetic = Seasons.CosmeticById[id]
			table.insert(items, {
				Id = id,
				Kind = cosmetic.Kind,
				Owned = arena.Unlocked[id] == true,
			})
		end
		table.insert(rewards, { Rank = rank.Id, Items = items })
	end
	return {
		Number = season.Number,
		Active = Seasons.current(now) ~= nil,
		-- Restzeit statt Datum: die Uhr des Clients muss nicht stimmen
		Left = math.max(0, season.End - now),
		Length = season.End - season.Start,
		Rewards = rewards,
	}
end

local function sendState(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local arena = data.Arena
	local now = os.time()
	local modes = {}
	for id, state in arena.Modes do
		modes[id] = {
			Standing = RankCore.standing(state),
			Placed = state.Placed,
			Need = state.Need,
			Matches = state.Matches,
			Wins = state.Wins,
			Peak = state.Peak,
		}
	end
	local allowed, reason = ArenaCore.canRanked(arena, now)
	send(player, {
		Type = "State",
		Open = Places.Arena ~= 0 or RunService:IsStudio(),
		Ranked = allowed,
		RankedReason = reason,
		LeaverLeft = math.max(0, arena.Leaver.Until - now),
		Season = seasonPayload(arena),
		Modes = modes,
		Unlocked = arena.Unlocked,
		Selected = arena.Selected,
		Titles = data.Titles,
		Trials = arena.Trials,
		Stats = arena.Stats,
		History = arena.History,
		At = workspace:GetServerTimeNow(),
	})
end

---------------------------------------------------------------------------
-- Laden: Saisonwechsel und nachträgliche Abzüge
---------------------------------------------------------------------------

local function onLoaded(player: Player)
	local closed: { ArenaCore.Closed } = {}
	local seed: { [string]: number } = {}
	DataService.update(player, function(data)
		closed = ArenaCore.rollover(data.Arena, os.time())
		-- Umstieg auf die Sternenarena 2.0: Galaxie-Spieler stehen gleich in den neuen Ranglisten
		if data.Arena.Seed then
			data.Arena.Seed = nil
			for _, mode in Ranks.Modes do
				local state = data.Arena.Modes[mode]
				local standing = state and RankCore.standing(state)
				if standing and standing.Ranked and standing.Rank == "Galaxy" then
					seed[mode] = state.Points
				end
			end
		end
	end)
	local season = Seasons.current(os.time())
	if season then
		for mode, points in seed do
			task.spawn(
				ArenaBoard.submit,
				ArenaBoard.topName(mode, season.Number),
				player.UserId,
				points,
				false
			)
		end
	end
	for _, season in closed do
		AuditLog.write(player.UserId, "ArenaSeason", {
			Season = season.Season,
			Rank = season.Rank,
			Granted = #season.Granted,
		})
		send(
			player,
			{ Type = "SeasonEnd", Season = season.Season, Rank = season.Rank, Granted = season.Granted }
		)
	end
	-- Verbindungsabbruch in einem gewerteten Match: der Abzug wird hier nachgebucht
	task.spawn(function()
		local key = tostring(player.UserId)
		local ok, note = pcall(function()
			return MemoryStoreService:GetHashMap(Config.Stores.Left):GetAsync(key)
		end)
		if ok and type(note) == "table" and type(note.Mode) == "string" and player.Parent then
			pcall(function()
				MemoryStoreService:GetHashMap(Config.Stores.Left):RemoveAsync(key)
			end)
			local ban = 0
			DataService.update(player, function(data)
				ban = ArenaCore.leave(data.Arena, note.Mode, tonumber(note.At) or os.time())
			end)
			send(player, { Type = "Leaver", Ban = ban, Points = Config.Leaver.Points })
			publish(player)
		end
	end)
	publish(player)
	sendState(player)

	-- "Nochmal" aus der Arena: gleich wieder anstellen
	local arrival = Travel.arrivalData(player)
	local requeue = arrival and arrival.Requeue
	if requeue == "Menu" then
		-- "Modus wechseln": das Arena-Menü öffnet sich gleich nach der Ankunft
		task.delay(1.5, function()
			if player.Parent then
				send(player, { Type = "OpenMenu" })
			end
		end)
	elseif type(requeue) == "string" then
		local mode, kind = string.match(requeue, "^(%w+):([RU])$")
		if mode and Config.ModeById[mode] then
			task.delay(2.5, function()
				if player.Parent then
					QueueService.requeue(player, mode, kind == "R")
				end
			end)
		end
	end
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------

local function choose(player: Player, slot: unknown, id: unknown)
	if type(slot) ~= "string" or type(id) ~= "string" then
		return
	end
	local ok = false
	DataService.update(player, function(data)
		ok = ArenaCore.select(data.Arena, data.Titles, slot, id, data.Live.Achievements.Done)
	end)
	if ok then
		publish(player)
		sendState(player)
	end
end

local function sendBoard(player: Player, kind: unknown, key: unknown)
	local now = os.clock()
	if now - (lastBoard[player] or -math.huge) < 1.5 or type(key) ~= "string" then
		return
	end
	lastBoard[player] = now
	local entries: { ArenaBoard.Entry } = {}
	local own: number? = nil
	if kind == "Top" and Config.ModeById[key] then
		local season = Seasons.current(os.time()) or Seasons.latest(os.time())
		if season then
			local name = ArenaBoard.topName(key, season.Number)
			entries = ArenaBoard.top(name, Ranks.TopSize, false)
			own = ArenaBoard.rank(name, player.UserId, Ranks.TopSize, false)
		end
	elseif kind == "Trial" and Levels.ById[key] then
		local name = ArenaBoard.trialName(key)
		entries = ArenaBoard.top(name, Config.Trial.BoardSize, true)
		own = ArenaBoard.rank(name, player.UserId, Config.Trial.BoardSize, true)
	else
		return
	end
	local list = {}
	for index, entry in entries do
		if index > 50 then
			break
		end
		table.insert(list, { UserId = entry.UserId, Name = resolveName(entry.UserId), Value = entry.Value })
	end
	if player.Parent then
		send(player, { Type = "Board", Kind = kind, Key = key, Entries = list, OwnRank = own })
	end
end

local function startTrial(player: Player, levelId: unknown, ghost: unknown)
	if type(levelId) ~= "string" or not Levels.ById[levelId] or QueueService.isQueued(player) then
		return
	end
	-- (die Level der Event-Welten haben keine Zeitjagd: sie sind nur zeitweise offen)
	if Levels.isEventWorld(Levels.ById[levelId].World) then
		return
	end
	-- (schon unterwegs: ein zweites Tippen startet keine zweite Reise)
	if departing[player] or player:GetAttribute("Teleporting") then
		return
	end
	local data = DataService.get(player)
	local progress = data and data.Levels[levelId]
	if not progress or not progress.Completed then
		return send(player, { Type = "Error", Key = "trial.error.locked" })
	end
	departing[player] = true
	send(player, { Type = "Depart", LevelId = Config.Trial.Prefix .. levelId })
	task.wait(Travel.PrepareTime)
	local ok, err = Travel.toTrial(
		player,
		Config.Trial.Prefix .. levelId,
		if type(ghost) == "number" and ghost > 0 and ghost < 2 ^ 53 then math.floor(ghost) else nil
	)
	departing[player] = nil
	if not ok and player.Parent then
		warn(`[ArenaGateService] Zeitjagd nicht möglich: {err}`)
		send(player, {
			Type = "Error",
			Key = if RunService:IsStudio() then "travel.studio" else "travel.error.failed",
		})
	end
end

local function onAction(player: Player, action: unknown, a: unknown, b: unknown, c: unknown)
	if action == "Open" then
		sendState(player)
	elseif action == "Select" then
		choose(player, a, b)
	elseif action == "Board" then
		task.spawn(sendBoard, player, a, b)
	elseif action == "Trial" then
		task.spawn(startTrial, player, a, b)
	else
		QueueService.onAction(player, action, a, b, c)
	end
end

---------------------------------------------------------------------------
-- Tafeln am Tor und Ankunft
---------------------------------------------------------------------------

local boardMode = 0

local function updateWorldBoards()
	local now = os.time()
	local season = Seasons.current(now) or Seasons.latest(now)
	if not season then
		return
	end
	-- die Rangtafel zeigt reihum die besten jedes Modus
	boardMode = boardMode % #Ranks.Modes + 1
	local mode = Ranks.Modes[boardMode]
	local entries = ArenaBoard.top(ArenaBoard.topName(mode, season.Number), 5, false)
	for _, board in CollectionService:GetTagged("SF_ArenaBoard") do
		local title = board:FindFirstChild("Title", true)
		if title and title:IsA("TextLabel") then
			title.Text = BOARD_TITLES[mode] or mode
		end
		for rank = 1, 5 do
			local line = board:FindFirstChild("Line" .. rank, true)
			if line and line:IsA("TextLabel") then
				local entry = entries[rank]
				line.Text = if entry
					then string.format("%d.  %s   %d", rank, resolveName(entry.UserId), entry.Value)
					else string.format("%d.  –", rank)
			end
		end
	end
	local days = math.max(0, math.ceil((season.End - now) / 86400))
	for _, board in CollectionService:GetTagged("SF_SeasonBoard") do
		local title = board:FindFirstChild("Title", true)
		if title and title:IsA("TextLabel") then
			title.Text = "SEASON " .. season.Number
		end
		local line = board:FindFirstChild("Line1", true)
		if line and line:IsA("TextLabel") then
			line.Text = tostring(days)
		end
	end
end

-- Platz vor dem Arena-Tor (für die Rückkehr aus einem Match)
local function gateSpawn(): CFrame?
	for _, area in CollectionService:GetTagged(AREA_TAG) do
		if area:GetAttribute("AreaId") == "Arena" then
			local anchor = area:FindFirstChild("PromptAnchor")
			local part = if anchor and anchor:IsA("BasePart")
				then anchor
				elseif area:IsA("BasePart") then area
				else nil
			if part then
				local toCentre = Vector3.new(-part.Position.X, 0, -part.Position.Z)
				local back = if toCentre.Magnitude > 1 then toCentre.Unit * 10 else Vector3.new(0, 0, 10)
				local position = part.Position + back + Vector3.new(0, 4, 0)
				return CFrame.lookAt(position, Vector3.new(part.Position.X, position.Y, part.Position.Z))
			end
		end
	end
	return nil
end

function ArenaGateService.start()
	Net.on(Net.Events.QueueAction, onAction)

	PlayerService.addSpawnResolver(function(player)
		if returning[player] then
			returning[player] = nil
			return gateSpawn()
		end
		return nil
	end)
	local function onAdded(player: Player)
		local arrival = Travel.arrivalData(player)
		local from = arrival and arrival.ReturnFrom
		if
			type(from) == "string"
			and (
				string.sub(from, 1, #Config.Prefix) == Config.Prefix
				or string.sub(from, 1, #Config.Trial.Prefix) == Config.Trial.Prefix
			)
		then
			returning[player] = true
		end
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, player in Players:GetPlayers() do
		onAdded(player)
	end

	DataService.ProfileLoaded:Connect(function(player)
		task.spawn(onLoaded, player)
	end)
	DataService.ProfileReset:Connect(function(player)
		publish(player)
		sendState(player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			task.spawn(onLoaded, player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		returning[player] = nil
		lastBoard[player] = nil
		departing[player] = nil
	end)

	task.spawn(function()
		while true do
			pcall(updateWorldBoards)
			task.wait(BOARD_SECONDS)
		end
	end)
end

return ArenaGateService
