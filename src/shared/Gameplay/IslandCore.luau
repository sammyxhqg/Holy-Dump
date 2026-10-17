--!strict
-- Regeln der Himmelsinsel – ohne Roblox-Dienste, damit Server und Client dasselbe rechnen
-- und sich alles für sich prüfen lässt: Ertrag der ausgestellten Sternwesen (auch offline),
-- Sockel, Deko platzieren, Upgrades. Die Zeit reicht immer der Server herein (Unix-Sekunden).
--
-- Arbeitet auf dem Teil des Spielstands mit Sammlung und Insel ("Owner").

local Config = require(script.Parent.Parent.Config.Island)
local Creatures = require(script.Parent.Parent.Config.Creatures)
local Deco = require(script.Parent.Parent.Config.IslandDeco)
local Shop = require(script.Parent.Parent.Config.Shop)

export type Placed = {
	K: string, -- Deko-Id
	X: number,
	Z: number,
	R: number, -- Drehung in Grad
}

export type Island = {
	Level: number,
	Deco: { [string]: Placed }, -- laufende Nummer (als Text) -> Objekt
	NextId: number,
	Pedestals: { [string]: string }, -- Sockel-Nummer (als Text) -> Sternwesen-Id
	Since: number, -- seit wann der aktuelle Ertrag läuft (Unix-Zeit des Servers)
	Stored: number, -- schon angesammelter, noch nicht abgeholter Sternenstaub
	Likes: number, -- erhaltene Likes (Stand beim letzten Laden)
	Liked: { Day: number, Ids: { [string]: boolean } }, -- heute selbst vergebene Likes
}

export type Owner = {
	Stardust: number,
	Creatures: { [string]: { Kind: string, Level: number, Nova: boolean? } },
	Equipped: { string },
	Island: Island,
	-- Phase 8 (fehlt auf dem Client): freigeschaltete besondere Deko und Game Passes
	Live: { Deco: { [string]: boolean }, Shop: { Passes: { [string]: boolean } } }?,
}

-- Was Besucher sehen dürfen (und was beim Aufbau der Insel gebraucht wird)
export type Public = {
	Level: number,
	Deco: { [string]: Placed },
	Pedestals: { [string]: { Kind: string, Level: number, Nova: boolean } },
	Likes: number,
}

local IslandCore = {}

function IslandCore.fresh(now: number): Island
	return {
		Level = 1,
		Deco = {},
		NextId = 1,
		Pedestals = {},
		Since = now,
		Stored = 0,
		Likes = 0,
		Liked = { Day = 0, Ids = {} },
	}
end

function IslandCore.levelDef(island: Island): Config.LevelDef
	return Config.Levels[math.clamp(island.Level, 1, Config.MaxLevel)]
end

---------------------------------------------------------------------------
-- Ertrag
---------------------------------------------------------------------------

-- Sternenstaub pro Stunde eines einzelnen Sternwesens
function IslandCore.rateOf(creature: { Kind: string, Level: number, Nova: boolean? }): number
	local def = Creatures.ById[creature.Kind]
	local base = def and Config.Production[def.Rarity] or 0
	local rate = base * (1 + (creature.Level - 1) * Config.LevelBonus)
	return if creature.Nova then rate * Config.NovaFactor else rate
end

-- Sternenstaub pro Stunde aller ausgestellten Sternwesen
function IslandCore.rate(owner: Owner): number
	local total = 0
	for _, uuid in owner.Island.Pedestals do
		local creature = owner.Creatures[uuid]
		if creature then
			total += IslandCore.rateOf(creature)
		end
	end
	return total
end

function IslandCore.capacity(owner: Owner): number
	return IslandCore.rate(owner) * Config.StorageHours
end

-- Was gerade zum Abholen bereitliegt (gedeckelt). Eine zurückgestellte Uhr bringt nichts:
-- negative Zeitspannen zählen als null.
function IslandCore.pending(owner: Owner, now: number): number
	local island = owner.Island
	local hours = math.max(0, now - island.Since) / 3600
	local total = island.Stored + IslandCore.rate(owner) * hours
	-- der Speicher fasst StorageHours des aktuellen Ertrags; was schon lag, verfällt nicht
	return math.min(total, math.max(IslandCore.capacity(owner), island.Stored))
end

