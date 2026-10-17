--!strict
-- Admin-Panel auf dem Server. Läuft in allen Places.
--   * Wer Admin ist: Config.Admins.UserIds, dazu jeder Entwickler (DevService.isDeveloper) und –
--     mit Config.Admins.Studio – jeder im Studio-Playtest. Admins tragen das Spieler-Attribut
--     "SF_Admin" (nur damit zeigt der Client das Panel).
--   * Remote AdminAction ({ Type = <Aktion>, ... }): JEDE Aktion wird hier erneut geprüft
--     (Berechtigung, Form, Grenzen aus Config.AdminTools), steht danach im AuditLog
--     (AuditLog.write(adminUserId, "Admin", { Action = ..., Ok = ..., ... })) und wird über
--     AdminState beantwortet ({ Type = "Result", Action, Ok, Message?, Detail? }).
--
-- Aktionen:
--   Event     Event-Typ starten / stoppen (EventType, Mode, Scope "Here" | "All", Duration?)
--   Luck      Kapsel-Glück setzen (Value 1..10, Duration, Scope); 1 nimmt es wieder weg
--   NovaRain  Supernova-Regen starten (Scope, Duration?)
--   Moment    Server-Moment auslösen (Moment = Id, Scope); Reset = true nimmt stattdessen seine
--             dauerhafte Veränderung zurück (zum Testen, z. B. das Kürbistor)
--   Announce  Ansage an diesen oder alle Server (Text; läuft durch den Textfilter, DevService)
--   Kick      Spieler dieses Servers entfernen (UserId, Reason, Note?)
--   Ban       Roblox-Bann für das ganze Spiel (UserId, Duration aus der Liste, Reason, Note?)
--   Unban     Bann aufheben (UserId)
--   Inspect   Übersicht über einen Spielstand (UserId; online oder gespeichert)
--   Give      einem Spieler hier etwas geben (UserId, Reward) – über Rewards.grant
--   Take      einem Spieler hier etwas nehmen (UserId, Kind, Id?, Amount?)
--   Errors    neueste Fehler aller Server (ErrorLog)
--   Reports   neueste Bug-Meldungen (ErrorLog)
--   Restart   alle Lobby-Server neu starten (derselbe Weg wie das Entwickler-Werkzeug)
--   Sync      Angaben zu diesem Server (keine Aktion, steht nicht im AuditLog)
-- Admins können weder sich selbst noch andere Admins oder Entwickler kicken oder bannen.

local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Admins = require(Shared.Config.Admins)
local AdminTools = require(Shared.Config.AdminTools)
local Capsules = require(Shared.Config.Capsules)
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local Creatures = require(Shared.Config.Creatures)
local Developers = require(Shared.Config.Developers)
local Events = require(Shared.Config.Events)
local Levels = require(Shared.Config.Levels)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local RankCore = require(Shared.Gameplay.RankCore)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Seasons = require(Shared.Config.Seasons)
local Updates = require(Shared.Config.Updates)
local Version = require(Shared.Config.Version)

local AuditLog = require(script.Parent.AuditLog)
local Cosmetics = require(script.Parent.Cosmetics)
local CreatureService = require(script.Parent.CreatureService)
local DataService = require(script.Parent.Data.DataService)
local DevService = require(script.Parent.DevService)
local ErrorLog = require(script.Parent.ErrorLog)
local EventService = require(script.Parent.EventService)
local Rewards = require(script.Parent.Rewards)

-- (der Sternenpass entsteht parallel: seine Stufe steht nur in der Übersicht, wenn es ihn gibt)
local passModule = Shared.Gameplay:FindFirstChild("PassCore")
local PassCore: any = if passModule then (require :: any)(passModule) else nil

type Data = { [string]: unknown }
-- Ergebnis einer Aktion: geklappt?, Locale-Schlüssel der Antwort, Zeile fürs AuditLog,
-- technischer Zusatz (z. B. die Fehlermeldung von Roblox)
type Handler = (admin: Player, data: Data) -> (boolean, string, { [string]: any }?, string?)

local AdminService = {}

local startedAt = 0
local running: { [Player]: boolean } = {} -- eine Aktion nach der anderen je Admin
local lastSlow: { [Player]: number } = {}

