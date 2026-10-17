--!strict
-- Regeln des Shops – ohne Roblox-Dienste, damit Server und Client dasselbe rechnen:
-- wechselnde Angebote (fest nach UTC-Tag und -Woche), Besitz, Richtlinien-Sperren,
-- gebuchte Käufe (PurchaseIds) und was ein Developer Product gutschreibt.
--
-- Alles, was ein Produkt gibt, landet im Spielstand selbst (Sternenstaub, ungeöffnete
-- Kapseln, Pass-Fortschritt) und braucht nie Inventarplatz – so kann eine Gutschrift nicht
-- scheitern, und Gutschrift und Kaufvermerk stehen im selben Spielstand (ShopService).

local Config = require(script.Parent.Parent.Config.Shop)
local LiveCore = require(script.Parent.LiveCore)
local PassCore = require(script.Parent.PassCore)
local RewardCore = require(script.Parent.RewardCore)

export type Offer = {
	Key: string, -- "D:<Id>" (Tag) oder "W:<Id>" (Woche)
	Group: "Daily" | "Weekly",
	Reward: RewardCore.Reward,
	Price: number, -- Sternenstaub
	Round: number, -- Tages- bzw. Wochennummer, in der das Angebot gilt
}

export type Rotation = {
	Daily: { Offer },
	Weekly: { Offer },
	DailyEnds: number, -- Unix-Zeit (UTC), zu der die Tagesangebote wechseln
	WeeklyEnds: number,
}

-- Was die Richtlinien von Roblox für einen Spieler verbieten (ServerScriptService.Shared.Policy)
export type Limits = {
	Random: boolean, -- bezahlter Zufall gesperrt
	Trading: boolean, -- bezahlte Gegenstände dürfen nicht getauscht werden
}

local ShopCore = {}

---------------------------------------------------------------------------
-- Wechselnde Angebote
---------------------------------------------------------------------------

