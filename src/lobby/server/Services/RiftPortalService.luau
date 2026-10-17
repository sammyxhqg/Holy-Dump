--!strict
-- Himmelsriss-Portal in der Lobby: Stufe wählen, Tages-Riss, Leaderboard.
--   * hält für jeden Spieler ein "Angebot" je freigeschalteter Stufe bereit (ein fertiger
--     Riss mit Seed), damit Thema und Modifikatoren VOR dem Start zu sehen sind. Ein Angebot
--     bleibt, bis es gespielt wird – neu öffnen würfelt nicht neu.
--   * startet einen Riss: allein sofort, in einer Party wählt der Leiter und alle
--     bestätigen (wie bei den Story-Leveln, PartyService / LevelSelectService)
--   * Tages-Riss: für alle gleich (Seed aus dem Datum), Leaderboard solo und Party getrennt
--   * schreibt die Platzierungs-Belohnung des letzten gespielten Tages gut, sobald der
--     Spieler danach wieder in die Lobby kommt
--   * wer aus einem Riss zurückkommt, steht wieder vor dem Portal
-- Der Client schickt nur Wünsche (RiftAction); geprüft wird hier und noch einmal bei der
-- Ankunft im Gameplay-Place (RiftRules).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local RiftCore = require(Shared.Gameplay.RiftCore)
local Rifts = require(Shared.Config.Rifts)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local AuditLog = require(SharedServer.AuditLog)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local PartyService = require(SharedServer.Party.PartyService)
local RiftBoard = require(SharedServer.RiftBoard)
local RiftRules = require(SharedServer.RiftRules)
local Travel = require(SharedServer.Travel)

local PlayerService = require(script.Parent.PlayerService)

local START_COOLDOWN = 3
local BOARD_COOLDOWN = 2
local WORLD_BOARD_INTERVAL = 60
local AREA_TAG = "SF_Area"

local RiftPortalService = {}

local random = Random.new()
-- Spieler -> Stufe -> Riss-Kennung
local offers: { [Player]: { [number]: string } } = {}
local lastStart: { [Player]: number } = {}
local lastBoard: { [Player]: number } = {}
-- gerade aus einem Riss zurück: einmal vor dem Portal spawnen
local returning: { [Player]: boolean } = {}
local names: { [number]: string } = {}

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.RiftState):FireClient(player, payload)
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

-- Angebote für alle freigeschalteten Stufen (fehlende würfeln)
local function ensureOffers(player: Player, unlocked: number): { [number]: string }
	local own = offers[player]
	if not own then
		own = {}
		offers[player] = own
	end
	for tier = 1, math.clamp(unlocked, 1, Rifts.MaxTier) do
		if not own[tier] or not RiftCore.plan(own[tier]) then
			own[tier] = RiftCore.format(tier, random:NextInteger(1, 2 ^ 31 - 1))
		end
	end
	return own
end

