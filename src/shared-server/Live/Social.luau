--!strict
-- Freunde und Benachrichtigungen (Server).
--
--   Freunde-Bonus   einmal pro UTC-Tag, wenn ein Roblox-Freund auf demselben Server spielt.
--                   Geprüft wird beim Laden eines Spielstands gegen alle Anwesenden (und damit
--                   auch, wenn später jemand dazukommt). Bestätigte Freundschaften merkt sich
--                   der Server für die Sitzung – nach Mitternacht braucht es keine neue Abfrage.
--   Einladung       kommt ein NEUER Spieler über eine Einladung (GetJoinData().ReferredByPlayerId),
--                   bekommt er ein Willkommensgeschenk und der Einladende eine Belohnung:
--                   sofort, wenn er auf diesem Server ist – sonst wartet sie im DataStore
--                   "SF_Invites_v1" auf seinen nächsten Besuch der Sternwarte. Je neuem Spieler
--                   einmal, insgesamt höchstens Config.Social.Invite.Max.
--                   ReferredByPlayerId gibt es nur beim Beitritt zum Experience, darum läuft
--                   dieser Teil nur in der Sternwarte (start({ Lobby = true })).
--   Benachrichtigungen  die Antwort auf die freiwillige Nachfrage merkt sich der Spielstand
--                   (Live.Social.Notify); gefragt wird nur auf dem Client, nie von selbst.
--   Community       wer in der Roblox-Gruppe des Spiels ist (Config.Social.Community), bekommt
--                   einmal ein Geschenk (Live.Social.Community). Geprüft beim Laden und auf
--                   Knopfdruck nach dem Beitritt im Logbuch (mit kurzer Pause gegen Dauerfeuer).

local DataStoreService = game:GetService("DataStoreService")
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Social)
local LiveCore = require(Shared.Gameplay.LiveCore)
local Places = require(Shared.Config.Places)

local SharedServer = script.Parent.Parent
local Analytics = require(SharedServer.Analytics)
local DataService = require(SharedServer.Data.DataService)
local Progress = require(SharedServer.Progress)
local Rewards = require(SharedServer.Rewards)
local Schema = require(SharedServer.Data.Schema)

local Outbox = require(script.Parent.Outbox)

local STORE_NAME = "SF_Invites_v1"

local Social = {}

-- Paare, die in dieser Sitzung schon geprüft sind, und die bestätigten Freundschaften
local checked: { [Player]: { [Player]: boolean } } = {}
local communityAt: { [Player]: number } = {} -- letzte Prüfung der Gruppe (os.clock)
local friends: { [Player]: { [Player]: boolean } } = {}
local store: DataStore? = nil

local function getStore(): DataStore?
	if RunService:IsStudio() and Places.StudioMockData then
		return nil
	end
	if not store then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAME)
		end)
		store = if ok then result else nil
	end
	return store
end

local function ofPlayer(map: { [Player]: { [Player]: boolean } }, player: Player): { [Player]: boolean }
	local own = map[player]
	if not own then
		own = {}
		map[player] = own
	end
	return own
end

---------------------------------------------------------------------------
-- Freunde-Bonus
---------------------------------------------------------------------------