-- Aktionen, die Roblox-Dienste anfragen (DataStore, Bann, Textfilter, MessagingService).
-- Das Fehler-Protokoll gehört nicht dazu: ErrorLog.recent liest selbst nur alle paar Sekunden.
local SLOW: { [string]: boolean } = {
	Announce = true,
	Kick = true,
	Ban = true,
	Unban = true,
	Inspect = true,
	Restart = true,
}

function AdminService.isAdmin(player: Player): boolean
	if Admins.Studio and RunService:IsStudio() then
		return true
	end
	return table.find(Admins.UserIds, player.UserId) ~= nil or DevService.isDeveloper(player)
end

-- Vor Kick und Bann geschützt: Admins und Entwickler (nach den Listen – im Studio gilt zwar
-- jeder als Admin, aber nur, um das Panel testen zu können)
local function isProtected(userId: number): boolean
	return table.find(Developers.UserIds, userId) ~= nil or table.find(Admins.UserIds, userId) ~= nil
end

local function send(player: Player, payload: { [string]: any })
	if player.Parent == Players then
		Net.event(Net.Events.AdminState):FireClient(player, payload)
	end
end

---------------------------------------------------------------------------
-- Eingaben prüfen
---------------------------------------------------------------------------

local function scopeOf(data: Data): "Here" | "All"
	return if data.Scope == "All" then "All" else "Here"
end

local function userIdOf(raw: unknown): number?
	if type(raw) == "number" and raw == math.floor(raw) and raw > 0 and raw < 2 ^ 53 then
		return raw
	end
	return nil
end

local function onlineTarget(data: Data): Player?
	local userId = userIdOf(data.UserId)
	return if userId then Players:GetPlayerByUserId(userId) else nil
end

-- Dauer in Sekunden (nil: der Vorgabewert des Events gilt)
local function durationOf(raw: unknown, limit: number): number?
	if type(raw) == "number" and raw == raw then
		return math.clamp(math.floor(raw), 10, limit)
	end
	return nil
end

local function reasonOf(raw: unknown): string
	if type(raw) == "string" and table.find(AdminTools.Reasons, raw) then
		return raw
	end
	return "Other"
end

-- Freie Anmerkung: eine Zeile, höchstens NoteLength Zeichen (nil = keine)
local function noteOf(raw: unknown): string?
	if type(raw) ~= "string" or #raw > AdminTools.NoteLength * 4 then
		return nil
	end
	local text = string.gsub(raw, "%c", " ")
	text = string.gsub(text, "%s+", " ")
	text = string.match(text, "^%s*(.-)%s*$") or ""
	local length = utf8.len(text)
	if not length or length < 1 or length > AdminTools.NoteLength then
		return nil
	end
	return text
end

local function command(payload: { [string]: any }, scope: "Here" | "All", by: number): boolean
	local run = (EventService :: any).command
	if type(run) ~= "function" then
		return false
	end
	local ok, done = pcall(run, payload, scope, by)
	if not ok then
		warn(`[AdminService] EventService.command: {tostring(done)}`)
	end
	return ok and done == true
end

---------------------------------------------------------------------------
-- Spielstand: Übersicht und Bestände
---------------------------------------------------------------------------

local function tableOf(value: any): { [any]: any }
	return if type(value) == "table" then value else {}
end

local function numberOf(value: any): number
	return if type(value) == "number" then value else 0
end

local function countOf(value: any): number
	local count = 0
	for _ in tableOf(value) do
		count += 1
	end
	return count
end

