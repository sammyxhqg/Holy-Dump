--!strict
-- Kürbisnacht (Halloween) rechnen – ohne Roblox-Dienste, auf Server und Client gleich.
-- Zahlen und Schalter: Config.Halloween.
--
--   HalloweenCore.inWindow(now)          Schalter an und now im Zeitraum? Nur aus Datum und
--                                        Config: auf jedem Server dasselbe. Damit rechnet
--                                        alles, was überall gleich herauskommen muss
--                                        (Riss-Thema, Kapsel, Aufgaben).
--   HalloweenCore.active(now, running)   läuft das Event HIER gerade? running reicht herein,
--                                        wer den Event-Kalender kennt (EventService auf dem
--                                        Server, EventController auf dem Client): true/false,
--                                        ob ein Event "Halloween" läuft – so zählt auch, was
--                                        ein Admin von Hand startet oder stoppt. Ohne running
--                                        (nil) entscheidet allein der Zeitraum.
--   HalloweenCore.worldOpen(now, running, flagSet)   ist das Laternental (Welt 10) offen? Event
--                                        läuft (wie active) UND die Welt-Flagge
--                                        PumpkinNightDone ist gesetzt (flagSet). Mit
--                                        World.KeepOpenAfterEvent genügt nach dem Start die Flagge.
--   HalloweenCore.isWorldLevel(levelId)  gehört dieses Level zum Laternental?
--   HalloweenCore.Offers / .offer(key)   Angebote des Event-Shops (beim Laden geprüft)
--   HalloweenCore.owns(data, offer)      einmaliges Angebot schon gekauft?
--   HalloweenCore.riftLights(tier) / .raidLights(tier)   Kürbislichter für Riss und Raid

local Config = require(script.Parent.Parent.Config.Halloween)
local Capsules = require(script.Parent.Parent.Config.Capsules)
local IslandDeco = require(script.Parent.Parent.Config.IslandDeco)
local Levels = require(script.Parent.Parent.Config.Levels)
local RewardCore = require(script.Parent.RewardCore)
local Seasons = require(script.Parent.Parent.Config.Seasons)

export type Offer = {
	Key: string,
	Reward: RewardCore.Reward,
	Price: number, -- Kürbislichter
	Repeat: boolean, -- beliebig oft zu kaufen (sonst einmal und für immer)
}

local HalloweenCore = {}

-- Spieler-Attribut mit dem Stand der Kürbislichter (HalloweenService spiegelt ihn dorthin;
-- Components.CurrencyCounter liest "SF_Currency_<Währung>")
HalloweenCore.Attribute = "SF_Currency_" .. Config.Currency

function HalloweenCore.inWindow(now: number): boolean
	return Config.Enabled and now >= Config.From and now < Config.To
end

function HalloweenCore.active(now: number, running: boolean?): boolean
	if not Config.Enabled then
		return false
	end
	if running ~= nil then
		return running
	end
	return HalloweenCore.inWindow(now)
end

---------------------------------------------------------------------------
-- Das Laternental (Welt 10)
---------------------------------------------------------------------------

function HalloweenCore.worldOpen(now: number, running: boolean?, flagSet: boolean): boolean
	if not Config.Enabled or not flagSet then
		return false
	end
	if Config.World.KeepOpenAfterEvent and now >= Config.From then
		return true
	end
	return HalloweenCore.active(now, running)
end

function HalloweenCore.isWorldLevel(levelId: unknown): boolean
	local def = if type(levelId) == "string" then Levels.ById[levelId] else nil
	return def ~= nil and def.World == Config.World.Number
end

---------------------------------------------------------------------------
-- Kürbislichter
---------------------------------------------------------------------------

function HalloweenCore.riftLights(tier: number): number
	local drops = Config.Drops
	return drops.RiftBase + drops.RiftPerTier * math.max(1, math.floor(tier))
end

-- tier: Beitragsstufe des Nox-Raids ("Bronze" | "Silver" | "Gold")
function HalloweenCore.raidLights(tier: string?): number
	local amount = if tier then (Config.Drops.Raid :: { [string]: number })[tier] else nil
	return amount or 0
end

---------------------------------------------------------------------------
-- Event-Shop
---------------------------------------------------------------------------

local offers: { Offer } = {}
local byKey: { [string]: Offer } = {}
for index, entry in Config.Shop :: { any } do
	local where = `Config.Halloween.Shop[{index}]`
	local key = entry.Key
	assert(type(key) == "string" and #key >= 1 and #key <= 24, `{where}: Key fehlt oder ist zu lang`)
	assert(not byKey[key], `{where}: Key doppelt: {key}`)
	assert(
		type(entry.Price) == "number" and entry.Price >= 1 and entry.Price == math.floor(entry.Price),
		`{where}: Price muss eine ganze Zahl ab 1 sein`
	)
	local reward = entry.Reward
	assert(RewardCore.valid(reward), `{where}: Reward hat die falsche Form`)
	local id = reward.Id
	if reward.Kind == "Capsule" then
		assert(Capsules.ById[id], `{where}: Kapsel {tostring(id)} gibt es nicht`)
		assert(entry.Repeat == true, `{where}: Kapseln brauchen Repeat = true`)
	elseif reward.Kind == "Cosmetic" then
		assert(Seasons.CosmeticById[id], `{where}: Kosmetik {tostring(id)} gibt es nicht`)
		assert(entry.Repeat ~= true, `{where}: Kosmetik gibt es nur einmal`)
	elseif reward.Kind == "Deco" then
		local def = IslandDeco.ById[id]
		assert(def and def.Exclusive, `{where}: {tostring(id)} ist keine besondere Deko`)
		assert(entry.Repeat ~= true, `{where}: Deko wird einmal freigeschaltet`)
	else
		-- (alles andere bräuchte Inventarplatz oder ließe sich nicht als "schon gekauft" erkennen)
		error(`{where}: im Event-Shop gibt es nur Kapseln, Kosmetik und Deko`)
	end
	local offer: Offer = table.freeze({
		Key = key,
		Reward = reward,
		Price = entry.Price,
		Repeat = entry.Repeat == true,
	})
	table.insert(offers, offer)
	byKey[key] = offer
end

HalloweenCore.Offers = table.freeze(offers)

function HalloweenCore.offer(key: unknown): Offer?
	return if type(key) == "string" then byKey[key] else nil
end

-- Schon gekauft? (nur einmalige Angebote) data = Spielstand oder dieselbe Form auf dem
-- Client ({ Arena = { Unlocked }, Live = { Deco } }, siehe ShopController.ownership).
function HalloweenCore.owns(data: any, offer: Offer): boolean
	local id = offer.Reward.Id or ""
	if offer.Repeat then
		return false
	elseif offer.Reward.Kind == "Cosmetic" then
		return data.Arena.Unlocked[id] == true
	elseif offer.Reward.Kind == "Deco" then
		return data.Live.Deco[id] == true
	end
	return false
end

return table.freeze(HalloweenCore)
