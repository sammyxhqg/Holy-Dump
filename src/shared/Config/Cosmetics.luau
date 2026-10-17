--!strict
-- Kosmetik außerhalb der Arena-Saisons: Sternenpass, Shop, Events, Erfolge. Die Einträge haben
-- dieselbe Form wie in Config.Seasons (dort wird diese Liste eingemischt, Typ Seasons.Cosmetic);
-- freigeschaltet und ausgewählt wird sie wie die Saison-Kosmetik (Spielstand Arena.Unlocked /
-- Arena.Selected, Belohnung { Kind = "Cosmetic", Id = ... }).
--
-- Arten zusätzlich zu den Saison-Arten:
--   Trail      Spur hinter der Figur: Color, Color2, Style ("Stars" | "Ribbon" | "Sparks")
--   PipOutfit  Pips Aufmachung: Color (Schal/Leuchten), Style ("Scarf" | "Crown" | "Cape" |
--              "Bow" | "Halo" | "WitchHat" – gebaut in Shared.Client.PipOutfit)
-- Keine Kosmetik gibt einen Vorteil – auch nicht in der Arena.

--
-- Ids: "P1…" = Sternenpass der Saison 1, "Sh…" = Shop (Rotation, Game Pass). Namen stehen in
-- Locale.Parts.Shop unter "cosmetic.<Id>". Wo es eine Kosmetik gibt, steht in Config.Pass
-- (Stufen) und Config.Shop (Rotation, Pässe) – hier nur, wie sie aussieht.

local rgb = Color3.fromRGB

local function aura(id: string, color: Color3, color2: Color3): { [string]: any }
	return { Id = id, Kind = "Aura", NameKey = "cosmetic." .. id, Color = color, Color2 = color2 }
end

local function trail(id: string, style: string, color: Color3, color2: Color3): { [string]: any }
	return {
		Id = id,
		Kind = "Trail",
		NameKey = "cosmetic." .. id,
		Style = style,
		Color = color,
		Color2 = color2,
	}
end

-- Color = Stoff bzw. Metall und Pips Leuchten, Color2 = Akzent (Saum, Edelstein)
local function outfit(id: string, style: string, color: Color3, color2: Color3): { [string]: any }
	return {
		Id = id,
		Kind = "PipOutfit",
		NameKey = "cosmetic." .. id,
		Style = style,
		Color = color,
		Color2 = color2,
	}
end

local function nameColor(id: string, color: Color3): { [string]: any }
	return { Id = id, Kind = "NameColor", NameKey = "cosmetic." .. id, Color = color }
end

local function starColor(id: string, color: Color3): { [string]: any }
	return { Id = id, Kind = "StarColor", NameKey = "cosmetic." .. id, Color = color }
end

local function title(id: string): { [string]: any }
	return { Id = id, Kind = "Title", NameKey = "cosmetic." .. id }
end

-- Look für ein Sternwesen: Tint färbt den Körper, Color die leuchtenden Teile
local function skin(id: string, creature: string, tint: Color3, glow: Color3): { [string]: any }
	return {
		Id = id,
		Kind = "Skin",
		NameKey = "cosmetic." .. id,
		Creature = creature,
		Tint = tint,
		Color = glow,
	}
end

