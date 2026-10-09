--!strict
-- Minimale Lokalisierung (DE/EN): Locale.get(lang, key) mit Fallback auf Englisch und
-- danach auf den Schlüssel selbst, damit fehlende Texte sofort auffallen.

export type Language = "de" | "en"

local tables: { [string]: { [string]: string } } = {
	de = require(script.de),
	en = require(script.en),
}

local FALLBACK: Language = "en"

local Locale = {}

Locale.Supported = table.freeze({ "de", "en" }) :: { Language }

function Locale.get(language: string, key: string): string
	local primary = tables[language]
	if primary and primary[key] then
		return primary[key]
	end
	return tables[FALLBACK][key] or key
end

-- Leitet die Sprache aus der Roblox-Locale des Spielers ab (z. B. "de-de").
function Locale.fromLocaleId(localeId: string): Language
	local prefix = string.lower(string.sub(localeId, 1, 2))
	if tables[prefix] then
		return prefix :: Language
	end
	return FALLBACK
end

return table.freeze(Locale)
