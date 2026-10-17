--!strict
-- Entwickler-Werkzeuge (Config.Developers). Läuft in beiden Places.
--   * markiert Entwickler mit dem Spieler-Attribut "SF_Dev" (für die UI)
--   * DevAction "ResetData": setzt den EIGENEN Spielstand auf den Anfang zurück
--   * DevAction "GrantStardust" / "GrantCapsules" / "GrantCreatures": Testmaterial für die
--     Sammlung (nur für den eigenen Spielstand, steht im AuditLog)
--   * DevAction "RestartLobbies": startet sofort alle Lobby-Server neu (nach einem
--     Update; die Spieler werden weitergeleitet, siehe lobby UpdateService)
--   * DevAction "Gift": Sternenstaub, Kapseln oder Sternwesen an andere verschenken
--     (Config.DevGifts) – an einen Spieler, an alle auf diesem Server oder an alle, die
--     gerade online sind. Andere Server erreicht das Geschenk über MessagingService; sie
--     melden zurück, bei wie vielen Spielern es angekommen ist. Steht im AuditLog.
--   * DevAction "Message": Nachricht an alle Spieler auf allen Servern (Config.DevMessages),
--     mit Profilbild und Namen des Absenders. Der Text läuft hier durch den Roblox-Textfilter
--     (das geht nur auf dem Server, auf dem der Absender ist) und geht gefiltert weiter.
-- Jede Aktion wird hier geprüft – der Client darf nichts davon allein.

local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Admins = require(Shared.Config.Admins)
local Capsules = require(Shared.Config.Capsules)
local Developers = require(Shared.Config.Developers)
local DevGifts = require(Shared.Config.DevGifts)
local DevMessages = require(Shared.Config.DevMessages)
local Net = require(Shared.Net)
local Updates = require(Shared.Config.Updates)

local DataService = require(script.Parent.Data.DataService)
local Schema = require(script.Parent.Data.Schema)

local ACTION_COOLDOWN = 3

local Analytics = require(script.Parent.Analytics)
local AuditLog = require(script.Parent.AuditLog)
local CreatureService = require(script.Parent.CreatureService)
local Creatures = require(Shared.Config.Creatures)

local DevService = {}

local lastAction: { [Player]: number } = {}

function DevService.isDeveloper(player: Player): boolean
	if Developers.Studio and RunService:IsStudio() then
		return true
	end
	return table.find(Developers.UserIds, player.UserId) ~= nil
end

local function onPlayer(player: Player)
	player:SetAttribute("SF_Dev", DevService.isDeveloper(player))
end

---------------------------------------------------------------------------
-- Geschenke
---------------------------------------------------------------------------

type Gift = { Kind: string, Item: string?, Amount: number, Nova: boolean }
-- Empfänger: alle Online-Spieler, alle auf diesem Server oder ein Spieler (UserId)
type Target = { Scope: "All" | "Server" | "User", UserId: number? }

-- Rückmeldungen der anderen Server, solange ein Geschenk unterwegs ist (Geschenk-Id -> Zähler)
local pending: { [string]: { Given: number, Failed: number } } = {}
local seen: { [string]: boolean } = {} -- schon verteilte Geschenke (falls eine Nachricht doppelt kommt)

-- Prüft ein Geschenk (vom Client oder von einem anderen Server): nur bekannte Dinge in den
-- Mengen aus Config.DevGifts.
local function parseGift(raw: unknown): Gift?
	if type(raw) ~= "table" then
		return nil
	end
	local data = raw :: { [string]: unknown }
	local kind, item, amount = data.Kind, data.Item, data.Amount
	if type(amount) ~= "number" then
		return nil
	end
	if kind == "Stardust" then
		if table.find(DevGifts.Stardust, amount) then
			return { Kind = "Stardust", Amount = amount, Nova = false }
		end
	elseif kind == "Capsule" then
		if type(item) == "string" and Capsules.ById[item] and table.find(DevGifts.CapsuleCounts, amount) then
			return { Kind = "Capsule", Item = item, Amount = amount, Nova = false }
		end
	elseif kind == "Creature" then
		if
			type(item) == "string"
			and Creatures.ById[item]
			and table.find(DevGifts.CreatureCounts, amount)
		then
			return { Kind = "Creature", Item = item, Amount = amount, Nova = data.Nova == true }
		end
	end
	return nil
end

