--!strict
-- Icon-Katalog. Zwei Arten von Bildern (erzeugt von tools/render_icons.py, Liste in
-- assets/icons/MANIFEST.md):
--   art_<name>   vollfarbige 3D-Icons (Color = true) – werden nie eingefärbt
--   icon_<name>  einfärbbare Fassung: hell schattiert in Grau bzw. weiße Bedien-Glyphe mit
--                dunkler Kontur – Farbe über ImageColor3 (Zustände, Edelstein-Knöpfe)
-- Fehlt das vollfarbige Bild (noch nicht hochgeladen), gilt das einfärbbare wie bisher; fehlt
-- beides, zeigt Components.Icon den Text-Glyph als Fallback.

local AssetIds = require(script.Parent.AssetIds)

export type IconDef = {
	Image: string?, -- bestes vorhandene Bild (vollfarbig, sonst das einfärbbare)
	Mono: string?, -- einfärbbare Fassung
	Color: boolean, -- Image ist vollfarbig: nie einfärben
	Glyph: string,
}

-- Einfärbbares Bild (Bedien-Glyphe, Effekt-Textur)
local function icon(assetName: string, glyph: string): IconDef
	local image = AssetIds.Images[assetName]
	return table.freeze({
		Image = image,
		Mono = image,
		Color = false,
		Glyph = glyph,
	})
end

-- Vollfarbiges 3D-Icon art_<name>. mono = einfärbbare Fassung (falls es eine gibt), alt = schon
-- hochgeladenes einfärbbares Bild als Ersatz, solange die neuen Bilder noch fehlen (so sieht
-- die UI bis zum Hochladen aus wie vorher, statt nur einen Text-Glyph zu zeigen)
local function art(name: string, glyph: string, mono: string?, alt: string?): IconDef
	local colour = AssetIds.Images["art_" .. name]
	local tint = (if mono then AssetIds.Images[mono] else nil) or (if alt then AssetIds.Images[alt] else nil)
	return table.freeze({
		Image = colour or tint,
		Mono = tint,
		Color = colour ~= nil,
		Glyph = glyph,
	})
end

