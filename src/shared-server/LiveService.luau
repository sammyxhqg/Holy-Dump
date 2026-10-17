--!strict
-- Gründe, jeden Tag wiederzukommen (alle Places): tägliche Belohnung, Aufgaben, Erfolge,
-- Codes, Freunde-Bonus. Dieser Service ist der eine Einstieg: er nimmt die Wünsche des Clients
-- an (LiveAction), hört auf die Fortschritts-Meldungen (Progress.Reported) und schickt nach
-- jeder Änderung den Stand des Spielers (LiveState, Type = "State"). Die Bereiche selbst
-- stehen in eigenen Modulen unter Live/ (Daily, Quests, Achievements, Codes, Social).
--
-- LiveAction (C->S), immer eine Tabelle mit Type:
--   { Type = "Sync" }                                Stand anfordern (Menü geöffnet)
--   { Type = "Daily" }                               tägliche Belohnung abholen
--   { Type = "Quest", Kind = "Daily"|"Weekly", Id }  Aufgabe abholen
--   { Type = "Achievement", Id }                     Erfolg abholen
--   { Type = "Code", Text }                          Code einlösen
--   { Type = "Notify", Answer = "Asked"|"Yes"|"No" } Antwort auf die Benachrichtigungs-Frage
--   { Type = "Invite" }                              "Freunde einladen" geöffnet (Auswertung)
--
-- LiveState (S->C): State | Claimed (What = Daily/Quest/Bonus/Achievement) | QuestReady |
--   Reached (Erfolge) | AutoClaimed | Code | Friend | Welcome | Invited | Error
--
-- Fortschritt wird gebündelt eingerechnet: Meldungen sammeln sich kurz (FLUSH_DELAY) und
-- schreiben dann in einem Zug in den Spielstand – auch wenn beim Einsammeln von Sternenstaub
-- viele auf einmal kommen. Vor jeder Freigabe eines Spielstands wird der Rest eingerechnet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AchievementConfig = require(Shared.Config.Achievements)
local AchievementCore = require(Shared.Gameplay.AchievementCore)
local Capsules = require(Shared.Config.Capsules)
local CodeConfig = require(Shared.Config.Codes)
local Creatures = require(Shared.Config.Creatures)
local DailyConfig = require(Shared.Config.Daily)
local LiveCore = require(Shared.Gameplay.LiveCore)
local Net = require(Shared.Net)
local QuestConfig = require(Shared.Config.Quests)
local QuestCore = require(Shared.Gameplay.QuestCore)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Seasons = require(Shared.Config.Seasons)
local SocialConfig = require(Shared.Config.Social)

local DataService = require(script.Parent.Data.DataService)
local Progress = require(script.Parent.Progress)

local Achievements = require(script.Parent.Live.Achievements)
local Codes = require(script.Parent.Live.Codes)
local Daily = require(script.Parent.Live.Daily)
local Outbox = require(script.Parent.Live.Outbox)
local Quests = require(script.Parent.Live.Quests)
local Social = require(script.Parent.Live.Social)

-- So lange sammeln sich Fortschritts-Meldungen, bevor sie eingerechnet werden
local FLUSH_DELAY = 0.5
-- Stand nach bloßem Fortschritt höchstens so oft schicken (Abholen und Co. gehen sofort)
local PUSH_DELAY = 1.5
-- So oft schaut der Server, ob ein neuer UTC-Tag begonnen hat
local CLOCK_INTERVAL = 20

type Report = { Stat: string, Amount: number, Detail: string? }

local LiveService = {}

local ready: { [Player]: boolean } = {}
local reports: { [Player]: { Report } } = {}
local pushThreads: { [Player]: thread } = {}
local pushUrgent: { [Player]: boolean } = {}
local lobby = false

---------------------------------------------------------------------------
-- Stand an den Client
---------------------------------------------------------------------------