-- Einem Spieler auf diesem Server das Geschenk geben. false: nichts angekommen
-- (Spielstand noch nicht geladen oder Inventar voll).
local function give(player: Player, gift: Gift, by: number): boolean
	if not DataService.get(player) then
		return false
	end
	local ok = false
	if gift.Kind == "Stardust" then
		ok = DataService.update(player, function(data)
			data.Stardust += gift.Amount
		end)
		if ok then
			Net.event(Net.Events.DevResult):FireClient(player, "Received", gift.Amount)
			local saved = DataService.get(player)
			if saved then
				Analytics.economy(player, "Source", "Stardust", gift.Amount, saved.Stardust, "Dev")
			end
		end
	elseif not CreatureService.isReady(player) then
		return false
	elseif gift.Kind == "Capsule" then
		ok = CreatureService.grantCapsule(player, gift.Item :: string, gift.Amount, "Dev")
	elseif gift.Kind == "Creature" then
		for _ = 1, gift.Amount do
			-- solange Platz ist; ein volles Inventar bekommt den Rest nicht
			if CreatureService.grant(player, gift.Item :: string, "Dev", nil, gift.Nova) then
				ok = true
			else
				break
			end
		end
	end
	if ok then
		AuditLog.write(player.UserId, "DevGift", {
			By = by,
			Kind = gift.Kind,
			Item = gift.Item,
			Amount = gift.Amount,
			Nova = gift.Nova,
		})
	end
	return ok
end

-- Geschenk an die Empfänger auf DIESEM Server; liefert (angekommen, nicht angekommen)
local function giveHere(target: Target, gift: Gift, by: number): (number, number)
	local receivers: { Player } = {}
	if target.Scope == "User" then
		local player = target.UserId and Players:GetPlayerByUserId(target.UserId)
		if player then
			table.insert(receivers, player)
		end
	else
		receivers = Players:GetPlayers()
	end
	local given, failed = 0, 0
	for _, player in receivers do
		if give(player, gift, by) then
			given += 1
		else
			failed += 1
		end
	end
	return given, failed
end

local function publish(topic: string, data: { [string]: any }): boolean
	return (pcall(function()
		MessagingService:PublishAsync(topic, data)
	end))
end

-- Nachricht eines anderen Servers: ein Geschenk für Spieler hier oder die Rückmeldung
-- auf ein Geschenk von hier.
local function onGiftMessage(raw: unknown)
	if type(raw) ~= "table" then
		return
	end
	local data = raw :: { [string]: unknown }
	local ack = data.Ack
	if type(ack) == "string" then
		local counts = pending[ack]
		if counts and type(data.Given) == "number" and type(data.Failed) == "number" then
			counts.Given += data.Given
			counts.Failed += data.Failed
		end
		return
	end
	local id, by = data.Id, data.By
	if type(id) ~= "string" or type(by) ~= "number" or data.Job == game.JobId or seen[id] then
		return
	end
	-- Nachrichten kommen nur von unseren Servern; der Absender muss trotzdem Entwickler sein
	if not RunService:IsStudio() and not table.find(Developers.UserIds, by) then
		return
	end
	local gift = parseGift(data.Gift)
	if not gift then
		return
	end
	local target: Target
	if data.Target == "All" then
		target = { Scope = "All" }
	elseif type(data.Target) == "number" then
		target = { Scope = "User", UserId = data.Target }
	else
		return
	end
	seen[id] = true
	local given, failed = giveHere(target, gift, by)
	if given + failed > 0 then
		publish(DevGifts.Topic, { Ack = id, Given = given, Failed = failed })
	end
end

-- Empfänger aus der Anfrage des Clients. Ein Name wird zur UserId aufgelöst (wartet);
-- liefert nil und einen Grund, wenn es den Namen nicht gibt.
local function parseTarget(raw: unknown): (Target?, string?)
	if type(raw) ~= "table" then
		return nil, "Invalid"
	end
	local data = raw :: { [string]: unknown }
	local scope = data.Scope
	if scope == "All" then
		return { Scope = "All" }, nil
	elseif scope == "Server" then
		return { Scope = "Server" }, nil
	elseif scope == "User" then
		local userId = data.UserId
		if type(userId) == "number" and userId == math.floor(userId) and userId > 0 then
			return { Scope = "User", UserId = userId }, nil
		end
	elseif scope == "Name" then
		local name = data.Name
		if
			type(name) ~= "string"
			or #name < 3
			or #name > DevGifts.NameLength
			or string.find(name, "[^%w_]")
		then
			return nil, "Unknown"
		end
		for _, other in Players:GetPlayers() do
			if string.lower(other.Name) == string.lower(name) then
				return { Scope = "User", UserId = other.UserId }, nil
			end
		end
		local ok, userId = pcall(function()
			return Players:GetUserIdFromNameAsync(name)
		end)
		if ok and type(userId) == "number" then
			return { Scope = "User", UserId = userId }, nil
		end
		return nil, "Unknown"
	end
	return nil, "Invalid"
end

