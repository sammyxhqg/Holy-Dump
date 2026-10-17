--!strict
-- Kürbisnacht (Halloween) auf dem Server – läuft in allen Places. Zahlen und Schalter:
-- Config.Halloween, Regeln: Gameplay.HalloweenCore.
--
--   * Kürbislichter fürs Spielen: der Service hört auf die Fortschritts-Meldungen
--     (Progress.Reported: Level, Riss, Sternschnuppe, Nox-Raid, Aufgaben) und schreibt gut,
--     solange das Event läuft. Kein Spiel-Service kennt Halloween.
--   * Event-Shop: der Client fragt über das Remote EventAction ("HalloweenBuy", Schlüssel des
--     Angebots); geprüft, bezahlt (Rewards.spend) und vergeben (Rewards.grant) wird hier.
--   * Stand der Kürbislichter als Spieler-Attribut (HalloweenCore.Attribute) für die Anzeige.
--
--   HalloweenService.active()              läuft das Event auf diesem Server? (Schalter an und
--                                          ein Event "Halloween" läuft – Kalender oder Admin)
--   HalloweenService.Changed               Signal (active): das Event hat begonnen / geendet
--   HalloweenService.collectLight(player)  ein gefundenes Kürbislicht gutschreiben (Lobby,
--                                          PumpkinLightService): "Granted" | "Capped" | "Off"
--
-- An den Client (Remote EventState, kommt über EventController.Message an):
--   { Type = "HalloweenGain", Amount }     Kürbislichter fürs Spielen (kurz gesammelt)
--   { Type = "HalloweenLight", Amount }    ein Licht in der Sternwarte gefunden
--   { Type = "HalloweenCapped" }           für heute genug Lichter gefunden
--   { Type = "HalloweenBought", Key, Reward } / { Type = "HalloweenError", Key = Textschlüssel }
--
-- Nach dem Event bleiben die Kürbislichter im Spielstand; ausgeben lassen sie sich nicht mehr.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Halloween)
local HalloweenCore = require(Shared.Gameplay.HalloweenCore)
local LiveCore = require(Shared.Gameplay.LiveCore)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.Data.DataService)
local EventService = require(script.Parent.EventService)
local Progress = require(script.Parent.Progress)
local Rewards = require(script.Parent.Rewards)
local ShopService = require(script.Parent.ShopService)

local CURRENCY = Config.Currency
local GAIN_DELAY = 0.6 -- so lange werden Gutschriften zu einer Meldung gesammelt
local CAPPED_COOLDOWN = 60 -- "für heute genug" höchstens so oft je Spieler (Sekunden)
local MIRROR_INTERVAL = 20 -- Stand der Lichter regelmäßig spiegeln (z. B. nach Admin-Eingriffen)

local HalloweenService = {}

HalloweenService.Changed = Signal.new() :: Signal.Signal<boolean>

local started = false
local wasActive = false
local pending: { [Player]: number } = {}
local lastCapped: { [Player]: number } = {}

function HalloweenService.active(): boolean
	return HalloweenCore.active(EventService.now(), EventService.isActive(Config.EventType) ~= nil)
end

local function send(player: Player, payload: { [string]: any })
	if player.Parent == Players then
		Net.event(Net.Events.EventState):FireClient(player, payload)
	end
end

local function fail(player: Player, key: string)
	send(player, { Type = "HalloweenError", Key = key })
end

-- Stand der Kürbislichter als Attribut (die Anzeige liest es)
local function mirror(player: Player)
	local data = DataService.get(player)
	if data then
		player:SetAttribute(HalloweenCore.Attribute, data.Live.Events.Currency[CURRENCY] or 0)
	end
end

-- Mehrere Gutschriften kurz hintereinander (Level geschafft + zum ersten Mal) ergeben einen Hinweis
local function announce(player: Player, amount: number)
	local waiting = pending[player]
	pending[player] = (waiting or 0) + amount
	if waiting ~= nil then
		return
	end
	task.delay(GAIN_DELAY, function()
		local total = pending[player]
		pending[player] = nil
		if total then
			send(player, { Type = "HalloweenGain", Amount = total })
		end
	end)
end

-- Kürbislichter gutschreiben, solange das Event läuft. bucket / cap: Tageszähler im
-- Spielstand ("Lights" | "Play") und seine Grenze – es gibt nur, was heute noch frei ist.
-- Liefert, wie viele es wurden.
local function earn(player: Player, amount: number, source: string, bucket: string?, cap: number?): number
	local give = math.floor(amount)
	if give <= 0 or not HalloweenService.active() or not DataService.get(player) then
		return 0
	end
	if bucket and cap then
		local day = LiveCore.dayKey(os.time())
		local free = 0
		local ok = DataService.update(player, function(current)
			local events = current.Live.Events :: any
			local own = events.Halloween
			if type(own) ~= "table" then
				own = { Day = 0, Lights = 0, Play = 0 }
				events.Halloween = own
			end
			if own.Day ~= day then
				own.Day = day
				own.Lights = 0
				own.Play = 0
			end
			local used = if type(own[bucket]) == "number" then own[bucket] else 0
			free = math.clamp(cap - used, 0, give)
			own[bucket] = used + free
		end)
		if not ok then
			return 0
		end
		give = free
	end
	if give <= 0 then
		return 0
	end
	local reward = { Kind = "Currency" :: "Currency", Id = CURRENCY, Amount = give }
	if not Rewards.grant(player, reward, "Halloween:" .. source) then
		return 0
	end
	return give
