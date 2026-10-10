--!strict
-- Wer Entwickler-Werkzeuge benutzen darf (z. B. den eigenen Spielstand
-- zurücksetzen, Einstellungen > Entwickler). Der Server prüft das; der Client
-- zeigt die Knöpfe nur an, wenn das Spieler-Attribut "SF_Dev" gesetzt ist.

return table.freeze({
	-- Roblox-UserIds
	UserIds = table.freeze({
		2316506483, -- Zocker409
	}),
	-- Im Studio-Playtest gilt jeder als Entwickler
	Studio = true,
})