local Cosmetics: { { [string]: any } } = {
	-- Sternenpass Saison 1: kostenlose Spur ---------------------------------------------
	nameColor("P1NameMint", rgb(120, 235, 190)),
	trail("P1TrailStars", "Stars", rgb(255, 214, 110), rgb(255, 241, 191)),
	outfit("P1PipScarf", "Scarf", rgb(235, 96, 88), rgb(255, 226, 150)),
	starColor("P1StarMint", rgb(130, 240, 200)),
	aura("P1AuraMeadow", rgb(140, 235, 170), rgb(255, 226, 130)),
	title("P1TitleWanderer"),

	-- Sternenpass Saison 1: Premium-Spur ------------------------------------------------
	nameColor("P1NameSky", rgb(130, 200, 255)),
	nameColor("P1NameSunset", rgb(255, 160, 110)),
	starColor("P1StarRose", rgb(255, 150, 200)),
	starColor("P1StarGold", rgb(255, 205, 90)),
	aura("P1AuraComet", rgb(120, 220, 255), rgb(245, 250, 255)),
	aura("P1AuraEmber", rgb(255, 140, 90), rgb(255, 220, 120)),
	aura("P1AuraNebula", rgb(180, 140, 255), rgb(255, 140, 200)),
	trail("P1TrailRibbon", "Ribbon", rgb(110, 215, 255), rgb(170, 140, 255)),
	trail("P1TrailSparks", "Sparks", rgb(255, 130, 190), rgb(255, 220, 240)),
	trail("P1TrailAurora", "Ribbon", rgb(110, 235, 180), rgb(180, 140, 255)),
	trail("P1TrailComet", "Stars", rgb(130, 220, 255), rgb(255, 255, 255)),
	outfit("P1PipCrown", "Crown", rgb(255, 200, 80), rgb(255, 110, 150)),
	outfit("P1PipCape", "Cape", rgb(120, 96, 220), rgb(255, 214, 110)),
	outfit("P1PipBow", "Bow", rgb(255, 130, 180), rgb(255, 235, 245)),
	title("P1TitlePathfinder"),
	title("P1TitleDreamer"),
	title("P1TitleStarlight"),
	skin("P1SproutBlossom", "Sprout", rgb(255, 170, 200), rgb(255, 225, 150)),
	skin("P1PuffCloud", "Puff", rgb(170, 215, 255), rgb(240, 250, 255)),
	skin("P1BeaconAurora", "Beacon", rgb(120, 225, 190), rgb(190, 150, 255)),
	skin("P1CometFrost", "Comet", rgb(160, 225, 255), rgb(235, 250, 255)),

	-- Shop: Rotation (Sternenstaub) -----------------------------------------------------
	nameColor("ShNameCoral", rgb(255, 138, 110)),
	nameColor("ShNameLilac", rgb(200, 170, 255)),
	nameColor("ShNameLime", rgb(190, 240, 110)),
	starColor("ShStarCoral", rgb(255, 150, 120)),
	starColor("ShStarIce", rgb(190, 235, 255)),
	aura("ShAuraSnow", rgb(235, 245, 255), rgb(160, 215, 255)),
	aura("ShAuraSunny", rgb(255, 225, 110), rgb(255, 170, 80)),
	aura("ShAuraBubble", rgb(140, 225, 255), rgb(255, 170, 220)),
	trail("ShTrailSunset", "Ribbon", rgb(255, 150, 100), rgb(255, 215, 110)),
	trail("ShTrailMint", "Sparks", rgb(120, 235, 190), rgb(230, 255, 240)),
	trail("ShTrailNight", "Stars", rgb(170, 140, 255), rgb(120, 200, 255)),
	outfit("ShPipScarfBlue", "Scarf", rgb(90, 150, 240), rgb(240, 245, 255)),
	outfit("ShPipHalo", "Halo", rgb(255, 235, 150), rgb(255, 255, 235)),
	outfit("ShPipCapeGold", "Cape", rgb(240, 180, 70), rgb(255, 110, 120)),
	title("ShTitleNightOwl"),
	title("ShTitleSunbeam"),
	skin("ShTwinkleRose", "Twinkle", rgb(255, 150, 190), rgb(255, 215, 230)),
	skin("ShBubbleMint", "Bubble", rgb(130, 230, 190), rgb(220, 255, 240)),
	skin("ShFlickerBlue", "Flicker", rgb(110, 170, 255), rgb(200, 235, 255)),

	-- Shop: Game Pass "VIP" (Config.Shop.Passes.Vip.Cosmetics) --------------------------
	aura("ShVipAura", rgb(255, 214, 110), rgb(255, 250, 225)),
	title("ShVipTitle"),

	-- Community: Geschenk für den Beitritt zur Roblox-Gruppe (Config.Social.Community)
	title("CmTitleStarFriend"),
	trail("CmTrailCommunity", "Stars", rgb(255, 214, 110), rgb(130, 220, 255)),

	-- Kürbisnacht (Halloween): Event-Shop für Kürbislichter (Config.Halloween.Shop). Ids
	-- "Hw…", Namen in Locale.Parts.Halloween. Orange und Violett, nichts Gruseliges.
	nameColor("HwNamePumpkin", rgb(255, 150, 60)),
	starColor("HwStarWitch", rgb(190, 130, 255)),
	title("HwTitleSpook"),
	title("HwTitlePumpkinKing"),
	trail("HwTrailEmber", "Sparks", rgb(255, 150, 60), rgb(190, 120, 255)),
	trail("HwTrailGhost", "Ribbon", rgb(200, 170, 255), rgb(245, 240, 255)),
	aura("HwAuraNight", rgb(255, 150, 60), rgb(170, 110, 255)),
	outfit("HwPipWitchHat", "WitchHat", rgb(96, 62, 150), rgb(255, 170, 60)),
	skin("HwTwinkleSpook", "Twinkle", rgb(150, 110, 220), rgb(255, 160, 70)),
}

return Cosmetics