-- Bisherigen Ertrag festschreiben – vor jeder Änderung an den Sockeln, damit ein neues
-- Sternwesen nicht rückwirkend für die vergangene Zeit zählt
function IslandCore.bank(owner: Owner, now: number)
	owner.Island.Stored = IslandCore.pending(owner, now)
	owner.Island.Since = now
end

-- Einsammeln: liefert den ganzen Sternenstaub, der Rest hinter dem Komma bleibt liegen
function IslandCore.collect(owner: Owner, now: number): number
	IslandCore.bank(owner, now)
	local amount = math.floor(owner.Island.Stored)
	if amount < Config.CollectMin then
		return 0
	end
	owner.Island.Stored -= amount
	owner.Stardust += amount
	return amount
end

---------------------------------------------------------------------------
-- Sockel
---------------------------------------------------------------------------

-- Auf welchem Sockel steht dieses Sternwesen? (nil = auf keinem)
function IslandCore.pedestalOf(island: Island, uuid: string): string?
	for slot, displayed in island.Pedestals do
		if displayed == uuid then
			return slot
		end
	end
	return nil
end

-- Sternwesen auf einen Sockel stellen (uuid = nil räumt ihn). Ein ausgerüstetes Wesen
-- begleitet den Spieler und kann nicht gleichzeitig auf der Insel stehen.
function IslandCore.setPedestal(owner: Owner, slot: number, uuid: string?, now: number): (boolean, string?)
	local island = owner.Island
	if slot ~= math.floor(slot) or slot < 1 or slot > IslandCore.levelDef(island).Pedestals then
		return false, "Slot"
	end
	if uuid ~= nil then
		if not owner.Creatures[uuid] then
			return false, "Missing"
		elseif table.find(owner.Equipped, uuid) then
			return false, "Equipped"
		end
	end
	IslandCore.bank(owner, now)
	if uuid ~= nil then
		-- stand es schon woanders, zieht es um
		local old = IslandCore.pedestalOf(island, uuid)
		if old then
			island.Pedestals[old] = nil
		end
	end
	island.Pedestals[tostring(slot)] = uuid
	return true, nil
end

-- Sockel räumen, deren Sternwesen es nicht mehr gibt (z. B. nach einem Zurücksetzen)
function IslandCore.cleanPedestals(owner: Owner, now: number): boolean
	local changed = false
	for slot, uuid in owner.Island.Pedestals do
		if not owner.Creatures[uuid] or table.find(owner.Equipped, uuid) then
			if not changed then
				IslandCore.bank(owner, now)
				changed = true
			end
			owner.Island.Pedestals[slot] = nil
		end
	end
	return changed
end

-- Punkt auf der Insel aus Winkel (Grad, 0 = zum Ankunftsplatz) und Abstand: (x, z)
function IslandCore.polar(angleDeg: number, distance: number): (number, number)
	local angle = math.rad(angleDeg)
	return math.sin(angle) * distance, math.cos(angle) * distance
end

-- Platz eines Sockels auf der Insel (x, z)
function IslandCore.pedestalPosition(slot: number): (number, number)
	local spot = Config.Pedestals[slot]
	return IslandCore.polar(spot.Angle, spot.Distance)
end

-- Bereiche, die es auf dieser Insel-Stufe gibt (Name -> Eintrag aus Config.Island.Areas)
function IslandCore.areas(
	level: number
): { [string]: { Model: string, Angle: number, Distance: number, Radius: number } }
	local list = {}
	for index = 1, math.clamp(level, 1, Config.MaxLevel) do
		local area = Config.Levels[index].Area
		if area and Config.Areas[area] then
			list[area] = Config.Areas[area]
		end
	end
	return list
end

---------------------------------------------------------------------------
-- Deko
---------------------------------------------------------------------------

local function snap(value: number, step: number): number
	return math.floor(value / step + 0.5) * step
end

function IslandCore.decoCount(island: Island): number
	local n = 0
	for _ in island.Deco do
		n += 1
	end
	return n
end

