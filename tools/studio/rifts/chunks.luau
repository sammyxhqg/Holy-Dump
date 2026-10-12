-- Starfall – Level-Stücke der Himmelsrisse bauen (Studio, Edit-Mode, per Studio-MCP).
--
-- Ein Stück ist ein kurzer, in sich geschlossener Abschnitt, gebaut mit dem Level-Baukasten
-- (levels/kit.luau) und dem Streckenbau (levels/track.luau). Es beginnt im Ursprung
-- (Laufrichtung -Z) und endet auf einem Bodenstück mit Checkpoint; dessen vordere Kante
-- ist der Ausgang. Der Server reiht die Stücke zur Laufzeit aneinander (RiftService):
-- Ausgang des einen = Ursprung des nächsten. Jedes Stück landet als Model in
-- ServerStorage.RiftChunks mit den Attributen
--   Exit (CFrame)   Ausgang relativ zum Ursprung
--   Length          Strecke in Studs, ParTime  Richtzeit bei zügigem Spiel (Sekunden)
--   Checkpoints     Anzahl der Checkpoints im Stück
-- Die Daten für die Auswahl (Schwierigkeit, Tags) stehen in Config.RiftChunks.
--
-- Nutzung (siehe README):
--   local Chunks = require(<dieses Modul>).new(Kit, Track)
--   Chunks:theme("Meadow", THEME, { Tint = ... })
--   Chunks:build("M_Petals", "Meadow", function(t, b, gate)
--       t:steps(4, { Rise = 1 })
--       gate.from(4, function() b:enemy(...) end)   -- gibt es erst ab Stufe 4
--       gate.upTo(3, function() ... end)            -- Hilfen, die ab Stufe 4 fehlen
--       t:checkpoint("M")                           -- immer das letzte Teil
--   end)
--
-- Feste kleine Plattformen werden so umgebaut, dass sie mit dem Modifikator "Brüchiger
-- Boden" zerfallen können (Aussehen hängt am Kollisionsteil, Attribut Brittle).

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Chunks = {}
Chunks.__index = Chunks

-- Plattformen bis zu diesem Radius können brüchig werden (größere sind Inseln: dort stehen
-- Checkpoints, Gegner und Sternpunkte)
local BRITTLE_RADIUS = 6.6

function Chunks.new(Kit, Track)
	local self = setmetatable({}, Chunks)
	self.Kit = Kit
	self.Track = Track
	self.themes = {}
	self.reports = {}
	return self
end

-- Thema anmelden: theme wie bei Track.new, kitOptions wie bei Kit.new (z. B. Tint)
function Chunks:theme(name: string, theme, kitOptions)
	self.themes[name] = { theme = theme, options = kitOptions or {} }
end

-- Alles, was fn anlegt, bekommt das Attribut (MinTier / MaxTier)
local function gated(model: Model, attribute: string, tier: number, fn: () -> ())
	local before = {}
	for _, folder in model:GetChildren() do
		for _, item in folder:GetChildren() do
			before[item] = true
		end
	end
	fn()
	for _, folder in model:GetChildren() do
		for _, item in folder:GetChildren() do
			if not before[item] then
				item:SetAttribute(attribute, tier)
			end
		end
	end
end

-- Aussehen einer festen Plattform an ihr Kollisionsteil hängen (wie bei bröckelnden Teilen)
local function attach(visual: Model, collider: BasePart)
	for _, part in visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Anchored = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = collider
			weld.Part1 = part
			weld.Parent = part
			part.Parent = collider
		end
	end
	collider.Name = visual.Name
	-- Stufen-Grenzen des Aussehens gelten für das Ganze
	for _, attribute in { "MinTier", "MaxTier" } do
		if visual:GetAttribute(attribute) ~= nil then
			collider:SetAttribute(attribute, visual:GetAttribute(attribute))
		end
	end
	visual:Destroy()
end

function Chunks:markBrittle(model: Model)
	local ground = model:FindFirstChild("Ground")
	if not ground then
		return 0
	end
	local count = 0
	local children = ground:GetChildren()
	for index = 1, #children - 1 do
		local visual, collider = children[index], children[index + 1]
		local shape = self.Kit.PLATFORMS[visual.Name]
		if
			visual:IsA("Model")
			and collider:IsA("BasePart")
			and collider.Name == "Collider"
			and shape
			and (shape.Size ~= nil or shape.Radius <= BRITTLE_RADIUS)
		then
			attach(visual, collider)
			collider:SetAttribute("Brittle", true)
			count += 1
		end
	end
	return count
end

