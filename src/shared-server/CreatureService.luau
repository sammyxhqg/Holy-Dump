--!strict
-- Sternwesen auf dem Server (beide Places): Sammlung, Ausrüsten, Sperren, Kapseln öffnen,
-- Sternschmiede, Sternenkatalog. Jede Änderung an der Sammlung läuft hier durch – der
-- Client schickt nur Wünsche (CreatureAction), geprüft und entschieden wird hier.
--   * eindeutige Ids (UUID) vergibt nur dieser Service
--   * Zufall (Kapsel, Supernova) würfelt nur dieser Service
--   * jede Kapsel, Verschmelzung und Belohnung steht im AuditLog
-- Der Client bekommt seine Sammlung als Ganzes (CreatureState, Type = "State"); die
-- ausgerüsteten Wesen stehen zusätzlich als Spieler-Attribut bereit, damit alle sie sehen.
--
-- Kapseln und Schmiede gibt es nur in der Sternwarte (start({ Shop = true })).
-- Nach dem Laden werden zuerst offene Tausche nachgeholt (TradeJournal); bis dahin nimmt
-- der Service von diesem Spieler nichts an.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Capsules = require(Shared.Config.Capsules)
local CapsuleCore = require(Shared.Gameplay.CapsuleCore)
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local Creatures = require(Shared.Config.Creatures)
local Net = require(Shared.Net)
local Rifts = require(Shared.Config.Rifts)
local ShopCore = require(Shared.Gameplay.ShopCore)
local Signal = require(Shared.Util.Signal)
local TradeCore = require(Shared.Gameplay.TradeCore)
local Trading = require(Shared.Config.Trading)

local Analytics = require(script.Parent.Analytics)
local AuditLog = require(script.Parent.AuditLog)
local DataService = require(script.Parent.Data.DataService)
local Progress = require(script.Parent.Progress)
local Schema = require(script.Parent.Data.Schema)
local TradeJournal = require(script.Parent.Trade.TradeJournal)

local PLAYTIME_INTERVAL = 30

local CreatureService = {}

-- (Spieler) Sammlung oder Ausrüstung hat sich geändert
CreatureService.Changed = Signal.new() :: Signal.Signal<Player>

local random = Random.new()
local ready: { [Player]: boolean } = {} -- Tausche nachgeholt, Aktionen erlaubt
local busyChecks: { (uuid: string) -> boolean } = {}
local shop = false

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.CreatureState):FireClient(player, payload)
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

local function newId(): string
	return HttpService:GenerateGUID(false)
end

local function today(): { month: number, day: number }
	local date = os.date("!*t") :: any
	return { month = date.month, day = date.day }
end

-- Event-Faktor (1 = kein Event). Erst beim Aufruf geladen: der Event-Service vergibt selbst
-- Belohnungen, die über diesen Service laufen – oben eingebunden wäre das ein Kreis.
local function eventModifier(name: string): number
	local ok, value = pcall(function()
		return (require(script.Parent.EventService) :: any).modifier(name)
	end)
	return if ok and type(value) == "number" and value > 0 then value else 1
end

-- Hinweis an den Spieler (Locale-Schlüssel, erscheint als Toast)
function CreatureService.notify(player: Player, key: string)
	fail(player, key)
end

-- Steckt dieses Sternwesen gerade in einem Tausch?
function CreatureService.isBusy(uuid: string): boolean
	for _, check in busyChecks do
		if check(uuid) then
			return true
		end
	end
	return false
end

function CreatureService.addBusyCheck(check: (uuid: string) -> boolean)
	table.insert(busyChecks, check)
end

function CreatureService.isReady(player: Player): boolean
	return ready[player] == true
end

function CreatureService.tradeUnlocked(data: Schema.PlayerData): boolean
	return RunService:IsStudio() or data.PlayTime >= Trading.MinPlayTime
end

