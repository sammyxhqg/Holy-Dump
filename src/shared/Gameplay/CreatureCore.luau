--!strict
-- Regeln rund um das Sternwesen-Inventar – ohne Roblox-Dienste, damit sie sich für sich
-- prüfen lassen und Server wie Client dasselbe rechnen. Arbeitet auf dem Teil des
-- Spielstands, der die Sammlung trägt ("Collection").
--
-- Jedes Sternwesen ist ein eigener Eintrag mit eindeutiger Id (UUID, Schlüssel in
-- Creatures) und Herkunft. Es gibt keine Stapel: zwei gleiche Wesen sind zwei Einträge.
-- Nichts hier erzeugt Ids oder Zufall – beides reicht der Server herein.

local Config = require(script.Parent.Parent.Config.Creatures)
local Shop = require(script.Parent.Parent.Config.Shop)
local Trading = require(script.Parent.Parent.Config.Trading)

export type Origin = "Capsule" | "Level" | "Trade" | "Forge" | "Reward" | "Dev" | "Rift"

export type Creature = {
	Kind: string, -- Id in Config.Creatures
	Level: number, -- 1 .. MaxLevel (Sternschmiede)
	Nova: boolean?, -- Supernova-Variante
	Locked: boolean?, -- gesperrt: nicht tauschbar, nicht verschmelzbar
	Origin: Origin,
	From: string?, -- Kapsel-Id, Level-Id oder UserId des Tauschpartners
	At: number, -- Unix-Zeit, zu der es in diesen Besitz kam
	-- stammt aus einer für Robux gekauften Kapsel (bleibt beim Tauschen und Verschmelzen
	-- erhalten): wo Roblox den Handel mit bezahlten Gegenständen verbietet, wird es nicht getauscht
	Paid: boolean?,
}

export type Collection = {
	Creatures: { [string]: Creature },
	Equipped: { string }, -- drei Plätze (vier mit dem Game Pass "Slot4"), "" = leer
	InventorySlots: number, -- Grundgröße; Game Passes kommen obendrauf (CreatureCore.slots)
	-- Auf dem Client (Sammlung aus dem CreatureState): die Zahl der Plätze, wie der Server
	-- sie gemeldet hat. Auf dem Server fehlt das Feld – dort wird aus Live gerechnet.
	MaxEquipped: number?,
	-- Spielstand-Teil mit den Game Passes (Live.Shop.Passes); fehlt auf dem Client
	Live: { Shop: { Passes: { [string]: boolean } } }?,
	Catalog: {
		Seen: { [string]: boolean }, -- Kind -> schon einmal besessen
		Nova: { [string]: boolean }, -- Kind -> als Supernova besessen
		Claimed: { [string]: boolean }, -- Meilenstein-Id -> Belohnung abgeholt
	},
	-- Himmelsinsel (Phase 6): Sockel-Nummer -> ausgestelltes Sternwesen
	Island: { Pedestals: { [string]: string } }?,
}

local CreatureCore = {}

function CreatureCore.count(data: Collection): number
	local n = 0
	for _ in data.Creatures do
		n += 1
	end
	return n
end

-- Summe eines Vorteils über alle Game Passes, die der Spieler besitzt (Config.Shop.Passes)
local function passBonus(data: Collection, field: "Equip" | "Slots"): number
	local live = data.Live
	if not live then
		return 0
	end
	local total = 0
	for key, def in Shop.Passes do
		if live.Shop.Passes[key] == true then
			total += (def :: any)[field] or 0
		end
	end
	return total
end

-- Plätze im Inventar: gespeicherte Grundgröße plus Game Pass. Der Pass wird gerechnet, nicht
-- gespeichert – fällt er weg, bleibt alles da, es passt nur nichts Neues mehr hinein.
function CreatureCore.slots(data: Collection): number
	return data.InventorySlots + passBonus(data, "Slots")
end

-- Plätze für ausgerüstete Sternwesen (drei, mit Game Pass vier). Fällt der Pass weg, bleibt
-- der Eintrag auf Platz vier stehen, zählt aber nicht mehr mit (und lässt sich ablegen).
function CreatureCore.maxEquipped(data: Collection): number
	return data.MaxEquipped or (Config.MaxEquipped + passBonus(data, "Equip"))
end

function CreatureCore.hasSpace(data: Collection, extra: number?): boolean
	return CreatureCore.count(data) + (extra or 1) <= CreatureCore.slots(data)
end

function CreatureCore.isEquipped(data: Collection, uuid: string): boolean
	return table.find(data.Equipped, uuid) ~= nil
end

-- Steht dieses Sternwesen auf einem Sockel der Himmelsinsel?
function CreatureCore.isDisplayed(data: Collection, uuid: string): boolean
	local island = data.Island
	if island then
		for _, displayed in island.Pedestals do
			if displayed == uuid then
				return true
			end
		end
	end
	return false
end

