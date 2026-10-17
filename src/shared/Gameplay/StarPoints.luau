--!strict
-- Quellen für Sternpunkte. Ein Punkt hat eine eindeutige Id ("<quelle>:<id>")
-- und eine aktuelle Weltposition. Heute liefert nur das Level Punkte
-- (Tag SF_StarPoint); im Koop kann eine weitere Quelle z. B. Spieler als
-- Punkte anbieten ("player:<UserId>"), ohne dass Zeichnen oder Erkennung
-- angepasst werden müssen.

local CollectionService = game:GetService("CollectionService")

local LevelTags = require(script.Parent.Parent.Config.LevelTags)

export type Point = {
	Id: string,
	Position: Vector3,
	Instance: BasePart?, -- für Effekte (Anhänge-Punkt für Linien)
}

export type Provider = {
	-- alle aktuell verfügbaren Punkte dieser Quelle
	list: () -> { Point },
	-- einzelne Id (ohne Präfix) auflösen
	resolve: (localId: string) -> Point?,
}

local StarPoints = {}

local providers: { [string]: Provider } = {}

function StarPoints.register(source: string, provider: Provider)
	providers[source] = provider
end

function StarPoints.all(): { Point }
	local result = {}
	for _, provider in providers do
		for _, point in provider.list() do
			table.insert(result, point)
		end
	end
	return result
end

function StarPoints.resolve(id: string): Point?
	local source, localId = string.match(id, "^([^:]+):(.+)$")
	local provider = source and providers[source]
	if not provider or not localId then
		return nil
	end
	return provider.resolve(localId)
end

-- Standard-Quelle: Sternpunkte im geladenen Level
local function levelPoint(part: Instance): Point?
	local level = workspace:FindFirstChild("Level")
	if not part:IsA("BasePart") or not level or not part:IsDescendantOf(level) then
		return nil
	end
	local pointId = part:GetAttribute("PointId")
	if type(pointId) ~= "string" then
		return nil
	end
	-- gerade verschluckt (Sternenfresser) oder noch verborgen (Arena eines Riss-Wächters)
	if part:GetAttribute("Eaten") == true then
		return nil
	end
	return { Id = "level:" .. pointId, Position = part.Position, Instance = part }
end

-- Getaggte Sternpunkte und Id -> Teile, nur neu aufgebaut, wenn ein Punkt dazukommt oder
-- wegfällt (beim Zeichnen wird jedes Bild gesucht; GetTagged baut jedes Mal eine neue Liste)
local tagged: { Instance }? = nil
local byId: { [string]: { Instance } }? = nil
local watching = false

local function taggedPoints(): { Instance }
	if not watching then
		watching = true
		local function dirty()
			tagged = nil
			byId = nil
		end
		CollectionService:GetInstanceAddedSignal(LevelTags.StarPoint):Connect(dirty)
		CollectionService:GetInstanceRemovedSignal(LevelTags.StarPoint):Connect(dirty)
	end
	local list = tagged
	if not list then
		list = CollectionService:GetTagged(LevelTags.StarPoint)
		tagged = list
	end
	return list :: { Instance }
end

local function partsWithId(): { [string]: { Instance } }
	local parts = taggedPoints()
	local map = byId
	if not map then
		local built: { [string]: { Instance } } = {}
		for _, part in parts do
			local pointId = part:GetAttribute("PointId")
			if type(pointId) == "string" then
				local same = built[pointId]
				if not same then
					same = {}
					built[pointId] = same
				end
				table.insert(same, part)
			end
		end
		map = built
		byId = built
	end
	return map :: { [string]: { Instance } }
end

StarPoints.register("level", {
	list = function()
		local result = {}
		for _, part in taggedPoints() do
			local point = levelPoint(part)
			if point then
				table.insert(result, point)
			end
		end
		return result
	end,
	resolve = function(localId: string)
		-- GetTagged liefert auf dem Server auch die Vorlagen in ServerStorage,
		-- levelPoint filtert alles außerhalb des geladenen Levels aus
		local listed = partsWithId()[localId]
		local current = false -- trägt ein verzeichnetes Teil die Id noch?
		for _, part in listed or {} do
			if part:GetAttribute("PointId") == localId then
				current = true
				local point = levelPoint(part)
				if point then
					return point
				end
			end
		end
		if current then
			return nil
		end
		-- (nicht im Verzeichnis, z. B. Id erst später gesetzt: wie früher alle durchsehen)
		for _, part in taggedPoints() do
			if part:GetAttribute("PointId") == localId then
				local point = levelPoint(part)
				if point then
					return point
				end
			end
		end
		return nil
	end,
})

return StarPoints