-- Sammlung an den Client schicken und die ausgerüsteten Wesen für alle veröffentlichen
function CreatureService.sync(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	player:SetAttribute(Creatures.EquippedAttribute, CreatureCore.publicEquipped(data))
	send(player, {
		Type = "State",
		Creatures = data.Creatures,
		Equipped = data.Equipped,
		-- Plätze samt Game Passes (Grundgröße + Rucksack, drei oder vier Begleiter)
		Slots = CreatureCore.slots(data),
		MaxEquipped = CreatureCore.maxEquipped(data),
		Catalog = data.Catalog,
		Capsules = data.Capsules,
		Titles = data.Titles,
		Trades = data.Trades,
		-- Himmelsrisse und Himmelsinsel: Splitter für die Schmiede, ausgestellte Sternwesen
		Splinters = data.Rifts.Splinters,
		Displayed = data.Island.Pedestals,
		TradeUnlocked = CreatureService.tradeUnlocked(data),
		TradeAfter = math.max(0, Trading.MinPlayTime - data.PlayTime),
	})
	CreatureService.Changed:Fire(player)
end

-- Summe der Boni der ausgerüsteten Sternwesen (leer, solange nichts geladen ist)
function CreatureService.bonuses(player: Player): { [string]: number }
	-- Arena: alle haben dieselben Fähigkeiten, Sternwesen sind dort nur Begleiter
	if workspace:GetAttribute("SF_NoBonuses") == true then
		return {}
	end
	local data = DataService.get(player)
	return if data then CreatureCore.bonuses(data) else {}
end

function CreatureService.bonus(player: Player, kind: Creatures.AbilityType): number
	return CreatureService.bonuses(player)[kind] or 0
end

---------------------------------------------------------------------------
-- Vergeben (für andere Services: Käfige, Belohnungen)
---------------------------------------------------------------------------

-- Ein Sternwesen schenken. Liefert seine Id – oder nil, wenn das Inventar voll ist.
function CreatureService.grant(
	player: Player,
	kind: string,
	origin: CreatureCore.Origin,
	from: string?,
	nova: boolean?
): string?
	local data = DataService.get(player)
	if not data or not Creatures.ById[kind] then
		return nil
	end
	if not CreatureCore.hasSpace(data, 1) then
		return nil
	end
	local uuid = newId()
	DataService.update(player, function(current)
		CreatureCore.grant(current, uuid, kind, origin, from, os.time(), nova)
	end)
	AuditLog.write(
		player.UserId,
		"Grant",
		{ Id = uuid, Kind = kind, Origin = origin, From = from, Nova = nova }
	)
	send(
		player,
		{ Type = "Gained", Uuid = uuid, Kind = kind, Nova = nova == true, Origin = origin, From = from }
	)
	CreatureService.sync(player)
	return uuid
end

-- Ungeöffnete Kapseln schenken
function CreatureService.grantCapsule(
	player: Player,
	capsuleId: string,
	amount: number?,
	reason: string?
): boolean
	if not Capsules.ById[capsuleId] then
		return false
	end
	local count = amount or 1
	-- nur ganze, positive, endliche Mengen (ein Minus oder NaN würde den Vorrat zerstören)
	if count ~= math.floor(count) or count < 1 or count >= math.huge then
		return false
	end
	local ok = DataService.update(player, function(data)
		data.Capsules[capsuleId] = (data.Capsules[capsuleId] or 0) + count
	end)
	if ok then
		AuditLog.write(player.UserId, "CapsuleGift", { Capsule = capsuleId, Count = count, Reason = reason })
		send(player, { Type = "CapsuleGift", Capsule = capsuleId, Count = count, Reason = reason })
		CreatureService.sync(player)
	end
	return ok
end

-- Einmalige Belohnung: give läuft nur beim ersten Mal (Schlüssel im Spielstand)
function CreatureService.once(player: Player, key: string, give: () -> boolean): boolean
	local data = DataService.get(player)
	if not data or data.Rewards[key] then
		return false
	end
	if not give() then
		return false
	end
	DataService.update(player, function(current)
		current.Rewards[key] = true
	end)
	return true
end

-- Gefangenen Stern eines Levels befreien: sein festes Sternwesen gibt es genau einmal.
-- Liefert "Granted", "Already" oder "Full" (Inventar voll – der Käfig bleibt zu).
function CreatureService.freeCage(player: Player, levelId: string, kind: string): string
	local data = DataService.get(player)
	if not data or not Creatures.ById[kind] then
		return "Full"
	end
	if data.Cages[levelId] then
		return "Already"
	end
	local uuid = CreatureService.grant(player, kind, "Level", levelId)
	if not uuid then
		return "Full"
	end
	DataService.update(player, function(current)
		current.Cages[levelId] = true
	end)
	return "Granted"
end

---------------------------------------------------------------------------
-- Aktionen des Spielers
---------------------------------------------------------------------------

local function announce(player: Player, kind: string, nova: boolean)
	local def = Creatures.ById[kind]
	if not def then
		return
	end
	if nova or def.Rarity == Capsules.AnnounceFrom then
		Net.event(Net.Events.Announce):FireAllClients({
			Type = "Creature",
			UserId = player.UserId,
			Name = player.DisplayName,
			Kind = kind,
			Nova = nova,
		})
	end
end

local function openCapsules(
	player: Player,
	data: Schema.PlayerData,
	capsuleId: unknown,
	amount: unknown,
	pay: unknown
)
	if not shop then
		return
	end
	-- Event-Faktoren vorab lesen (zwischen Prüfen und Bezahlen darf nichts warten)
	local luck = eventModifier("CapsuleLuck")
	local novaFactor = eventModifier("NovaChance")
	local capsule = type(capsuleId) == "string" and Capsules.ById[capsuleId]
	if not capsule then
		return fail(player, "capsule.error.unknown")
	end
	if
		type(amount) ~= "number"
		or amount ~= math.floor(amount)
		or amount < 1
		or amount > Capsules.MaxBatch
	then
		return fail(player, "capsule.error.amount")
	end
	local owned = pay == "Owned"
	if not owned and not CapsuleCore.available(capsule, today()) then
		return fail(player, "capsule.error.season")
	end
	if not CreatureCore.hasSpace(data, amount) then
		return fail(player, "capsule.error.full")
	end
	local price = (capsule.Price.Stardust or 0) * amount
	if owned then
		if (data.Capsules[capsule.Id] or 0) < amount then
			return fail(player, "capsule.error.none")
		end
	elseif data.Stardust < price then
		return fail(player, "capsule.error.stardust")
	end

	-- alles geprüft: bezahlen und würfeln in einem Zug (ohne Warten dazwischen)
	local results = {}
	local paid = 0 -- so viele der geöffneten Kapseln stammen aus einem Robux-Kauf
	DataService.update(player, function(current)
		if owned then
			paid = ShopCore.takePaidCapsules(current, capsule.Id, amount)
			current.Capsules[capsule.Id] -= amount
			if current.Capsules[capsule.Id] <= 0 then
				current.Capsules[capsule.Id] = nil
			end
		else
			current.Stardust -= price
		end
		for _ = 1, amount do
			local kind, nova =
				CapsuleCore.roll(capsule, random:NextNumber(), random:NextNumber(), luck, novaFactor)
			local uuid = newId()
			local isNew = not current.Catalog.Seen[kind]
			local creature = CreatureCore.grant(current, uuid, kind, "Capsule", capsule.Id, os.time(), nova)
			-- aus einer bezahlten Kapsel: Vermerk für die Tausch-Richtlinie von Roblox
			if #results < paid then
				creature.Paid = true
			end
			table.insert(results, { Uuid = uuid, Kind = kind, Nova = nova, New = isNew })
		end
		current.Collection.Capsules += amount
	end)
	local logged = {}
	local novas = 0
	for _, result in results do
		table.insert(logged, { Id = result.Uuid, Kind = result.Kind, Nova = result.Nova })
		announce(player, result.Kind, result.Nova)
		novas += if result.Nova then 1 else 0
	end
	AuditLog.write(player.UserId, "Capsule", {
		Capsule = capsule.Id,
		Paid = if owned then "Owned" else price,
		Results = logged,
	})
	if #results > 0 then
		if not owned then
			Analytics.economy(player, "Sink", "Stardust", price, data.Stardust, "CapsuleShop", capsule.Id)
		end
		Analytics.funnel(player, "FirstCapsule")
		Progress.report(player, "CapsuleOpened", #results, capsule.Id)
		Progress.report(player, "NovaFound", novas)
	end
	send(player, { Type = "Opened", Capsule = capsule.Id, Results = results })
	CreatureService.sync(player)
end

local function forge(player: Player, data: Schema.PlayerData, uuids: unknown, splinter: unknown)
	if not shop then
		return
	end
	local novaFactor = eventModifier("NovaChance")
	-- ein Riss-Splitter als Zutat hebt die Supernova-Chance (nur, wenn einer da ist)
	local useSplinter = splinter == true
	if useSplinter and data.Rifts.Splinters < 1 then
		return fail(player, "forge.error.splinter")
	end
	if type(uuids) ~= "table" then
		return fail(player, "forge.error.invalid")
	end
	local list: { string } = {}
	for _, uuid in uuids :: { any } do
		if type(uuid) ~= "string" or #list >= Trading.Forge.Need then
			return fail(player, "forge.error.invalid")
		end
		if CreatureService.isBusy(uuid) then
			return fail(player, "forge.error.busy")
		end
		table.insert(list, uuid)
	end
	local ok, reason = CreatureCore.forgeCheck(data, list)
	if not ok then
		return fail(player, "forge.error." .. string.lower(reason or "invalid"))
	end
	-- war schon eine Zutat Supernova, ist das Ergebnis keine neu gefundene
	local hadNova = false
	for _, uuid in list do
		local used = data.Creatures[uuid]
		if used and used.Nova then
			hadNova = true
		end
	end
	local newUuid = newId()
	local result: CreatureCore.Creature? = nil
	DataService.update(player, function(current)
		result = CreatureCore.forge(
			current,
			list,
			newUuid,
			os.time(),
			random:NextNumber(),
			-- (Event "NovaChance": gedeckelt, siehe CapsuleCore.novaChance; Faktor 1 ändert nichts)
			CapsuleCore.novaChance(
				if useSplinter then Rifts.SplinterNovaChance else Trading.Forge.NovaChance,
				novaFactor
			)
		)
		if result then
			current.Collection.Forges += 1
			if useSplinter then
				current.Rifts.Splinters -= 1
			end
		end
	end)
	local made = result
	if not made then
		return fail(player, "forge.error.invalid")
	end
	AuditLog.write(player.UserId, "Forge", {
		Used = list,
		Id = newUuid,
		Kind = made.Kind,
		Level = made.Level,
		Nova = made.Nova,
		Splinter = useSplinter,
	})
	if made.Nova then
		announce(player, made.Kind, true)
	end
	Progress.report(player, "Forged")
	if made.Nova and not hadNova then
		Progress.report(player, "NovaFound")
	end
	send(
		player,
		{ Type = "Forged", Uuid = newUuid, Kind = made.Kind, Level = made.Level, Nova = made.Nova == true }
	)
	CreatureService.sync(player)
end

local function claim(player: Player, data: Schema.PlayerData, id: unknown)
	if type(id) ~= "string" or CreatureCore.milestoneState(data, id) ~= "Ready" then
		return
	end
	for _, milestone in Trading.Milestones do
		if milestone.Id == id then
			local reward = milestone.Reward
			DataService.update(player, function(current)
				current.Catalog.Claimed[id] = true
				if type(reward.Stardust) == "number" then
					current.Stardust += reward.Stardust
				end
				if type(reward.Capsule) == "string" then
					current.Capsules[reward.Capsule] = (current.Capsules[reward.Capsule] or 0) + 1
				end
				if type(reward.Title) == "string" then
					current.Titles[reward.Title] = true
				end
			end)
			AuditLog.write(player.UserId, "Milestone", { Id = id, Reward = reward })
			if type(reward.Stardust) == "number" then
				Analytics.economy(player, "Source", "Stardust", reward.Stardust, data.Stardust, "Catalog", id)
			end
			send(player, { Type = "Claimed", Id = id, Reward = reward })
			CreatureService.sync(player)
			return
		end
	end
end

local function onAction(player: Player, action: unknown, a: unknown, b: unknown, c: unknown)
	local data = DataService.get(player)
	if not data or not ready[player] then
		return
	end
	if action == "Equip" and type(a) == "string" then
		local slot = if type(b) == "number" then b else nil
		local changed, reason = false, nil :: string?
		DataService.update(player, function(current)
			changed, reason = CreatureCore.equip(current, a, slot)
		end)
		if changed then
			CreatureService.sync(player)
		elseif reason == "Displayed" then
			-- steht auf der Himmelsinsel: erst vom Sockel nehmen
			fail(player, "creature.error.displayed")
		end
	elseif action == "Unequip" and type(a) == "string" then
		local changed = false
		DataService.update(player, function(current)
			changed = CreatureCore.unequip(current, a)
		end)
		if changed then
			CreatureService.sync(player)
		end
	elseif action == "Lock" and type(a) == "string" then
		-- in einem laufenden Tausch lässt sich nichts sperren (das Angebot stünde sonst falsch da)
		if CreatureService.isBusy(a) then
			return fail(player, "creature.error.busy")
		end
		local changed = false
		DataService.update(player, function(current)
			changed = CreatureCore.setLocked(current, a, b == true)
		end)
		if changed then
			CreatureService.sync(player)
		end
	elseif action == "Open" then
		openCapsules(player, data, a, b, c)
	elseif action == "Forge" then
		forge(player, data, a, b)
	elseif action == "Claim" then
		claim(player, data, a)
	elseif action == "Sync" then
		CreatureService.sync(player)
	end
end

---------------------------------------------------------------------------
-- Laden, Spielzeit
---------------------------------------------------------------------------

-- Offene Tausche nachholen (nach einem Server-Ausfall), dann ist der Spieler bereit
local function onLoaded(player: Player)
	local userId = player.UserId
	local applied = TradeJournal.reconcile(userId, function(record): boolean?
		local changed = false
		local loaded = DataService.update(player, function(data)
			changed = TradeCore.applySide(data, record, userId)
		end)
		-- Spielstand inzwischen freigegeben (gegangen, Teleport): Vormerkung stehen lassen,
		-- sonst ginge diese Seite des Tauschs für immer verloren
		if not loaded then
			return nil
		end
		return changed
	end)
	if player.Parent ~= Players then
		return
	end
	if #applied > 0 then
		for _, record in applied do
			AuditLog.write(userId, "TradeRecovered", { Id = record.Id, A = record.A, B = record.B })
		end
		-- erst speichern, dann austragen: sonst ginge der Tausch bei einem weiteren Ausfall verloren
		-- (geprüft wird der wirklich geschriebene Stand: ein Speichern, das schon vor dem
		-- Nachholen unterwegs war, zählt nicht)
		local function allSaved(saved: any): boolean
			local marks = type(saved) == "table" and saved.AppliedTrades
			if type(marks) ~= "table" then
				return false
			end
			for _, record in applied do
				if marks[record.Id] == nil then
					return false
				end
			end
			return true
		end
		if DataService.saveChecked(player, allSaved) then
			for _, record in applied do
				TradeJournal.finish(userId, record.Id)
			end
		end
		-- (saveChecked wartet: inzwischen gegangen = PlayerRemoving schon gelaufen, nicht mehr eintragen)
		if player.Parent ~= Players then
			return
		end
	end
	ready[player] = true
	CreatureService.sync(player)
end

function CreatureService.start(options: { Shop: boolean? }?)
	shop = options ~= nil and options.Shop == true
	AuditLog.start()
	Net.on(Net.Events.CreatureAction, onAction)

	DataService.ProfileLoaded:Connect(function(player)
		task.spawn(onLoaded, player)
	end)
	DataService.ProfileReset:Connect(function(player)
		CreatureService.sync(player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			task.spawn(onLoaded, player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		ready[player] = nil
	end)

	-- Spielzeit zählen (Tauschen ist erst ab einer Mindestspielzeit frei)
	task.spawn(function()
		while true do
			task.wait(PLAYTIME_INTERVAL)
			for _, player in Players:GetPlayers() do
				local data = DataService.get(player)
				if data then
					local before = CreatureService.tradeUnlocked(data)
					data.PlayTime += PLAYTIME_INTERVAL
					if not before and CreatureService.tradeUnlocked(data) then
						CreatureService.sync(player)
					end
					-- jede volle Minute Spielzeit melden (Aufgaben, Sternenpass)
					if
						math.floor(data.PlayTime / 60) > math.floor((data.PlayTime - PLAYTIME_INTERVAL) / 60)
					then
						Progress.report(player, "PlayMinutes", 1)
					end
				end
			end
		end
	end)
end

return CreatureService