-- Kompakte Übersicht statt des rohen Spielstands. Gespeicherte Stände (offline) können aus
-- einer älteren Version stammen: jedes Feld darf fehlen.
local function summarize(data: any): { [string]: any }
	local levels = tableOf(data.Levels)
	local done = 0
	for _, progress in levels do
		if type(progress) == "table" and progress.Completed == true then
			done += 1
		end
	end
	local capsules = {}
	for id, amount in tableOf(data.Capsules) do
		if type(id) == "string" and type(amount) == "number" and amount > 0 then
			capsules[id] = amount
		end
	end
	local rifts = tableOf(data.Rifts)
	local arena = tableOf(data.Arena)
	local live = tableOf(data.Live)
	local pass = tableOf(live.Pass)
	local shop = tableOf(live.Shop)

	local ranks = {}
	for mode, state in tableOf(arena.Modes) do
		local ok, standing = pcall(RankCore.standing, state)
		if ok and type(mode) == "string" then
			ranks[mode] = {
				Ranked = standing.Ranked,
				Rank = standing.Rank,
				Division = standing.Division,
				Points = standing.Points,
			}
		end
	end

	local passTier = nil
	if PassCore and type(PassCore.tier) == "function" then
		local ok, tier = pcall(PassCore.tier, numberOf(pass.Points))
		passTier = if ok and type(tier) == "number" then tier else nil
	end

	local codes: { { Code: string, At: number } } = {}
	for code, at in tableOf(live.Codes) do
		if type(code) == "string" then
			table.insert(codes, { Code = code, At = numberOf(at) })
		end
	end
	table.sort(codes, function(a, b)
		return a.At > b.At
	end)
	local lastCodes = {}
	for index = 1, math.min(#codes, 5) do
		lastCodes[index] = codes[index].Code
	end

	local currency = {}
	for id, amount in tableOf(tableOf(live.Events).Currency) do
		if type(id) == "string" and type(amount) == "number" and amount ~= 0 then
			currency[id] = amount
		end
	end

	-- Sternwesen (neueste zuerst) und Kosmetik: damit das Panel etwas zum Nehmen anbieten kann
	local creatures: { { [string]: any } } = {}
	for uuid, creature in tableOf(data.Creatures) do
		if type(uuid) == "string" and type(creature) == "table" then
			table.insert(creatures, {
				Uuid = uuid,
				Kind = creature.Kind,
				Level = creature.Level,
				Nova = creature.Nova == true,
				Locked = creature.Locked == true,
				At = numberOf(creature.At),
			})
		end
	end
	local creatureCount = #creatures
	table.sort(creatures, function(a, b)
		if a.At ~= b.At then
			return a.At > b.At
		end
		return a.Uuid < b.Uuid
	end)
	while #creatures > AdminTools.InspectCreatures do
		table.remove(creatures)
	end
	local cosmetics: { string } = {}
	for id, owned in tableOf(arena.Unlocked) do
		if type(id) == "string" and owned == true then
			table.insert(cosmetics, id)
		end
	end
	local cosmeticCount = #cosmetics
	table.sort(cosmetics)
	while #cosmetics > AdminTools.InspectCosmetics do
		table.remove(cosmetics)
	end

	return {
		Save = numberOf(data.Version),
		Stardust = numberOf(data.Stardust),
		LevelsDone = done,
		LevelsTotal = #Levels.List,
		Creatures = creatureCount,
		Slots = numberOf(data.InventorySlots),
		Capsules = capsules,
		RiftTier = numberOf(rifts.Unlocked),
		RiftRuns = numberOf(rifts.Runs),
		Splinters = numberOf(rifts.Splinters),
		Ranks = ranks,
		PassSeason = numberOf(pass.Season),
		PassPoints = numberOf(pass.Points),
		PassTier = passTier,
		PassPremium = pass.Premium == true,
		Purchases = #tableOf(shop.Receipts),
		Robux = numberOf(shop.Robux),
		PlayTime = numberOf(data.PlayTime),
		Streak = numberOf(tableOf(live.Daily).Streak),
		Codes = lastCodes,
		Currency = currency,
		Titles = countOf(data.Titles),
		CreatureList = creatures,
		Cosmetics = cosmeticCount,
		CosmeticList = cosmetics,
	}
end

-- Bestand eines Spielers an einer Sache (für "vorher / nachher" im AuditLog)
local function holding(player: Player, kind: string, id: string?): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	local key = id or ""
	if kind == "Stardust" then
		return data.Stardust
	elseif kind == "Capsule" then
		return data.Capsules[key] or 0
	elseif kind == "Currency" then
		return data.Live.Events.Currency[key] or 0
	elseif kind == "Creature" then
		return CreatureCore.count(data :: any)
	elseif kind == "Cosmetic" then
		return if data.Arena.Unlocked[key] then 1 else 0
	elseif kind == "PassPoints" then
		return data.Live.Pass.Points
	elseif kind == "Splinters" then
		return data.Rifts.Splinters
	end
	return 0
end

-- Gibt es diese Sache? (Kapsel, Währung, Sternwesen-Art, Kosmetik)
local function validId(kind: string, id: unknown): boolean
	if kind == "Stardust" or kind == "PassPoints" or kind == "Splinters" then
		return true
	end
	if type(id) ~= "string" or #id == 0 or #id > 64 then
		return false
	end
	if kind == "Capsule" then
		return Capsules.ById[id] ~= nil
	elseif kind == "Currency" then
		return Events.Currencies[id] ~= nil
	elseif kind == "Creature" then
		return Creatures.ById[id] ~= nil
	elseif kind == "Cosmetic" then
		return Seasons.CosmeticById[id] ~= nil
	end
	return false
end

local function amountOf(raw: unknown, limit: number): number
	if type(raw) == "number" and raw == raw then
		return math.clamp(math.floor(raw), 1, limit)
	end
	return 1
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------

local Actions: { [string]: Handler } = {}

function Actions.Event(admin, data)
	local mode, eventType = data.Mode, data.EventType
	if (mode ~= "Start" and mode ~= "Stop") or type(eventType) ~= "string" or not Events.Types[eventType] then
		return false, "admin.result.invalid"
	end
	-- (ein Server-Moment braucht seine Id: dafür gibt es die Aktion "Moment")
	if mode == "Start" and eventType == "Moment" then
		return false, "admin.result.invalid"
	end
	local scope = scopeOf(data)
	local duration = durationOf(data.Duration, AdminTools.MaxDuration)
	local ok
	if mode == "Start" then
		ok = command({ Action = "Start", Type = eventType, Duration = duration }, scope, admin.UserId)
	else
		ok = command({ Action = "Stop", Type = eventType }, scope, admin.UserId)
	end
	return ok,
		if ok then "admin.result.done" else "admin.result.nothing",
		{ Mode = mode, Type = eventType, Scope = scope, Duration = duration }
end

function Actions.Luck(admin, data)
	local raw = data.Value
	if type(raw) ~= "number" or raw ~= raw then
		return false, "admin.result.invalid"
	end
	local limits = AdminTools.Luck
	local value = math.clamp(math.floor(raw / limits.Step + 0.5) * limits.Step, limits.Min, limits.Max)
	local duration = durationOf(data.Duration, limits.MaxDuration) or AdminTools.DefaultDuration
	local scope = scopeOf(data)
	local before = EventService.modifier("CapsuleLuck")
	local ok = command(
		{ Action = "Modifier", Name = "CapsuleLuck", Value = value, Duration = duration },
		scope,
		admin.UserId
	)
	return ok,
		if ok then "admin.result.done" else "admin.result.nothing",
		{
			Value = value,
			Duration = duration,
			Scope = scope,
			Before = before,
			After = EventService.modifier("CapsuleLuck"),
		}
end

function Actions.NovaRain(admin, data)
	local scope = scopeOf(data)
	local duration = durationOf(data.Duration, AdminTools.MaxDuration)
	local ok = command({ Action = "Start", Type = "NovaRain", Duration = duration }, scope, admin.UserId)
	return ok,
		if ok then "admin.result.done" else "admin.result.nothing",
		{ Scope = scope, Duration = duration }
end

function Actions.Moment(admin, data)
	local id = data.Moment
	if type(id) ~= "string" or #id == 0 or #id > 40 or string.find(id, "[^%w_]") then
		return false, "admin.result.invalid"
	end
	local scope = scopeOf(data)
	local reset = data.Reset == true
	local params: { [string]: any } = { Moment = id }
	if reset then
		params.Reset = true
	end
	local ok = command({ Action = "Start", Type = "Moment", Params = params }, scope, admin.UserId)
	return ok,
		if ok then "admin.result.done" else "admin.result.nothing",
		{ Moment = id, Scope = scope, Reset = reset }
end

function Actions.Announce(admin, data)
	local scope = scopeOf(data)
	local ok, reached, text = DevService.announce(admin, data.Text, scope == "All")
	if not ok then
		return false, "admin.announce.failed", { Scope = scope }
	end
	local everywhere = scope == "Here" or reached or RunService:IsStudio()
	return true,
		if everywhere then "admin.result.done" else "admin.announce.local",
		{ Scope = scope, Text = text, Reached = reached }
end

function Actions.Kick(admin, data)
	local target = onlineTarget(data)
	if not target then
		return false, "admin.result.offline"
	end
	if target == admin or isProtected(target.UserId) then
		return false, "admin.result.protected", { Target = target.UserId }
	end
	local reason = reasonOf(data.Reason)
	-- die Anmerkung liest der Betroffene: sie läuft durch den Textfilter
	local note = noteOf(data.Note)
	if note then
		local ok, filtered = pcall(function()
			return TextService:FilterStringAsync(note, admin.UserId, Enum.TextFilterContext.PublicChat)
				:GetNonChatStringForBroadcastAsync()
		end)
		note = if ok and type(filtered) == "string" and filtered ~= "" then filtered else nil
	end
	if target.Parent ~= Players then
		return false, "admin.result.offline"
	end
	local language = Locale.fromLocaleId(target.LocaleId)
	local text = string.format(
		Locale.get(language, "admin.kick.message"),
		Locale.get(language, "admin.reason." .. reason)
	)
	if note then
		text ..= " (" .. note .. ")"
	end
	target:Kick(text)
	return true, "admin.result.done", { Target = target.UserId, Reason = reason, Note = note }
end

function Actions.Ban(admin, data)
	local userId = userIdOf(data.UserId)
	local duration = data.Duration
	if not userId or type(duration) ~= "number" or not table.find(AdminTools.BanDurations, duration) then
		return false, "admin.result.invalid"
	end
	if userId == admin.UserId or isProtected(userId) then
		return false, "admin.result.protected", { Target = userId }
	end
	local reason = reasonOf(data.Reason)
	local note = noteOf(data.Note)
	local target = Players:GetPlayerByUserId(userId)
	local language = if target then Locale.fromLocaleId(target.LocaleId) else "en"
	-- der Betroffene liest nur den festen Grund; die Anmerkung bleibt intern
	local display = string.format(
		Locale.get(language, "admin.ban.message"),
		Locale.get(language, "admin.reason." .. reason)
	)
	local private = `{reason} (Admin {admin.UserId})`
	if note then
		private ..= ": " .. note
	end
	local ok, err = pcall(function()
		(Players :: any):BanAsync({
			UserIds = { userId },
			Duration = duration,
			DisplayReason = display,
			PrivateReason = private,
			ApplyToUniverse = true,
			ExcludeAltAccounts = false,
		})
	end)
	local line =
		{ Target = userId, Duration = duration, Reason = reason, Note = note, Error = nil :: string? }
	if not ok then
		line.Error = tostring(err)
		return false, "admin.ban.failed", line, tostring(err)
	end
	return true, "admin.ban.done", line
end

function Actions.Unban(admin, data)
	local userId = userIdOf(data.UserId)
	if not userId then
		return false, "admin.result.invalid"
	end
	local ok, err = pcall(function()
		(Players :: any):UnbanAsync({ UserIds = { userId }, ApplyToUniverse = true })
	end)
	if not ok then
		return false,
			"admin.ban.failed",
			{ Target = userId, By = admin.UserId, Error = tostring(err) },
			tostring(err)
	end
	return true, "admin.unban.done", { Target = userId }
end

function Actions.Inspect(admin, data)
	local userId = userIdOf(data.UserId)
	if not userId then
		return false, "admin.result.invalid"
	end
	local target = Players:GetPlayerByUserId(userId)
	local saved: any = if target then DataService.get(target) else DataService.peek(userId)
	local name: string? = if target then target.Name else nil
	if not name then
		local ok, found = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		name = if ok and type(found) == "string" then found else nil
	end
	local summary = nil
	if type(saved) == "table" then
		local ok, built = pcall(summarize, saved)
		summary = if ok then built else nil
	end
	send(admin, {
		Type = "Inspect",
		UserId = userId,
		Name = name,
		Online = target ~= nil,
		Protected = isProtected(userId),
		Summary = summary,
	})
	return summary ~= nil,
		if summary then "admin.inspect.done" else "admin.inspect.none",
		{ Target = userId, Online = target ~= nil }
end

function Actions.Give(admin, data)
	local target = onlineTarget(data)
	if not target then
		return false, "admin.result.offline"
	end
	local raw = data.Reward
	if type(raw) ~= "table" then
		return false, "admin.result.invalid"
	end
	local fields = raw :: { [string]: unknown }
	local kind = fields.Kind
	if
		type(kind) ~= "string"
		or not table.find(AdminTools.GiveKinds, kind)
		or not validId(kind, fields.Id)
	then
		return false, "admin.result.invalid"
	end
	local limits = (AdminTools.Give :: any)[kind]
	local reward: RewardCore.Reward = {
		Kind = kind :: any,
		Id = if type(fields.Id) == "string" then fields.Id else nil,
		Amount = amountOf(fields.Amount, limits.Max),
		Nova = if kind == "Creature" then fields.Nova == true else nil,
	}
	if not DataService.get(target) or not RewardCore.valid(reward) then
		return false, "admin.result.nodata"
	end
	if not Rewards.canTake(target, { reward }) then
		return false, "admin.give.full", { Target = target.UserId, Kind = kind, Id = reward.Id }
	end
	local before = holding(target, kind, reward.Id)
	local ok = Rewards.grant(target, reward, `Admin:{admin.UserId}`)
	local line = {
		Target = target.UserId,
		Kind = kind,
		Id = reward.Id,
		Amount = reward.Amount,
		Nova = reward.Nova,
		Before = before,
		After = holding(target, kind, reward.Id),
	}
	if ok then
		-- auch im Protokoll des Empfängers nachvollziehbar
		AuditLog.write(target.UserId, "AdminGive", {
			By = admin.UserId,
			Kind = kind,
			Id = reward.Id,
			Amount = reward.Amount,
			Before = line.Before,
			After = line.After,
		})
	end
	return ok, if ok then "admin.give.done" else "admin.give.failed", line
end

function Actions.Take(admin, data)
	local target = onlineTarget(data)
	if not target then
		return false, "admin.result.offline"
	end
	local kind, id = data.Kind, data.Id
	if type(kind) ~= "string" or not table.find(AdminTools.TakeKinds, kind) then
		return false, "admin.result.invalid"
	end
	local current = DataService.get(target)
	if not current then
		return false, "admin.result.nodata"
	end
	local line: { [string]: any } = { Target = target.UserId, Kind = kind, Id = id }

	if kind == "Creature" then
		-- ein bestimmtes Sternwesen (seine eindeutige Id), nicht "irgendeins dieser Art"
		if type(id) ~= "string" or not current.Creatures[id] then
			return false, "admin.take.missing", line
		end
		if CreatureService.isBusy(id) then
			return false, "admin.take.busy", line
		end
		line.Before = CreatureCore.count(current :: any)
		local taken: CreatureCore.Creature? = nil
		DataService.update(target, function(saved)
			taken = CreatureCore.take(saved :: any, id)
		end)
		local creature = taken
		if not creature then
			return false, "admin.take.missing", line
		end
		line.After = CreatureCore.count(current :: any)
		line.Creature = { Kind = creature.Kind, Level = creature.Level, Nova = creature.Nova }
		CreatureService.sync(target)
	else
		if not validId(kind, id) then
			return false, "admin.result.invalid", line
		end
		local key = if type(id) == "string" then id else ""
		local before = holding(target, kind, key)
		-- nie unter null: höchstens, was da ist
		local amount = math.min(amountOf(data.Amount, 2 ^ 31), before)
		if amount <= 0 then
			return false, "admin.take.missing", line
		end
		DataService.update(target, function(saved)
			if kind == "Stardust" then
				saved.Stardust -= amount
			elseif kind == "Capsule" then
				local left = (saved.Capsules[key] or 0) - amount
				saved.Capsules[key] = if left > 0 then left else nil
			elseif kind == "Currency" then
				local wallet = saved.Live.Events.Currency
				wallet[key] = (wallet[key] or 0) - amount
			elseif kind == "Cosmetic" then
				saved.Arena.Unlocked[key] = nil
				-- gerade getragen: ablegen
				for slot, worn in saved.Arena.Selected do
					if worn == key then
						saved.Arena.Selected[slot] = ""
					end
				end
			end
		end)
		line.Amount = amount
		line.Before = before
		line.After = holding(target, kind, key)
		if kind == "Capsule" then
			CreatureService.sync(target)
		elseif kind == "Cosmetic" then
			Cosmetics.publish(target, current)
		end
	end
	AuditLog.write(target.UserId, "AdminTake", {
		By = admin.UserId,
		Kind = kind,
		Id = id,
		Amount = line.Amount,
		Creature = line.Creature,
		Before = line.Before,
		After = line.After,
	})
	return true, "admin.take.done", line
end

function Actions.Errors(admin, _data)
	local list = ErrorLog.recent("Errors", AdminTools.LogCount)
	send(admin, { Type = "Errors", Entries = list })
	return true, "admin.log.loaded", { Count = #list }
end

function Actions.Reports(admin, _data)
	local list = ErrorLog.recent("Reports", AdminTools.LogCount)
	send(admin, { Type = "Reports", Entries = list })
	return true, "admin.log.loaded", { Count = #list }
end

function Actions.Restart(admin, _data)
	-- erreicht jeden laufenden Lobby-Server (lobby UpdateService hört auf dieses Thema)
	local ok, err = pcall(function()
		MessagingService:PublishAsync(Updates.RestartTopic, admin.Name)
	end)
	if not ok then
		return false, "admin.restart.failed", { Error = tostring(err) }, tostring(err)
	end
	-- im Studio gibt es keine anderen Server
	local live = not RunService:IsStudio()
	return live, if live then "admin.restart.done" else "admin.restart.studio", {}
end

---------------------------------------------------------------------------
-- Remote und Start
---------------------------------------------------------------------------

local function sendServer(player: Player)
	send(player, {
		Type = "Server",
		StartedAt = startedAt,
		Place = ErrorLog.place(),
		PlaceVersion = game.PlaceVersion,
		Version = Version.Number,
		Job = string.sub(game.JobId, 1, 8),
		Reserved = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0,
	})
end

local function onAction(player: Player, payload: unknown)
	if not AdminService.isAdmin(player) or type(payload) ~= "table" then
		return
	end
	local data = payload :: Data
	local kind = data.Type
	if type(kind) ~= "string" then
		return
	end
	if kind == "Sync" then
		sendServer(player)
		return
	end
	local handler = Actions[kind]
	if not handler then
		return
	end
	local function answer(ok: boolean, message: string, detail: string?)
		send(player, { Type = "Result", Action = kind, Ok = ok, Message = message, Detail = detail })
	end
	if running[player] then
		answer(false, "admin.result.busy", nil)
		return
	end
	if SLOW[kind] then
		local now = os.clock()
		if now - (lastSlow[player] or -math.huge) < AdminTools.SlowCooldown then
			answer(false, "admin.result.busy", nil)
			return
		end
		lastSlow[player] = now
	end
	running[player] = true
	local called, ok, message, line, detail = pcall(handler, player, data)
	running[player] = nil
	if not called then
		-- der Fehler steht (über ScriptContext hinaus) auch im AuditLog
		AuditLog.write(player.UserId, "Admin", { Action = kind, Ok = false, Error = tostring(ok) })
		answer(false, "admin.result.error", tostring(ok))
		return
	end
	local entry: { [string]: any } = line or {}
	entry.Action = kind
	entry.Ok = ok
	AuditLog.write(player.UserId, "Admin", entry)
	answer(ok, message, detail)
end

local function onPlayer(player: Player)
	player:SetAttribute("SF_Admin", AdminService.isAdmin(player))
end

function AdminService.start()
	startedAt = workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		running[player] = nil
		lastSlow[player] = nil
	end)
	Net.on(Net.Events.AdminAction, function(player: Player, payload: unknown)
		onAction(player, payload)
	end)
end

return AdminService