return table.freeze({
	-- Währungen und Sammelstücke
	Stardust = art("stardust", "✦", "icon_stardust"),
	Star = art("star", "★", "icon_star"),
	Shard = art("shard", "◆", "icon_shard"),
	Splinter = art("splinter", "◆", "icon_splinter", "icon_shard"),
	Pumpkin = art("pumpkin", "●", "icon_pumpkin", "fx_sparkle"), -- Kürbislichter (Event-Währung)
	Creature = art("creature", "★", "icon_creature"),
	Heart = art("heart", "♥", "icon_heart"),
	Gift = art("gift", "▣", nil, "icon_star"),
	-- Laternental (Welt 10): Irrlicht, Tagebuchseite, Kürbislaterne
	Wisp = art("wisp", "◆", "icon_wisp", "icon_shard"),
	Diary = art("diary", "✉", "icon_diary", "fx_star"),
	Lantern = art("lantern", "●", "icon_lantern", "icon_map"),

	-- Shop: Pakete, Kapseln, Pässe
	DustS = art("dust_s", "✦", nil, "icon_stardust"),
	DustM = art("dust_m", "✦", nil, "icon_stardust"),
	DustL = art("dust_l", "✦", nil, "icon_stardust"),
	DustXL = art("dust_xl", "✦", nil, "icon_stardust"),
	Capsule = art("capsule", "●", "icon_capsule", "icon_bag"),
	CapsuleMeadow = art("capsule_meadow", "●", "icon_capsule", "icon_bag"),
	CapsuleRift = art("capsule_rift", "●", "icon_capsule", "icon_bag"),
	CapsuleHalloween = art("capsule_halloween", "●", "icon_capsule", "icon_bag"),
	CapsuleTrio = art("capsule_trio", "●", nil, "icon_bag"),
	CapsuleBox = art("capsule_box", "▣", nil, "icon_bag"),
	Pass = art("pass", "★", "icon_pass", "icon_star"),
	PassPremium = art("pass_premium", "★", nil, "icon_star"),
	PassTiers = art("pass_tiers", "»", nil, "icon_next"),
	PassPoints = art("pass_points", "★", "icon_pass_points", "icon_star"),
	Vip = art("vip", "♛", nil, "icon_crown"),
	Slot = art("slot", "+", nil, "icon_creature"),
	BagPlus = art("bag_plus", "+", nil, "icon_bag"),
	IslandPlus = art("island_plus", "+", nil, "icon_island"),

	-- Logbuch und Belohnungsarten
	Calendar = art("calendar", "▦", nil, "icon_star"),
	Quest = art("quest", "✎", nil, "icon_feather"),
	Trophy = art("trophy", "♛", nil, "icon_crown"),
	Medal = art("medal", "✪", nil, "icon_star"),
	Code = art("code", "#", nil, "icon_star"),
	Logbook = art("logbook", "✎", nil, "icon_feather"),
	Bell = art("bell", "!", nil, "fx_sparkle"),
	Crown = art("crown", "♛", "icon_crown"),
	Title = art("title", "❝", nil, "icon_crown"),
	Trail = art("trail", "~", nil, "fx_sparkle"),
	Aura = art("aura", "◎", nil, "fx_sparkle"),
	Brush = art("brush", "✎", nil, "fx_sparkle"), -- Namensfarbe
	Palette = art("palette", "●", nil, "icon_constellation"), -- Sternbild-Farbe
	Hat = art("hat", "▲", nil, "fx_sparkle"), -- Pips Aufmachung
	Skin = art("skin", "★", nil, "icon_creature"), -- Sternwesen-Look
	Deco = art("deco", "✿", nil, "icon_island"),

	-- Menüs und Orte
	Bag = art("bag", "▣", "icon_bag"),
	Shop = art("shop", "◆", "icon_shop"),
	Gear = art("gear", "⚙", "icon_gear"),
	Map = art("map", "✪", "icon_map"),
	Rift = art("rift", "✧", "icon_rift"),
	Arena = art("arena", "⚔", "icon_arena"),
	Trade = art("trade", "⇄", "icon_trade"),
	Island = art("island", "◓", "icon_island"),
	Hammer = art("hammer", "T", "icon_hammer"),
	Friends = art("friends", "♥", nil, "icon_heart"),
	Album = art("album", "▤", nil, "icon_bag"), -- Katalog
	Letter = art("letter", "✉", nil, "icon_star"), -- Erinnerungen
	Bug = art("bug", "!"),
	Wrench = art("wrench", "⚒", nil, "icon_hammer"), -- Admin
	Constellation = art("constellation", "✧", "icon_constellation"),
	Timer = art("timer", "◷", "icon_timer"),
	Lock = art("lock", "🔒", "icon_lock"),

	-- Fähigkeiten und Riss-Eigenschaften
	Fire = art("fire", "✹", "icon_fire"),
	Shield = art("shield", "◈", "icon_shield"),
	Dragon = art("dragon", "✦", "icon_dragon"),
	Feather = art("feather", "~", "icon_feather"),
	Moon = art("moon", "☾", "icon_moon"),
	Crack = art("crack", "/", "icon_crack"),
	Wind = art("wind", "≈", "icon_wind"),

	-- Rangabzeichen der Arena
	RankSpark = art("rank_spark", "+", "icon_rank_spark"),
	RankStar = art("rank_star", "*", "icon_rank_star"),
	RankComet = art("rank_comet", "/", "icon_rank_comet"),
	RankSupernova = art("rank_supernova", "O", "icon_rank_supernova"),
	RankGalaxy = art("rank_galaxy", "@", "icon_rank_galaxy"),

	-- Bedien-Glyphen (einfärbbar, weiße Form mit dunkler Kontur)
	Close = icon("icon_close", "✕"),
	Check = icon("icon_check", "✓"),
	Pause = icon("icon_pause", "II"),
	Restart = icon("icon_restart", "↻"),
	Home = icon("icon_home", "⌂"),
	Next = icon("icon_next", "▶"),
	Back = icon("icon_back", "◀"),
	Up = icon("icon_up", "▲"),
	Down = icon("icon_down", "▼"),
	Sprint = icon("icon_sprint", "»"),
	Plus = icon("icon_plus", "+"),
	Minus = icon("icon_minus", "−"),
	More = icon("icon_more", "…"),

	-- Effekt-Texturen (weiß, werden eingefärbt)
	Glow = icon("fx_glow", ""),
	Shine = icon("fx_star", "✦"),
	Ornament = icon("fx_constellation", ""),
	Sparkle = icon("fx_sparkle", "✦"),
}) :: { [string]: IconDef }