end

---------------------------------------------------------------------------
-- Kürbislichter fürs Spielen
---------------------------------------------------------------------------

local function onProgress(player: Player, stat: string, amount: number, detail: string?)
	local drops = Config.Drops
	local given = 0
	if stat == "LevelDone" then
		given = earn(player, drops.LevelDone * amount, "Level", "Play", drops.PlayDailyCap)
	elseif stat == "LevelFirst" then
		given = earn(player, drops.LevelFirst, "LevelFirst")
	elseif stat == "RiftDone" then
		local lights = HalloweenCore.riftLights(tonumber(detail) or 1)
		given = earn(player, lights, "Rift", "Play", drops.PlayDailyCap)
	elseif stat == "RiftDaily" then
		given = earn(player, drops.RiftDaily, "RiftDaily", "Play", drops.PlayDailyCap)
	elseif stat == "ShootingStar" then
		given = earn(player, drops.ShootingStar, "ShootingStar")
	elseif stat == "RaidJoined" then
		given = earn(player, HalloweenCore.raidLights(detail), "Raid")
	elseif stat == "RaidWon" then
		given = earn(player, drops.RaidWon, "RaidWon")
	elseif stat == "QuestDone" then
		given = earn(player, drops.QuestDone * amount, "Quest")
	end
	if given > 0 then
		announce(player, given)
	end
end

-- Ein Kürbislicht in der Sternwarte gefunden (die Nähe prüft der PumpkinLightService)
function HalloweenService.collectLight(player: Player): "Granted" | "Capped" | "Off"
	if not HalloweenService.active() or not DataService.get(player) then
		return "Off"
	end
	local lights = Config.Lights
	local given = earn(player, lights.Amount, "Light", "Lights", lights.DailyCap)
	if given <= 0 then
		local now = os.clock()
		if now - (lastCapped[player] or -math.huge) >= CAPPED_COOLDOWN then
			lastCapped[player] = now
			send(player, { Type = "HalloweenCapped" })
		end
		return "Capped"
	end
	send(player, { Type = "HalloweenLight", Amount = given })
	Progress.report(player, "PumpkinLight", given)
	return "Granted"
end

---------------------------------------------------------------------------
-- Event-Shop
---------------------------------------------------------------------------

local function onBuy(player: Player, key: unknown)
	local data = DataService.get(player)
	if not data then
		return
	end
	if not HalloweenService.active() then
		return fail(player, "halloween.error.closed")
	end
	local offer = HalloweenCore.offer(key)
	if not offer then
		return fail(player, "shop.error.unknown")
	end
	if HalloweenCore.owns(data, offer) then
		return fail(player, "shop.error.owned")
	end
	if not Rewards.canTake(player, { offer.Reward }) then
		return fail(player, "reward.full")
	end
	if not Rewards.spend(player, CURRENCY, offer.Price, "HalloweenShop", offer.Key) then
		return fail(player, "halloween.error.lights")
	end
	if not Rewards.grant(player, offer.Reward, "HalloweenShop:" .. offer.Key) then
		-- sollte nie passieren (Kapseln, Kosmetik und Deko brauchen keinen Platz): Lichter zurück
		Rewards.grant(
			player,
			{ Kind = "Currency", Id = CURRENCY, Amount = offer.Price },
			"HalloweenShop:Refund"
		)
		mirror(player)
		return fail(player, "shop.error.failed")
	end
	mirror(player)
	Analytics.custom(player, "HalloweenOffer", offer.Price, { offer.Key })
	send(player, { Type = "HalloweenBought", Key = offer.Key, Reward = offer.Reward })
	-- der Shop zeigt "schon gekauft" aus dem Besitz, den der ShopService meldet
	ShopService.sync(player)
end

---------------------------------------------------------------------------

local function refresh()
	local active = HalloweenService.active()
	if active ~= wasActive then
		wasActive = active
		HalloweenService.Changed:Fire(active)
	end
end

-- Nach EventService, CreatureService, LiveService und ShopService starten.
function HalloweenService.start()
	if started then
		return
	end
	started = true
	-- Schalter aus: es gibt den Event-Typ nicht, nichts wird angemeldet
	if not Config.Enabled then
		return
	end

	Progress.Reported:Connect(onProgress)
	EventService.onAction("HalloweenBuy", onBuy)
	EventService.onSync(mirror)

	Rewards.Granted:Connect(function(player, reward)
		if reward.Kind == "Currency" and reward.Id == CURRENCY then
			mirror(player)
		end
	end)
	DataService.ProfileLoaded:Connect(function(player: Player)
		mirror(player)
	end)
	DataService.ProfileReset:Connect(function(player: Player)
		mirror(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
		lastCapped[player] = nil
	end)

	local function onEvent(event: EventService.ActiveEvent)
		if event.Type == Config.EventType then
			-- (der EventService hat seine Liste schon umgestellt, wenn er das Signal schickt)
			refresh()
		end
	end
	EventService.Started:Connect(onEvent)
	EventService.Ended:Connect(onEvent)
	refresh()

	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				mirror(player)
			end
			task.wait(MIRROR_INTERVAL)
		end
	end)
end

return HalloweenService
