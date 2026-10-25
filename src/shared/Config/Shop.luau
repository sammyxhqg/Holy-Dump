--!strict
-- Shop: Game Passes, Developer Products und die wechselnden Angebote für Sternenstaub.
--
-- Grundsatz: fair. Alles Wichtige erreicht man ohne Robux. Robux kaufen Komfort, Kosmetik und
-- Abkürzungen – nie einen Vorteil in der Arena (dort zählen weder Sternwesen noch Käufe).
--
-- >>> Vor dem Start im Creator Dashboard anlegen und die Ids hier eintragen. <<<
-- Ein Eintrag mit Id = 0 ist im Shop unsichtbar und lässt sich nicht kaufen. Die Preise
-- stellt man im Dashboard ein; die Zahlen in den Kommentaren sind Vorschläge.
--
-- Regeln von Roblox, die der Code einhält (ShopService, Policy):
--   * Random = true      bezahlter Zufall (Kapseln): für Spieler mit ArePaidRandomItemsRestricted
--                        unsichtbar und gesperrt; die Chancen stehen immer vor dem Kauf da
--   * Currency = true    Sternenstaub für Robux: damit ließen sich Kapseln kaufen, darum gilt
--                        für diese Spieler dieselbe Sperre (RestrictCurrency)
--   * was aus Robux-Kapseln schlüpft, ist "bezahlt" (Creature.Paid) und wird nicht getauscht,
--     wenn IsPaidItemTradingAllowed für einen der beiden Spieler false ist

local Capsules = require(script.Parent.Capsules)
local IslandDeco = require(script.Parent.IslandDeco)
local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)
local Seasons = require(script.Parent.Seasons)

export type PassDef = {
	Id: number, -- Game-Pass-Id (0 = noch nicht angelegt)
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	Equip: number?, -- zusätzliche Plätze für ausgerüstete Sternwesen
	Slots: number?, -- zusätzliche Inventar-Plätze
	Deco: number?, -- zusätzliche Deko-Objekte auf der Himmelsinsel
	Vip: boolean?, -- Chat-Zeichen (Attribut SF_Vip)
	Cosmetics: { string }?, -- Kosmetik, die der Pass freischaltet
}

export type ProductDef = {
	Id: number, -- Developer-Product-Id (0 = noch nicht angelegt)
	Kind: "Stardust" | "Capsules" | "PassPremium" | "PassTiers",
	Icon: string,
	Accent: string,
	Amount: number?, -- Sternenstaub bzw. Pass-Stufen
	Capsules: { [string]: number }?, -- Kapsel-Id -> Anzahl
	Random: boolean?, -- bezahlter Zufall
	Currency: boolean?, -- Spielwährung für Robux
}

export type Offer = { Reward: RewardCore.Reward, Price: number }

local function offer(kind: RewardCore.Kind, id: string, price: number): Offer
	return table.freeze({ Reward = table.freeze({ Kind = kind, Id = id }), Price = price })
end

local Passes: { [string]: PassDef } = {
	-- VIP: Chat-Zeichen, eigene Aura und Titel. Vorschlag: 449 Robux
	Vip = {
		Id = 2036810403,
		Icon = "Vip",
		Accent = "Star",
		Vip = true,
		Cosmetics = { "ShVipAura", "ShVipTitle" },
	},
	-- Vierter Begleiter: ein vierter Platz für ausgerüstete Sternwesen. Vorschlag: 349 Robux
	Slot4 = { Id = 2038352387, Icon = "Slot", Accent = "Pink", Equip = 1 },
	-- Großer Rucksack: mehr Platz für Sternwesen. Vorschlag: 199 Robux
	Bag = { Id = 2037734395, Icon = "BagPlus", Accent = "Cyan", Slots = 100 },
	-- Insel-Plus: mehr Deko auf der Himmelsinsel. Vorschlag: 249 Robux
	IslandPlus = { Id = 2036606418, Icon = "IslandPlus", Accent = "Mint", Deco = 40 },
}

local Products: { [string]: ProductDef } = {
	-- Sternenstaub. Vorschläge: 49 / 199 / 449 Robux
	DustS = { Id = 0, Kind = "Stardust", Icon = "DustS", Accent = "Star", Amount = 1000, Currency = true },
	DustM = { Id = 0, Kind = "Stardust", Icon = "DustM", Accent = "Star", Amount = 5000, Currency = true },
	DustL = { Id = 0, Kind = "Stardust", Icon = "DustL", Accent = "Star", Amount = 14000, Currency = true },
	-- Kapseln (landen ungeöffnet im Vorrat – das Inventar kann dabei nie voll sein).
	-- Vorschläge: 79 / 249 Robux
	CapsuleTrio = {
		Id = 3718577936,
		Kind = "Capsules",
		Icon = "CapsuleTrio",
		Accent = "Mint",
		Capsules = { Meadow = 3 },
		Random = true,
	},
	CapsuleBox = {
		Id = 3718578003,
		Kind = "Capsules",
		Icon = "CapsuleBox",
		Accent = "Cyan",
		Capsules = { Normal = 6, Meadow = 6 },
		Random = true,
	},
	-- Premium-Spur des Sternenpasses der laufenden Saison. Vorschlag: 399 Robux
	PassPremium = { Id = 3718578122, Kind = "PassPremium", Icon = "PassPremium", Accent = "Violet" },
	-- Pass-Stufen überspringen. Vorschläge: 39 / 149 Robux
	PassTier1 = { Id = 3718578243, Kind = "PassTiers", Icon = "PassTiers", Accent = "Violet", Amount = 1 },
	PassTier5 = { Id = 3718578279, Kind = "PassTiers", Icon = "PassTiers", Accent = "Violet", Amount = 5 },
}