local function onGift(player: Player, raw: unknown)
	local reply = Net.event(Net.Events.DevResult)
	local gift = parseGift(raw)
	if not gift then
		reply:FireClient(player, "Gift", 0, 0)
		return
	end
	local target, reason = parseTarget(raw)
	if not target then
		reply:FireClient(player, if reason == "Unknown" then "GiftUnknown" else "Gift", 0, 0)
		return
	end
	local given, failed = giveHere(target, gift, player.UserId)
	-- alle Online-Spieler – oder ein Spieler, der nicht hier ist: die anderen Server fragen
	if target.Scope == "All" or (target.Scope == "User" and given + failed == 0) then
		local id = HttpService:GenerateGUID(false)
		local counts = { Given = 0, Failed = 0 }
		pending[id] = counts
		seen[id] = true
		local sent = publish(DevGifts.Topic, {
			Id = id,
			Job = game.JobId,
			By = player.UserId,
			Target = if target.Scope == "All" then "All" else target.UserId,
			Gift = gift,
		})
		if sent then
			task.wait(DevGifts.AckWait)
		end
		pending[id] = nil
		given += counts.Given
		failed += counts.Failed
	end
	print(
		`[Dev] {player.Name} verschenkt {gift.Amount} x {gift.Item or gift.Kind}: {given} angekommen, {failed} nicht`
	)
	if player.Parent == Players then
		reply:FireClient(player, "Gift", given, failed)
	end
end

---------------------------------------------------------------------------
-- Nachrichten an alle
---------------------------------------------------------------------------

type Message = { UserId: number, Name: string, Display: string, Text: string }

local lastMessage: { [Player]: number } = {}

-- Text einer Nachricht säubern: eine Zeile, außen ohne Leerraum, 1 bis MaxLength Zeichen
local function cleanText(raw: unknown): string?
	if type(raw) ~= "string" or #raw > DevMessages.MaxLength * 4 then
		return nil
	end
	local text = string.gsub(raw, "%c", " ")
	text = string.gsub(text, "%s+", " ")
	text = string.match(text, "^%s*(.-)%s*$") or ""
	local length = utf8.len(text)
	if not length or length < 1 or length > DevMessages.MaxLength then
		return nil
	end
	return text
end

local function showMessage(message: Message)
	Net.event(Net.Events.DevMessage):FireAllClients(message)
end

-- Nachricht eines anderen Servers (dort schon gefiltert): hier allen zeigen
local function onMessageRelay(raw: unknown)
	if type(raw) ~= "table" then
		return
	end
	local data = raw :: { [string]: unknown }
	local id, by, name, display = data.Id, data.By, data.Name, data.Display
	if type(id) ~= "string" or type(by) ~= "number" or data.Job == game.JobId or seen[id] then
		return
	end
	-- (Ansagen aus dem Admin-Panel kommen von Admins, siehe DevService.announce)
	if
		not RunService:IsStudio()
		and not table.find(Developers.UserIds, by)
		and not table.find(Admins.UserIds, by)
	then
		return
	end
	local text = cleanText(data.Text)
	if not text or type(name) ~= "string" or type(display) ~= "string" or #name > 40 or #display > 80 then
		return
	end
	seen[id] = true
	showMessage({ UserId = by, Name = name, Display = display, Text = text })
end

local function onMessage(player: Player, raw: unknown)
	local reply = Net.event(Net.Events.DevResult)
	local text = cleanText(raw)
	if not text then
		reply:FireClient(player, "Message", false)
		return
	end
	local now = os.clock()
	if now - (lastMessage[player] or -math.huge) < DevMessages.Cooldown then
		reply:FireClient(player, "MessageWait")
		return
	end
	lastMessage[player] = now
	-- Pflicht: Text, den andere lesen, läuft durch den Roblox-Textfilter
	local ok, filtered = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" or filtered == "" then
		lastMessage[player] = nil
		if player.Parent == Players then
			reply:FireClient(player, "Message", false)
		end
		return
	end
	local message: Message =
		{ UserId = player.UserId, Name = player.Name, Display = player.DisplayName, Text = filtered }
	showMessage(message)
	local id = HttpService:GenerateGUID(false)
	seen[id] = true
	local sent = publish(DevMessages.Topic, {
		Id = id,
		Job = game.JobId,
		By = message.UserId,
		Name = message.Name,
		Display = message.Display,
		Text = message.Text,
	})
	AuditLog.write(player.UserId, "DevMessage", { Text = filtered, Sent = sent })
	print(`[Dev] {player.Name} schreibt an alle: {filtered}`)
	if player.Parent == Players then
		-- zweiter Wert: hat die Nachricht auch die anderen Server erreicht?
		reply:FireClient(player, "Message", true, sent or RunService:IsStudio())
	end
end

