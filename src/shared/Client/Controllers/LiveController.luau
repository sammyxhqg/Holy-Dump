--!strict
-- Tägliche Belohnung, Aufgaben, Erfolge, Codes und Freunde auf dem Client (alle Places):
-- hält den Stand, den der Server zuletzt geschickt hat (Store), schickt Wünsche (LiveAction)
-- und zeigt kleine Hinweise, wenn eine Aufgabe oder ein Erfolg fertig ist – auch mitten im
-- Level. Entschieden wird alles auf dem Server (ServerScriptService.Shared.LiveService).
--
-- Für den HUD-Knopf: Store-Feld claimable = so viel wartet gerade aufs Abholen
-- (claimableDaily / claimableQuests / claimableAchievements je Reiter).

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Achievements = require(Shared.Config.Achievements)
local DailyConfig = require(Shared.Config.Daily)
local LiveCore = require(Shared.Gameplay.LiveCore)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local QuestCore = require(Shared.Gameplay.QuestCore)
local Quests = require(Shared.Config.Quests)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(script.Parent.AudioController)
local BadgeUnlockController = require(script.Parent.BadgeUnlockController)
local ToastController = require(script.Parent.ToastController)

export type DailyState = { CanClaim: boolean, Next: number, Claimed: number, Streak: number, Total: number }
export type QuestState = {
	DayKey: number,
	WeekKey: number,
	Daily: { LiveCore.QuestEntry },
	Weekly: { LiveCore.QuestEntry },
	Bonus: boolean, -- Wochenbonus dieser Woche schon vergeben
}
export type AchievementState = {
	Progress: { [string]: number },
	Done: { [string]: number },
	Claimed: { [string]: boolean },
}
export type SocialState = {
	FriendToday: boolean,
	Invited: number,
	InvitedMax: number,
	Notify: string,
	Community: boolean, -- Community-Geschenk schon bekommen
	GroupId: number?, -- Roblox-Gruppe der Community
}
export type CodeResult = { Ok: boolean, Key: string?, Code: string?, Rewards: { RewardCore.Reward }? }

export type State = {
	loaded: boolean,
	at: number, -- Serverzeit (Unix, UTC), zu der der Stand galt
	daily: DailyState,
	quests: QuestState,
	achievements: AchievementState,
	social: SocialState,
	claimable: number,
	claimableDaily: number,
	claimableQuests: number,
	claimableAchievements: number,
	codeBusy: boolean, -- ein Code wird gerade geprüft
	code: CodeResult?, -- Antwort auf den letzten Code
	canInvite: boolean, -- Roblox erlaubt diesem Spieler Einladungen
	canNotify: boolean, -- Roblox erlaubt die Nachfrage nach Benachrichtigungen
}

-- Abstand zwischen zwei Hinweisen, damit sie sich nicht gegenseitig verdrängen
local TOAST_GAP = 3.4
local TOAST_QUEUE = 4
-- So lange wartet der Codes-Reiter höchstens auf eine Antwort
local CODE_TIMEOUT = 10

local LiveController = {}

LiveController.Store = Store.new({
	loaded = false,
	at = 0,
	daily = { CanClaim = false, Next = 1, Claimed = 0, Streak = 0, Total = 0 },
	quests = { DayKey = 0, WeekKey = 0, Daily = {}, Weekly = {}, Bonus = false },
	achievements = { Progress = {}, Done = {}, Claimed = {} },
	social = {
		FriendToday = false,
		Invited = 0,
		InvitedMax = 0,
		Notify = "",
		Community = false,
		GroupId = nil,
	},
	claimable = 0,
	claimableDaily = 0,
	claimableQuests = 0,
	claimableAchievements = 0,
	codeBusy = false,
	canInvite = false,
	canNotify = false,
} :: any)

-- (Was, Nachricht) – der Server hat etwas vergeben: "Daily" (Day, Rewards), "Quest" (Kind, Id,
-- Rewards), "Bonus" (Rewards), "Achievement" (Id, Rewards). Das Menü spielt daraus die Animation.
LiveController.Claimed = Signal.new() :: Signal.Signal<string, { [string]: any }>

local notifyService: any = nil
local codeToken = 0

local function send(payload: { [string]: any })
	Net.event(Net.Events.LiveAction):FireServer(payload)
end

---------------------------------------------------------------------------
-- Texte
---------------------------------------------------------------------------

local function translate(key: string): string
	return Locale.get(AppStore:get().language, key)
end

-- Text mit eingesetztem Ziel ("Schaffe %d Level" -> "Schaffe 2 Level")
local function withGoal(text: string, goal: number): string
	if string.find(text, "%%d") then
		return string.format(text, goal)
	end
	return text
end

function LiveController.questText(def: Quests.QuestDef, t: (key: string) -> string): string
	return withGoal(t(def.TextKey), def.Goal)
end

function LiveController.achievementText(def: Achievements.AchievementDef, t: (key: string) -> string): string
	return withGoal(t(def.DescKey), def.Goal)
end

---------------------------------------------------------------------------
-- Hinweise (nacheinander, nie mehrere gleichzeitig)
---------------------------------------------------------------------------

