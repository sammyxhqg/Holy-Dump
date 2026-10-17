--!strict
-- Wertet Config.Unlocks aus: welche Funktionen der Sternwarte sieht dieser Spieler schon?
-- Rein rechnend und gleich für Server (prüft, bevor er "vorgestellt" im Spielstand vermerkt)
-- und Client (blendet HUD-Knöpfe und Bereiche ein oder zeigt "Kommt nach Level 1-3").
--
-- Gerechnet wird auf einer schlanken Sicht (Context): der Server baut sie aus dem Spielstand
-- (fromData), der Client aus dem, was er ohnehin kennt (Fortschritt, Sammlung, Einstieg).
-- Einmal Vorgestelltes (Seen) bleibt offen – auch wenn die Bedingung später nicht mehr gilt,
-- etwa weil Sternwesen verschmolzen oder getauscht wurden.

local Levels = require(script.Parent.Parent.Config.Levels)
local Unlocks = require(script.Parent.Parent.Config.Unlocks)

export type Context = {
	Veteran: boolean, -- hat schon vor Phase 8 gespielt: alles offen, keine Karten
	Tour: number, -- laufender Schritt der Runde mit Pip (0 = nicht begonnen, -1 = vorbei)
	Seen: { [string]: boolean }, -- Funktion -> schon vorgestellt
	Creatures: number, -- besessene oder entdeckte Sternwesen (der größere Wert)
	Reached: number, -- Rang des weitesten geschafften Story-Levels (0 = keins)
}

-- Was einer Funktion noch fehlt (für den Hinweis am gesperrten Knopf oder Bereich)
export type Missing = "Level" | "Creatures" | "Tour"

local UnlockCore = {}

-- Rang eines Story-Levels: Welt und Reihenfolge in einer Zahl. Geheim- und Zusatzlevel
-- zählen nicht (ihre Reihenfolge sagt nichts darüber, wie weit jemand ist), ebenso wenig die
-- Level der Event-Welten (Laternental): sie sind ein Ausflug neben der Geschichte.
local function rank(levelId: string): number
	local def = Levels.ById[levelId]
	if not def or (def.Kind ~= "Level" and def.Kind ~= "Boss") or Levels.isEventWorld(def.World) then
		return 0
	end
	return def.World * 100 + def.Order
end

-- Rang des weitesten geschafften Levels (levels = Level-Id -> { Completed })
function UnlockCore.reached(levels: { [string]: any }): number
	local best = 0
	for levelId, progress in levels do
		if type(progress) == "table" and progress.Completed == true then
			best = math.max(best, rank(levelId))
		end
	end
	return best
end

local function count(map: any): number
	local n = 0
	if type(map) == "table" then
		for _, value in map do
			if value then
				n += 1
			end
		end
	end
	return n
end

-- Sicht aus dem Spielstand (Server)
function UnlockCore.fromData(data: any): Context
	local onboarding = data.Live.Onboarding
	return {
		Veteran = onboarding.Funnel.Veteran == true,
		Tour = onboarding.Tour,
		Seen = onboarding.Unlocked,
		Creatures = math.max(count(data.Creatures), count(data.Catalog.Seen)),
		Reached = UnlockCore.reached(data.Levels),
	}
end

-- Ist der Spieler schon so weit, dass keine Level-Bedingung mehr offen ist? Dann braucht er
-- weder Runde noch Karten (z. B. wer viele Level mit Freunden gespielt hat, bevor er die
-- Sternwarte zum ersten Mal betritt).
function UnlockCore.advanced(ctx: Context): boolean
	for _, def in Unlocks.List do
		if def.Needs.Level and ctx.Reached < rank(def.Needs.Level) then
			return false
		end
	end
	return true
end

-- Was fehlt noch? nil = alle Bedingungen erfüllt
function UnlockCore.missing(def: Unlocks.UnlockDef, ctx: Context): Missing?
	local needs = def.Needs
	local tourOver = ctx.Tour < 0
	if needs.TourDone and not tourOver then
		return "Tour"
	end
	if needs.TourStep and not tourOver and ctx.Tour < needs.TourStep then
		return "Tour"
	end
	if needs.Level and ctx.Reached < rank(needs.Level) then
		return "Level"
	end
	if needs.Creatures and ctx.Creatures < needs.Creatures then
		return "Creatures"
	end
	return nil
end

-- Ist diese Funktion (Config.Unlocks-Id) für den Spieler da? Unbekanntes ist immer da.
function UnlockCore.isOpen(id: string, ctx: Context): boolean
	local def = Unlocks.ById[id]
	if not def or ctx.Veteran or ctx.Seen[id] == true then
		return true
	end
	return UnlockCore.missing(def, ctx) == nil
end

-- HUD-Knopf (Config.HudMenus-Id) bzw. Bereich (Config.LobbyAreas-Id)
function UnlockCore.hudOpen(menuId: string, ctx: Context): boolean
	local def = Unlocks.ByHud[menuId]
	return def == nil or UnlockCore.isOpen(def.Id, ctx)
end

function UnlockCore.areaOpen(areaId: string, ctx: Context): boolean
	local def = Unlocks.ByArea[areaId]
	return def == nil or UnlockCore.isOpen(def.Id, ctx)
end

-- Alle Funktionen auf einmal: Id -> offen
function UnlockCore.openSet(ctx: Context): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, def in Unlocks.List do
		set[def.Id] = UnlockCore.isOpen(def.Id, ctx)
	end
	return set
end

-- Gerade aufgegangen, aber noch nicht vorgestellt (in der Reihenfolge der Karten)
function UnlockCore.fresh(ctx: Context): { Unlocks.UnlockDef }
	local list: { Unlocks.UnlockDef } = {}
	if ctx.Veteran then
		return list
	end
	for _, def in Unlocks.List do
		if not ctx.Seen[def.Id] and UnlockCore.missing(def, ctx) == nil then
			table.insert(list, def)
		end
	end
	return list
end

-- Hinweis an einer gesperrten Funktion: Locale-Schlüssel und der Wert für {name}
-- ("Kommt nach Level {name}" + "1-3"). nil = nichts gesperrt.
function UnlockCore.hint(id: string, ctx: Context): (string?, string?)
	local def = Unlocks.ById[id]
	if not def or UnlockCore.isOpen(id, ctx) then
		return nil, nil
	end
	local missing = UnlockCore.missing(def, ctx)
	if missing == "Level" then
		return "unlock.hint.level", def.Needs.Level
	elseif missing == "Creatures" then
		return "unlock.hint.creatures", tostring(def.Needs.Creatures)
	end
	return "unlock.hint.tour", nil
end

return table.freeze(UnlockCore)
