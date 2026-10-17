--!strict
-- Regeln der Codes (rein rechnerisch): Eingabe vereinheitlichen und prüfen, ob ein Code für
-- diesen Spieler gerade gilt. Das globale Limit zählt der Server (Live.Codes) – das braucht
-- einen DataStore und steht darum nicht hier.

local Config = require(script.Parent.Parent.Config.Codes)

export type Status = "Ok" | "Empty" | "Unknown" | "Expired" | "Used"

local CodeCore = {}

-- Eingabe vereinheitlichen: alles außer Buchstaben und Ziffern fällt weg (Leerzeichen,
-- Bindestriche), der Rest wird groß geschrieben und auf die Höchstlänge gekürzt
function CodeCore.normalise(text: string): string
	local clean = string.upper((string.gsub(text, "[^%w]", "")))
	return string.sub(clean, 1, Config.MaxLength)
end

-- Gilt dieser (schon vereinheitlichte) Code jetzt für einen Spieler mit diesen eingelösten Codes?
function CodeCore.check(code: string, redeemed: { [string]: number }, now: number): (Status, Config.CodeDef?)
	if code == "" then
		return "Empty", nil
	end
	local def = Config.ByCode[code]
	-- ein Code, der noch nicht gilt, verrät sich nicht: er wirkt wie unbekannt
	if not def or (def.From ~= nil and now < def.From) then
		return "Unknown", nil
	end
	if redeemed[code] ~= nil then
		return "Used", def
	end
	if def.Expires ~= nil and now >= def.Expires then
		return "Expired", def
	end
	return "Ok", def
end

return table.freeze(CodeCore)
