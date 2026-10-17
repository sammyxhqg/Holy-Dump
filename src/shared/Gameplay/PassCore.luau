--!strict
-- Regeln des Sternenpasses – ohne Roblox-Dienste, damit Server und Client dasselbe rechnen
-- und sich jeder Grenzfall für sich prüfen lässt. Arbeitet auf dem Teil "Live.Pass" des
-- Spielstands (Form: LiveCore). Zahlen und Belohnungen: Config.Pass; Saisons: Config.Seasons.
--
--   Stufe            = Punkte // PointsPerTier (höchstens Config.Pass.Tiers)
--   Saisonwechsel    = rollover(): alte Saison abschließen (offene Belohnungen kommen zurück
--                      und werden vom Server gutgeschrieben), Punkte und Haken zurücksetzen
--   Premium          = gilt je Saison; ein Kauf ohne laufende Saison (oder ein zweiter in
--                      derselben) wird als Gutschein gemerkt und zählt für die nächste
--   Stufen kaufen    = Punkte; was über die letzte Stufe hinausgeht, zählt für die nächste Saison

local Config = require(script.Parent.Parent.Config.Pass)
local RewardCore = require(script.Parent.RewardCore)
local Seasons = require(script.Parent.Parent.Config.Seasons)

export type Pass = {
	Season: number,
	Points: number,
	Premium: boolean,
	Free: { [string]: boolean },
	Paid: { [string]: boolean },
	Vouchers: number,
	Carry: number,
	PlayDay: number,
	PlayPoints: number,
}

export type Track = "Free" | "Paid"

export type Claimable = { Tier: number, Track: Track, Reward: RewardCore.Reward }

local PassCore = {}

local MAX_POINTS = Config.Tiers * Config.PointsPerTier

-- Laufende Saison, für die es einen Pass gibt (nil = Zwischensaison)
function PassCore.current(now: number): Seasons.Season?
	local season = Seasons.current(now)
	if season and Config.BySeason[season.Number] then
		return season
	end
	return nil
end

function PassCore.tiers(season: number): { Config.Tier }?
	return Config.BySeason[season]
end

-- Erreichte Stufe (0 .. Tiers)
function PassCore.tier(points: number): number
	return math.clamp(math.floor(points / Config.PointsPerTier), 0, Config.Tiers)
end

-- Fortschritt in der laufenden Stufe: (Punkte in der Stufe, Punkte je Stufe). Auf der
-- letzten Stufe ist der Balken voll.
function PassCore.progress(points: number): (number, number)
	if points >= MAX_POINTS then
		return Config.PointsPerTier, Config.PointsPerTier
	end
	return math.max(0, points) % Config.PointsPerTier, Config.PointsPerTier
end

function PassCore.isClaimed(pass: Pass, tier: number, track: Track): boolean
	local marks = if track == "Paid" then pass.Paid else pass.Free
	return marks[tostring(tier)] == true
end

-- Lässt sich diese Belohnung jetzt abholen? Liefert sonst den Grund.
function PassCore.canClaim(pass: Pass, tier: number, track: Track): (boolean, string?)
	local tiers = Config.BySeason[pass.Season]
	if not tiers then
		return false, "Season"
	end
	if tier ~= math.floor(tier) or tier < 1 or tier > #tiers then
		return false, "Tier"
	end
	if track ~= "Free" and track ~= "Paid" then
		return false, "Tier"
	end
	if tier > PassCore.tier(pass.Points) then
		return false, "Locked"
	end
	if track == "Paid" and not pass.Premium then
		return false, "Premium"
	end
	if PassCore.isClaimed(pass, tier, track) then
		return false, "Claimed"
	end
	return true, nil
end

function PassCore.reward(season: number, tier: number, track: Track): RewardCore.Reward?
	local tiers = Config.BySeason[season]
	local entry = tiers and tiers[tier]
	if not entry then
		return nil
	end
	return if track == "Paid" then entry.Paid else entry.Free
end