local toasts: { { Key: string, Name: string?, Sound: string? } } = {}
local toastRunning = false

local function toast(key: string, name: string?, sound: string?)
	if #toasts >= TOAST_QUEUE then
		return
	end
	table.insert(toasts, { Key = key, Name = name, Sound = sound })
	if toastRunning then
		return
	end
	toastRunning = true
	task.spawn(function()
		while #toasts > 0 do
			local entry = table.remove(toasts, 1) :: { Key: string, Name: string?, Sound: string? }
			ToastController.show(entry.Key, entry.Name)
			if entry.Sound then
				AudioController.play(entry.Sound)
			end
			task.wait(TOAST_GAP)
		end
		toastRunning = false
	end)
end

---------------------------------------------------------------------------
-- Wünsche an den Server
---------------------------------------------------------------------------

function LiveController.refresh()
	send({ Type = "Sync" })
end

function LiveController.claimDaily()
	send({ Type = "Daily" })
end

function LiveController.claimQuest(kind: string, id: string)
	send({ Type = "Quest", Kind = kind, Id = id })
end

function LiveController.claimAchievement(id: string)
	send({ Type = "Achievement", Id = id })
end

function LiveController.redeem(text: string)
	if LiveController.Store:get().codeBusy then
		return
	end
	codeToken += 1
	local token = codeToken
	LiveController.Store:set({ codeBusy = true, code = Store.None })
	send({ Type = "Code", Text = text })
	-- kommt keine Antwort (Verbindung, Limit des Remotes), gibt der Reiter den Knopf wieder frei
	task.delay(CODE_TIMEOUT, function()
		if token == codeToken and LiveController.Store:get().codeBusy then
			LiveController.Store:set({ codeBusy = false, code = { Ok = false, Key = "code.error.busy" } })
		end
	end)
end

function LiveController.clearCode()
	LiveController.Store:set({ code = Store.None })
end

-- Was Roblox diesem Spieler gerade erlaubt: Freunde einladen, nach Benachrichtigungen fragen.
-- Beim Öffnen des Menüs aufrufen; nichts davon fragt von selbst.
function LiveController.checkCapabilities()
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(Players.LocalPlayer)
		end)
		LiveController.Store:set({ canInvite = ok and can == true })
	end)
	task.spawn(function()
		local service = notifyService
		if not service then
			return
		end
		local ok, can = pcall(function()
			return service:CanPromptOptInAsync()
		end)
		LiveController.Store:set({ canNotify = ok and can == true })
	end)
end

-- "Freunde einladen": öffnet die Einladung von Roblox
function LiveController.invite()
	task.spawn(function()
		local player = Players.LocalPlayer
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if not (ok and can) then
			LiveController.Store:set({ canInvite = false })
			ToastController.show("social.invite.unavailable")
			return
		end
		send({ Type = "Invite" })
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
	end)
end

-- "Der Community beitreten": Roblox fragt nach dem Beitritt zur Gruppe, danach prüft der Server
-- (und vergibt das Geschenk einmal). Auch ohne Dialog (schon Mitglied) wird geprüft.
function LiveController.joinCommunity(groupId: number)
	task.spawn(function()
		pcall(function()
			GroupService:PromptJoinAsync(groupId)
		end)
		send({ Type = "Community" })
	end)
end

-- "Bei Events Bescheid sagen": Roblox fragt, ob der Spieler Benachrichtigungen möchte
function LiveController.askNotify()
	local service = notifyService
	if not service or not LiveController.Store:get().canNotify then
		return
	end
	send({ Type = "Notify", Answer = "Asked" })
	pcall(function()
		service:PromptOptIn()
	end)
end

---------------------------------------------------------------------------
-- Nachrichten des Servers
---------------------------------------------------------------------------

local function countReady(list: { LiveCore.QuestEntry }): number
	local total = 0
	for _, entry in list do
		if not entry.Claimed and QuestCore.isComplete(entry) then
			total += 1
		end
	end
	return total
end