-- So viele Deko-Objekte passen auf die Insel: Grenze der Stufe plus Game Pass "IslandPlus".
-- Der Pass wird gerechnet, nicht gespeichert – fällt er weg, bleibt alles stehen, es passt
-- nur nichts Neues mehr dazu.
function IslandCore.decoLimit(owner: Owner): number
	local limit = IslandCore.levelDef(owner.Island).DecoLimit
	local live = owner.Live
	if live then
		for key, def in Shop.Passes do
			if live.Shop.Passes[key] == true then
				limit += def.Deco or 0
			end
		end
	end
	return limit
end

-- Besondere Deko (Sternenpass, Shop, Events) muss erst freigeschaltet sein
function IslandCore.decoUnlocked(owner: Owner, kind: string): boolean
	local def = Deco.ById[kind]
	if not def or not def.Exclusive then
		return def ~= nil
	end
	local live = owner.Live
	return live ~= nil and live.Deco[kind] == true
end

-- Position und Drehung auf das Raster bringen
function IslandCore.snapPlacement(x: number, z: number, rotation: number): (number, number, number)
	return snap(x, Config.Grid), snap(z, Config.Grid), snap(rotation, Config.RotationStep) % 360
end

-- Darf dieses Objekt hier stehen? ignore = Nummer des Objekts, das gerade verschoben wird.
function IslandCore.canPlace(
	island: Island,
	kind: string,
	x: number,
	z: number,
	ignore: string?
): (boolean, string?)
	local def = Deco.ById[kind]
	if not def then
		return false, "Unknown"
	end
	if x ~= x or z ~= z then
		return false, "Bounds"
	end
	local level = IslandCore.levelDef(island)
	if math.sqrt(x * x + z * z) + def.Radius > level.Radius - Config.Margin then
		return false, "Bounds"
	end
	-- Sternenbaum, Ankunftsplatz und Sockel bleiben frei (flache Objekte dürfen bis an die Sockel)
	if math.sqrt(x * x + z * z) < Config.CenterClear + def.Radius then
		return false, "Blocked"
	end
	local dz = z - Config.SpawnDistance
	if not def.Flat and math.sqrt(x * x + dz * dz) < Config.SpawnClear + def.Radius then
		return false, "Blocked"
	end
	for slot = 1, level.Pedestals do
		local px, pz = IslandCore.pedestalPosition(slot)
		local limit = if def.Flat then Config.PedestalClear * 0.5 else Config.PedestalClear + def.Radius
		if math.sqrt((x - px) ^ 2 + (z - pz) ^ 2) < limit then
			return false, "Blocked"
		end
	end
	-- Sternenstaub-Glas und die festen Bereiche der höheren Stufen
	local jx, jz = IslandCore.polar(Config.Jar.Angle, Config.Jar.Distance)
	if math.sqrt((x - jx) ^ 2 + (z - jz) ^ 2) < Config.Jar.Clear + def.Radius then
		return false, "Blocked"
	end
	for _, area in IslandCore.areas(island.Level) do
		local ax, az = IslandCore.polar(area.Angle, area.Distance)
		if math.sqrt((x - ax) ^ 2 + (z - az) ^ 2) < area.Radius + def.Radius then
			return false, "Blocked"
		end
	end
	if not def.Flat then
		for id, other in island.Deco do
			local otherDef = Deco.ById[other.K]
			if id ~= ignore and otherDef and not otherDef.Flat then
				local limit = (def.Radius + otherDef.Radius) * Config.Overlap
				if math.sqrt((x - other.X) ^ 2 + (z - other.Z) ^ 2) < limit then
					return false, "Overlap"
				end
			end
		end
	end
	return true, nil
end

-- Kaufen und aufstellen. Liefert die Nummer des neuen Objekts.
function IslandCore.place(
	owner: Owner,
	kind: string,
	x: number,
	z: number,
	rotation: number
): (string?, string?)
	local island = owner.Island
	local def = Deco.ById[kind]
	if not def then
		return nil, "Unknown"
	end
	if not IslandCore.decoUnlocked(owner, kind) then
		return nil, "Exclusive"
	end
	if (def.Level or 1) > island.Level then
		return nil, "Level"
	end
	if IslandCore.decoCount(island) >= IslandCore.decoLimit(owner) then
		return nil, "Limit"
	end
	if owner.Stardust < def.Price then
		return nil, "Stardust"
	end
	local sx, sz, sr = IslandCore.snapPlacement(x, z, rotation)
	local ok, reason = IslandCore.canPlace(island, kind, sx, sz, nil)
	if not ok then
		return nil, reason
	end
	owner.Stardust -= def.Price
	local id = tostring(island.NextId)
	island.NextId += 1
	island.Deco[id] = { K = kind, X = sx, Z = sz, R = sr }
	return id, nil
