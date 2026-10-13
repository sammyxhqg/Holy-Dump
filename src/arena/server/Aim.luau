--!strict
-- Zielhilfe für Bots: lohnt sich der Sternenschuss von dieser Station gerade?
-- Eine Station ist ein Satz aus drei Sternpunkten (Attribut Arrow = "id,id,id" am Knoten);
-- ihre Schussrichtung steht durch die Lage der Punkte fest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constellations = require(Shared.Config.Constellations)
local ConstellationShapes = require(Shared.Gameplay.ConstellationShapes)
local StarPoints = require(Shared.Gameplay.StarPoints)

local ConstellationService = require(ServerScriptService.Server.Services.ConstellationService)

local Types = require(script.Parent.Types)

local Aim = {}

-- Punkt-Kennungen einer Station ("a,b,c") als Sternpunkt-Ids
function Aim.ids(station: string): { string }
	local ids = {}
	for id in string.gmatch(station, "[^,]+") do
		table.insert(ids, "level:" .. id)
	end
	return ids
end

-- Steht ein Gegner von shooter in der Schusslinie dieser Station? wanted filtert Ziele.
function Aim.lined(
	match: Types.Match,
	shooter: Types.Member,
	station: string,
	wanted: ((member: Types.Member) -> boolean)?
): boolean
	local positions = {}
	for _, id in Aim.ids(station) do
		local point = StarPoints.resolve(id)
		if not point then
			return false
		end
		table.insert(positions, point.Position)
	end
	if #positions ~= 3 then
		return false
	end
	local tip, direction = ConstellationShapes.arrowRay(positions)
	for _, other in match.Members do
		if
			other ~= shooter
			and not other.Left
			and not other.Out
			and (shooter.Team == 0 or other.Team ~= shooter.Team)
			and (not wanted or wanted(other))
		then
			local position = match.positionOf(other)
			if position then
				local offset = position + Vector3.new(0, 2.5, 0) - tip
				local along = offset:Dot(direction)
				local side = (offset - direction * along).Magnitude
				if
					along > 2
					and along < Constellations.Arrow.Range * 0.6
					and side < Constellations.Arrow.Radius + 1.5
				then
					return true
				end
			end
		end
	end
	return false
end

-- Bot schießt von einer Station, wenn es sich lohnt (Abklingzeit und Zielgenauigkeit aus seiner Stärke)
function Aim.tryShoot(
	match: Types.Match,
	member: Types.Member,
	station: unknown,
	wanted: ((member: Types.Member) -> boolean)?
): boolean
	local bot = member.Bot
	if not bot or type(station) ~= "string" or os.clock() < (bot.Data.NextShot or 0) then
		return false
	end
	if not Aim.lined(match, member, station, wanted) then
		return false
	end
	bot.Data.NextShot = os.clock() + 60 / math.max(1, bot.Level.Shoot) * bot.Random:NextNumber(0.5, 1.2)
	if bot.Random:NextNumber() > bot.Level.Aim then
		return false
	end
	return ConstellationService.botCast(bot.Id, bot.Model, Aim.ids(station)) ~= nil
end

return Aim