local function sendState(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local rifts = data.Rifts
	local today = RiftCore.day(os.time())
	local own = ensureOffers(player, rifts.Unlocked)
	local list: { [string]: string } = {}
	for tier, id in own do
		list[tostring(tier)] = id
	end
	local daily = rifts.Daily
	send(player, {
		Type = "State",
		Open = RunService:IsStudio() or RiftRules.open(data),
		Unlocked = rifts.Unlocked,
		Cleared = rifts.Cleared,
		Best = rifts.Best,
		Runs = rifts.Runs,
		Splinters = rifts.Splinters,
		Offers = list,
		Daily = {
			Id = RiftCore.formatDaily(today),
			Day = today,
			Played = daily.Day == today and daily.Rewarded,
			Time = if daily.Day == today then daily.Time else nil,
			Party = if daily.Day == today then daily.Party else nil,
			-- Serverzeit, zu der der nächste Tages-Riss beginnt
			NextAt = workspace:GetServerTimeNow() + RiftCore.untilNextDay(os.time()),
		},
	})
end

---------------------------------------------------------------------------
-- Starten
---------------------------------------------------------------------------

local function start(player: Player, id: string)
	local now = os.clock()
	if player:GetAttribute("Teleporting") then
		return
	end
	if now - (lastStart[player] or -math.huge) < START_COOLDOWN then
		-- (der Ladebildschirm steht womöglich schon: eine Antwort nimmt ihn zurück)
		return fail(player, "island.error.wait")
	end
	lastStart[player] = now
	local data = DataService.waitFor(player, 10)
	if not data then
		return fail(player, "travel.error.data")
	end
	-- (nur eigene Angebote: die Kennung kommt aus offers, nie vom Client)
	local ok, reason = RiftRules.canPlay(data, id, os.time(), false, offers[player])
	if not ok then
		return fail(player, reason or "rift.error.unknown")
	end
	-- gespielt wird das Angebot nur einmal: beim nächsten Öffnen liegt dort ein neues.
	-- Der Spielstand merkt es sich als Ticket – damit lassen ihn der Gameplay-Server und der
	-- Party-Start (LevelSelectService) hinein, mit keinem anderen Seed derselben Stufe.
	local parsed = RiftCore.parse(id)
	if parsed and not parsed.Daily then
		if offers[player] then
			offers[player][parsed.Tier] = nil
		end
		DataService.update(player, function(current)
			current.Rifts.Ticket = id
		end)
	end
	-- In einer Party wählt der Leiter; es geht los, wenn alle bereit sind
	if PartyService.requestStart(player, id) then
		return
	end
	local sent, err = Travel.toLevel(player, id)
	if not sent then
		warn(`[RiftPortal] {player.Name} -> {id}: {err}`)
		Net.event(Net.Events.TravelFailed)
			:FireClient(player, if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
	end
end

---------------------------------------------------------------------------
-- Leaderboard
---------------------------------------------------------------------------

local function resolveNames(userIds: { number })
	local missing = {}
	for _, userId in userIds do
		if not names[userId] then
			local online = Players:GetPlayerByUserId(userId)
			if online then
				names[userId] = online.DisplayName
			else
				table.insert(missing, userId)
			end
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok and type(infos) == "table" then
		for _, info in infos do
			names[info.Id] = if info.DisplayName ~= "" then info.DisplayName else info.Username
		end
	end
	for _, userId in missing do
		names[userId] = names[userId] or "?"
	end
end

local function boardEntries(day: number, mode: RiftBoard.Mode, count: number): { { [string]: any } }
	local top = RiftBoard.top(day, mode, count)
	local ids = {}
	for _, entry in top do
		for _, userId in entry.UserIds do
			table.insert(ids, userId)
		end
	end
	resolveNames(ids)
	local list = {}
	for rank, entry in top do
		local entryNames = {}
		for _, userId in entry.UserIds do
			table.insert(entryNames, names[userId] or "?")
		end
		table.insert(list, { Rank = rank, UserIds = entry.UserIds, Names = entryNames, Time = entry.Time })
	end
	return list
end

local function sendBoard(player: Player, mode: unknown)
	local now = os.clock()
	if now - (lastBoard[player] or -math.huge) < BOARD_COOLDOWN then
		return
	end
	lastBoard[player] = now
	local boardMode: RiftBoard.Mode = if mode == "Party" then "Party" else "Solo"
	local today = RiftCore.day(os.time())
	local entries = boardEntries(today, boardMode, Rifts.Daily.BoardSize)
	if player.Parent ~= Players then
		return
	end
	local ownRank: number? = nil
	for _, entry in entries do
		if table.find(entry.UserIds, player.UserId) then
			ownRank = entry.Rank
			break
		end
	end
	send(player, { Type = "Board", Mode = boardMode, Day = today, Entries = entries, OwnRank = ownRank })
end

-- Tafel neben dem Portal: die besten fünf des Tages (Solo), für alle sichtbar
local function updateWorldBoards()
	local today = RiftCore.day(os.time())
	local entries = boardEntries(today, "Solo", 5)
	for _, board in CollectionService:GetTagged("SF_RiftBoard") do
		for rank = 1, 5 do
			local line = board:FindFirstChild("Line" .. rank, true)
			if line and line:IsA("TextLabel") then
				local entry = entries[rank]
				line.Text = if entry
					then string.format(
						"%d.  %s   %s",
						rank,
						entry.Names[1] or "?",
						RiftCore.clock(entry.Time)
					)
					else string.format("%d.  –", rank)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Platzierung des letzten gespielten Tages belohnen
---------------------------------------------------------------------------

local function rewardRank(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local daily = data.Rifts.Daily
	local day = daily.Day
	local today = RiftCore.day(os.time())
	if day <= 0 or day >= today or daily.RankDay >= day or daily.Time == nil then
		return
	end
	local mode: RiftBoard.Mode = if daily.Party then "Party" else "Solo"
	local rank = RiftBoard.rank(day, mode, player.UserId)
	if player.Parent ~= Players then
		return
	end
	local reward = rank and RiftCore.rankReward(rank)
	local granted = false
	DataService.update(player, function(current)
		local own = current.Rifts.Daily
		-- (inzwischen schon gutgeschrieben? z. B. doppelt geladen)
		if own.Day ~= day or own.RankDay >= day then
			return
		end
		own.RankDay = day
		if reward then
			current.Stardust += reward.Stardust
			current.Rifts.Splinters += reward.Splinters
			granted = true
		end
	end)
	if not granted or not reward or not rank then
		return
	end
	if reward.Capsules > 0 then
		CreatureService.grantCapsule(player, Rifts.Daily.Capsule, reward.Capsules, "RiftRank")
	end
	AuditLog.write(player.UserId, "RiftRank", { Day = day, Mode = mode, Rank = rank, Reward = reward })
	Analytics.economy(player, "Source", "Stardust", reward.Stardust, data.Stardust, "RiftRank")
	send(player, {
		Type = "RankReward",
		Rank = rank,
		Mode = mode,
		Stardust = reward.Stardust,
		Capsules = reward.Capsules,
		Splinters = reward.Splinters,
	})
end

---------------------------------------------------------------------------
-- Kommen und Gehen
---------------------------------------------------------------------------

-- Platz vor dem Portal (Bereich "Rift"): dort steht, wer aus einem Riss zurückkommt
local function portalSpawn(): CFrame?
	for _, area in CollectionService:GetTagged(AREA_TAG) do
		if area:GetAttribute("AreaId") == "Rift" then
			local anchor = area:FindFirstChild("PromptAnchor")
			local part = if anchor and anchor:IsA("BasePart")
				then anchor
				elseif area:IsA("BasePart") then area
				else nil
			if part then
				-- ein paar Schritte vor dem Portal, Blick zum Riss
				local toCentre = Vector3.new(-part.Position.X, 0, -part.Position.Z)
				local back = if toCentre.Magnitude > 1 then toCentre.Unit * 10 else Vector3.new(0, 0, 10)
				local position = part.Position + back + Vector3.new(0, 4, 0)
				return CFrame.lookAt(position, Vector3.new(part.Position.X, position.Y, part.Position.Z))
			end
		end
	end
	return nil
end

local function onPlayerAdded(player: Player)
	local arrival = Travel.arrivalData(player)
	if arrival and RiftCore.isRift(arrival.ReturnFrom) then
		returning[player] = true
	end
end

local function onAction(player: Player, action: unknown, argument: unknown)
	if action == "Open" then
		sendState(player)
	elseif action == "Start" and type(argument) == "number" then
		local own = offers[player]
		local id = own and own[argument]
		if id then
			start(player, id)
		else
			fail(player, "rift.error.locked")
		end
	elseif action == "StartDaily" then
		start(player, RiftCore.formatDaily(RiftCore.day(os.time())))
	elseif action == "Board" then
		task.spawn(sendBoard, player, argument)
	end
end

function RiftPortalService.start()
	Net.on(Net.Events.RiftAction, onAction)

	PlayerService.addSpawnResolver(function(player)
		if returning[player] then
			returning[player] = nil
			return portalSpawn()
		end
		return nil
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		offers[player] = nil
		lastStart[player] = nil
		lastBoard[player] = nil
		returning[player] = nil
	end)

	DataService.ProfileLoaded:Connect(function(player)
		task.spawn(function()
			-- kurz warten: CreatureService holt nach dem Laden erst offene Tausche nach
			task.wait(3)
			if player.Parent == Players then
				rewardRank(player)
				sendState(player)
			end
		end)
	end)

	task.spawn(function()
		while true do
			pcall(updateWorldBoards)
			task.wait(WORLD_BOARD_INTERVAL)
		end
	end)
end

return RiftPortalService
