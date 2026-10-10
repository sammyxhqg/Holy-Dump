--!strict
-- Fortschritts-Regeln, gleich für Server (verbindlich) und Client (Anzeige):
-- Freischaltung, Scherben-Zähler, Weltfortschritt in Prozent.
-- Arbeitet auf einer schlanken Sicht der Spielerdaten ("Snapshot"), die der
-- Server als JSON-Attribut "Progress" an den Client spiegelt.

local Levels = require(script.Parent.Parent.Config.Levels)
local WorldMap = require(script.Parent.Parent.Config.WorldMap)

export type LevelProgress = {
	Completed: boolean?,
	Shards: { [string]: boolean }?,
	Message: boolean?,
	BestTime: number?,
	FriendStars: { [string]: boolean }?, -- nur im Koop erreichbar, zählt nicht zum Weltfortschritt
	Unlocked: boolean?, -- schon einmal gespielt (z. B. mit Freunden): bleibt frei
}

export type Snapshot = {
	Levels: { [string]: LevelProgress },
	Secrets: { [string]: boolean }, -- Level-Id -> geheimer Ausgang gefunden
	Cutscenes: { [string]: boolean }, -- Cutscene-Id -> gesehen
	MapRevealed: { [string]: boolean }, -- Level-Id -> Weg-Animation gezeigt
}

export type LockReason = "Previous" | "Shards" | "Secret" | "NotBuilt"

local Progress = {}

function Progress.empty(): Snapshot
	return { Levels = {}, Secrets = {}, Cutscenes = {}, MapRevealed = {} }
end

local function count(map: { [string]: boolean }?): number
	local n = 0
	for _, value in map or {} do
		if value then
			n += 1
		end
	end
	return n
end

-- Gefundene Kometenscherben einer Welt
function Progress.shardCount(snapshot: Snapshot, world: number): number
	local total = 0
	for _, def in Levels.List do
		if def.World == world then
			local progress = snapshot.Levels[def.Id]
			total += math.min(def.Shards, count(progress and progress.Shards))
		end
	end
	return total
end

function Progress.shardTotal(world: number): number
	local total = 0
	for _, def in Levels.List do
		if def.World == world then
			total += def.Shards
		end
	end
	return total
end

-- Gefundene Freundessterne eines Levels / einer Welt (Koop-Sammelobjekt)
function Progress.friendStarCount(snapshot: Snapshot, levelId: string): number
	local def = Levels.ById[levelId]
	local progress = snapshot.Levels[levelId]
	return math.min(def and def.FriendStars or 0, count(progress and progress.FriendStars))
end

function Progress.friendStarsOfWorld(snapshot: Snapshot, world: number): (number, number)
	local have, total = 0, 0
	for _, def in Levels.List do
		if def.World == world then
			total += def.FriendStars or 0
			have += Progress.friendStarCount(snapshot, def.Id)
		end
	end
	return have, total
end

-- Hat der Spieler dieses Level schon selbst gespielt oder geschafft? Dann bleibt es
-- frei – auch wenn er es nur mit Freunden erreicht hat und die Level davor fehlen.
-- Alles, was man einmal spielen konnte, kann man danach auch allein spielen.
local function played(snapshot: Snapshot, levelId: string): boolean
	local own = snapshot.Levels[levelId]
	return own ~= nil and (own.Unlocked == true or own.Completed == true)
end

-- Warum ein Level gesperrt ist (nil = frei)
function Progress.lockReason(snapshot: Snapshot, levelId: string): LockReason?
	local def = Levels.ById[levelId]
	if not def then
		return "Previous"
	end
	if played(snapshot, levelId) then
		return nil
	end
	if def.RequiresSecret and not snapshot.Secrets[def.RequiresSecret] then
		return "Secret"
	end
	if def.UnlockedBy then
		local previous = snapshot.Levels[def.UnlockedBy]
		if not (previous and previous.Completed) then
			return "Previous"
		end
	end
	if def.RequiresShards and Progress.shardCount(snapshot, def.World) < def.RequiresShards then
		return "Shards"
	end
	return nil
end

function Progress.isUnlocked(snapshot: Snapshot, levelId: string): boolean
	return Progress.lockReason(snapshot, levelId) == nil
end

-- Ist der Weg zu diesem Level auf der Karte sichtbar? Der Boss-Weg erscheint
-- schon, sobald 1-8 geschafft ist (dort steht dann, wie viele Scherben fehlen);
-- der Geheimweg erst mit dem geheimen Ausgang.
function Progress.isPathOpen(snapshot: Snapshot, levelId: string): boolean
	local reason = Progress.lockReason(snapshot, levelId)
	if reason == nil or reason == "Shards" then
		return true
	end
	-- Liegt dieses Level auf dem Weg zu einem, das der Spieler schon gespielt hat
	-- (mit Freunden weiter vorn eingestiegen)? Dann bleibt der Weg begehbar, damit er
	-- allein wieder dorthin laufen kann – das Level selbst bleibt gesperrt.
	for _, node in WorldMap.Nodes do
		if node.Id ~= levelId and played(snapshot, node.Id) then
			local from = node.From
			while from do
				if from == levelId then
					return true
				end
				local previous = WorldMap.ById[from]
				from = previous and previous.From
			end
		end
	end
	return false
end

function Progress.isCompleted(snapshot: Snapshot, levelId: string): boolean
	local progress = snapshot.Levels[levelId]
	return progress ~= nil and progress.Completed == true
end

-- Weltfortschritt 0..100: pro Level zählen Abschluss, jede Scherbe und die Botschaft
function Progress.worldPercent(snapshot: Snapshot, world: number): number
	local have, total = 0, 0
	for _, def in Levels.List do
		if def.World == world then
			local progress = snapshot.Levels[def.Id]
			total += 1 + def.Shards + (if def.HasMessage then 1 else 0)
			if progress then
				have += if progress.Completed then 1 else 0
				have += math.min(def.Shards, count(progress.Shards))
				have += if def.HasMessage and progress.Message then 1 else 0
			end
		end
	end
	return if total > 0 then math.floor(have / total * 100 + 0.5) else 0
end

-- Alle Scherben und Botschaften der Welt gefunden und alles geschafft?
function Progress.isWorldComplete(snapshot: Snapshot, world: number): boolean
	return Progress.worldPercent(snapshot, world) >= 100
end

-- Level, die gerade frei sind (für den Vergleich vorher/nachher)
function Progress.unlockedSet(snapshot: Snapshot): { [string]: boolean }
	local set = {}
	for _, def in Levels.List do
		if Progress.isUnlocked(snapshot, def.Id) then
			set[def.Id] = true
		end
	end
	return set
end

return table.freeze(Progress)
