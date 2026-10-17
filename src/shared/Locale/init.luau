--!strict
-- Minimale Lokalisierung (DE/EN): Locale.get(lang, key) mit Fallback auf Englisch und
-- danach auf den Schlüssel selbst, damit fehlende Texte sofort auffallen.

export type Language = "de" | "en"

local tables: { [string]: { [string]: string } } = {
	de = table.clone(require(script.de)),
	en = table.clone(require(script.en)),
}

-- Texte einzelner Bereiche liegen als eigene Module unter Parts: jedes liefert
-- { de = { Schlüssel = Text }, en = { ... } }. So wächst nicht alles in zwei Dateien.
for _, part in script.Parts:GetChildren() do
	if part:IsA("ModuleScript") then
		local texts = (require :: any)(part)
		for language, entries in texts do
			local target = tables[language]
			assert(target, `Locale.Parts.{part.Name}: unbekannte Sprache {language}`)
			for key, text in entries do
				assert(target[key] == nil, `Locale.Parts.{part.Name}: Schlüssel doppelt: {key}`)
				target[key] = text
			end
		end
	end
end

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

-- Schlüssel für eine Anzahl: bei genau 1 die Einzahl ("<key>.one"), wenn es sie gibt –
-- sonst stünde "1 Likes" / "1 Tage" da. Aufruf: string.format(t(Locale.countKey(key, n)), n)
function Locale.countKey(key: string, count: number): string
	if count == 1 then
		local one = key .. ".one"
		if tables[FALLBACK][one] then
			return one
		end
	end
	return key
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
