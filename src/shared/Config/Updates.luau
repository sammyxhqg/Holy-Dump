--!strict
-- Neustart der Lobby-Server nach einem Update (nur Lobby-Place).
-- Siehe lobby/server/Services/UpdateService.

return table.freeze({
	-- false: nach einem Veröffentlichen startet KEIN Server von selbst neu – erst, wenn ein Admin
	-- im Admin-Panel (Reiter Server) "Lobby-Server neu starten" drückt. Dann sehen alle den
	-- Update-Hinweis mit Countdown und wechseln gemeinsam auf die neue Version.
	-- true: wie früher – jeder Lobby-Server merkt eine neue Version selbst und startet neu.
	Automatic = false,
	PollInterval = 10, -- Sekunden zwischen zwei Blicken, ob eine neue Version veröffentlicht ist
	Countdown = 15, -- so lange steht der Hinweis, bevor es weitergeht
	RoomSettle = 3, -- Wartezimmer: so lange darf niemand mehr dazukommen, dann geht es zurück
	RoomMax = 12, -- ... spätestens aber nach so vielen Sekunden
	RetryDelay = 20, -- Weiterleitung fehlgeschlagen: nach so vielen Sekunden erneut versuchen
	Topic = "SF_LobbyVersion", -- MessagingService: neue Server melden ihre Versionsnummer
	RestartTopic = "SF_LobbyRestart", -- MessagingService: Entwickler startet alle Lobby-Server sofort neu
	Attribute = "SF_Updating", -- Spieler-Attribut im Wartezimmer ("Return")
})
