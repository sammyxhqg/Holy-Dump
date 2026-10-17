--!strict
-- Admin-Panel auf dem Client. Der Server (AdminService) markiert Admins mit dem
-- Spieler-Attribut "SF_Admin"; nur dann zeigt die UI das Panel (UI/Screens/AdminPanel), und
-- nur dann schickt dieser Controller Aktionen los. Geprüft wird ohnehin alles auf dem Server.
--
--   AdminController.Store      admin, busy (laufende Aktion), result (letzte Antwort),
--                              inspect (Übersicht eines Spielers), errors, reports, server
--   AdminController.event / luck / novaRain / moment / announce / kick / ban / unban /
--   inspect / give / take / loadLog / restart / sync      je eine Aktion des Remotes AdminAction
--
-- Über dasselbe Remote (AdminState) kommen zwei Dinge für ALLE Spieler, darum startet der
-- Controller überall:
--   { Type = "Report" }    Antwort auf eine Bug-Meldung (Einstellungen) -> Hinweis
--   { Type = "Shutdown" }  der Server schließt (Shared.Shutdown): Hinweis, dann – bei einem
--                          Update – der Ladebildschirm für die gemeinsame Weiterreise

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AppStore = require(script.Parent.Parent.Stores.AppStore)
local AudioController = require(script.Parent.AudioController)
local ToastController = require(script.Parent.ToastController)
local TravelController = require(script.Parent.TravelController)

export type Result = { Action: string, Ok: boolean, Message: string, Detail: string?, At: number }

export type Inspect = {
	UserId: number,
	Name: string?,
	Online: boolean,
	Protected: boolean,
	Summary: { [string]: any }?, -- nil: kein Spielstand gefunden
}

export type Server = {
	StartedAt: number,
	Place: string,
	PlaceVersion: number,
	Version: string,
	Job: string,
	Reserved: boolean,
}

export type State = {
	admin: boolean,
	busy: string?,
	result: Result?,
	inspect: Inspect?,
	errors: { { [string]: any } },
	reports: { { [string]: any } },
	errorsLoaded: boolean,
	reportsLoaded: boolean,
	server: Server?,
}

export type Scope = "Here" | "All"

local AdminController = {}

AdminController.Store = Store.new({
	admin = false,
	busy = nil,
	result = nil,
	inspect = nil,
	errors = {},
	reports = {},
	errorsLoaded = false,
	reportsLoaded = false,
	server = nil,
} :: State)

local BUSY_TIMEOUT = 8
local sendId = 0

function AdminController.isAdmin(): boolean
	return Players.LocalPlayer:GetAttribute("SF_Admin") == true
end

local function send(action: string, fields: { [string]: any }?)
	if not AdminController.isAdmin() then
		return
	end
	local payload: { [string]: any } = fields or {}
	payload.Type = action
	if action ~= "Sync" then
		AdminController.Store:set({ busy = action })
		-- bleibt die Antwort aus (Limit des Remotes), gibt das Panel die Knöpfe wieder frei
		sendId += 1
		local id = sendId
		task.delay(BUSY_TIMEOUT, function()
			if sendId == id and AdminController.Store:get().busy then
				AdminController.Store:set({ busy = Store.None })
			end
		end)
	end
	Net.event(Net.Events.AdminAction):FireServer(payload)
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------

-- mode: "Start" | "Stop"; duration nil = Vorgabe des Events
function AdminController.event(mode: string, eventType: string, scope: Scope, duration: number?)
	send("Event", { Mode = mode, EventType = eventType, Scope = scope, Duration = duration })
end

-- value 1 nimmt das Glück wieder weg
function AdminController.luck(value: number, duration: number?, scope: Scope)
	send("Luck", { Value = value, Duration = duration, Scope = scope })
end

function AdminController.novaRain(scope: Scope, duration: number?)
	send("NovaRain", { Scope = scope, Duration = duration })
end

-- reset = true: die dauerhafte Veränderung des Moments wieder wegnehmen (statt ihn abzuspielen)
function AdminController.moment(id: string, scope: Scope, reset: boolean?)
	send("Moment", { Moment = id, Scope = scope, Reset = if reset then true else nil })
end

function AdminController.announce(text: string, scope: Scope)
	send("Announce", { Text = text, Scope = scope })
end

function AdminController.kick(userId: number, reason: string, note: string?)
	send("Kick", { UserId = userId, Reason = reason, Note = note })
end

-- duration: Sekunden aus Config.AdminTools.BanDurations (-1 = dauerhaft)
function AdminController.ban(userId: number, duration: number, reason: string, note: string?)
	send("Ban", { UserId = userId, Duration = duration, Reason = reason, Note = note })
