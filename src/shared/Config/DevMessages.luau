--!strict
-- Nachrichten von Entwicklern an alle Spieler auf allen Servern (Einstellungen >
-- Entwickler > Nachricht an alle). Jeder Spieler sieht eine Karte mit Profilbild und Namen
-- des Absenders und dem Text. Der Server (DevService) filtert den Text mit dem
-- Roblox-Textfilter, bevor er ihn weitergibt.

return table.freeze({
	Topic = "SF_DevMessage", -- MessagingService: Nachricht an die anderen Server
	MaxLength = 200, -- Zeichen
	Cooldown = 10, -- Sekunden zwischen zwei Nachrichten desselben Entwicklers

	-- So lange steht die Karte: Grundzeit plus Lesezeit je Zeichen
	ShowTime = 6,
	ShowPerChar = 0.06,
})
