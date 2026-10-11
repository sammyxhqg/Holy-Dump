--!strict
-- Geschenke von Entwicklern an Spieler (Einstellungen > Entwickler > Geschenke verteilen).
-- Der Server (DevService) nimmt nur an, was hier steht – das Menü zeigt dieselben Mengen.
-- Ein Geschenk geht an einen Spieler (auch auf einem anderen Server), an alle auf dem
-- eigenen Server oder an alle, die gerade online sind (alle Server beider Places).

return table.freeze({
	Topic = "SF_DevGift", -- MessagingService: Geschenk an die anderen Server und ihre Rückmeldung
	AckWait = 3, -- Sekunden, die der Server auf Rückmeldungen der anderen Server wartet

	Stardust = table.freeze({ 100, 500, 1000, 2500, 5000, 10000, 50000 }),
	CapsuleCounts = table.freeze({ 1, 3, 5, 10, 25 }),
	CreatureCounts = table.freeze({ 1, 2, 3, 5 }),

	NameLength = 20, -- längster Roblox-Name
})