end

function AdminController.unban(userId: number)
	send("Unban", { UserId = userId })
end

function AdminController.inspect(userId: number)
	send("Inspect", { UserId = userId })
end

-- reward: Form wie Gameplay.RewardCore
function AdminController.give(userId: number, reward: { [string]: any })
	send("Give", { UserId = userId, Reward = reward })
end

function AdminController.take(userId: number, kind: string, id: string?, amount: number?)
	send("Take", { UserId = userId, Kind = kind, Id = id, Amount = amount })
end

function AdminController.loadLog(kind: "Errors" | "Reports")
	send(kind, nil)
end

function AdminController.restart()
	send("Restart", nil)
end

function AdminController.sync()
	send("Sync", nil)
end

-- Übersicht schließen (z. B. ein anderer Spieler wird gewählt)
function AdminController.clearInspect()
	AdminController.Store:set({ inspect = Store.None })
end

---------------------------------------------------------------------------
-- Antworten des Servers
---------------------------------------------------------------------------

local function listOf(raw: unknown): { { [string]: any } }
	local list = {}
	if type(raw) == "table" then
		for _, entry in raw :: { unknown } do
			if type(entry) == "table" then
				table.insert(list, entry :: { [string]: any })
			end
		end
	end
	return list
end

local function onResult(payload: { [string]: any })
	local action, message = payload.Action, payload.Message
	if type(action) ~= "string" or type(message) ~= "string" then
		return
	end
	local ok = payload.Ok == true
	AdminController.Store:set({
		busy = Store.None,
		result = {
			Action = action,
			Ok = ok,
			Message = message,
			Detail = if type(payload.Detail) == "string" then payload.Detail else nil,
			At = os.clock(),
		},
	})
	AudioController.play(if ok then "Sparkle" else "Notice")
	-- nach Geben / Nehmen die Übersicht des Spielers auffrischen
	local inspect = AdminController.Store:get().inspect
	if ok and inspect and inspect.Online and (action == "Give" or action == "Take") then
		task.delay(0.3, AdminController.inspect, inspect.UserId)
	end
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "Report" then
		-- Antwort auf die eigene Bug-Meldung
		if payload.Ok == true then
			AudioController.play("Sparkle")
			ToastController.show("bugreport.sent")
		elseif payload.Reason == "Wait" then
			ToastController.show("bugreport.wait")
		else
			ToastController.show("bugreport.failed")
		end
	elseif kind == "Shutdown" then
		local stage = payload.Stage
		if stage == "Notice" then
			-- offene Menüs schließen, damit der Hinweis nicht dahinter verschwindet
			AppStore:set({ modal = Store.None })
			AudioController.play("Notice")
			ToastController.show(if payload.Reason == "Update" then "shutdown.update" else "shutdown.close")
		elseif stage == "Go" then
			-- der Ladebildschirm reist als Standbild mit (wie bei jeder Reise)
			TravelController.begin({ Destination = "Lobby" }, function() end)
		elseif stage == "Failed" then
			TravelController.fail("shutdown.failed")
		end
	elseif not AdminController.isAdmin() then
		return
	elseif kind == "Result" then
		onResult(payload)
	elseif kind == "Inspect" and type(payload.UserId) == "number" then
		AdminController.Store:set({
			inspect = {
				UserId = payload.UserId,
				Name = if type(payload.Name) == "string" then payload.Name else nil,
				Online = payload.Online == true,
				Protected = payload.Protected == true,
				Summary = if type(payload.Summary) == "table" then payload.Summary else nil,
			},
		})
	elseif kind == "Errors" then
		AdminController.Store:set({ errors = listOf(payload.Entries), errorsLoaded = true })
	elseif kind == "Reports" then
		AdminController.Store:set({ reports = listOf(payload.Entries), reportsLoaded = true })
	elseif kind == "Server" then
		AdminController.Store:set({
			server = {
				StartedAt = if type(payload.StartedAt) == "number" then payload.StartedAt else 0,
				Place = tostring(payload.Place or "?"),
				PlaceVersion = if type(payload.PlaceVersion) == "number" then payload.PlaceVersion else 0,
				Version = tostring(payload.Version or "?"),
				Job = tostring(payload.Job or ""),
				Reserved = payload.Reserved == true,
			},
		})
	end
end

function AdminController.start()
	local player = Players.LocalPlayer
	local function refresh()
		AdminController.Store:set({ admin = AdminController.isAdmin() })
	end
	player:GetAttributeChangedSignal("SF_Admin"):Connect(refresh)
	refresh()
	Net.event(Net.Events.AdminState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
end

return AdminController
