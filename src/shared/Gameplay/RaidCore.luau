--!strict
-- Regeln des Nox-Raids als reine Rechnung (keine Services, keine Instanzen): Skalierung mit
-- der Spielerzahl, Phasen und Leben, Beitrag und Belohnung, dazu die Geometrie der Angriffe.
-- Server (RaidService) und Client (RaidController) rechnen damit dasselbe – der Client prüft
-- Treffer für die eigene Figur, der Server prüft nach. Werte: Config.Raid.
--
-- Winkel zählen ab +Z im Uhrzeigersinn von oben (wie in den Lobby-Bauskripten):
-- RaidCore.polar(Winkel, Abstand) = (sin, 0, cos) * Abstand. Alle Positionen sind relativ
-- zum Anker (Inselmitte auf Höhe der Wiese).

local Config = require(script.Parent.Parent.Config.Raid)
local RewardCore = require(script.Parent.RewardCore)

export type Contribution = {
	Delivered: number, -- abgegebene Lichtfunken
	Hits: number, -- Treffer eingesteckt
	Dodged: number, -- Angriffe miterlebt, ohne getroffen zu werden
	Present: number, -- Sekunden aktiv dabei
}

local RaidCore = {}

---------------------------------------------------------------------------
-- Skalierung
---------------------------------------------------------------------------

-- Base + PerPlayer je weiterem Spieler, höchstens Max (mindestens 1)
function RaidCore.scale(scale: Config.Scale, players: number): number
	local count = math.floor(scale.Base + scale.PerPlayer * math.max(0, players - 1))
	return math.clamp(count, 1, scale.Max)
end

-- So viele Lichtfunken braucht der nächste Strahl
function RaidCore.sparksNeeded(players: number): number
	local rule = Config.SparksPerSegment
	local count = math.max(1, players)
	return math.clamp(math.round(rule.Base * count ^ rule.Exponent), 1, rule.Max)
end

-- So viele Angriffsmuster laufen gleichzeitig
function RaidCore.simultaneous(players: number, phase: number): number
	local rule = Config.Simultaneous
	local wanted = 1 + math.max(0, players - 1) // rule.PerPlayers
	return math.clamp(wanted, 1, math.min(rule.Max, math.max(1, phase)))
end

---------------------------------------------------------------------------
-- Leben und Phasen
---------------------------------------------------------------------------

function RaidCore.totalSegments(): number
	local total = 0
	for _, phase in Config.Phases do
		total += phase.Segments
	end
	return total
end

-- Aus dem restlichen Leben (Segmente insgesamt) die Phase und ihre restlichen Segmente.
-- left <= 0 liefert die letzte Phase mit 0.
function RaidCore.locate(left: number): (number, number)
	local remaining = RaidCore.totalSegments() - math.max(0, left)
	for index, phase in Config.Phases do
		if remaining < phase.Segments then
			return index, phase.Segments - remaining
		end
		remaining -= phase.Segments
	end
	return #Config.Phases, 0
end

-- Leben eines Raids, der erst nach einem Teil (0..1) der Event-Zeit beginnt: entsprechend
-- weniger, damit er in der restlichen Zeit zu schaffen bleibt (mindestens ein Segment)
function RaidCore.startingSegments(elapsedFraction: number): number
	local total = RaidCore.totalSegments()
	local gone = math.floor(total * math.clamp(elapsedFraction, 0, 1) * Config.LateStart)
	return math.max(1, total - gone)
end

---------------------------------------------------------------------------
-- Beitrag und Belohnung
---------------------------------------------------------------------------

function RaidCore.points(contribution: Contribution): number
	local rule = Config.Rewards.Points
	return contribution.Delivered * rule.Spark
		+ contribution.Dodged * rule.Dodge
		+ contribution.Hits * rule.Hit
end

-- Erreichte Stufe ("Bronze" | "Silver" | "Gold") oder nil, wenn der Beitrag nicht reicht
function RaidCore.tier(contribution: Contribution): string?
	if contribution.Present < Config.Rewards.MinPresent then
		return nil
	end
	local points = RaidCore.points(contribution)
	local best: string? = nil
	for _, tier in Config.Rewards.Tiers do
		if points >= tier.Points then
			best = tier.Id
		end
	end
	return best
end

-- Stufe, die gerade erreicht wäre, ohne auf die Mindestzeit zu schauen (für die Anzeige)
function RaidCore.tierPreview(contribution: Contribution): string?
	local preview = table.clone(contribution)
	preview.Present = math.max(preview.Present, Config.Rewards.MinPresent)
	return RaidCore.tier(preview)
end