function Chunks:build(id: string, themeName: string, define): string
	local entry = self.themes[themeName]
	assert(entry, `Thema nicht angemeldet: {themeName}`)
	local options = table.clone(entry.options)
	options.VoidHeight = options.VoidHeight or -60
	local b = self.Kit.new(id, options)
	local t = self.Track.new(b, entry.theme, Vector3.zero, 0)
	local gate = {
		from = function(tier: number, fn: () -> ())
			gated(b.model, "MinTier", tier, fn)
		end,
		upTo = function(tier: number, fn: () -> ())
			gated(b.model, "MaxTier", tier, fn)
		end,
	}
	define(t, b, gate)

	local model: Model = b.model
	local brittle = self:markBrittle(model)
	model:SetAttribute("Exit", CFrame.new(t.pos) * CFrame.Angles(0, math.rad(t.heading), 0))
	model:SetAttribute("Length", math.floor(t.length + 0.5))
	model:SetAttribute("ParTime", math.floor(t.time * 10 + 0.5) / 10)
	model:SetAttribute("Checkpoints", t.order)
	model:SetAttribute("Theme", themeName)
	model:SetAttribute("VoidHeight", nil)
	model.WorldPivot = CFrame.new()

	-- Prüfen: genau ein Ausgang mit Checkpoint oder Ziel
	local goals, checkpoints = 0, 0
	for _, part in model:GetDescendants() do
		if CollectionService:HasTag(part, "SF_Goal") then
			goals += 1
		elseif CollectionService:HasTag(part, "SF_Checkpoint") then
			checkpoints += 1
		end
	end
	assert(goals + checkpoints >= 1, `{id}: Stück endet weder mit Checkpoint noch mit Ziel`)

	local folder = ServerStorage:FindFirstChild("RiftChunks")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "RiftChunks"
		folder.Parent = ServerStorage
	end
	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	model.Parent = folder

	local report = string.format(
		"%s: %d Studs, %.0f s, %d Teile, %d brüchig",
		id,
		t.length,
		t.time,
		#model:GetDescendants(),
		brittle
	)
	table.insert(self.reports, report)
	return report
end

---------------------------------------------------------------------------
-- Bausteine, die es nur in Rissen gibt
---------------------------------------------------------------------------

local function hitbox(b, model: Model, position: Vector3, diameter: number)
	local part = b:collider(Enum.PartType.Ball, Vector3.one * diameter, CFrame.new(position), model)
	part.Name = "Hitbox"
	part.CanCollide = false
	part.CanTouch = false
end

-- Rissgeist: schwebt an position (Körpermitte) und gleitet auf Spieler zu
function Chunks.wisp(b, position: Vector3, rotY: number?)
	local model = b:asset(
		"RiftWisp",
		CFrame.new(position) * CFrame.Angles(0, math.rad(rotY or 0), 0),
		b.folders.Shadows
	)
	hitbox(b, model, position, 4.6)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(model, "SF_RiftWisp")
	b:count("Wisp")
	return model
end

-- Sternenfresser: sitzt auf ground und verschluckt die Sternpunkte in seiner Nähe
function Chunks.eater(b, ground: Vector3, rotY: number?)
	local centre = ground + Vector3.new(0, 3.4, 0)
	local model =
		b:asset("StarEater", CFrame.new(centre) * CFrame.Angles(0, math.rad(rotY or 0), 0), b.folders.Shadows)
	hitbox(b, model, centre, 5.6)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(model, "SF_StarEater")
	b:count("Eater")
	return model
end

-- Ende eines Risses: großes Bodenstück mit der Belohnungs-Truhe (sie ist das Ziel)
function Chunks.chest(b, t)
	local center = t:ground("L")
	local last = t.last
	local position = center + t:f() * (last.half * 0.35)
	if not b.templates.RiftChest then
		-- Truhe noch nicht importiert: das gewohnte Sternentor
		b:goal(position, t.heading)
		return center
	end
	b:asset("RiftChest", CFrame.new(position) * CFrame.Angles(0, math.rad(t.heading), 0), b.folders.Gameplay)
	local trigger = Instance.new("Part")
	trigger.Name = "Goal"
	trigger.Size = Vector3.new(9, 8, 9)
	trigger.CFrame = CFrame.new(position + Vector3.new(0, 4, 0))
	trigger.Anchored = true
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.Transparency = 1
	trigger.Parent = b.folders.Gameplay
	CollectionService:AddTag(trigger, "SF_Goal")
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(150, 220, 255)
	light.Brightness = 1.1
	light.Range = 18
	light.Parent = trigger
	b:dustRing(center + Vector3.new(0, 2.5, 0), last.half * 0.55, 10)
	return center
end

-- Arena eines Riss-Wächters hinter dem letzten Bodenstück: runde Fläche (Radius 34), in
-- der Mitte der Anker des Wächters, auf der Eingangsseite drei Sternpunkte, die zusammen
-- einen Sternenschuss auf die Mitte ergeben (sie erscheinen erst, wenn er erschöpft ist).
function Chunks.arena(b, t, assetName: string, guardianId: string)
	local radius = 34
	local f, r = t:f(), t:r()
	local center = t:at(9 + radius)
	b:platform(assetName, center, { RotY = t.heading, Float = true })

	local anchor = Instance.new("Part")
	anchor.Name = "GuardianAnchor"
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new(center) * CFrame.Angles(0, math.rad(t.heading), 0)
	anchor.Anchored = true
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor:SetAttribute("Guardian", guardianId)
	anchor.Parent = b.folders.Gameplay
	CollectionService:AddTag(anchor, "SF_GuardianAnchor")

	-- Pfeil: zwei Sterne hinten, die Spitze zeigt zur Mitte
	local p1, p2, p3 = "G1", "G2", "G3"
	local up = Vector3.new(0, 4.5, 0)
	b:starPoint(center - f * 25 - r * 5 + up, p1, p2)
	b:starPoint(center - f * 18 + up, p2, p3)
	b:starPoint(center - f * 25 + r * 5 + up, p3)
	for _, id in { p1, p2, p3 } do
		local star = b.model:FindFirstChild("StarPoint_" .. id, true)
		if star then
			star:SetAttribute("Guardian", true)
		end
	end
	t:advance(center, radius, 30)
	t.last = nil
	b:count("Arena")
	return center
end

function Chunks:summary(): string
	return table.concat(self.reports, "\n")
end

return Chunks
