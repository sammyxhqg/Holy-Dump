--!strict
-- Shop auf dem Server (ALLE Places – auch Level und Arena: ein Kauf, der im einen Place
-- bezahlt wurde, kann erst im nächsten gutgeschrieben werden).
--   * Developer Products: MarketplaceService.ProcessReceipt (es gibt genau einen pro Server – er
--     gehört diesem Service)
--   * Game Passes: Besitz prüfen, im Spielstand merken, Vorteile anwenden
--   * wechselnde Angebote für Sternenstaub (Regeln: Gameplay.ShopCore)
--   * Richtlinien von Roblox (Policy): bezahlter Zufall, Handel mit Bezahltem
-- Der Client fragt mit ShopAction { Type = "Sync" | "Buy" | "Prompt" | "PromptPass" | "Wear" }
-- und bekommt ShopState { Type = "State" | "Bought" | "Purchased" | "PassOwned" | "Error" }.
-- Ein Kauf-Fenster von Roblox öffnet sich nur nach einem ausdrücklichen Klick im Shop.
--
-- ---------------------------------------------------------------------------------------
-- ProcessReceipt – warum das so gebaut ist
-- ---------------------------------------------------------------------------------------
-- Roblox ruft ProcessReceipt für jeden bezahlten Kauf auf und so lange immer wieder (auch
-- nach einem Teleport im nächsten Server, auch Tage später), bis einmal PurchaseGranted
-- zurückkommt. Zwei Dinge dürfen nie passieren: bezahlt, aber nichts bekommen – und doppelt
-- bekommen. Beides hängt an einer einzigen Regel:
--
--   Gutschrift und Kaufvermerk (PurchaseId) stehen im SELBEN Spielstand und werden in EINEM
--   Zug hineingeschrieben (ein DataService.update, ohne Warten darin). ProfileStore
--   speichert den Spielstand immer als Ganzes – es gibt also keinen gespeicherten Stand, in
--   dem nur eines von beidem steht.
--
-- Daraus folgt für jeden Fall:
--   1. Produkt unbekannt, Spieler weg, Spielstand nicht geladen -> NotProcessedYet.
--      Nichts ist passiert, Roblox versucht es später wieder.
--   2. PurchaseId steht schon im Spielstand -> nicht noch einmal gutschreiben. Steht sie auch
--      im zuletzt GESCHRIEBENEN Stand (DataService.lastSaved), ist alles sicher: PurchaseGranted.
--      Steht sie nur im Arbeitsstand (ein früherer Versuch hat gutgeschrieben, aber das
--      Speichern wurde nicht bestätigt), wird nur noch einmal gespeichert.
--   3. Sonst: gutschreiben + vermerken, dann sofort speichern und warten, bis der geschriebene
--      Stand die PurchaseId wirklich enthält (DataService.saveChecked – ein Speichern, das
--      schon vor der Gutschrift unterwegs war, zählt nicht). Erst dann PurchaseGranted.
--   4. Speichern nicht bestätigt (DataStore hängt, Spieler geht gerade) -> NotProcessedYet.
--      Die Gutschrift bleibt im Arbeitsstand. Wird er später doch gespeichert (Auto-Save,
--      Verlassen, Teleport), enthält er Gutschrift UND Vermerk: der nächste Versuch – hier
--      oder im nächsten Server – landet in Fall 2 und schreibt nicht doppelt gut. Geht der
--      Stand verloren (Server-Absturz vor dem Speichern), fehlen Gutschrift UND Vermerk: der
--      nächste Versuch schreibt ganz normal gut. Verloren oder doppelt gibt es nicht.
--   5. Eine Gutschrift kann nicht scheitern: Produkte geben nur, was im Spielstand selbst
--      Platz hat (Sternenstaub, ungeöffnete Kapseln, Pass-Fortschritt) – nie ein Sternwesen
--      direkt. Ein Pass-Kauf ohne laufende Saison wird zum Gutschein (PassCore).
-- Der Spielstand merkt sich die letzten Config.Shop.ReceiptsKept PurchaseIds; Roblox fragt
-- nur nach Käufen, die es noch nicht als gutgeschrieben kennt – das reicht weit.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaCore = require(Shared.Gameplay.ArenaCore)
local Config = require(Shared.Config.Shop)
local Net = require(Shared.Net)
local PassCore = require(Shared.Gameplay.PassCore)
local Seasons = require(Shared.Config.Seasons)
local ShopCore = require(Shared.Gameplay.ShopCore)
local Signal = require(Shared.Util.Signal)