-- Bonus vergeben, wenn heute noch keiner kam und gerade ein Freund da ist
local function award(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local today = LiveCore.dayKey(os.time())
	if data.Live.Social.FriendDay >= today then
		return
	end
	local friend: Player? = nil
	for other in ofPlayer(friends, player) do
		if other.Parent == Players and DataService.get(other) then
			friend = other
			break
		end
	end
	if not friend then
		return
	end
	-- erst vermerken, dann vergeben
	DataService.update(player, function(current)
		current.Live.Social.FriendDay = today
	end)
	local granted = Rewards.grantAll(player, Config.FriendBonus, "Friend")
	Progress.report(player, "FriendPlayed")
	Analytics.custom(player, "FriendBonus")
	Outbox.send(player, { Type = "Friend", Name = friend.DisplayName, Rewards = granted })
	Outbox.changed(player)
end

-- Freundschaften dieses Spielers mit allen Anwesenden prüfen (wartet auf Roblox)
function Social.checkFriends(player: Player)
	local known = ofPlayer(checked, player)
	local found: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and not known[other] and DataService.get(other) then
			known[other] = true
			ofPlayer(checked, other)[player] = true
			local ok, isFriend = pcall(function()
				return player:IsFriendsWith(other.UserId)
			end)
			if player.Parent ~= Players then
				return
			end
			if ok and isFriend and other.Parent == Players then
				ofPlayer(friends, player)[other] = true
				ofPlayer(friends, other)[player] = true
				table.insert(found, other)
			elseif not ok then
				-- Abfrage gescheitert: beim nächsten Anlass noch einmal versuchen
				known[other] = nil
				-- (nicht über ofPlayer: ist der andere während der Abfrage gegangen, legte das
				-- seinen Eintrag neu an – und der bliebe samt Player für immer liegen)
				local theirs = checked[other]
				if theirs then
					theirs[player] = nil
				end
			end
		end
	end
	award(player)
	for _, other in found do
		award(other)
	end
end

-- Ein neuer UTC-Tag hat begonnen: wer gerade mit einem Freund spielt, bekommt den Bonus wieder
function Social.newDay()
	for _, player in Players:GetPlayers() do
		award(player)
	end
end

---------------------------------------------------------------------------
-- Einladungen
---------------------------------------------------------------------------

local function invitedCount(data: Schema.PlayerData): number
	local total = 0
	for _ in data.Live.Social.Invited do
		total += 1
	end
	return total
end

-- Dem Einladenden einen neuen Spieler gutschreiben (einmal je Spieler, bis zum Deckel)
local function credit(inviter: Player, inviteeId: number)
	local data = DataService.get(inviter)
	local key = tostring(inviteeId)
	if not data or data.Live.Social.Invited[key] ~= nil or invitedCount(data) >= Config.Invite.Max then
		return
	end
	DataService.update(inviter, function(current)
		current.Live.Social.Invited[key] = os.time()
	end)
	local granted = Rewards.grantAll(inviter, Config.Invite.Inviter, "Invite")
	Analytics.custom(inviter, "InviteRewarded")
	Outbox.send(inviter, { Type = "Invited", Rewards = granted })
	Outbox.changed(inviter)
end

-- Der Einladende ist nicht hier: die Gutschrift wartet auf seinen nächsten Besuch
local function storePending(inviterId: number, inviteeId: number)
	local target = getStore()
	if not target then
		return
	end
	local ok, err = pcall(function()
		target:UpdateAsync(tostring(inviterId), function(old)
			local list = if type(old) == "table" then old else {}
			if table.find(list, inviteeId) or #list >= Config.Invite.Max then
				return nil
			end
			table.insert(list, inviteeId)
			return list
		end)
	end)
	if not ok then
		warn(`[Social] Einladung von {inviterId} konnte nicht vermerkt werden: {err}`)
	end
end

-- Wartende Gutschriften abholen (Sternwarte, nach dem Laden; wartet auf den DataStore)
local function takePending(player: Player)
	local target = getStore()
	local data = DataService.get(player)
	if not target or not data or invitedCount(data) >= Config.Invite.Max then
		return
	end
	local key = tostring(player.UserId)
	local ok, list = pcall(function()
		return target:GetAsync(key)
	end)
	if not ok or type(list) ~= "table" or #list == 0 or not DataService.get(player) then
		return
	end
	local taken: { any } = {}
	local cleared = pcall(function()
		target:UpdateAsync(key, function(old)
			taken = if type(old) == "table" then old else {}
			return {}
		end)
	end)
	if not cleared then
		return
	end
	if not DataService.get(player) then
		-- während des Wartens gegangen (oder Teleport): Gutschriften zurücklegen, sonst wären sie weg
		for _, inviteeId in taken do
			if type(inviteeId) == "number" then
				storePending(player.UserId, inviteeId)
			end
		end
		return
	end
	for _, inviteeId in taken do
		if type(inviteeId) == "number" then
			credit(player, inviteeId)
		end
	end
end

-- Ist dieser Spieler über eine Einladung gekommen? (nur neue Spieler, nur einmal)
local function checkInvite(player: Player)
	local data = DataService.get(player)
	if not data or data.Live.Social.InvitedBy ~= 0 or data.PlayTime > Config.Invite.NewPlayTime then
		return
	end
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	local referrer = if ok and type(joinData) == "table" then (joinData :: any).ReferredByPlayerId else nil
	if type(referrer) ~= "number" or referrer <= 0 or referrer == player.UserId then
		return
	end
	DataService.update(player, function(current)
		current.Live.Social.InvitedBy = referrer
	end)
	local granted = Rewards.grantAll(player, Config.Invite.Welcome, "InviteWelcome")
	Analytics.custom(player, "InviteJoined")
	Outbox.send(player, { Type = "Welcome", Rewards = granted })
	Outbox.changed(player)

	local inviter = Players:GetPlayerByUserId(referrer)
	if inviter and DataService.get(inviter) then
		credit(inviter, player.UserId)
	else
		storePending(referrer, player.UserId)
	end
end

-- Nach dem Laden eines Spielstands in der Sternwarte (wartet auf Roblox-Dienste)
function Social.checkInvites(player: Player)
	checkInvite(player)
	if player.Parent == Players then
		takePending(player)
	end
end

---------------------------------------------------------------------------
-- Benachrichtigungen, Stand
---------------------------------------------------------------------------

-- Antwort auf die Nachfrage merken ("Asked" = gefragt, noch offen)
function Social.setNotify(player: Player, answer: unknown)
	if answer ~= "Asked" and answer ~= "Yes" and answer ~= "No" then
		return
	end
	local data = DataService.get(player)
	if not data or data.Live.Social.Notify == answer then
		return
	end
	DataService.update(player, function(current)
		current.Live.Social.Notify = answer :: string
	end)
	Analytics.custom(player, "NotifyOptIn", 1, { answer :: string })
	Outbox.changed(player)
end

---------------------------------------------------------------------------
-- Community
---------------------------------------------------------------------------

-- Ist der Spieler in der Gruppe, bekommt er das Geschenk (einmal je Spielstand). force: auch
-- kurz nach der letzten Prüfung (beim Laden); sonst gilt Config.Social.Community.Cooldown.
function Social.checkCommunity(player: Player, force: boolean?)
	local data = DataService.get(player)
	if not data or data.Live.Social.Community then
		return
	end
	local clock = os.clock()
	if not force and clock - (communityAt[player] or -math.huge) < Config.Community.Cooldown then
		return
	end
	communityAt[player] = clock
	-- (IsInGroup / GetRankInGroup merken sich die Antwort für die ganze Sitzung – ein Beitritt
	-- während des Spiels käme so nie an; GetGroupsAsync fragt jedes Mal frisch nach)
	local ok, groups = pcall(GroupService.GetGroupsAsync, GroupService, player.UserId)
	local member = false
	if ok and type(groups) == "table" then
		for _, group in groups do
			if type(group) == "table" and group.Id == Config.Community.GroupId then
				member = true
				break
			end
		end
	end
	if not member or player.Parent ~= Players then
		if not force then
			Outbox.send(player, { Type = "Community", Joined = false })
		end
		return
	end
	local current = DataService.get(player)
	if not current or current.Live.Social.Community then
		return
	end
	-- erst vermerken, dann vergeben
	DataService.update(player, function(save)
		save.Live.Social.Community = true
	end)
	local granted = Rewards.grantAll(player, Config.Community.Rewards, "Community")
	Analytics.custom(player, "CommunityJoined")
	Outbox.send(player, { Type = "Community", Joined = true, Rewards = granted })
	Outbox.changed(player)
end

-- "Freunde einladen" wurde geöffnet (nur für die Auswertung)
function Social.invitePrompted(player: Player)
	Analytics.custom(player, "InvitePrompt")
end

-- Stand fürs Menü
function Social.view(data: Schema.PlayerData, now: number): { [string]: any }
	local social = data.Live.Social
	return {
		FriendToday = social.FriendDay >= LiveCore.dayKey(now),
		Invited = invitedCount(data),
		InvitedMax = Config.Invite.Max,
		Notify = social.Notify,
		Community = social.Community,
		GroupId = Config.Community.GroupId,
	}
end

function Social.forget(player: Player)
	communityAt[player] = nil
	checked[player] = nil
	friends[player] = nil
	for _, map in { checked, friends } do
		for _, own in map do
			own[player] = nil
		end
	end
end

return Social