-- Count Angebote aus dem Topf für diese Runde. Der Topf wird je Durchlauf einmal gemischt
-- (fester Zufall aus der Nummer des Durchlaufs) und dann Stück für Stück gezeigt: innerhalb
-- eines Durchlaufs wiederholt sich nichts, und alle Spieler auf allen Servern sehen dasselbe.
local function draw(
	group: "Daily" | "Weekly",
	pool: { Config.Offer },
	count: number,
	round: number,
	salt: number
): { Offer }
	local perCycle = math.max(1, #pool // count)
	local cycle = round // perCycle
	local step = round % perCycle
	local order = table.create(#pool) :: { number }
	for index = 1, #pool do
		order[index] = index
	end
	local random = Random.new(cycle * 7919 + salt)
	for index = #order, 2, -1 do
		local other = random:NextInteger(1, index)
		order[index], order[other] = order[other], order[index]
	end
	local list: { Offer } = {}
	for index = 1, count do
		local entry = pool[order[step * count + index]]
		table.insert(list, {
			Key = (if group == "Daily" then "D:" else "W:") .. (entry.Reward.Id or ""),
			Group = group,
			Reward = entry.Reward,
			Price = entry.Price,
			Round = round,
		})
	end
	return list
end

local cached: { Day: number, Week: number, Value: Rotation }? = nil

function ShopCore.rotation(now: number): Rotation
	local day, week = LiveCore.dayKey(now), LiveCore.weekKey(now)
	if cached and cached.Day == day and cached.Week == week then
		return cached.Value
	end
	local rotation: Rotation = {
		Daily = draw("Daily", Config.Rotation.Daily.Pool, Config.Rotation.Daily.Count, day, 101),
		Weekly = draw("Weekly", Config.Rotation.Weekly.Pool, Config.Rotation.Weekly.Count, week, 211),
		DailyEnds = (day + 1) * 86400,
		-- (weekKey zählt ab Montag: drei Tage Versatz zum 1.1.1970, siehe LiveCore)
		WeeklyEnds = ((week + 1) * 7 - 3) * 86400,
	}
	cached = { Day = day, Week = week, Value = rotation }
	return rotation
end

-- Angebot, das gerade im Shop steht (nil: unbekannt oder schon gewechselt)
function ShopCore.findOffer(now: number, key: unknown): Offer?
	if type(key) ~= "string" then
		return nil
	end
	local rotation = ShopCore.rotation(now)
	for _, list in { rotation.Daily, rotation.Weekly } do
		for _, entry in list do
			if entry.Key == key then
				return entry
			end
		end
	end
	return nil
end

-- Besitzt der Spieler das schon? (Kosmetik und besondere Deko gibt es nur einmal)
-- data = Spielstand oder dieselbe Form auf dem Client ({ Arena = { Unlocked }, Live = { Deco } }).
function ShopCore.owns(data: any, reward: RewardCore.Reward): boolean
	local id = reward.Id or ""
	if reward.Kind == "Cosmetic" then
		return data.Arena.Unlocked[id] == true
	elseif reward.Kind == "Deco" then
		return data.Live.Deco[id] == true
	end
	return false
end

---------------------------------------------------------------------------
-- Game Passes
---------------------------------------------------------------------------

function ShopCore.hasPass(data: any, key: string): boolean
	local live = data.Live
	return live ~= nil and live.Shop.Passes[key] == true
end

---------------------------------------------------------------------------
-- Developer Products
---------------------------------------------------------------------------

-- Ist dieses Produkt für einen Spieler mit diesen Sperren tabu?
function ShopCore.restricted(def: Config.ProductDef, limits: Limits): boolean
	if not limits.Random then
		return false
	end
	return def.Random == true or (Config.RestrictCurrency and def.Currency == true)
end

-- Lässt sich das Produkt gerade sinnvoll kaufen? Liefert sonst den Grund:
-- "Unknown" (gibt es nicht / noch keine Id), "Policy" (für diesen Spieler gesperrt),
-- "Season" (keine laufende Pass-Saison), "Premium" (schon aktiv), "Tiers" (passt nicht mehr).
function ShopCore.canPrompt(data: any, key: unknown, limits: Limits, now: number): (boolean, string?)
	local def = if type(key) == "string" then Config.Products[key] else nil
	if not def or def.Id == 0 then
		return false, "Unknown"
	end
	if ShopCore.restricted(def, limits) then
		return false, "Policy"
	end
	local pass = data.Live.Pass
	if def.Kind == "PassPremium" then
		if not PassCore.current(now) then
			return false, "Season"
		elseif not PassCore.canBuyPremium(pass, now) then
			return false, "Premium"
		end
	elseif def.Kind == "PassTiers" then
		if not PassCore.current(now) then
			return false, "Season"
		elseif not PassCore.canBuyTiers(pass, def.Amount or 1, now) then
			return false, "Tiers"
		end
	end
	return true, nil
end

-- Wurde dieser Kauf schon gebucht?
function ShopCore.hasReceipt(data: any, purchaseId: string): boolean
	return table.find(data.Live.Shop.Receipts, purchaseId) ~= nil
end

-- Produkt gutschreiben UND den Kauf vermerken – in einem Zug, damit beides im selben
-- gespeicherten Stand landet. Kann nicht scheitern (siehe Kopf). Liefert false, wenn der
-- Kauf schon vermerkt war (dann ändert sich nichts).
function ShopCore.applyProduct(
	data: any,
	def: Config.ProductDef,
	purchaseId: string,
	robux: number,
	now: number
): boolean
	local shop = data.Live.Shop
	if table.find(shop.Receipts, purchaseId) then
		return false
	end
	if def.Kind == "Stardust" then
		data.Stardust += def.Amount or 0
	elseif def.Kind == "Capsules" then
		for capsule, count in def.Capsules or {} do
			data.Capsules[capsule] = (data.Capsules[capsule] or 0) + count
			shop.PaidCapsules[capsule] = (shop.PaidCapsules[capsule] or 0) + count
		end
	elseif def.Kind == "PassPremium" then
		PassCore.addPremium(data.Live.Pass, now)
	elseif def.Kind == "PassTiers" then
		PassCore.addTiers(data.Live.Pass, def.Amount or 1, now)
	end
	table.insert(shop.Receipts, 1, purchaseId)
	while #shop.Receipts > Config.ReceiptsKept do
		table.remove(shop.Receipts)
	end
	shop.Robux += math.max(0, robux)
	return true
end

---------------------------------------------------------------------------
-- Bezahlte Kapseln
---------------------------------------------------------------------------

-- Beim Öffnen von amount Kapseln aus dem Vorrat: so viele davon stammen aus Robux-Käufen
-- (die bezahlten werden zuerst geöffnet – im Zweifel gilt ein Sternwesen als bezahlt).
-- Zieht sie vom Zähler ab. Vor dem Abziehen der Kapseln selbst aufrufen.
function ShopCore.takePaidCapsules(data: any, capsuleId: string, amount: number): number
	local live = data.Live
	if not live then
		return 0
	end
	local paid = live.Shop.PaidCapsules
	local have = math.min(paid[capsuleId] or 0, data.Capsules[capsuleId] or 0)
	local used = math.clamp(amount, 0, have)
	local left = have - used
	paid[capsuleId] = if left > 0 then left else nil
	return used
end

return table.freeze(ShopCore)