local Analytics = require(script.Parent.Analytics)
local AuditLog = require(script.Parent.AuditLog)
local Cosmetics = require(script.Parent.Cosmetics)
local CreatureService = require(script.Parent.CreatureService)
local DataService = require(script.Parent.Data.DataService)
local ErrorLog = require(script.Parent.ErrorLog)
local PassService = require(script.Parent.PassService)
local Policy = require(script.Parent.Policy)
local Rewards = require(script.Parent.Rewards)

-- So lange wartet ProcessReceipt auf den Spielstand eines Spielers, der gerade erst ankommt
local LOAD_TIMEOUT = 20
-- ... und auf die Bestätigung, dass der Kauf im DataStore steht
local SAVE_TIMEOUT = 12
-- "Shop geöffnet" höchstens so oft je Spieler melden (Sekunden)
local OPENED_COOLDOWN = 30
-- Game Pass gekauft (Kauf-Fenster meldet "gekauft"): so lange wird bei Roblox nachgefragt, ob
-- der Spieler ihn wirklich besitzt (die Antwort hinkt direkt nach dem Kauf hinterher). Kommt in
-- dieser Zeit nie ein "ja", wird der Pass wieder genommen (Schutz gegen ein gefälschtes Signal).
local VERIFY_DELAYS = { 2, 5, 10, 20, 40 }
-- Besitz-Abfrage beim Beitritt: Pausen zwischen den Versuchen (Sekunden)
local JOIN_DELAYS = { 1, 3 }

local ShopService = {}

-- (Spieler, Pass-Schlüssel, besitzt ihn) – der Besitz eines Game Passes hat sich geändert
ShopService.PassChanged = Signal.new() :: Signal.Signal<Player, string, boolean>

local lastOpened: { [Player]: number } = {}
local started = false
-- Pässe, deren Kauf gerade bei Roblox nachgeprüft wird (je Spieler)
local verifying: { [Player]: { [string]: boolean } } = {}

local function send(player: Player, payload: { [string]: any })
	if player.Parent == Players then
		Net.event(Net.Events.ShopState):FireClient(player, payload)
	end
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

