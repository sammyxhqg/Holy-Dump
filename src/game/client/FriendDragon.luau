--!strict
-- Der Sternbild-Drache (nur Anzeige): ein Wesen aus leuchtenden Sternpunkten und
-- Linien, das einem Teil folgt – der Spielfigur, die gerade als Drache fliegt
-- (DragonController).
--   * Kopf mit Hörnern und Augen, dahinter ein Schlangenleib aus Sternen, der der
--     geflogenen Bahn folgt und sich dabei wellt; Rippen-Sterne machen ihn zum Sternbild
--   * zwei Flügel aus Linien, die schlagen (schneller, solange der Drache steigt)
--   * der Leib trägt die übergebenen Sternfarben, vom Kopf bis zur Schwanzspitze
--   * Verwandlung: Lichtblitz und Druckwelle, dann rollt sich der Leib Stern für Stern aus
--   * Feuerstoß (Lichtlanze nach vorn) und Schild (flirrende Kugel) auf Zuruf
-- Rund 90 kleine Teile pro Drache.

-- Partikel und Lichter folgen der Grafikstufe (GraphicsController).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local Party = require(Shared.Config.Party)

local NODES = 18
local SPACING = 2.7
local RIB_EVERY = 3
local WING_NODE = 4
local WING_TIPS = 3
local UNFURL = 0.05 -- Sekunden zwischen zwei Sternen beim Ausrollen
-- danach ist alles ausgerollt: Größen und Sichtbarkeit stehen fest (werden nicht mehr gesetzt)
local SETTLE = NODES * UNFURL + 0.3

type Wing = { tips: { Part }, bones: { Part }, edges: { Part }, side: number }

local FriendDragon = {}
FriendDragon.__index = FriendDragon

export type Dragon = typeof(setmetatable(
	{} :: {
		root: BasePart,
		holder: Folder,
		colors: { Party.StarColor },
		head: Vector3,
		look: Vector3,
		trail: { Vector3 }, -- geflogene Bahn, jüngster Punkt zuerst
		nodes: { Part },
		links: { Part },
		ribs: { { star: Part, line: Part, node: number, side: number } },
		wings: { Wing },
		face: { Part },
		shield: Part,
		shieldOn: boolean,
		wingsOn: boolean,
		flap: number,
		age: number,
		flash: Part?,
		ring: Part?,
		lance: Part?,
		lanceAge: number,
		trailEmitter: ParticleEmitter,
		follow: number, -- Schärfe, mit der der Kopf dem Root folgt
		settled: boolean, -- ausgerollt (SETTLE vorbei, Endwerte gesetzt)
		shieldAlpha: number, -- zuletzt gesetzte Transparenz des Schilds
		-- wiederverwendete Listen für update(): Leib-Punkte und ein gemeinsames BulkMoveTo
		positions: { Vector3 },
		moveParts: { BasePart },
		moveFrames: { CFrame },
	},
	FriendDragon
))