-- Neues Sternwesen in die Sammlung legen (der Server prüft vorher den Platz)
function CreatureCore.grant(
	data: Collection,
	uuid: string,
	kind: string,
	origin: Origin,
	from: string?,
	now: number,
	nova: boolean?,
	level: number?
): Creature
	assert(Config.ById[kind], `unbekanntes Sternwesen: {kind}`)
	assert(data.Creatures[uuid] == nil, `Sternwesen-Id schon vergeben: {uuid}`)
	local creature: Creature = {
		Kind = kind,
		Level = math.clamp(level or 1, 1, Config.MaxLevel),
		Nova = if nova then true else nil,
		Origin = origin,
		From = from,
		At = now,
	}
	data.Creatures[uuid] = creature
	data.Catalog.Seen[kind] = true
	if nova then
		data.Catalog.Nova[kind] = true
	end
	return creature
end

-- Sternwesen aus der Sammlung nehmen (auch von seinem Ausrüstplatz)
function CreatureCore.take(data: Collection, uuid: string): Creature?
	local creature = data.Creatures[uuid]
	if not creature then
		return nil
	end
	data.Creatures[uuid] = nil
	for slot, equipped in data.Equipped do
		if equipped == uuid then
			data.Equipped[slot] = ""
		end
	end
	if data.Island then
		for slot, displayed in data.Island.Pedestals do
			if displayed == uuid then
				data.Island.Pedestals[slot] = nil
			end
		end
	end
	return creature
end

