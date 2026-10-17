--!strict
-- Wer das Admin-Panel benutzen darf. Der Server prüft jede Aktion (AdminService); der
-- Client zeigt das Panel nur, wenn das Spieler-Attribut "SF_Admin" gesetzt ist.
-- Entwickler (Config.Developers) sind immer auch Admins.

return table.freeze({
	-- Roblox-UserIds zusätzlicher Admins (z. B. Moderatoren)
	UserIds = table.freeze({} :: { number }),
	-- Im Studio-Playtest gilt jeder als Admin
	Studio = true,
})