local function glow(holder: Instance, size: Vector3, color: Color3, ball: boolean?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	if ball then
		part.Shape = Enum.PartType.Ball
	end
	part.Parent = holder
	return part
end

local function span(part: BasePart, from: Vector3, to: Vector3, thickness: number)
	local length = (to - from).Magnitude
	part.Size = Vector3.new(thickness, thickness, math.max(length, 0.05))
	if length > 0.01 then
		part.CFrame = CFrame.lookAt((from + to) / 2, to)
	end
end

-- Farbe entlang des Leibs: die Sternfarben der Spieler gehen ineinander über
local function bodyColor(colors: { Party.StarColor }, alpha: number, pale: boolean?): Color3
	local count = #colors
	if count == 0 then
		return Color3.new(1, 1, 1)
	end
	local scaled = math.clamp(alpha, 0, 1) * (count - 1) + 1
	local index = math.floor(scaled)
	local a = colors[math.clamp(index, 1, count)]
	local b = colors[math.clamp(index + 1, 1, count)]
	local blend = scaled - index
	return if pale then a.Pale:Lerp(b.Pale, blend) else a.Color:Lerp(b.Color, blend)
end

local function radiusOf(index: number): number
	-- dick am Hals, schlank zur Schwanzspitze
	local alpha = (index - 1) / (NODES - 1)
	return 2.5 - alpha * 1.8 + (if index == NODES then 0.6 else 0)
end

function FriendDragon.new(root: BasePart, colors: { Party.StarColor }, parent: Instance): Dragon
	local holder = Instance.new("Folder")
	holder.Name = "Dragon"
	holder.Parent = parent

	local self = setmetatable({
		root = root,
		holder = holder,
		colors = colors,
		head = root.Position,
		look = root.CFrame.LookVector,
		trail = { root.Position },
		nodes = {},
		links = {},
		ribs = {},
		wings = {},
		face = {},
		shieldOn = false,
		wingsOn = false,
		flap = 0,
		age = 0,
		lanceAge = 0,
		follow = 12,
		settled = false,
		shieldAlpha = 1,
		positions = table.create(NODES),
		moveParts = {},
		moveFrames = {},
	}, FriendDragon) :: any

	for index = 1, NODES do
		local alpha = (index - 1) / (NODES - 1)
		local node = glow(holder, Vector3.one * radiusOf(index), bodyColor(colors, alpha), true)
		self.nodes[index] = node
		if index > 1 then
			self.links[index - 1] = glow(holder, Vector3.one * 0.4, bodyColor(colors, alpha, true))
		end
		if index % RIB_EVERY == 0 and index < NODES - 1 then
			for _, side in { -1, 1 } do
				table.insert(self.ribs, {
					star = glow(holder, Vector3.one * 0.7, bodyColor(colors, alpha, true), true),
					line = glow(holder, Vector3.one * 0.2, bodyColor(colors, alpha, true)),
					node = index,
					side = side,
				})
			end
		end
	end

	-- Kopf: zwei Hörner, zwei Augen, Kinnstern
	local headColor = bodyColor(colors, 0, true)
	for _ = 1, 2 do
		table.insert(self.face, glow(holder, Vector3.new(0.5, 0.5, 3.4), headColor))
	end
	for _ = 1, 2 do
		table.insert(self.face, glow(holder, Vector3.one * 0.8, Color3.new(1, 1, 1), true))
	end
	table.insert(self.face, glow(holder, Vector3.one * 1.3, headColor, true))
	local headLight = Instance.new("PointLight")
	headLight.Color = headColor
	headLight.Brightness = 2
	headLight.Range = 34
	headLight.Parent = self.nodes[1]
	CollectionService:AddTag(headLight, "SF_DecorLight") -- auf "Niedrig" aus

	-- Flügel
	for _, side in { -1, 1 } do
		local wing: Wing = { tips = {}, bones = {}, edges = {}, side = side }
		local wingColor = bodyColor(colors, 0.3, true)
		for tip = 1, WING_TIPS do
			wing.tips[tip] = glow(holder, Vector3.one * 0.9, wingColor, true)
			wing.bones[tip] = glow(holder, Vector3.one * 0.28, wingColor)
			if tip > 1 then
				wing.edges[tip - 1] = glow(holder, Vector3.one * 0.22, wingColor)
			end
		end
		table.insert(self.wings, wing)
	end

	-- Schild
	local shield = glow(holder, Vector3.one * 30, bodyColor(colors, 1, true), true)
	shield.Material = Enum.Material.ForceField
	shield.Transparency = 1
	self.shield = shield

	-- Sternenstaub hinter dem Leib
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_star or AssetIds.Images.fx_sparkle or ""
	emitter.Color = ColorSequence.new(bodyColor(colors, 0.5, true))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.8, 1.6)
	emitter.Speed = NumberRange.new(1, 5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 34
	emitter.Parent = self.nodes[NODES]
	CollectionService:AddTag(emitter, "SF_Particle")
	self.trailEmitter = emitter

	-- Verwandlung: Lichtblitz und Druckwelle
	local flash = glow(holder, Vector3.one * 2, Color3.new(1, 1, 1), true)
	flash.Position = root.Position
	self.flash = flash
	local ring = glow(holder, Vector3.new(0.6, 2, 2), bodyColor(colors, 0, true))
	ring.Shape = Enum.PartType.Cylinder
	ring.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, 0, math.rad(90))
	self.ring = ring
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = AssetIds.Images.fx_star or ""
	burst.Color = ColorSequence.new(Color3.new(1, 1, 1))
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(1, 0) })
	burst.Lifetime = NumberRange.new(0.6, 1.3)
	burst.Speed = NumberRange.new(30, 70)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Drag = 3
	burst.Rate = 0
	burst.Parent = flash
	burst:Emit(GraphicsController.particles(70))

	return self :: Dragon
