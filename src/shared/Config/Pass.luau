--!strict
-- Sternenpass: ein Pass je Arena-Saison (Config.Seasons). 50 Stufen, jede mit einer
-- kostenlosen und einer Premium-Belohnung (Form: Gameplay.RewardCore). Punkte gibt es fürs
-- Spielen (Sources) und als Belohnung von Aufgaben ({ Kind = "PassPoints" }).
--
-- Fair bleibt es so:
--   * die kostenlose Spur bringt Sternenstaub, Kapseln und eigene Kosmetik – niemand muss zahlen
--   * Premium bringt vor allem mehr Kosmetik; nichts davon macht stärker, nichts gilt in der Arena
--   * keine Belohnung ist ein Sternwesen: so kann das Abholen nie am vollen Inventar scheitern,
--     und offene Belohnungen einer beendeten Saison lassen sich automatisch gutschreiben
--
-- Neue Saison: Eintrag in BySeason (Nummer wie in Config.Seasons), Kosmetik in
-- Config.Cosmetics ("P<n>…"), Namen in Locale.Parts.Shop.

local Capsules = require(script.Parent.Capsules)
local IslandDeco = require(script.Parent.IslandDeco)
local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)
local Seasons = require(script.Parent.Seasons)

export type Tier = { Free: RewardCore.Reward, Paid: RewardCore.Reward }

local TIERS = 50

local function dust(amount: number): RewardCore.Reward
	return { Kind = "Stardust", Amount = amount }
end

local function capsule(id: string, amount: number?): RewardCore.Reward
	return { Kind = "Capsule", Id = id, Amount = amount }
end

local function look(id: string): RewardCore.Reward
	return { Kind = "Cosmetic", Id = id }
end

local function deco(id: string): RewardCore.Reward
	return { Kind = "Deco", Id = id }
end

local function splinters(amount: number): RewardCore.Reward
	return { Kind = "Splinters", Amount = amount }
end

-- Saison 1: { kostenlos, Premium } je Stufe
local Season1: { { RewardCore.Reward } } = {
	{ dust(100), look("P1NameSky") }, -- 1
	{ capsule("Normal"), dust(200) },
	{ dust(120), capsule("Meadow") },
	{ dust(120), look("P1TrailSparks") },
	{ look("P1NameMint"), dust(250) }, -- 5
	{ dust(150), capsule("Normal", 2) },
	{ capsule("Normal"), look("P1StarRose") },
	{ dust(150), dust(250) },
	{ splinters(1), capsule("Meadow") },
	{ capsule("Meadow"), look("P1PipBow") }, -- 10
	{ dust(180), dust(300) },
	{ dust(180), deco("P1LanternMoon") },
	{ capsule("Normal"), capsule("Meadow") },
	{ dust(200), look("P1SproutBlossom") },
	{ look("P1TrailStars"), dust(300) }, -- 15
	{ dust(200), look("P1TitlePathfinder") },
	{ capsule("Normal"), capsule("Normal", 2) },
	{ dust(220), look("P1AuraComet") },
	{ splinters(1), dust(350) },
	{ capsule("Meadow"), look("P1TrailRibbon") }, -- 20
	{ dust(240), capsule("Meadow") },
	{ dust(240), look("P1NameSunset") },
	{ capsule("Normal"), dust(350) },
	{ dust(260), look("P1PuffCloud") },
	{ look("P1PipScarf"), look("P1PipCrown") }, -- 25
	{ dust(260), dust(400) },
	{ capsule("Normal"), capsule("Between") },
	{ dust(280), look("P1AuraEmber") },
	{ splinters(1), dust(400) },
	{ capsule("Between"), look("P1TrailComet") }, -- 30
	{ dust(300), capsule("Meadow", 2) },
	{ dust(300), deco("P1CrystalGold") },
	{ capsule("Normal"), dust(450) },
	{ dust(320), look("P1BeaconAurora") },
	{ look("P1StarMint"), look("P1StarGold") }, -- 35
	{ dust(320), dust(450) },
	{ capsule("Meadow"), capsule("Between") },
	{ dust(340), look("P1TitleDreamer") },
	{ splinters(2), dust(500) },
	{ deco("P1StarLampRose"), look("P1PipCape") }, -- 40
	{ dust(360), capsule("Meadow", 2) },
	{ dust(360), look("P1TrailAurora") },
	{ capsule("Meadow"), dust(500) },
	{ dust(380), look("P1CometFrost") },
	{ look("P1AuraMeadow"), capsule("Between", 2) }, -- 45
	{ dust(400), deco("P1GlobeAurora") },
	{ capsule("Between"), dust(600) },
	{ dust(450), look("P1AuraNebula") },
	{ capsule("Meadow", 2), splinters(3) },
	{ look("P1TitleWanderer"), look("P1TitleStarlight") }, -- 50
}

-- Prüft eine Saison-Tabelle beim Start (Tippfehler fallen sofort auf) und bringt sie in Form
local function build(season: number, rows: { { RewardCore.Reward } }): { Tier }
	assert(Seasons.ByNumber[season], `Sternenpass: Saison {season} fehlt in Config.Seasons`)
	assert(#rows == TIERS, `Sternenpass Saison {season}: {#rows} statt {TIERS} Stufen`)
	local tiers: { Tier } = {}
	for index, row in rows do
		for _, reward in row do
			local where = `Sternenpass Saison {season}, Stufe {index}`
			assert(RewardCore.valid(reward), `{where}: Belohnung hat die falsche Form`)
			assert(reward.Kind ~= "Creature", `{where}: Sternwesen sind als Pass-Belohnung nicht erlaubt`)
			local id = reward.Id or ""
			if reward.Kind == "Cosmetic" then
				assert(Seasons.CosmeticById[id], `{where}: unbekannte Kosmetik {id}`)
			elseif reward.Kind == "Capsule" then
				assert(Capsules.ById[id], `{where}: unbekannte Kapsel {id}`)
			elseif reward.Kind == "Deco" then
				local def = IslandDeco.ById[id]
				assert(def and def.Exclusive, `{where}: {id} ist keine besondere Deko`)
			end
		end
		tiers[index] = table.freeze({ Free = table.freeze(row[1]), Paid = table.freeze(row[2]) })
	end
	return table.freeze(tiers)
end

return table.freeze({
	Tiers = TIERS,
	PointsPerTier = 1000,
	-- Saisonnummer -> Stufen
	BySeason = table.freeze({
		[1] = build(1, Season1),
	}) :: { [number]: { Tier } },

	-- Punkte fürs Spielen: Meldung aus ServerScriptService.Shared.Progress -> Punkte je Mal.
	-- Aufgaben stehen mit 0 hier: sie geben ihre Punkte als Belohnung ({ Kind = "PassPoints" }).
	Sources = table.freeze({
		LevelDone = 40,
		LevelFirst = 60, -- zusätzlich beim ersten Mal
		BossDown = 80,
		RiftDone = 50,
		GuardianDown = 60,
		ArenaMatch = 40,
		ArenaWin = 20, -- zusätzlich zum Match
		TrialDone = 30,
		ShootingStar = 30,
		RaidJoined = 120,
		CoopLevel = 20, -- zusätzlich mit Freunden
		QuestDone = 0,
	}) :: { [string]: number },
	-- Weiche Tagesgrenze fürs Spielen: bis hierhin zählen die Punkte voll, danach nur noch
	-- mit OverCap. Niemand muss stundenlang grinden; Aufgaben-Punkte zählen nicht dazu.
	DailyCap = 600,
	OverCap = 0.25,

	-- Developer Products in Config.Shop.Products
	PremiumProduct = "PassPremium",
})