-- Ansage aus dem Admin-Panel (AdminService prüft vorher die Berechtigung): derselbe Weg wie
-- die Entwickler-Nachricht – Textfilter, Karte bei allen hier, mit everywhere auch auf allen
-- anderen Servern. Wartet auf den Filter. Liefert (angekommen, andere Server erreicht, Text).
function DevService.announce(player: Player, raw: unknown, everywhere: boolean): (boolean, boolean, string?)
	local text = cleanText(raw)
	if not text then
		return false, false, nil
	end
	local ok, filtered = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" or filtered == "" then
		return false, false, nil
	end
	local message: Message =
		{ UserId = player.UserId, Name = player.Name, Display = player.DisplayName, Text = filtered }
	showMessage(message)
	local sent = false
	if everywhere then
		local id = HttpService:GenerateGUID(false)
		seen[id] = true
		sent = publish(DevMessages.Topic, {
			Id = id,
			Job = game.JobId,
			By = message.UserId,
			Name = message.Name,
			Display = message.Display,
			Text = message.Text,
		})
	end
	return true, sent, filtered
end

function DevService.start()
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		lastMessage[player] = nil
	end)

	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(DevGifts.Topic, function(message)
				task.spawn(onGiftMessage, message.Data)
			end)
		end)
	end)

	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(DevMessages.Topic, function(message)
				task.spawn(onMessageRelay, message.Data)
			end)
		end)
	end)

	Net.on(Net.Events.DevAction, function(player, action, payload)
		if not DevService.isDeveloper(player) then
			return
		end
		local now = os.clock()
		if now - (lastAction[player] or -math.huge) < ACTION_COOLDOWN then
			return
		end
		lastAction[player] = now

		if action == "ResetData" then
			local ok = DataService.reset(player)
			if ok then
				print(`[Dev] {player.Name} hat den eigenen Spielstand zurückgesetzt`)
			end
			Net.event(Net.Events.DevResult):FireClient(player, "ResetData", ok)
		elseif action == "GrantStardust" then
			local ok = DataService.update(player, function(data)
				data.Stardust += 2000
			end)
			AuditLog.write(player.UserId, "DevGrant", { Stardust = 2000 })
			local saved = DataService.get(player)
			if ok and saved then
				Analytics.economy(player, "Source", "Stardust", 2000, saved.Stardust, "Dev")
			end
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "GrantCapsules" then
			local ok = CreatureService.grantCapsule(player, "Normal", 5, "Dev")
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "GrantCreatures" then
			-- drei gleiche (für die Schmiede) und zwei zufällige
			local kinds = { "Twinkle", "Twinkle", "Twinkle" }
			while #kinds < 5 do
				local def = Creatures.List[math.random(#Creatures.List)]
				if def.Rarity ~= "BlackStar" then
					table.insert(kinds, def.Id)
				end
			end
			local ok = true
			for _, kind in kinds do
				ok = CreatureService.grant(player, kind, "Dev") ~= nil and ok
			end
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "Gift" then
			task.spawn(onGift, player, payload)
		elseif action == "Message" then
			task.spawn(onMessage, player, payload)
		elseif action == "ResetRifts" then
			-- eigenen Riss-Fortschritt und die eigene Insel auf den Anfang (zum Testen)
			local ok = DataService.update(player, function(data: any)
				local fresh = Schema.fresh()
				data.Rifts = fresh.Rifts
				data.Island = fresh.Island
			end)
			AuditLog.write(player.UserId, "DevResetRifts", {})
			DataService.ProfileReset:Fire(player, DataService.get(player))
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "IslandSkip" then
			-- Zeit simulieren: die Insel tut so, als wären acht Stunden vergangen
			local ok = DataService.update(player, function(data: any)
				data.Island.Since -= 8 * 3600
			end)
			DataService.ProfileReset:Fire(player, DataService.get(player))
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "GrantSplinters" then
			local ok = DataService.update(player, function(data: any)
				data.Rifts.Splinters += 3
				data.Rifts.Unlocked = 10
			end)
			AuditLog.write(player.UserId, "DevGrant", { Splinters = 3, RiftTiers = 10 })
			CreatureService.sync(player)
			Net.event(Net.Events.DevResult):FireClient(player, "Grant", ok)
		elseif action == "RestartLobbies" then
			-- erreicht jeden laufenden Lobby-Server (auch diesen, wenn es einer ist)
			local ok = pcall(function()
				MessagingService:PublishAsync(Updates.RestartTopic, player.Name)
			end)
			print(`[Dev] {player.Name} startet alle Lobby-Server neu: {ok}`)
			Net.event(Net.Events.DevResult)
				:FireClient(player, "RestartLobbies", ok and not RunService:IsStudio())
		end
	end)
end

return DevService