-- Stand an den Client: Pässe, Sperren, Besitz (für "schon gekauft" und "angelegt")
function ShopService.sync(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local limits = Policy.limits(player)
	send(player, {
		Type = "State",
		Passes = data.Live.Shop.Passes,
		Bought = data.Live.Shop.Bought,
		Unlocked = data.Arena.Unlocked,
		Selected = data.Arena.Selected,
		Deco = data.Live.Deco,
		Random = limits.Random,
		Trading = limits.Trading,
		PolicyKnown = Policy.isKnown(player),
		Now = os.time(),
	})
end

---------------------------------------------------------------------------
-- Game Passes
---------------------------------------------------------------------------

function ShopService.hasPass(player: Player, key: string): boolean
	local data = DataService.get(player)
	return data ~= nil and ShopCore.hasPass(data, key)
end

-- Vorteile anwenden, die nicht ohnehin aus dem Spielstand gerechnet werden (Plätze und
-- Deko-Grenze rechnen CreatureCore / IslandCore selbst): VIP-Zeichen und Pass-Kosmetik.
local function applyPasses(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local vip = false
	local changed = false
	for key, def in Config.Passes do
		local owned = ShopCore.hasPass(data, key)
		vip = vip or (owned and def.Vip == true)
		for _, id in def.Cosmetics or {} do
			if owned and not data.Arena.Unlocked[id] then
				changed = true
				DataService.update(player, function(current)
					current.Arena.Unlocked[id] = true
				end)
			elseif not owned and data.Arena.Unlocked[id] then
				-- Pass weggefallen (Rückerstattung): seine Kosmetik geht mit
				changed = true
				DataService.update(player, function(current)
					current.Arena.Unlocked[id] = nil
					for slot, selected in current.Arena.Selected do
						if selected == id then
							current.Arena.Selected[slot] = ""
						end
					end
				end)
			end
		end
	end
	player:SetAttribute(Config.VipAttribute, if vip then true else nil)
	if changed then
		Cosmetics.publish(player, data)
	end
end

local function setPass(player: Player, key: string, owned: boolean): boolean
	local data = DataService.get(player)
	if not data or (data.Live.Shop.Passes[key] == true) == owned then
		return false
	end
	DataService.update(player, function(current)
		current.Live.Shop.Passes[key] = owned
	end)
	ShopService.PassChanged:Fire(player, key, owned)
	return true
end

-- Unbestätigter Kauf: Live.Shop.PassPending[Schlüssel] = Zeitpunkt. Steht der Vermerk, kam der
-- Pass nur über das Kauf-Fenster (PromptGamePassPurchaseFinished) und Roblox hat den Besitz noch
-- nicht bestätigt. (Feld außerhalb der Vorlage: es fehlt in fast jedem Spielstand.)
local function isPending(data: any, key: string): boolean
	local pending = data.Live.Shop.PassPending
	return type(pending) == "table" and pending[key] ~= nil
end

local function setPending(player: Player, key: string, at: number?)
	DataService.update(player, function(current)
		local shop = current.Live.Shop :: any
		local pending = if type(shop.PassPending) == "table" then shop.PassPending else nil
		if at then
			pending = pending or {}
			pending[key] = at
			shop.PassPending = pending
		elseif pending then
			pending[key] = nil
			if next(pending) == nil then
				shop.PassPending = nil
			end
		end
	end)
end

-- Besitz bei Roblox nachfragen, mit Wiederholungen. true / false = Antwort, nil = keine Antwort
local function queryPass(player: Player, passId: number, delays: { number }): boolean?
	for try = 1, #delays + 1 do
		local ok, owned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok and type(owned) == "boolean" then
			return owned
		end
		if player.Parent ~= Players or try > #delays then
			return nil
		end
		task.wait(delays[try])
	end
	return nil
end

-- Vorteile nach einer Änderung am Pass-Besitz neu anwenden und dem Client zeigen
local function refreshPerks(player: Player)
	applyPasses(player)
	-- Plätze im Inventar und für Begleiter hängen an den Pässen
	CreatureService.sync(player)
	ShopService.sync(player)
end

-- Preis für die eigene Statistik (nur zum Mitzählen; scheitert die Abfrage, fehlt er eben)
local function recordPrice(player: Player, passId: number)
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(passId, Enum.InfoType.GamePass)
	end)
	local price = if ok and type(info) == "table" then info.PriceInRobux else nil
	if type(price) == "number" and price > 0 then
		DataService.update(player, function(current)
			current.Live.Shop.Robux += price
		end)
	end
end

-- Einen unbestätigten Kauf im Hintergrund nachprüfen (VERIFY_DELAYS). Roblox sagt "ja": der
-- Vermerk fällt weg. Sagt Roblox in der ganzen Zeit nur "nein": der Pass wird wieder genommen
-- (und nicht gespeichert behalten) – aber nur mit mayRevoke. Direkt nach dem Kauf im selben
-- Server (mayRevoke = false) merkt sich Roblox die Besitz-Antwort oft für die Sitzung und sagt
-- weiter "nein": dort bleibt der Pass samt Vermerk, erst der nächste Server (Beitritt, frische
-- Antwort) entscheidet. Antwortet Roblox gar nicht, bleibt der Pass samt Vermerk – ein echter
-- Käufer verliert ihn nie wegen einer Störung; der nächste Beitritt prüft erneut.
local function verifyPass(player: Player, key: string, passId: number, mayRevoke: boolean)
	local own = verifying[player]
	if not own then
		own = {}
		verifying[player] = own
	end
	if own[key] then
		return
	end
	own[key] = true
	local confirmed, denied = false, false
	for _, delay in VERIFY_DELAYS do
		task.wait(delay)
		if player.Parent ~= Players or not DataService.get(player) then
			break
		end
		local ok, owned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok and owned == true then
			confirmed = true
			break
		elseif ok and owned == false then
			denied = true
		end
	end
	if verifying[player] == own then
		own[key] = nil
	end
	local data = DataService.get(player)
	-- gegangen oder Teleport: der Vermerk ist gespeichert, der nächste Server prüft weiter
	if player.Parent ~= Players or not data or not isPending(data, key) then
		return
	end
	if confirmed then
		setPending(player, key, nil)
		AuditLog.write(player.UserId, "GamePassConfirmed", { Pass = key, Id = passId })
		recordPrice(player, passId)
		return
	end
	if not denied or not mayRevoke then
		warn(
			`[ShopService] Game Pass {key} von {player.Name}: noch nicht bestätigt, Prüfung beim nächsten Beitritt`
		)
		return
	end
	setPending(player, key, nil)
	if setPass(player, key, false) then
		refreshPerks(player)
	end
	AuditLog.write(player.UserId, "GamePassRevoked", { Pass = key, Id = passId })
	Analytics.custom(player, "ShopPassUnconfirmed", 1, { key })
	ErrorLog.note(
		`[ShopService] Game Pass {key} ({passId}) nie bestätigt, zurückgenommen`,
		"ShopService.verifyPass"
	)
end

-- Besitz aller Pässe bei Roblox nachfragen (beim Beitritt). Es gilt die Antwort von Roblox:
-- "ja" gibt den Pass, "nein" nimmt ihn (Rückerstattung, nie gekauft) – außer bei einem gerade
-- erst gekauften, noch unbestätigten Pass: der wird nachgeprüft (verifyPass), denn direkt nach
-- dem Kauf hinkt Roblox hinterher. Antwortet Roblox auch nach Wiederholungen nicht, bleibt, was
-- im Spielstand steht – so überstehen die Vorteile einen Aussetzer der Schnittstelle.
local function checkPasses(player: Player)
	local changed = false
	for key, def in Config.Passes do
		if def.Id ~= 0 then
			local owned = queryPass(player, def.Id, JOIN_DELAYS)
			local data = DataService.get(player)
			if player.Parent ~= Players or not data then
				return
			end
			if owned == true then
				changed = setPass(player, key, true) or changed
				if isPending(data, key) then
					setPending(player, key, nil)
				end
			elseif owned == false then
				if isPending(data, key) and ShopCore.hasPass(data, key) then
					task.spawn(verifyPass, player, key, def.Id, true)
				else
					changed = setPass(player, key, false) or changed
				end
			elseif isPending(data, key) then
				task.spawn(verifyPass, player, key, def.Id, true)
			end
		end
	end
	applyPasses(player)
	if changed then
		-- Plätze im Inventar und für Begleiter hängen an den Pässen
		CreatureService.sync(player)
	end
	ShopService.sync(player)
end

-- Kauf-Fenster eines Game Passes wurde geschlossen. Gekauft: der Pass gilt sofort (die
-- Besitz-Abfrage von Roblox hinkt direkt nach dem Kauf hinterher) – aber nur vorläufig: er
-- bekommt einen Vermerk und wird im Hintergrund bei Roblox nachgeprüft (verifyPass).
local function onPassPrompt(player: Player, passId: number, purchased: boolean)
	local key = Config.PassById[passId]
	if not key or not purchased or not DataService.get(player) then
		return
	end
	if not setPass(player, key, true) then
		return
	end
	setPending(player, key, os.time())
	refreshPerks(player)
	AuditLog.write(player.UserId, "GamePass", { Pass = key, Id = passId })
	Analytics.custom(player, "ShopPass", 1, { key })
	send(player, { Type = "PassOwned", Key = key })
	task.spawn(verifyPass, player, key, passId, false)
end

---------------------------------------------------------------------------
-- Developer Products
---------------------------------------------------------------------------

-- Was nach einer Gutschrift noch zu tun ist: Client und andere Services informieren,
-- Protokoll, Analytics. Läuft genau einmal je Kauf.
local function afterProduct(player: Player, key: string, def: Config.ProductDef, receipt: { [string]: any })
	local data = DataService.get(player)
	if not data then
		return
	end
	AuditLog.write(player.UserId, "Purchase", {
		Product = key,
		PurchaseId = receipt.PurchaseId,
		Robux = receipt.CurrencySpent,
		Place = receipt.PlaceIdWherePurchased,
	})
	Analytics.custom(player, "ShopPurchase", tonumber(receipt.CurrencySpent) or 0, { key, def.Kind })
	if def.Kind == "Stardust" then
		Analytics.economy(player, "Source", "Stardust", def.Amount or 0, data.Stardust, "Robux", key)
	elseif def.Kind == "Capsules" then
		CreatureService.sync(player)
	else
		PassService.sync(player)
	end
	send(player, { Type = "Purchased", Key = key })
	ShopService.sync(player)
end

-- Steht dieser Kauf in diesem Stand? (auch für den geschriebenen Stand: der kann aus einer
-- älteren Fassung stammen, darum jede Ebene prüfen)
local function hasReceipt(data: any, purchaseId: string): boolean
	local live = type(data) == "table" and data.Live
	local shop = type(live) == "table" and live.Shop
	local receipts = type(shop) == "table" and shop.Receipts
	return type(receipts) == "table" and table.find(receipts, purchaseId) ~= nil
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local notYet = Enum.ProductPurchaseDecision.NotProcessedYet
	local granted = Enum.ProductPurchaseDecision.PurchaseGranted

	local purchaseId = receipt.PurchaseId
	local key = Config.ProductById[receipt.ProductId]
	local def = key and Config.Products[key]
	if not def or type(purchaseId) ~= "string" then
		-- (Fall 1) kein Produkt aus Config.Shop: nicht anfassen, Roblox erstattet später
		warn(`[ShopService] Kauf für unbekanntes Produkt {receipt.ProductId}`)
		return notYet
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return notYet
	end
	local data = DataService.waitFor(player, LOAD_TIMEOUT)
	if not data or player.Parent ~= Players then
		return notYet
	end

	local function isSaved(saved: any): boolean
		return hasReceipt(saved, purchaseId)
	end

	if not hasReceipt(data, purchaseId) then
		-- (Fall 3) noch nie gebucht. Vorher den Pass auf die laufende Saison bringen, damit
		-- Premium und Stufen in der richtigen Saison landen (eigener Schritt; darf alles).
		if def.Kind == "PassPremium" or def.Kind == "PassTiers" then
			PassService.ensureSeason(player)
		end
		local applied = false
		local ok = DataService.update(player, function(current)
			-- Gutschrift und Vermerk in einem Zug – hier drin wird nicht gewartet
			applied = ShopCore.applyProduct(
				current,
				def,
				purchaseId,
				tonumber(receipt.CurrencySpent) or 0,
				os.time()
			)
		end)
		if not ok then
			-- Spielstand ist inzwischen freigegeben: nichts gebucht
			return notYet
		end
		if applied then
			-- (Signale und Remotes; ein Fehler hier darf den Kauf nicht mehr aufhalten)
			task.spawn(afterProduct, player, key, def, receipt)
		end
	elseif isSaved(DataService.lastSaved(player)) then
		-- (Fall 2) schon gebucht und geschrieben
		return granted
	end

	-- (Fall 2, 3, 4) gebucht – jetzt muss es geschrieben sein, bevor Roblox "erledigt" hört
	if DataService.saveChecked(player, isSaved, SAVE_TIMEOUT) then
		return granted
	end
	warn(`[ShopService] Kauf {purchaseId} von {player.Name} gebucht, Speichern noch nicht bestätigt`)
	return notYet
end

---------------------------------------------------------------------------
-- Aktionen des Spielers
---------------------------------------------------------------------------

-- Angebot der Rotation für Sternenstaub kaufen
local function onBuy(player: Player, key: unknown)
	local data = DataService.get(player)
	if not data then
		return
	end
	local offer = ShopCore.findOffer(os.time(), key)
	if not offer then
		-- gerade gewechselt: der Client bekommt den neuen Stand
		fail(player, "shop.error.gone")
		return ShopService.sync(player)
	end
	if ShopCore.owns(data, offer.Reward) then
		return fail(player, "shop.error.owned")
	end
	if not Rewards.canTake(player, { offer.Reward }) then
		return fail(player, "reward.full")
	end
	local sku = "Offer:" .. (offer.Reward.Id or "")
	if not Rewards.spend(player, "Stardust", offer.Price, "Shop", sku) then
		return fail(player, "shop.error.stardust")
	end
	if not Rewards.grant(player, offer.Reward, "Shop:" .. sku) then
		-- sollte nie passieren (Kosmetik und Deko brauchen keinen Platz): Geld zurück
		Rewards.grant(player, { Kind = "Stardust", Amount = offer.Price }, "Shop:Refund")
		return fail(player, "shop.error.failed")
	end
	DataService.update(player, function(current)
		current.Live.Shop.Bought[offer.Key] = offer.Round
	end)
	Analytics.custom(player, "ShopOffer", offer.Price, { offer.Reward.Id or "", offer.Group })
	send(player, { Type = "Bought", Key = offer.Key, Reward = offer.Reward })
	ShopService.sync(player)
end

-- Kauf-Fenster für ein Developer Product öffnen – erst nach allen Prüfungen
local function onPrompt(player: Player, key: unknown)
	local data = DataService.get(player)
	if not data then
		return
	end
	-- (wartet kurz auf Roblox; ohne Antwort gilt die strenge Auskunft)
	local limits = Policy.fetch(player, 4)
	if player.Parent ~= Players then
		return
	end
	PassService.ensureSeason(player)
	local ok, reason = ShopCore.canPrompt(data, key, limits, os.time())
	if not ok then
		return fail(player, "shop.error." .. string.lower(reason or "unknown"))
	end
	local def = Config.Products[key :: string]
	Analytics.custom(player, "ShopPrompt", 1, { key :: string })
	local prompted, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, def.Id)
	end)
	if not prompted then
		warn(`[ShopService] Kauf-Fenster für {key} ließ sich nicht öffnen: {err}`)
		fail(player, "shop.error.failed")
	end