-- Alles, was gerade abholbar ist (Stufe für Stufe, kostenlos vor Premium)
function PassCore.claimable(pass: Pass): { Claimable }
	local list: { Claimable } = {}
	local tiers = Config.BySeason[pass.Season]
	if not tiers then
		return list
	end
	for tier = 1, math.min(PassCore.tier(pass.Points), #tiers) do
		if not pass.Free[tostring(tier)] then
			table.insert(list, { Tier = tier, Track = "Free" :: Track, Reward = tiers[tier].Free })
		end
		if pass.Premium and not pass.Paid[tostring(tier)] then
			table.insert(list, { Tier = tier, Track = "Paid" :: Track, Reward = tiers[tier].Paid })
		end
	end
	return list
end

-- Abholen vermerken (der Server vergibt danach die Belohnung)
function PassCore.mark(pass: Pass, tier: number, track: Track, claimed: boolean)
	local marks = if track == "Paid" then pass.Paid else pass.Free
	marks[tostring(tier)] = if claimed then true else nil
end

-- Saisonwechsel. Gehört der Fortschritt zu einer anderen Saison als der laufenden, wird sie
-- abgeschlossen: alles Erreichte, aber nicht Abgeholte kommt als Liste zurück (der Server
-- schreibt es gut – Pass-Belohnungen brauchen nie Inventarplatz), dann beginnt der Pass neu.
-- In der Zwischensaison (keine laufende Saison) steht Season auf 0; Punkte, die dann
-- anfallen, zählen als Vorsprung für die nächste Saison.
-- Liefert (hat sich etwas geändert, offene Belohnungen der alten Saison).
function PassCore.rollover(pass: Pass, now: number): (boolean, { RewardCore.Reward })
	local season = PassCore.current(now)
	local number = if season then season.Number else 0
	local leftovers: { RewardCore.Reward } = {}
	if pass.Season == number then
		return false, leftovers
	end
	local head = 0
	if Config.BySeason[pass.Season] then
		for _, entry in PassCore.claimable(pass) do
			table.insert(leftovers, entry.Reward)
		end
	else
		-- Zwischensaison oder unbekannte Saison: gesammelte Punkte gehen als Vorsprung mit
		head = math.max(0, pass.Points)
	end
	pass.Season = number
	pass.Points = 0
	pass.Premium = false
	pass.Free = {}
	pass.Paid = {}
	if number ~= 0 then
		pass.Points = math.min(MAX_POINTS, head + math.max(0, pass.Carry))
		pass.Carry = 0
		if pass.Vouchers > 0 then
			pass.Vouchers -= 1
			pass.Premium = true
		end
	else
		pass.Carry = math.max(0, pass.Carry) + head
	end
	return true, leftovers
end

-- Punkte gutschreiben (Aufgaben, Spielen). Liefert (alte Stufe, neue Stufe).
function PassCore.addPoints(pass: Pass, amount: number): (number, number)
	local before = PassCore.tier(pass.Points)
	pass.Points = math.max(0, pass.Points + math.max(0, math.floor(amount)))
	return before, PassCore.tier(pass.Points)
end

-- Punkte fürs Spielen mit weicher Tagesgrenze: bis DailyCap zählt alles voll, danach nur
-- noch mit OverCap. Liefert, wie viele Punkte es wirklich gibt (und bucht sie).
function PassCore.addPlayPoints(pass: Pass, amount: number, day: number): number
	if day > pass.PlayDay then -- (nur vorwärts: Uhren der Server gehen leicht verschieden)
		pass.PlayDay = day
		pass.PlayPoints = 0
	end
	local wanted = math.max(0, amount)
	local full = math.clamp(Config.DailyCap - pass.PlayPoints, 0, wanted)
	local given = math.floor(full + (wanted - full) * Config.OverCap + 0.5)
	-- gezählt wird, was ohne Grenze verdient wäre: so bleibt die Grenze ehrlich
	pass.PlayPoints += wanted
	if given > 0 then
		PassCore.addPoints(pass, given)
	end
	return given
end

-- Gekaufte Premium-Spur. Kann nie scheitern: läuft keine Saison (oder ist Premium schon
-- aktiv), bleibt der Kauf als Gutschein stehen und gilt für die nächste Saison.
-- Liefert "Active" oder "Voucher".
function PassCore.addPremium(pass: Pass, now: number): string
	local season = PassCore.current(now)
	if season and pass.Season == season.Number and not pass.Premium then
		pass.Premium = true
		return "Active"
	end
	pass.Vouchers = math.max(0, pass.Vouchers) + 1
	return "Voucher"
end

-- Gekaufte Stufen. Kann nie scheitern: was nicht mehr in diese Saison passt (letzte Stufe
-- erreicht, Zwischensaison), zählt als Vorsprung für die nächste. Liefert (alte, neue Stufe).
function PassCore.addTiers(pass: Pass, tiers: number, now: number): (number, number)
	local points = math.max(0, math.floor(tiers)) * Config.PointsPerTier
	local before = PassCore.tier(pass.Points)
	local season = PassCore.current(now)
	if season and pass.Season == season.Number then
		local room = math.max(0, MAX_POINTS - pass.Points)
		local used = math.min(room, points)
		pass.Points += used
		pass.Carry = math.max(0, pass.Carry) + (points - used)
	else
		pass.Carry = math.max(0, pass.Carry) + points
	end
	return before, PassCore.tier(pass.Points)
end

-- Kann der Spieler die Premium-Spur gerade sinnvoll kaufen? (laufende Saison, noch kein Premium)
function PassCore.canBuyPremium(pass: Pass, now: number): boolean
	local season = PassCore.current(now)
	return season ~= nil and pass.Season == season.Number and not pass.Premium
end

-- ... und so viele Stufen überspringen? (sie müssen noch in diese Saison passen)
function PassCore.canBuyTiers(pass: Pass, tiers: number, now: number): boolean
	local season = PassCore.current(now)
	return season ~= nil
		and pass.Season == season.Number
		and PassCore.tier(pass.Points) + tiers <= Config.Tiers
end

return table.freeze(PassCore)