-- Ausrüsten: auf den gewünschten Platz (oder den ersten freien). Liegt dort schon eins,
-- wird es ersetzt; ist das Wesen schon auf einem anderen Platz, wechselt es.
function CreatureCore.equip(data: Collection, uuid: string, slot: number?): (boolean, string?)
	if not data.Creatures[uuid] then
		return false, "Missing"
	end
	if CreatureCore.isDisplayed(data, uuid) then
		return false, "Displayed"
	end
	local max = CreatureCore.maxEquipped(data)
	local target = slot
	if not target then
		for index = 1, max do
			if (data.Equipped[index] or "") == "" then
				target = index
				break
			end
		end
	end
	if not target then
		return false, "Full"
	end
	if target ~= math.floor(target) or target < 1 or target > max then
		return false, "Slot"
	end
	-- (auch Plätze jenseits von max durchsehen: dort kann nach einem weggefallenen Pass noch
	-- etwas stehen)
	for index = 1, math.max(max, #data.Equipped) do
		if data.Equipped[index] == uuid or data.Equipped[index] == nil then
			data.Equipped[index] = ""
		end
	end
	data.Equipped[target] = uuid
	return true, nil
end

function CreatureCore.unequip(data: Collection, uuid: string): boolean
	local found = false
	for index = 1, #data.Equipped do
		if data.Equipped[index] == uuid then
			data.Equipped[index] = ""
			found = true
		end
	end
	return found
end

function CreatureCore.setLocked(data: Collection, uuid: string, locked: boolean): boolean
	local creature = data.Creatures[uuid]
	if not creature then
		return false
	end
	creature.Locked = if locked then true else nil
	return true
end

-- Darf dieses Sternwesen den Besitz verlassen (Tausch, Schmiede)?
function CreatureCore.canGive(data: Collection, uuid: string): (boolean, string?)
	local creature = data.Creatures[uuid]
	if not creature then
		return false, "Missing"
	elseif creature.Locked then
		return false, "Locked"
	elseif CreatureCore.isDisplayed(data, uuid) then
		-- steht auf der Himmelsinsel: erst vom Sockel nehmen
		return false, "Displayed"
	end
	return true, nil
end

-- Stärke einer Fähigkeit dieses Sternwesens (Stufe und Supernova eingerechnet)
function CreatureCore.power(creature: Creature, base: number): number
	local scale = 1 + (creature.Level - 1) * Config.LevelBonus
	if creature.Nova then
		scale += Config.NovaBonus
	end
	return base * scale
end

-- Summe aller Boni der ausgerüsteten Sternwesen, gedeckelt (Config.Caps)
function CreatureCore.bonuses(data: Collection): { [string]: number }
	local totals: { [string]: number } = {}
	for index = 1, CreatureCore.maxEquipped(data) do
		local creature = data.Creatures[data.Equipped[index] or ""]
		local def = creature and Config.ById[creature.Kind]
		if creature and def then
			for _, ability in def.Abilities do
				totals[ability.Type] = (totals[ability.Type] or 0)
					+ CreatureCore.power(creature, ability.Value)
			end
		end
	end
	for kind, total in totals do
		local cap = Config.Caps[kind]
		if cap then
			totals[kind] = math.min(total, cap)
		end
	end
	return totals
end

-- Was alle sehen dürfen: die ausgerüsteten Wesen als "Kind:Stufe:N;..." (N = Supernova)
function CreatureCore.publicEquipped(data: Collection): string
	local parts = {}
	for index = 1, CreatureCore.maxEquipped(data) do
		local creature = data.Creatures[data.Equipped[index] or ""]
		if creature and Config.ById[creature.Kind] then
			table.insert(parts, `{creature.Kind}:{creature.Level}:{if creature.Nova then "N" else "-"}`)
		end
	end
	return table.concat(parts, ";")
end

-- Gegenstück auf dem Client
function CreatureCore.parseEquipped(text: unknown): { { Kind: string, Level: number, Nova: boolean } }
	local list = {}
	if type(text) == "string" then
		for kind, level, nova in string.gmatch(text, "(%w+):(%d+):([N%-])") do
			if Config.ById[kind] then
				table.insert(list, { Kind = kind, Level = tonumber(level) or 1, Nova = nova == "N" })
			end
		end
	end
	return list
end

-- Tauschwert (nur für die Warnung bei ungleichen Tauschen)
function CreatureCore.value(creature: Creature): number
	local def = Config.ById[creature.Kind]
	local rarity = def and Config.Rarities[def.Rarity]
	local value = (if rarity then rarity.Value else 1) * 3 ^ (creature.Level - 1)
	return if creature.Nova then value * 40 else value
end

---------------------------------------------------------------------------
-- Sternschmiede
---------------------------------------------------------------------------

-- Lassen sich diese Sternwesen verschmelzen? Liefert die Art und die neue Stufe.
function CreatureCore.forgeCheck(data: Collection, uuids: { string }): (boolean, string?, string?, number?)
	if #uuids ~= Trading.Forge.Need then
		return false, "Count", nil, nil
	end
	local seen: { [string]: boolean } = {}
	local kind: string? = nil
	local level: number? = nil
	for _, uuid in uuids do
		if type(uuid) ~= "string" or seen[uuid] then
			return false, "Duplicate", nil, nil
		end
		seen[uuid] = true
		local ok, reason = CreatureCore.canGive(data, uuid)
		if not ok then
			return false, reason, nil, nil
		end
		local creature = data.Creatures[uuid]
		if kind == nil then
			kind, level = creature.Kind, creature.Level
		elseif creature.Kind ~= kind or creature.Level ~= level then
			return false, "Mismatch", nil, nil
		end
	end
	if (level :: number) >= Config.MaxLevel then
		return false, "MaxLevel", nil, nil
	end
	return true, nil, kind, (level :: number) + 1
end

-- Verschmelzen: die Zutaten verschwinden, ein Wesen der nächsten Stufe entsteht. novaRoll
-- ist eine Zufallszahl 0..1 vom Server. War eine Zutat schon Supernova, bleibt sie es.
-- novaChance: abweichende Supernova-Chance (mit einem Riss-Splitter als Zutat).
function CreatureCore.forge(
	data: Collection,
	uuids: { string },
	newUuid: string,
	now: number,
	novaRoll: number,
	novaChance: number?
): (Creature?, string?)
	local ok, reason, kind, level = CreatureCore.forgeCheck(data, uuids)
	if not ok or not kind or not level then
		return nil, reason
	end
	if data.Creatures[newUuid] then
		return nil, "Id"
	end
	local nova = novaRoll < (novaChance or Trading.Forge.NovaChance)
	local equipSlot: number? = nil
	local paid = false
	for _, uuid in uuids do
		local slot = table.find(data.Equipped, uuid)
		equipSlot = equipSlot or slot
		local creature = CreatureCore.take(data, uuid)
		if creature and creature.Nova then
			nova = true
		end
		if creature and creature.Paid then
			paid = true
		end
	end
	local result = CreatureCore.grant(data, newUuid, kind, "Forge", nil, now, nova, level)
	-- steckte ein bezahltes Sternwesen darin, gilt auch das Ergebnis als bezahlt
	if paid then
		result.Paid = true
	end
	-- war eine Zutat ausgerüstet, nimmt das neue Wesen ihren Platz ein
	if equipSlot then
		data.Equipped[equipSlot] = newUuid
	end
	return result, nil
end

---------------------------------------------------------------------------
-- Sternenkatalog
---------------------------------------------------------------------------

function CreatureCore.catalogCount(data: Collection, rarity: string?, nova: boolean?): number
	local n = 0
	for kind in if nova then data.Catalog.Nova else data.Catalog.Seen do
		local def = Config.ById[kind]
		if def and (rarity == nil or def.Rarity == rarity) then
			n += 1
		end
	end
	return n
end

-- Ist dieser Meilenstein erreicht und noch nicht abgeholt?
function CreatureCore.milestoneState(
	data: Collection,
	id: string
): ("Locked" | "Ready" | "Claimed", number, number)
	for _, milestone in Trading.Milestones do
		if milestone.Id == id then
			local have = CreatureCore.catalogCount(data, milestone.Rarity, milestone.Nova)
			if data.Catalog.Claimed[id] then
				return "Claimed", have, milestone.Count
			end
			return if have >= milestone.Count then "Ready" else "Locked", have, milestone.Count
		end
	end
	return "Locked", 0, 0
end

return table.freeze(CreatureCore)