end

local function onPromptPass(player: Player, key: unknown)
	local data = DataService.get(player)
	local def = if type(key) == "string" then Config.Passes[key] else nil
	if not data or not def or def.Id == 0 then
		return fail(player, "shop.error.unknown")
	end
	if ShopCore.hasPass(data, key :: string) then
		return fail(player, "shop.error.owned")
	end
	Analytics.custom(player, "ShopPrompt", 1, { key :: string })
	local prompted, err = pcall(function()
		MarketplaceService:PromptGamePassPurchase(player, def.Id)
	end)
	if not prompted then
		warn(`[ShopService] Kauf-Fenster für {key} ließ sich nicht öffnen: {err}`)
		fail(player, "shop.error.failed")
	end
end

-- Kosmetik gleich im Shop oder Pass anlegen (dieselbe Regel wie im Arena-Menü). Auch das
-- Abzeichen über dem Kopf kommt hierher (Logbuch, Reiter Erfolge): Slot "Badge" mit einem Wert
-- aus Gameplay.BadgeCore – ein Erfolg nur, wenn er erreicht ist.
local function onWear(player: Player, slot: unknown, id: unknown)
	if type(slot) ~= "string" or type(id) ~= "string" or #id > 40 then
		return
	end
	if not table.find(Seasons.Slots, slot) then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local ok = false
	DataService.update(player, function(current)
		ok = ArenaCore.select(current.Arena, current.Titles, slot, id, current.Live.Achievements.Done)
	end)
	if ok then
		Cosmetics.publish(player, data)
		ShopService.sync(player)
	end