local function push(player: Player)
	pushThreads[player] = nil
	pushUrgent[player] = nil
	local data = DataService.get(player)
	if not data or not ready[player] then
		return
	end
	-- vor jedem Stand: festhalten, was an Erfolgen inzwischen erreicht ist
	Achievements.evaluate(player)
	local now = os.time()
	Outbox.send(player, {
		Type = "State",
		At = now,
		Daily = Daily.view(data, now),
		Quests = Quests.view(data),
		Achievements = Achievements.view(data),
		Social = Social.view(data, now),
	})
end

-- Stand demnächst schicken. urgent: gleich (der Spieler wartet auf eine Antwort).
local function queuePush(player: Player, urgent: boolean)
	local thread = pushThreads[player]
	if thread then
		if not urgent or pushUrgent[player] then
			return
		end
		task.cancel(thread)
	end
	pushUrgent[player] = urgent
	pushThreads[player] = task.delay(if urgent then 0 else PUSH_DELAY, push, player)
end

-- Für andere Services (z. B. das Admin-Panel nach einer Änderung am Spielstand)
function LiveService.push(player: Player)
	queuePush(player, true)
end

---------------------------------------------------------------------------
-- Fortschritt
---------------------------------------------------------------------------

-- Gesammelte Meldungen eines Spielers einrechnen: Aufgaben und Erfolgs-Zähler
local function flush(player: Player)
	local list = reports[player]
	reports[player] = nil
	if not list or not ready[player] or not DataService.get(player) then
		return
	end
	-- zuerst der Tageswechsel: Fortschritt gehört zu den Aufgaben von heute
	Quests.rotate(player)

	local completed: { string } = {}
	local touched = false
	DataService.update(player, function(current)
		for _, report in list do
			local done, changed =
				QuestCore.progress(current.Live.Quests, report.Stat, report.Amount, report.Detail)
			for _, def in done do
				table.insert(completed, def.Id)
			end
			if AchievementCore.count(current.Live.Achievements, report.Stat, report.Amount) then
				changed = true
			end
			touched = touched or changed
		end
	end)

	if #completed > 0 then
		Outbox.send(player, { Type = "QuestReady", Ids = completed })
		queuePush(player, true)
	elseif touched then
		queuePush(player, false)
	elseif Achievements.evaluate(player) then
		-- kein Zähler, aber ein Wert im Spielstand hat einen Erfolg ausgelöst (z. B. Kapseln)
		queuePush(player, true)
	end
end

local function onReport(player: Player, stat: string, amount: number, detail: string?)
	if not DataService.get(player) then
		return
	end
	local list = reports[player]
	if not list then
		list = {}
		reports[player] = list
		task.delay(FLUSH_DELAY, flush, player)
	end
	table.insert(list, { Stat = stat, Amount = amount, Detail = detail })
end

---------------------------------------------------------------------------
-- Wünsche des Clients
---------------------------------------------------------------------------

-- Weitere Wünsche über dasselbe Remote: ein anderer Service übernimmt einen eigenen Type
-- (z. B. der Einstieg in der Sternwarte: Type = "Tour"). Geprüft wird dort.
local extraActions: { [string]: (player: Player, request: { [string]: unknown }) -> () } = {}

function LiveService.handle(action: string, handler: (player: Player, request: { [string]: unknown }) -> ())
	extraActions[action] = handler
end

local function onAction(player: Player, payload: unknown)
	if type(payload) ~= "table" or not ready[player] then
		return
	end
	local request = payload :: { [string]: unknown }
	local action = request.Type
	local extra = if type(action) == "string" then extraActions[action] else nil
	if extra then
		extra(player, request)
	elseif action == "Sync" then
		Quests.rotate(player)
		queuePush(player, true)
	elseif action == "Daily" then
		Daily.claim(player)
	elseif action == "Quest" then
		Quests.claim(player, request.Kind, request.Id)
	elseif action == "Achievement" then
		Achievements.claim(player, request.Id)
	elseif action == "Code" then
		Codes.redeem(player, request.Text)
	elseif action == "Notify" then
		Social.setNotify(player, request.Answer)
	elseif action == "Invite" then
		Social.invitePrompted(player)
	elseif action == "Community" then
		Social.checkCommunity(player)
	end
