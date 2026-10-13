--!strict
-- Icon-Katalog. Bild aus AssetIds (generiert aus assets/icons), sonst ein
-- Text-Glyph als Fallback, damit die UI auch ohne Upload funktioniert.

local AssetIds = require(script.Parent.AssetIds)

export type IconDef = {
	Image: string?,
	Glyph: string,
}

local function icon(assetName: string, glyph: string): IconDef
	return table.freeze({
		Image = AssetIds.Images[assetName],
		Glyph = glyph,
	})
end

return table.freeze({
	Stardust = icon("icon_stardust", "✦"),
	Creature = icon("icon_creature", "★"),
	Bag = icon("icon_bag", "▣"),
	Shop = icon("icon_shop", "◆"),
	Gear = icon("icon_gear", "⚙"),
	Close = icon("icon_close", "✕"),
	Map = icon("icon_map", "✪"),
	Rift = icon("icon_rift", "✧"),
	Arena = icon("icon_arena", "⚔"),
	Trade = icon("icon_trade", "⇄"),
	Star = icon("icon_star", "★"),
	Glow = icon("fx_glow", ""),
	Shine = icon("fx_star", "✦"),
	Ornament = icon("fx_constellation", ""),
	Sparkle = icon("fx_sparkle", "✦"),
	Pause = icon("icon_pause", "II"),
	Timer = icon("icon_timer", "◷"),
	Shard = icon("icon_shard", "◆"),
	Restart = icon("icon_restart", "↻"),
	Home = icon("icon_home", "⌂"),
	Next = icon("icon_next", "▶"),
	Up = icon("icon_up", "▲"),
	Down = icon("icon_down", "▼"),
	Sprint = icon("icon_sprint", "»"),
	Lock = icon("icon_lock", "🔒"),
	Constellation = icon("icon_constellation", "✧"),
	Crown = icon("icon_crown", "★"),
	Fire = icon("icon_fire", "✹"),
	Shield = icon("icon_shield", "◈"),
	Dragon = icon("icon_dragon", "✦"),
	-- Himmelsrisse und Himmelsinsel (Phase 6)
	Feather = icon("icon_feather", "~"),
	Moon = icon("icon_moon", "☾"),
	Crack = icon("icon_crack", "/"),
	Wind = icon("icon_wind", "≈"),
	Heart = icon("icon_heart", "♥"),
	Hammer = icon("icon_hammer", "T"),
	Island = icon("icon_island", "◓"),
	-- Rangabzeichen der Arena
	RankSpark = icon("icon_rank_spark", "+"),
	RankStar = icon("icon_rank_star", "*"),
	RankComet = icon("icon_rank_comet", "/"),
	RankSupernova = icon("icon_rank_supernova", "O"),
	RankGalaxy = icon("icon_rank_galaxy", "@"),
}) :: { [string]: IconDef }