end

function FriendDragon.position(self: Dragon): Vector3
	return self.head
end

-- Wie dicht der Kopf dem Root folgt: 12 glättet die Schritte eines vom Server bewegten
-- Roots, höher für einen Root, den der eigene Client jeden Frame bewegt
function FriendDragon.setFollow(self: Dragon, sharpness: number)
	self.follow = sharpness
end

function FriendDragon.setShield(self: Dragon, on: boolean)
	self.shieldOn = on
end

function FriendDragon.setWings(self: Dragon, on: boolean)
	self.wingsOn = on
end

-- Feuerstoß: Lichtlanze nach vorn, die sofort wieder verglüht
function FriendDragon.fire(self: Dragon, range: number)
	local old = self.lance
	if old then
		old:Destroy()
	end
	local lance = glow(self.holder, Vector3.one, Color3.new(1, 0.95, 0.75))
	local from = self.head + self.look * 3
	span(lance, from, from + self.look * range, 3.4)
	local light = Instance.new("PointLight")
	light.Color = bodyColor(self.colors, 0.66, true)
	light.Brightness = 4
	light.Range = 40
	light.Parent = lance
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = AssetIds.Images.fx_star or ""
	sparks.Color = ColorSequence.new(bodyColor(self.colors, 0.66, true))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Speed = NumberRange.new(10, 34)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 0
	sparks.Parent = lance
	sparks:Emit(GraphicsController.particles(60))
	self.lance = lance
	self.lanceAge = 0
end