end

---------------------------------------------------------------------------
-- Laden, Tageswechsel, Start
---------------------------------------------------------------------------

local function onLoaded(player: Player)
	ready[player] = true
	-- erst die Aufgaben von heute, dann alles, was Fortschritt melden kann
	Quests.rotate(player)
	Achievements.catchUpBadges(player)
	queuePush(player, true)
	task.spawn(function()
		if lobby then
			Social.checkInvites(player)
		end
		if player.Parent == Players then
			Social.checkFriends(player)
		end
		if player.Parent == Players then
			Social.checkCommunity(player, true)
		end
	end)
end

-- Prüft beim Start, ob alle Belohnungen auf etwas zeigen, das es gibt (Tippfehler in einer
-- Config fielen sonst erst auf, wenn ein Spieler leer ausgeht)
local function validate()
	local function check(where: string, rewards: { RewardCore.Reward })
		for _, reward in rewards do
			local id = reward.Id or ""
			local known = true
			if reward.Kind == "Capsule" then
				known = Capsules.ById[id] ~= nil
			elseif reward.Kind == "Creature" then
				known = Creatures.ById[id] ~= nil
			elseif reward.Kind == "Cosmetic" then
				known = Seasons.CosmeticById[id] ~= nil
			end
			if not known then
				warn(`[LiveService] {where}: unbekannte Belohnung {reward.Kind} "{id}"`)
			end
		end
	end
	for index, day in DailyConfig.Days do
		check("Config.Daily Tag " .. index, day.Rewards)
	end
	for _, def in QuestConfig.ById do
		check("Config.Quests " .. def.Id, def.Rewards)
	end
	check("Config.Quests WeeklyBonus", QuestConfig.WeeklyBonus)
	for _, def in AchievementConfig.List do
		check("Config.Achievements " .. def.Id, AchievementCore.rewards(def))
	end
	for _, def in CodeConfig.List do
		check("Config.Codes " .. def.Code, def.Rewards)
	end
	check("Config.Social FriendBonus", SocialConfig.FriendBonus)
	check("Config.Social Invite.Inviter", SocialConfig.Invite.Inviter)
	check("Config.Social Invite.Welcome", SocialConfig.Invite.Welcome)
end

-- options.Lobby: dieser Server ist die Sternwarte (nur dort kommen Spieler über Einladungen an)
function LiveService.start(options: { Lobby: boolean? }?)
	lobby = options ~= nil and options.Lobby == true
	validate()

	Net.on(Net.Events.LiveAction, onAction)
	Progress.Reported:Connect(onReport)
	Outbox.Changed:Connect(function(player)
		queuePush(player, true)
	end)

	DataService.ProfileLoaded:Connect(function(player)
		onLoaded(player)
	end)
	DataService.ProfileReset:Connect(function(player)
		Quests.rotate(player)
		queuePush(player, true)
	end)
	-- vor dem Speichern beim Verlassen oder Teleport: gesammelten Fortschritt einrechnen
	DataService.addReleaseGuard(flush)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			task.spawn(onLoaded, player)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		flush(player)
		ready[player] = nil
		reports[player] = nil
		local thread = pushThreads[player]
		if thread then
			task.cancel(thread)
		end
		pushThreads[player] = nil
		pushUrgent[player] = nil
		Achievements.forget(player)
		Codes.forget(player)
		Social.forget(player)
	end)

	-- Tageswechsel (UTC): neue Aufgaben, Kalender wieder offen, Freunde-Bonus wieder möglich
	task.spawn(function()
		local lastDay = LiveCore.dayKey(os.time())
		while true do
			task.wait(CLOCK_INTERVAL)
			local day = LiveCore.dayKey(os.time())
			if day ~= lastDay then
				lastDay = day
				for _, player in Players:GetPlayers() do
					if ready[player] then
						Quests.rotate(player)
						queuePush(player, true)
					end
				end
				Social.newDay()
			end
		end
	end)
end

return LiveService