-- Wechselnde Angebote für Sternenstaub. Aus jedem Topf stehen Count Angebote im Shop; gezogen
-- wird fest nach UTC-Tag bzw. -Woche (Gameplay.ShopCore), für alle Spieler gleich. Innerhalb
-- einer Runde durch den Topf wiederholt sich nichts.
local Rotation = {
	Daily = {
		Count = 4,
		Pool = {
			offer("Cosmetic", "ShNameCoral", 600),
			offer("Cosmetic", "ShNameLilac", 600),
			offer("Cosmetic", "ShNameLime", 600),
			offer("Cosmetic", "ShStarCoral", 700),
			offer("Cosmetic", "ShStarIce", 700),
			offer("Cosmetic", "ShTitleNightOwl", 900),
			offer("Cosmetic", "ShTitleSunbeam", 900),
			offer("Cosmetic", "ShAuraSnow", 1500),
			offer("Cosmetic", "ShAuraSunny", 1500),
			offer("Cosmetic", "ShTrailMint", 1400),
			offer("Cosmetic", "ShTrailNight", 1400),
			offer("Deco", "ShCampfireViolet", 800),
		},
	},
	Weekly = {
		Count = 3,
		Pool = {
			offer("Cosmetic", "ShAuraBubble", 2400),
			offer("Cosmetic", "ShTrailSunset", 2200),
			offer("Cosmetic", "ShPipScarfBlue", 2600),
			offer("Cosmetic", "ShPipHalo", 3200),
			offer("Cosmetic", "ShPipCapeGold", 3200),
			offer("Cosmetic", "ShTwinkleRose", 2800),
			offer("Cosmetic", "ShBubbleMint", 2800),
			offer("Cosmetic", "ShFlickerBlue", 2800),
		},
	},
}

-- Prüfungen beim Start: Tippfehler fallen sofort auf
local passById: { [number]: string } = {}
for key, def in Passes do
	for _, id in def.Cosmetics or {} do
		assert(Seasons.CosmeticById[id], `Shop: Pass {key} nennt unbekannte Kosmetik {id}`)
	end
	if def.Id ~= 0 then
		assert(not passById[def.Id], `Shop: Game-Pass-Id doppelt: {def.Id}`)
		passById[def.Id] = key
	end
	table.freeze(def)
end
local productById: { [number]: string } = {}
for key, def in Products do
	for capsule, count in def.Capsules or {} do
		assert(Capsules.ById[capsule], `Shop: Produkt {key} nennt unbekannte Kapsel {capsule}`)
		assert(count >= 1 and count == math.floor(count), `Shop: Produkt {key}: Anzahl {count}`)
	end
	if def.Id ~= 0 then
		assert(not productById[def.Id], `Shop: Product-Id doppelt: {def.Id}`)
		productById[def.Id] = key
	end
	table.freeze(def)
end
for name, group in Rotation :: { [string]: { Count: number, Pool: { Offer } } } do
	assert(#group.Pool >= group.Count, `Shop: Topf {name} ist kleiner als die Zahl der Angebote`)
	local seen: { [string]: boolean } = {}
	for _, entry in group.Pool do
		local id = entry.Reward.Id or ""
		assert(not seen[id], `Shop: {id} steht doppelt im Topf {name}`)
		seen[id] = true
		assert(entry.Price > 0, `Shop: Angebot {id} ohne Preis`)
		if entry.Reward.Kind == "Cosmetic" then
			assert(Seasons.CosmeticById[id], `Shop: Angebot nennt unbekannte Kosmetik {id}`)
		elseif entry.Reward.Kind == "Deco" then
			local def = IslandDeco.ById[id]
			assert(def and def.Exclusive, `Shop: {id} ist keine besondere Deko`)
		else
			error(`Shop: Angebot {id}: nur Kosmetik und Deko (einmalig, bleibt für immer)`)
		end
	end
	table.freeze(group.Pool)
	table.freeze(group)
end

return table.freeze({
	Passes = table.freeze(Passes),
	-- Reihenfolge im Shop
	PassOrder = table.freeze({ "Vip", "Slot4", "Bag", "IslandPlus" }),
	PassById = table.freeze(passById),

	Products = table.freeze(Products),
	ProductOrder = table.freeze({
		"DustS",
		"DustM",
		"DustL",
		"CapsuleTrio",
		"CapsuleBox",
		"PassPremium",
		"PassTier1",
		"PassTier5",
	}),
	ProductById = table.freeze(productById),

	Rotation = table.freeze(Rotation),

	-- Spieler, für die bezahlter Zufall gesperrt ist, können auch keinen Sternenstaub kaufen
	-- (mit ihm ließen sich Kapseln öffnen). false = nur die Kapsel-Pakete sperren.
	RestrictCurrency = true,
	-- So viele verarbeitete Käufe (PurchaseIds) merkt sich ein Spielstand
	ReceiptsKept = 60,
	-- Attribut für das VIP-Zeichen im Chat
	VipAttribute = "SF_Vip",
})
