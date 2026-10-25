--!strict
-- Abzeichen über dem Kopf (rein rechnerisch, ohne Roblox-Dienste). Gewählt wird es im
-- Spielstand unter Arena.Selected.Badge – derselbe Platz wie die Saison-Abzeichen:
--
--   ""                gar kein Abzeichen
--   "Rank"            der aktuelle Arena-Rang (Standard; so sah es vor den Erfolgs-Abzeichen aus)
--   "<Kosmetik-Id>"   ein Saison-Abzeichen (Config.Seasons, Kind = "Badge"), freigeschaltet
--   "A:<Erfolgs-Id>"  ein erreichter Erfolg (Config.Achievements, Live.Achievements.Done)
--
-- Für alle sichtbar wird es als Spieler-Attribut SF_Badge (Cosmetics.publish), in knapper Form:
--   "R:<Rang>:<Stufe>"   Arena-Rang      "S:<Rang>:<Saison>"   Saison-Abzeichen
--   "A:<Erfolgs-Id>"     Erfolg          nil                   nichts zu zeigen
-- Die Clients machen daraus das Abzeichen im Namensschild (NameplateController).

local Achievements = require(script.Parent.Parent.Config.Achievements)
local Seasons = require(script.Parent.Parent.Config.Seasons)

export type Shown = {
	Kind: "Rank" | "Season" | "Achievement",
	Rank: string?, -- Rang (Arena-Rang, Saison-Abzeichen)
	Number: number?, -- Stufe des Rangs bzw. Saisonnummer
	Id: string?, -- Erfolgs-Id
}

local PREFIX = "A:"

local BadgeCore = {}

BadgeCore.None = ""
BadgeCore.Rank = "Rank"
BadgeCore.Attribute = "SF_Badge"

-- Wert im Spielstand für einen Erfolg
function BadgeCore.achievementValue(id: string): string
	return PREFIX .. id
end

-- Erfolgs-Id hinter einem Wert ("A:<Id>"), nil: kein (bekannter) Erfolg
function BadgeCore.achievementOf(value: string): string?
	if string.sub(value, 1, #PREFIX) ~= PREFIX then
		return nil
	end
	local id = string.sub(value, #PREFIX + 1)
	return if Achievements.ById[id] then id else nil
end

-- Darf der Spieler dieses Abzeichen tragen? unlocked = Arena.Unlocked, done =
-- Live.Achievements.Done (nil: unbekannt – dann kein Erfolg)
function BadgeCore.valid(value: string, unlocked: { [string]: boolean }, done: { [string]: number }?): boolean
	if value == BadgeCore.None or value == BadgeCore.Rank then
		return true
	end
	local achievement = BadgeCore.achievementOf(value)
	if achievement then
		return done ~= nil and done[achievement] ~= nil
	end
	local cosmetic = Seasons.CosmeticById[value]
	return cosmetic ~= nil and cosmetic.Kind == "Badge" and unlocked[value] == true
end

-- Attribut-Wert für die Clients (nil: nichts zu zeigen). standing = bester Arena-Rang
-- (ArenaCore.bestStanding), nil: noch keiner.
function BadgeCore.attribute(
	value: string,
	standing: { Rank: string, Division: number }?,
	done: { [string]: number }?
): string?
	if value == BadgeCore.Rank then
		return if standing then `R:{standing.Rank}:{standing.Division}` else nil
	end
	local achievement = BadgeCore.achievementOf(value)
	if achievement then
		return if done and done[achievement] ~= nil then PREFIX .. achievement else nil
	end
	local cosmetic = Seasons.CosmeticById[value]
	if cosmetic and cosmetic.Kind == "Badge" and cosmetic.Rank then
		return `S:{cosmetic.Rank}:{cosmetic.Season or 0}`
	end
	return nil
end

-- Attribut lesen (alles Unbekannte: nil)
function BadgeCore.parse(attribute: unknown): Shown?
	if type(attribute) ~= "string" then
		return nil
	end
	local kind, rest = string.match(attribute, "^(%u):(.+)$")
	if kind == "A" and rest and Achievements.ById[rest] then
		return { Kind = "Achievement", Id = rest }
	end
	local rank, number = string.match(rest or "", "^(%w+):(%d+)$")
	if not rank then
		return nil
	end
	if kind == "R" then
		return { Kind = "Rank", Rank = rank, Number = tonumber(number) }
	elseif kind == "S" then
		return { Kind = "Season", Rank = rank, Number = tonumber(number) }
	end
	return nil
end

-- Gruppe eines Erfolgs (für Farbe und Ersatz-Icon)
function BadgeCore.groupOf(id: string): { Id: string, Icon: string, Accent: string }?
	local def = Achievements.ById[id]
	if not def then
		return nil
	end
	for _, group in Achievements.Groups do
		if group.Id == def.Group then
			return group
		end
	end
	return nil
end

return table.freeze(BadgeCore)
