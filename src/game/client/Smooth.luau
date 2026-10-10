--!strict
-- Flüssige Darstellung von Dingen, die der Server bewegt (Schattenwesen, Schützen,
-- Schattenkugeln). Der Server setzt ihre Position nur einige Male pro Sekunde; direkt
-- angezeigt ruckelt das. Darum bekommt jedes dieser Dinge ein lokales Abbild:
--   * das Original bleibt maßgeblich (Treffer, Logik), wird aber lokal unsichtbar
--   * das Abbild folgt weich: Modelle gleiten nach, Kugeln fliegen mit ihrer
--     gemessenen Geschwindigkeit weiter, bis die nächste Position eintrifft
-- Farbe und Sichtbarkeit des Originals werden auf das Abbild übertragen.

local RunService = game:GetService("RunService")

local Smooth = {}

type PartPair = { source: BasePart, copy: BasePart }
type ModelEntry = { source: Model, copy: Model, pairs: { PartPair }, pivot: CFrame }
type PartEntry = {
	source: BasePart,
	copy: BasePart,
	last: Vector3,
	lastTime: number,
	velocity: Vector3,
}

local MODEL_SHARPNESS = 14
local PART_SHARPNESS = 30
local MAX_PREDICT = 0.2 -- länger wird eine Kugel nicht ohne neue Position weitergeführt

local models: { [Model]: ModelEntry } = {}
local parts: { [BasePart]: PartEntry } = {}
local folder: Folder? = nil

local function container(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_Smooth"
	created.Parent = workspace
	folder = created
	return created
end

-- Abbild vorbereiten: keine Tags, keine Kollision, verankert
local function strip(copy: Instance)
	for _, tag in copy:GetTags() do
		copy:RemoveTag(tag)
	end
	if copy:IsA("BasePart") then
		copy.Anchored = true
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CanTouch = false
	end
end

-- Lokales Abbild eines Modells, das dem Original weich folgt
function Smooth.model(source: Model): Model?
	local existing = models[source]
	if existing then
		return existing.copy
	end
	local copy = source:Clone()
	strip(copy)
	local sourceParts: { BasePart } = {}
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(sourceParts, descendant)
		end
	end
	local pairs: { PartPair } = {}
	local index = 0
	for _, descendant in copy:GetDescendants() do
		strip(descendant)
		if descendant:IsA("BasePart") then
			index += 1
			local original = sourceParts[index]
			if original then
				table.insert(pairs, { source = original, copy = descendant })
				original.LocalTransparencyModifier = 1
				for _, child in original:GetChildren() do
					if child:IsA("Light") or child:IsA("ParticleEmitter") then
						(child :: any).Enabled = false
					end
				end
			end
		end
	end
	copy.Parent = container()
	models[source] = { source = source, copy = copy, pairs = pairs, pivot = source:GetPivot() }
	return copy
end

-- Lokales Abbild eines einzelnen Teils (Kugel), das mit seiner Geschwindigkeit weiterfliegt
function Smooth.part(source: BasePart): BasePart
	local existing = parts[source]
	if existing then
		return existing.copy
	end
	local copy = source:Clone()
	strip(copy)
	copy.Parent = container()
	source.LocalTransparencyModifier = 1
	for _, child in source:GetChildren() do
		if child:IsA("Light") then
			child.Enabled = false
		end
	end
	parts[source] = {
		source = source,
		copy = copy,
		last = source.Position,
		lastTime = os.clock(),
		velocity = Vector3.zero,
	}
	return copy
end

function Smooth.partOf(source: BasePart): BasePart?
	local entry = parts[source]
	return entry and entry.copy
end

-- Alle Abbilder verwerfen (Level wurde gewechselt)
function Smooth.clear()
	for _, entry in models do
		entry.copy:Destroy()
		for _, pair in entry.pairs do
			if pair.source.Parent then
				pair.source.LocalTransparencyModifier = 0
			end
		end
	end
	table.clear(models)
	for _, entry in parts do
		entry.copy:Destroy()
	end
	table.clear(parts)
end

local function update(dt: number)
	local now = os.clock()
	local alpha = 1 - math.exp(-MODEL_SHARPNESS * dt)
	for source, entry in models do
		if not source.Parent then
			entry.copy:Destroy()
			models[source] = nil
			continue
		end
		entry.pivot = entry.pivot:Lerp(source:GetPivot(), alpha)
		entry.copy:PivotTo(entry.pivot)
		for _, pair in entry.pairs do
			local original = pair.source
			if pair.copy.Transparency ~= original.Transparency then
				pair.copy.Transparency = original.Transparency
			end
			if pair.copy.Color ~= original.Color then
				pair.copy.Color = original.Color
			end
		end
	end

	local partAlpha = 1 - math.exp(-PART_SHARPNESS * dt)
	for source, entry in parts do
		if not source.Parent then
			entry.copy:Destroy()
			parts[source] = nil
			continue
		end
		local position = source.Position
		if position ~= entry.last then
			local elapsed = now - entry.lastTime
			if elapsed > 1e-3 then
				entry.velocity = entry.velocity:Lerp((position - entry.last) / elapsed, 0.6)
			end
			entry.last = position
			entry.lastTime = now
		end
		local predicted = entry.last + entry.velocity * math.min(now - entry.lastTime, MAX_PREDICT)
		entry.copy.Position = entry.copy.Position:Lerp(predicted, partAlpha)
		if entry.copy.Size ~= source.Size then
			entry.copy.Size = source.Size
		end
		if entry.copy.Color ~= source.Color then
			entry.copy.Color = source.Color
		end
	end
end

function Smooth.start()
	RunService.RenderStepped:Connect(update)
end

return Smooth
