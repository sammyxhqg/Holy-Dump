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
	Constellation = icon("fx_constellation", ""),
	Sparkle = icon("fx_sparkle", "✦"),
}) :: { [string]: IconDef }