end

local function onAction(player: Player, payload: unknown)
	if type(payload) ~= "table" or not DataService.get(player) then
		return
	end
	local request = payload :: { [string]: any }
	local action = request.Type
	if action == "Sync" then
		if request.Opened == true then
			local now = os.clock()
			if now - (lastOpened[player] or -math.huge) > OPENED_COOLDOWN then
				lastOpened[player] = now
				Analytics.custom(player, "ShopOpened")
			end
		end
		ShopService.sync(player)
	elseif action == "Buy" then
		onBuy(player, request.Key)
	elseif action == "Prompt" then
		onPrompt(player, request.Key)
	elseif action == "PromptPass" then
		onPromptPass(player, request.Key)
	elseif action == "Wear" then
		onWear(player, request.Slot, request.Id)
	end
end

function ShopService.start()
	if started then
		return
	end
	started = true
	Policy.start()
	PassService.start()

	-- Der eine ProcessReceipt dieses Servers. Wirft er einen Fehler, wertet Roblox das wie
	-- NotProcessedYet – trotzdem abfangen, damit der Grund im Log steht.
	MarketplaceService.ProcessReceipt = function(receipt: { [string]: any })
		local ok, decision = pcall(processReceipt, receipt)
		if not ok then
			warn(`[ShopService] ProcessReceipt: {decision}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return decision
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onPassPrompt)

	Net.on(Net.Events.ShopAction, onAction)

	DataService.ProfileLoaded:Connect(function(player: Player)
		-- gemerkte Pässe gelten sofort, die Nachfrage bei Roblox läuft daneben
		applyPasses(player)
		task.spawn(checkPasses, player)
	end)
	DataService.ProfileReset:Connect(function(player: Player)
		task.spawn(checkPasses, player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			applyPasses(player)
			task.spawn(checkPasses, player)
		end
	end
	-- die Antwort von Roblox zu den Richtlinien ist da: der Shop zeigt, was erlaubt ist
	Policy.Loaded:Connect(function(player: Player)
		ShopService.sync(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastOpened[player] = nil
		verifying[player] = nil
	end)
end

-- (für Prüfungen in anderen Services, z. B. Tausch)
ShopService.limits = Policy.limits

-- Gibt es gerade eine Pass-Saison? (der Shop blendet Pass-Produkte sonst aus)
function ShopService.passSeason(): number
	local season = PassCore.current(os.time())
	return if season then season.Number else 0
end

return ShopService