-- Punkt auf der geflogenen Bahn, so weit hinter dem Kopf
local function along(self: Dragon, distance: number): Vector3
	local trail = self.trail
	local remaining = distance
	for index = 1, #trail - 1 do
		local a, b = trail[index], trail[index + 1]
		local segment = (b - a).Magnitude
		if segment >= remaining then
			return a:Lerp(b, if segment > 0 then remaining / segment else 0)
		end
		remaining -= segment
	end
	-- Bahn noch zu kurz (gerade erst verwandelt): gerade nach hinten verlängern
	return trail[#trail] - self.look * remaining
end

-- Alle Teile eines Bildes werden gesammelt und mit einem BulkMoveTo bewegt (rund 90 pro
-- Drache, statt jedes einzeln zu setzen). Kugeln stehen ungedreht: CFrame.new(Punkt) ist
-- dasselbe wie vorher das Setzen von Position.
local function move(self: Dragon, part: BasePart, frame: CFrame)
	local parts = self.moveParts
	local index = #parts + 1
	parts[index] = part
	self.moveFrames[index] = frame
end

-- wie span(), aber die Lage geht in die Sammel-Liste
local function spanTo(self: Dragon, part: BasePart, from: Vector3, to: Vector3, thickness: number)
	local length = (to - from).Magnitude
	part.Size = Vector3.new(thickness, thickness, math.max(length, 0.05))
	if length > 0.01 then
		move(self, part, CFrame.lookAt((from + to) / 2, to))
	end
end

function FriendDragon.update(self: Dragon, dt: number)
	self.age += dt
	local clock = os.clock()
	local root = self.root
	if root.Parent then
		-- weich folgen: der Server schickt die Lage nur einige Male pro Sekunde
		local follow = 1 - math.exp(-self.follow * dt)
		self.head = self.head:Lerp(root.Position, follow)
		local look = root.CFrame.LookVector
		self.look = self.look:Lerp(look, follow)
		if self.look.Magnitude > 0.01 then
			self.look = self.look.Unit
		end
	end
	local head, look = self.head, self.look
	local right = look:Cross(Vector3.yAxis)
	right = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
	table.clear(self.moveParts)
	table.clear(self.moveFrames)
	-- Größen und Sichtbarkeit nur, solange der Drache sich ausrollt (ein Bild über SETTLE
	-- hinaus, damit sicher die Endwerte stehen)
	local settling = not self.settled
	if settling and self.age > SETTLE then
		self.settled = true
	end

	-- Bahn fortschreiben (nur wenn der Kopf sich merklich bewegt hat)
	local trail = self.trail
	if (trail[1] - head).Magnitude > 0.6 then
		table.insert(trail, 1, head)
		local keep = math.ceil(NODES * SPACING / 0.6) + 8
		while #trail > keep do
			table.remove(trail)
		end
	else
		trail[1] = head
	end

	-- Leib: Sterne entlang der Bahn, mit einer Welle, die nach hinten läuft
	local positions = self.positions
	for index = 1, NODES do
		local alpha = (index - 1) / (NODES - 1)
		local point = along(self, (index - 1) * SPACING)
		local wave = math.sin(clock * 3.2 - index * 0.55) * 1.1 * alpha
		local sway = math.cos(clock * 2.1 - index * 0.4) * 0.8 * alpha
		point += Vector3.new(0, wave, 0) + right * sway
		positions[index] = point
		local node = self.nodes[index]
		local grow = 1
		if settling then
			-- ausrollen: jeder Stern ploppt etwas später auf
			grow = math.clamp((self.age - index * UNFURL) / 0.22, 0, 1)
			local pop = if grow < 1 then grow * (1.25 - 0.25 * grow) else 1
			node.Size = Vector3.one * math.max(0.05, radiusOf(index) * pop)
			node.Transparency = if grow <= 0 then 1 else 0
		end
		move(self, node, CFrame.new(point))
		if index > 1 then
			local link = self.links[index - 1]
			if settling then
				link.Transparency = if grow <= 0 then 1 else 0.15
			end
			spanTo(self, link, positions[index - 1], point, 0.4)
		end
	end
	for _, rib in self.ribs do
		local center = positions[rib.node]
		local reach = radiusOf(rib.node) * 0.9 + 1.4
		local breathe = math.sin(clock * 2.4 + rib.node) * 0.3
		local point = center + right * rib.side * (reach + breathe) - Vector3.new(0, 0.6, 0)
		move(self, rib.star, CFrame.new(point))
		if settling then
			local visible = self.age > rib.node * UNFURL + 0.2
			rib.star.Transparency = if visible then 0 else 1
			rib.line.Transparency = if visible then 0.35 else 1
		end
		spanTo(self, rib.line, center, point, 0.2)
	end

	-- Kopf
	local up = Vector3.yAxis
	local face = self.face
	for index = 1, 2 do
		local side = if index == 1 then -1 else 1
		local base = head + up * 1.1 + right * side * 0.9
		spanTo(self, face[index], base, base + up * 2.6 - look * 1.6 + right * side * 0.8, 0.5)
		move(self, face[2 + index], CFrame.new(head + look * 1.5 + up * 0.5 + right * side * 0.8))
	end
	move(self, face[5], CFrame.new(head + look * 2.2 - up * 0.5))

	-- Flügel: schlagen schneller, solange der Flügel-Spieler hält
	self.flap += dt * (if self.wingsOn then 11 else 3.5)
	local shoulder = positions[WING_NODE]
	local beat = math.sin(self.flap) * (if self.wingsOn then 0.75 else 0.3)
	local wingsVisible = self.age > WING_NODE * UNFURL + 0.25
	for _, wing in self.wings do
		local previous: Vector3? = nil
		for tip = 1, WING_TIPS do
			local back = (tip - 1) * 3.4 - 1
			local length = 11 - (tip - 1) * 2
			local outward = right * wing.side * math.cos(beat) * length
			local lift = up * (math.sin(beat) * length + 1.5)
			local point = shoulder + outward + lift - look * back
			move(self, wing.tips[tip], CFrame.new(point))
			if settling then
				wing.tips[tip].Transparency = if wingsVisible then 0 else 1
				wing.bones[tip].Transparency = if wingsVisible then 0.2 else 1
			end
			spanTo(self, wing.bones[tip], shoulder, point, 0.28)
			if previous then
				if settling then
					wing.edges[tip - 1].Transparency = if wingsVisible then 0.35 else 1
				end
				spanTo(self, wing.edges[tip - 1], previous, point, 0.22)
			end
			previous = point
		end
	end

	-- Schild (ganz aus bleibt bei 1 stehen, statt sich jedes Bild weiter anzunähern)
	local shield = self.shield
	move(self, shield, CFrame.new(positions[3]))
	if self.shieldOn or self.shieldAlpha < 1 then
		local goal = if self.shieldOn then 0.25 + math.sin(clock * 9) * 0.1 else 1
		local alpha = self.shieldAlpha + (goal - self.shieldAlpha) * math.min(1, 10 * dt)
		if not self.shieldOn and alpha > 0.998 then
			alpha = 1
		end
		self.shieldAlpha = alpha
		shield.Transparency = alpha
	end

	workspace:BulkMoveTo(self.moveParts, self.moveFrames, Enum.BulkMoveMode.FireCFrameChanged)

	-- Verwandlung: Blitz wächst und verglüht, Druckwelle läuft hinaus
	local flash = self.flash
	if flash then
		local t = self.age / 0.55
		if t >= 1 then
			flash:Destroy()
			self.flash = nil
		else
			flash.Size = Vector3.one * (2 + t * 46)
			flash.Transparency = 0.15 + t * 0.85
		end
	end
	local ring = self.ring
	if ring then
		local t = self.age / 0.9
		if t >= 1 then
			ring:Destroy()
			self.ring = nil
		else
			local size = 4 + t * 110
			ring.Size = Vector3.new(0.6, size, size)
			ring.Transparency = 0.25 + t * 0.75
		end
	end

	-- Feuerstoß verglüht
	local lance = self.lance
	if lance then
		self.lanceAge += dt
		local t = self.lanceAge / 0.4
		if t >= 1 then
			lance:Destroy()
			self.lance = nil
		else
			lance.Transparency = t
			local size = lance.Size
			lance.Size = Vector3.new(3.4 * (1 - t * 0.7), 3.4 * (1 - t * 0.7), size.Z)
		end
	end
end

function FriendDragon.destroy(self: Dragon)
	-- zerstiebt in Sternenstaub
	local burstHolder = Instance.new("Part")
	burstHolder.Anchored = true
	burstHolder.CanCollide = false
	burstHolder.CanQuery = false
	burstHolder.CanTouch = false
	burstHolder.Transparency = 1
	burstHolder.Size = Vector3.one
	burstHolder.Position = self.head
	burstHolder.Parent = workspace
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = AssetIds.Images.fx_star or ""
	burst.Color = ColorSequence.new(bodyColor(self.colors, 0.5, true))
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0) })
	burst.Lifetime = NumberRange.new(0.6, 1.4)
	burst.Speed = NumberRange.new(14, 40)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Drag = 2
	burst.Rate = 0
	burst.Parent = burstHolder
	burst:Emit(GraphicsController.particles(90))
	task.delay(2, function()
		burstHolder:Destroy()
	end)
	self.holder:Destroy()
end

return FriendDragon
