--!strict
-- Regeln der täglichen Belohnung (rein rechnerisch, ohne Roblox-Dienste). Gerechnet wird in
-- UTC-Tagen (LiveCore.dayKey), die Zeit reicht immer der Server herein.
--
--   * pro UTC-Tag lässt sich genau ein Kalendertag abholen
--   * ein verpasster Tag bestraft nicht: der Kalender geht einfach beim nächsten Tag weiter,
--     nur der Zähler "Tage in Folge" beginnt neu
--   * nach dem letzten Tag startet eine neue Runde bei Tag 1

local Config = require(script.Parent.Parent.Config.Daily)

export type Daily = {
	Day: number, -- so viele Tage der laufenden Runde sind abgeholt
	Last: number, -- UTC-Tagesnummer der letzten Abholung (0 = nie)
	Streak: number,
	Total: number,
}

-- Was der Kalender zeigt
export type View = {
	CanClaim: boolean,
	Next: number, -- dieser Kalendertag ist als nächster dran (1..Length)
	Claimed: number, -- so viele Kacheln sind abgehakt
	Streak: number, -- Tage in Folge (0, wenn die Reihe gerissen ist)
}

local DailyCore = {}

-- Heute schon abgeholt? (Läuft die Uhr eines Servers nach, gilt der spätere Tag weiter.)
function DailyCore.canClaim(daily: Daily, today: number): boolean
	return today > daily.Last
end

-- Der Kalendertag, den es als nächsten gibt
function DailyCore.nextDay(daily: Daily): number
	return if daily.Day >= Config.Length then 1 else math.max(0, daily.Day) + 1
end

function DailyCore.view(daily: Daily, today: number): View
	local canClaim = DailyCore.canClaim(daily, today)
	local full = daily.Day >= Config.Length
	return {
		CanClaim = canClaim,
		Next = DailyCore.nextDay(daily),
		-- eine volle Runde bleibt stehen, bis es wieder etwas abzuholen gibt
		Claimed = if full and canClaim then 0 else math.clamp(daily.Day, 0, Config.Length),
		Streak = if daily.Last >= today - 1 then daily.Streak else 0,
	}
end

-- Abholen (verändert daily). Liefert den abgeholten Kalendertag – oder nil, wenn heute schon
-- abgeholt wurde.
function DailyCore.claim(daily: Daily, today: number): number?
	if not DailyCore.canClaim(daily, today) then
		return nil
	end
	local day = DailyCore.nextDay(daily)
	daily.Streak = if daily.Last == today - 1 then daily.Streak + 1 else 1
	daily.Day = day
	daily.Last = today
	daily.Total += 1
	return day
end

return table.freeze(DailyCore)
