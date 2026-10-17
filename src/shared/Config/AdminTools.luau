--!strict
-- Grenzen und Auswahllisten des Admin-Panels (wer es benutzen darf: Config.Admins). Der
-- Server (AdminService) prüft jede Aktion gegen diese Werte, das Panel bietet genau sie an.

local HOUR = 3600
local DAY = 86400

return table.freeze({
	-- Gründe für Kick und Bann (Texte: "admin.reason.<Id>"); der Betroffene sieht den Grund
	Reasons = table.freeze({ "Behaviour", "Cheating", "Spam", "Other" }),
	-- Bann-Dauern in Sekunden, -1 = dauerhaft (Texte: "admin.ban.duration.<Sekunden>")
	BanDurations = table.freeze({ HOUR, DAY, 7 * DAY, 30 * DAY, -1 }),
	NoteLength = 120, -- Zeichen der freien Anmerkung zu Kick / Bann

	-- Kapsel-Glück von Hand (Modifikator "CapsuleLuck")
	Luck = table.freeze({ Min = 1, Max = 10, Step = 0.5, MaxDuration = 2 * HOUR }),
	-- Dauer von Hand gestarteter Events und des Glücks, zur Auswahl (Sekunden)
	Durations = table.freeze({ 300, 600, 1800, HOUR, 2 * HOUR }),
	DefaultDuration = 600,
	MaxDuration = 2 * HOUR,

	-- Server-Momente, die das Panel zum Auslösen anbietet (Params.Moment); weitere Ids lassen
	-- sich im Panel eintippen
	Moments = table.freeze({ "RedMoon", "PumpkinNight" } :: { string }),
	-- Hervorgehobene Szene oben im Reiter Events: ein Knopf "für alle starten" (mit Rückfrage),
	-- einer zum Testen nur hier und einer zum Zurücksetzen der dauerhaften Veränderung
	Featured = table.freeze({
		Moment = "PumpkinNight",
		Flag = "PumpkinNightDone", -- Welt-Flagge, deren Stand das Panel anzeigt
		Event = "Halloween", -- muss laufen, damit danach das Laternental offen ist
	}),

	-- Geben: erlaubte Arten (Gameplay.RewardCore) mit Höchstmenge je Aktion und den Mengen,
	-- die das Panel anbietet
	Give = table.freeze({
		Stardust = table.freeze({ Max = 1000000, Amounts = table.freeze({ 100, 1000, 10000, 100000 }) }),
		Capsule = table.freeze({ Max = 100, Amounts = table.freeze({ 1, 5, 10, 50 }) }),
		Currency = table.freeze({ Max = 100000, Amounts = table.freeze({ 10, 100, 1000 }) }),
		Creature = table.freeze({ Max = 10, Amounts = table.freeze({ 1, 3 }) }),
		Cosmetic = table.freeze({ Max = 1, Amounts = table.freeze({ 1 }) }),
		PassPoints = table.freeze({ Max = 100000, Amounts = table.freeze({ 100, 1000, 10000 }) }),
		Splinters = table.freeze({ Max = 1000, Amounts = table.freeze({ 1, 5, 20 }) }),
	}),
	GiveKinds = table.freeze({
		"Stardust",
		"Capsule",
		"Currency",
		"Creature",
		"Cosmetic",
		"PassPoints",
		"Splinters",
	}),
	-- Nehmen: Sternenstaub, Kapseln, Event-Währung, ein Sternwesen (über seine Id), eine Kosmetik
	TakeKinds = table.freeze({ "Stardust", "Capsule", "Currency", "Creature", "Cosmetic" }),

	LogCount = 40, -- so viele Fehler / Bug-Meldungen lädt das Panel
	InspectCreatures = 60, -- so viele Sternwesen stehen in der Übersicht eines Spielers (neueste)
	InspectCosmetics = 60,
	SlowCooldown = 2, -- Sekunden zwischen zwei Aktionen, die Roblox-Dienste anfragen
})