local function applyState(payload: { [string]: any })
	local daily = payload.Daily
	local quests = payload.Quests
	local achievements = payload.Achievements
	local social = payload.Social
	if
		type(daily) ~= "table"
		or type(quests) ~= "table"
		or type(achievements) ~= "table"
		or type(social) ~= "table"
	then
		return
	end
	local questState: QuestState = {
		DayKey = if type(quests.DayKey) == "number" then quests.DayKey else 0,
		WeekKey = if type(quests.WeekKey) == "number" then quests.WeekKey else 0,
		Daily = if type(quests.Daily) == "table" then quests.Daily else {},
		Weekly = if type(quests.Weekly) == "table" then quests.Weekly else {},
		Bonus = quests.Bonus == true,
	}
	local achievementState: AchievementState = {
		Progress = if type(achievements.Progress) == "table" then achievements.Progress else {},
		Done = if type(achievements.Done) == "table" then achievements.Done else {},
		Claimed = if type(achievements.Claimed) == "table" then achievements.Claimed else {},
	}
	local claimableDaily = if daily.CanClaim == true then 1 else 0
	local claimableQuests = countReady(questState.Daily) + countReady(questState.Weekly)
	local claimableAchievements = 0
	for id in achievementState.Done do
		if not achievementState.Claimed[id] and Achievements.ById[id] then
			claimableAchievements += 1
		end
	end
	LiveController.Store:set({
		loaded = true,
		at = if type(payload.At) == "number" then payload.At else workspace:GetServerTimeNow(),
		daily = {
			CanClaim = daily.CanClaim == true,
			Next = math.clamp(tonumber(daily.Next) or 1, 1, DailyConfig.Length),
			Claimed = math.clamp(tonumber(daily.Claimed) or 0, 0, DailyConfig.Length),
			Streak = tonumber(daily.Streak) or 0,
			Total = tonumber(daily.Total) or 0,
		},
		quests = questState,
		achievements = achievementState,
		social = {
			FriendToday = social.FriendToday == true,
			Invited = tonumber(social.Invited) or 0,
			InvitedMax = tonumber(social.InvitedMax) or 0,
			Notify = if type(social.Notify) == "string" then social.Notify else "",
			Community = social.Community == true,
			GroupId = if type(social.GroupId) == "number" then social.GroupId else nil,
		},
		claimable = claimableDaily + claimableQuests + claimableAchievements,
		claimableDaily = claimableDaily,
		claimableQuests = claimableQuests,
		claimableAchievements = claimableAchievements,
	})
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		applyState(payload)
	elseif kind == "Claimed" and type(payload.What) == "string" then
		if payload.What == "Daily" then
			AudioController.play(if payload.Day == DailyConfig.Length then "Fanfare" else "Sparkle")
		elseif payload.What == "Bonus" then
			toast("live.toast.bonus", nil, "Fanfare")
		else
			AudioController.play("Sparkle")
		end
		LiveController.Claimed:Fire(payload.What, payload)
	elseif kind == "QuestReady" and type(payload.Ids) == "table" then
		local ids = payload.Ids :: { any }
		local def = if #ids == 1 and type(ids[1]) == "string" then Quests.ById[ids[1]] else nil
		if def then
			toast("live.toast.quest", LiveController.questText(def, translate), "Notice")
		elseif #ids > 0 then
			toast("live.toast.quests", tostring(#ids), "Notice")
		end
	elseif kind == "Reached" and type(payload.Ids) == "table" then
		-- neue Abzeichen: eigene Karte oben rechts (BadgeUnlockController); passt ein großer
		-- Schwung (z. B. rückwirkend beim ersten Besuch) nicht in die Schlange, sagt ein
		-- Hinweis, wie viele es noch sind
		local rest = 0
		for _, id in payload.Ids :: { any } do
			if type(id) == "string" and Achievements.ById[id] and not BadgeUnlockController.push(id) then
				rest += 1
			end
		end
		if rest > 0 then
			toast("live.toast.achievements", tostring(rest), nil)
		end
	elseif kind == "AutoClaimed" then
		toast("live.toast.auto", nil, "Notice")
	elseif kind == "Friend" then
		toast("live.toast.friend", if type(payload.Name) == "string" then payload.Name else "", "Sparkle")
	elseif kind == "Community" then
		if payload.Joined == true then
			toast("live.toast.community", nil, "Fanfare")
		else
			toast("live.toast.communityMissing", nil, "Notice")
		end
	elseif kind == "Welcome" then
		toast("live.toast.welcome", nil, "Sparkle")
	elseif kind == "Invited" then
		toast("live.toast.invited", nil, "Sparkle")
	elseif kind == "Code" then
		codeToken += 1
		local ok = payload.Ok == true
		LiveController.Store:set({
			codeBusy = false,
			code = {
				Ok = ok,
				Key = if type(payload.Key) == "string" then payload.Key else nil,
				Code = if type(payload.Code) == "string" then payload.Code else nil,
				Rewards = if type(payload.Rewards) == "table" then payload.Rewards else nil,
			},
		})
		AudioController.play(if ok then "Fanfare" else "Notice")
	elseif kind == "Error" and type(payload.Key) == "string" then
		ToastController.show(payload.Key)
	end
end

function LiveController.start()
	Net.event(Net.Events.LiveState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)

	-- Benachrichtigungen: den Dienst gibt es nicht auf jeder Plattform – alles abgesichert
	local okService, service = pcall(function()
		return game:GetService("ExperienceNotificationService")
	end)
	if okService and service then
		notifyService = service
		pcall(function()
			service.OptInPromptClosed:Connect(function()
				-- nach der Nachfrage: darf nicht mehr gefragt werden, hat der Spieler zugestimmt
				local ok, can = pcall(function()
					return service:CanPromptOptInAsync()
				end)
				if ok then
					LiveController.Store:set({ canNotify = can == true })
					send({ Type = "Notify", Answer = if can then "No" else "Yes" })
				end
			end)
		end)
	end

	-- falls der Stand schon vor dem Start unterwegs war: noch einmal anfordern
	LiveController.refresh()
end

return LiveController
