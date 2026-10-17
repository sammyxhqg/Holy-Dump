--!strict
-- Spielstand-Teil "Live" (Phase 8): Events, tägliche Belohnung, Aufgaben, Erfolge, Codes,
-- Sternenpass, Shop, Soziales, Einstieg. Hier steht nur die FORM (frisch und repariert) –
-- die Regeln je Bereich liegen in ihren eigenen Modulen (EventCore, DailyCore, QuestCore,
-- AchievementCore, PassCore, ShopCore). Wer ein Feld braucht, ergänzt es hier in seinem
-- Abschnitt: fresh() ist die Vorlage, repair() füllt alten Spielständen fehlende Felder nach.

export type QuestEntry = { Id: string, Progress: number, Claimed: boolean }

export type Live = {
	-- Events: Währungen, Teilnahmen, einmalige Event-Belohnungen, gesehene Server-Momente
	Events: {
		Currency: { [string]: number },
		Joined: { [string]: number }, -- Event-Id -> letzte Teilnahme (os.time)
		Claimed: { [string]: number }, -- Schlüssel -> Zeitpunkt
		Moments: { [string]: boolean },
		-- Kürbisnacht: Tageszähler der Kürbislichter (Day = UTC-Tagesnummer, für die sie
		-- gelten; Lights = aus Funden in der Sternwarte, Play = aus Leveln und Rissen)
		Halloween: { Day: number, Lights: number, Play: number },
	},
	-- Tägliche Belohnung: 7-Tage-Kalender
	Daily: {
		Day: number, -- so viele Tage der laufenden Runde sind abgeholt (0..7)
		Last: number, -- UTC-Tagesnummer der letzten Abholung (0 = nie)
		Streak: number, -- Tage in Folge
		Total: number, -- abgeholte Tage insgesamt
	},
	-- Aufgaben: drei tägliche, fünf wöchentliche (aus dem Pool gewürfelt)
	Quests: {
		DayKey: number, -- UTC-Tagesnummer, für die Daily gilt
		WeekKey: number, -- Wochennummer, für die Weekly gilt
		Daily: { QuestEntry },
		Weekly: { QuestEntry },
		Done: number, -- abgeschlossene Aufgaben insgesamt
		Bonus: number, -- Wochennummer, für die der Wochenbonus (alle Wochenaufgaben) vergeben ist
		WeekEvents: string?, -- Event-Schalter, mit denen die Wochenaufgaben gewürfelt wurden
	},
	-- Erfolge: Zähler (Stat -> Wert) und erreichte Erfolge
	Achievements: {
		Stats: { [string]: number },
		Done: { [string]: number }, -- Erfolg -> Zeitpunkt, zu dem er erreicht wurde
		Claimed: { [string]: boolean }, -- Erfolg -> Belohnung abgeholt
		Badges: { [string]: boolean }, -- Roblox-Badge schon vergeben
	},
	Codes: { [string]: number }, -- eingelöster Code -> Zeitpunkt
	-- Sternenpass der laufenden Saison
	Pass: {
		Season: number, -- Saison, zu der der Fortschritt gehört (0 = keine)
		Points: number,
		Premium: boolean, -- Premium-Spur dieser Saison
		Free: { [string]: boolean }, -- Stufe (als Text) -> kostenlose Belohnung abgeholt
		Paid: { [string]: boolean }, -- ... Premium-Belohnung abgeholt
		Vouchers: number, -- gekaufte Premium-Spuren, die noch keiner Saison zugeordnet sind
		Carry: number, -- gekaufte Punkte, die erst in der nächsten Saison zählen
		PlayDay: number, -- UTC-Tagesnummer, für die PlayPoints gilt
		PlayPoints: number, -- heute durchs Spielen verdiente Punkte (weiche Tagesgrenze)
	},
	-- Shop: Game Passes, verarbeitete Käufe, gekaufte Angebote
	Shop: {
		Passes: { [string]: boolean }, -- Schlüssel aus Config.Shop.Passes -> besitzt ihn
		Receipts: { string }, -- zuletzt verarbeitete PurchaseIds (neueste zuerst, begrenzt)
		Bought: { [string]: number }, -- Angebots-Schlüssel -> Rotations-Nummer des Kaufs
		Robux: number, -- ausgegebene Robux insgesamt (für Analytics)
		-- Kapsel-Id -> so viele der ungeöffneten Kapseln (PlayerData.Capsules) kamen aus Robux-Käufen
		PaidCapsules: { [string]: number },
	},
	Deco: { [string]: boolean }, -- freigeschaltete besondere Insel-Deko
	-- Soziales: Freunde-Bonus, Benachrichtigungen
	Social: {
		FriendDay: number, -- UTC-Tagesnummer des letzten Freunde-Bonus
		Invited: { [string]: number }, -- UserId (als Text) eingeladener Freunde -> Zeitpunkt
		InvitedBy: number, -- wer diesen Spieler eingeladen hat (0 = niemand)
		Notify: string, -- "" = nie gefragt | "Asked" | "Yes" | "No"
		Community: boolean, -- Geschenk für den Beitritt zur Community-Gruppe ist vergeben
	},
	-- Einstieg: Lobby-Tour, schrittweise freigeschaltete Funktionen
	Onboarding: {
		Tour: number, -- laufender Schritt (0 = nicht begonnen, -1 = übersprungen / fertig)
		Unlocked: { [string]: boolean }, -- Funktion -> vorgestellt
		Funnel: { [string]: boolean }, -- gemeldete Schritte des Einstiegs-Funnels
		Capsule: boolean, -- geschenkte Kapsel nach dem ersten Level ist vergeben
	},
}

local LiveCore = {}

function LiveCore.fresh(): Live
	return {
		Events = {
			Currency = {},
			Joined = {},
			Claimed = {},
			Moments = {},
			Halloween = { Day = 0, Lights = 0, Play = 0 },
		},
		Daily = { Day = 0, Last = 0, Streak = 0, Total = 0 },
		Quests = { DayKey = 0, WeekKey = 0, Daily = {}, Weekly = {}, Done = 0, Bonus = 0 },
		Achievements = { Stats = {}, Done = {}, Claimed = {}, Badges = {} },
		Codes = {},
		Pass = {
			Season = 0,
			Points = 0,
			Premium = false,
			Free = {},
			Paid = {},
			Vouchers = 0,
			Carry = 0,
			PlayDay = 0,
			PlayPoints = 0,
		},
		Shop = { Passes = {}, Receipts = {}, Bought = {}, Robux = 0, PaidCapsules = {} },
		Deco = {},
		Social = { FriendDay = 0, Invited = {}, InvitedBy = 0, Notify = "", Community = false },
		Onboarding = { Tour = 0, Unlocked = {}, Funnel = {}, Capsule = false },
	}
end

-- Füllt fehlende oder kaputte Felder aus der Vorlage nach (zwei Ebenen tief)
function LiveCore.repair(live: any)
	local template = LiveCore.fresh() :: any
	for section, defaults in template do
		if type(live[section]) ~= "table" then
			live[section] = defaults
		else
			for key, value in defaults do
				if type(live[section][key]) ~= type(value) then
					live[section][key] = value
				end
			end
		end
	end
end

-- UTC-Tagesnummer und Wochennummer (Woche beginnt montags 00:00 UTC)
function LiveCore.dayKey(now: number): number
	return now // 86400
end

function LiveCore.weekKey(now: number): number
	-- der 1.1.1970 war ein Donnerstag: drei Tage Versatz bis Montag
	return (now // 86400 + 3) // 7
end

return table.freeze(LiveCore)