end

function IslandCore.move(owner: Owner, id: string, x: number, z: number, rotation: number): (boolean, string?)
	local placed = owner.Island.Deco[id]
	if not placed then
		return false, "Missing"
	end
	local sx, sz, sr = IslandCore.snapPlacement(x, z, rotation)
	local ok, reason = IslandCore.canPlace(owner.Island, placed.K, sx, sz, id)
	if not ok then
		return false, reason
	end
	placed.X, placed.Z, placed.R = sx, sz, sr
	return true, nil
end

-- Entfernen: einen Teil des Preises gibt es zurück. Liefert die Erstattung.
function IslandCore.remove(owner: Owner, id: string): number?
	local placed = owner.Island.Deco[id]
	if not placed then
		return nil
	end
	owner.Island.Deco[id] = nil
	local def = Deco.ById[placed.K]
	local refund = if def then math.floor(def.Price * Config.Refund) else 0
	owner.Stardust += refund
	return refund
end

---------------------------------------------------------------------------
-- Upgrades
---------------------------------------------------------------------------

-- Preis der nächsten Stufe (nil = schon ganz ausgebaut)
function IslandCore.upgradeCost(island: Island): number?
	local nextLevel = Config.Levels[island.Level + 1]
	return nextLevel and nextLevel.Cost
end

function IslandCore.upgrade(owner: Owner): (boolean, string?)
	local cost = IslandCore.upgradeCost(owner.Island)
	if not cost then
		return false, "Max"
	elseif owner.Stardust < cost then
		return false, "Stardust"
	end
	owner.Stardust -= cost
	owner.Island.Level += 1
	return true, nil
end

---------------------------------------------------------------------------
-- Besuche, Likes, Plätze
---------------------------------------------------------------------------

-- Die Insel so, wie Besucher sie sehen (keine Ids, kein Kontostand)
function IslandCore.public(owner: Owner): Public
	local island = owner.Island
	local pedestals = {}
	for slot, uuid in island.Pedestals do
		local creature = owner.Creatures[uuid]
		local number = tonumber(slot)
		if creature and number and number <= IslandCore.levelDef(island).Pedestals then
			pedestals[slot] = { Kind = creature.Kind, Level = creature.Level, Nova = creature.Nova == true }
		end
	end
	return { Level = island.Level, Deco = island.Deco, Pedestals = pedestals, Likes = island.Likes }
end

-- Darf dieser Spieler diese Insel heute (noch) liken? day = Tag der Serverzeit.
function IslandCore.canLike(island: Island, ownerId: number, selfId: number, day: number): (boolean, string?)
	if ownerId == selfId then
		return false, "Self"
	end
	if day > island.Liked.Day then -- (nur vorwärts: Uhren der Server gehen leicht verschieden)
		return true, nil
	end
	if island.Liked.Ids[tostring(ownerId)] then
		return false, "Already"
	end
	local n = 0
	for _ in island.Liked.Ids do
		n += 1
	end
	if n >= Config.LikeLimit then
		return false, "Limit"
	end
	return true, nil
end

-- Like vermerken (im Spielstand dessen, der ihn vergibt)
function IslandCore.markLiked(island: Island, ownerId: number, day: number)
	if day > island.Liked.Day then
		island.Liked = { Day = day, Ids = {} }
	end
	island.Liked.Ids[tostring(ownerId)] = true
end

-- Mittelpunkt des Insel-Platzes mit dieser Nummer (1, 2, 3 ...) im Lobby-Place: (x, y, z)
function IslandCore.plotPosition(index: number): (number, number, number)
	local ring = Config.Ring
	local remaining = index
	local distance = ring.Distance
	while true do
		local perRing = math.max(6, math.floor(2 * math.pi * distance / ring.Spacing))
		if remaining <= perRing then
			local angle = 2 * math.pi * (remaining - 1) / perRing
			return math.sin(angle) * distance, ring.Height, math.cos(angle) * distance
		end
		remaining -= perRing
		distance += ring.Step
	end
end

return IslandCore