-- Belohnungen einer Stufe. titleRoll = Zufallszahl 0..1 (der Aufrufer würfelt).
function RaidCore.rewards(tierId: string, won: boolean, titleRoll: number): { RewardCore.Reward }
	local rule = Config.Rewards
	local tier: Config.TierDef? = nil
	for _, candidate in rule.Tiers do
		if candidate.Id == tierId then
			tier = candidate
		end
	end
	local rewards: { RewardCore.Reward } = {}
	if not tier then
		return rewards
	end
	local factor = if won then 1 else rule.LoseFactor
	table.insert(rewards, { Kind = "Stardust", Amount = math.max(1, math.round(tier.Stardust * factor)) })
	table.insert(rewards, { Kind = "PassPoints", Amount = math.max(1, math.round(tier.PassPoints * factor)) })
	local gold = tier.Id == rule.Tiers[#rule.Tiers].Id
	if won or gold then
		table.insert(rewards, { Kind = "Capsule", Id = rule.Capsule, Amount = 1 })
	end
	if won and titleRoll < (if gold then rule.Title.GoldChance else rule.Title.Chance) then
		table.insert(rewards, { Kind = "Title", Id = rule.Title.Id })
	end
	return rewards
end

-- Schlüssel, unter dem der Spielstand einen abgeholten Raid merkt (Live.Events.Claimed)
function RaidCore.claimKey(eventId: string): string
	return "Raid:" .. eventId
end

---------------------------------------------------------------------------
-- Geometrie
---------------------------------------------------------------------------

function RaidCore.polar(angle: number, radius: number): Vector3
	return Vector3.new(math.sin(angle) * radius, 0, math.cos(angle) * radius)
end

-- Winkel (Bogenmaß, ab +Z) und Abstand eines Punkts relativ zum Anker
function RaidCore.angleOf(offset: Vector3): (number, number)
	return math.atan2(offset.X, offset.Z), math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
end

-- Kleinster Unterschied zweier Winkel (-pi..pi)
function RaidCore.wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

-- Liegt der Punkt auf oder vor einer Treppe aufs Plateau?
function RaidCore.onStairs(angle: number, radius: number): boolean
	local stairs = Config.Stairs
	if radius > stairs.Reach then
		return false
	end
	for _, degrees in stairs.Angles do
		if math.abs(RaidCore.wrap(angle - math.rad(degrees))) * radius < stairs.HalfWidth then
			return true
		end
	end
	return false
end

-- Höhe des Bodens an dieser Stelle (relativ zum Anker): Plateau oder Wiese
function RaidCore.groundHeight(radius: number): number
	return if radius <= Config.Plateau.Radius then Config.Plateau.Height else 0
end

-- Liegt der Punkt (relativ zum Anker) am Ankunftsplatz?
function RaidCore.nearSpawn(offset: Vector3): boolean
	local safe = Config.SpawnSafe
	local delta = offset - safe.Offset
	return Vector3.new(delta.X, 0, delta.Z).Magnitude < safe.Radius
end

---------------------------------------------------------------------------
-- Angriffe: Verlauf und Treffer (elapsed = Sekunden seit dem Einschlag-Zeitpunkt)
---------------------------------------------------------------------------

-- Radius eines Schattenrings; nil, solange er noch nicht läuft oder schon vorbei ist
function RaidCore.ringRadius(elapsed: number): number?
	local ring = Config.Attacks.Ring
	local radius = ring.From + elapsed * ring.Speed
	if elapsed < 0 or radius > ring.To then
		return nil
	end
	return radius
end

function RaidCore.ringTime(waves: number): number
	local ring = Config.Attacks.Ring
	return (math.max(1, waves) - 1) * ring.Gap + (ring.To - ring.From) / ring.Speed
end

-- flat = Abstand von der Mitte, feet = Höhe der Füße über der Wiese
function RaidCore.hitsRing(radius: number, flat: number, feet: number): boolean
	local ring = Config.Attacks.Ring
	return math.abs(flat - radius) < ring.Band and feet < ring.Height and feet > -4
end

-- Kreis am Boden (Meteor, Pfütze): delta = Füße minus Mittelpunkt des Kreises
function RaidCore.hitsCircle(radius: number, height: number, delta: Vector3): boolean
	return Vector3.new(delta.X, 0, delta.Z).Magnitude < radius and delta.Y < height and delta.Y > -4
end

function RaidCore.sweepTime(): number
	local sweep = Config.Attacks.Sweep
	return sweep.Arc / sweep.Speed
end

-- Richtung des Schattenstrahls: start und arc im Bogenmaß (arc mit Vorzeichen)
function RaidCore.sweepHeading(start: number, arc: number, elapsed: number): number
	return start + arc * math.clamp(elapsed / RaidCore.sweepTime(), 0, 1)
end

-- angle/flat = Winkel und Abstand der Figur, feet = Höhe der Füße über der Wiese
function RaidCore.hitsSweep(heading: number, angle: number, flat: number, feet: number): boolean
	local sweep = Config.Attacks.Sweep
	if flat < sweep.Inner or flat > sweep.Outer or feet >= sweep.Height or feet < -4 then
		return false
	end
	local delta = RaidCore.wrap(angle - heading)
	return math.abs(delta) < 0.7 and math.abs(math.sin(delta)) * flat < sweep.HalfWidth
end

return table.freeze(RaidCore)
