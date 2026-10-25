--!strict
-- Kulissen des Teasers (Client.NextWorld), im Code aus einzelnen Stücken gebaut – jedes Stück
-- ein wenig anders (Größe, Farbe, Lage), mit den Material-Varianten der Spielwelt (SF_*):
--   lighthouse  alter Leuchtturm auf einer Felsinsel: Felsbrocken, ein Turm aus Steinringen
--               (rot-weiß gebändert), Tür, Fenster, Galerie mit Geländer, Laternenhaus mit
--               Glas und Kuppel. Das Leuchtfeuer: Glut, Flammen, Schein, Licht, zwei
--               kreisende Lichtkegel – oder erloschen mit einem Rauchfaden.
--   ship        Nox' Schattenschiff: Rumpf aus Planken (Spanten-Kurve), Deck, Achterdeck mit
--               Steuerrad und Heckfenstern, zwei Masten mit Rahen und schwarzen Segeln, die sich
--               blähen, Klüver, Takelage, violette Laternen, Bug- und Heckwelle; am Bugspriet
--               hängt der Käfig (Vorlage HangingCage aus CutsceneProps)
--   whale       der Sternenwal: die Vorlage Starwhale (ReplicatedStorage.Creatures), riesig
--               skaliert, mit Wasser, das von ihm herabströmt, und funkelndem Rücken
--   vision      die Vision in Pips Stern: ein Sternbild aus Wellen mit einem Leuchtturm
-- Alles liegt im Ordner der Szene und wird mit ihr gelöscht.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Icons = require(Shared.Config.Icons)

local Fx = require(script.Parent.Parent.Opening.Fx)

local Set = {}

local V = Vector3.new
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

local STAR = Fx.Images.star
local SPARKLE = Fx.Images.sparkle
local GLOW = Fx.Images.glow
local PUFF = Fx.Images.puff
local FLAME = (AssetIds.Images :: { [string]: string }).fx_flame or SPARKLE

local sequence = Fx.sequence

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------

-- ein gebautes Stück: Material samt Variante der Spielwelt
local function piece(
	kit: Fx.Kit,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	variant: string?
): Part
	local part = Fx.part(kit, shape, size, color, 0)
	part.Material = material
	if variant then
		part.MaterialVariant = variant
	end
	return part
end

-- Farbe mit kleiner Abweichung (handgemacht: kein Stück gleicht dem anderen)
local function vary(random: Random, color: Color3, amount: number): Color3
	local shade = random:NextNumber(-amount, amount)
	return if shade > 0 then color:Lerp(WHITE, shade) else color:Lerp(Color3.new(), -shade)
end

local function light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local created = Instance.new("PointLight")
	created.Color = color
	created.Range = range
	created.Brightness = brightness
	created.Shadows = false
	created.Parent = parent
	return created
end

-- Dreieck aus zwei Keilen (Segel): liefert die beiden Keile mit ihren CFrames
local function triangle(
	a: Vector3,
	b: Vector3,
	c: Vector3,
	thickness: number
): { { size: Vector3, cframe: CFrame } }
	-- längste Seite nach ab
	local ab, ac, bc = (b - a).Magnitude, (c - a).Magnitude, (c - b).Magnitude
	if ac > ab and ac >= bc then
		a, b, c = a, c, b
	elseif bc > ab and bc > ac then
		a, b, c = b, c, a
	end
	local edge = b - a
	local length = edge.Magnitude
	local along = edge.Unit
	local foot = a + along * (c - a):Dot(along)
	local height = (c - foot).Magnitude
	if height < 1e-3 or length < 1e-3 then
		return {}
	end
	local up = (c - foot).Unit
	local normal = along:Cross(up).Unit
	local d1 = (foot - a).Magnitude
	local d2 = (b - foot).Magnitude
	local out = {}
	if d1 > 1e-3 then
		-- Keil 1: rechter Winkel bei foot, Spitze zu a
		local center = (a + foot) / 2 + up * height / 2
		table.insert(out, {
			size = V(thickness, height, d1),
			cframe = CFrame.fromMatrix(center, normal, up, -along),
		})
	end
	if d2 > 1e-3 then
		local center = (b + foot) / 2 + up * height / 2
		table.insert(out, {
			size = V(thickness, height, d2),
			cframe = CFrame.fromMatrix(center, -normal, up, along),
		})
	end
	return out
end

---------------------------------------------------------------------------
-- Leuchtturm
---------------------------------------------------------------------------

export type Lighthouse = Fx.Effect & {
	fire: number, -- 0 = erloschen, 1 = brennt
	flicker: number, -- 0..1 stockendes Feuer
	beams: number, -- 0..1 kreisende Lichtkegel
	smoke: number, -- 0..1 Rauchfaden
	lamp: Vector3, -- Mitte des Feuers
	gallery: number, -- Höhe des Galerie-Bodens (Welt)
	kidSpot: (angle: number) -> Vector3, -- Platz auf der Galerie (Winkel in Bogenmaß)
	axis: Vector3, -- Mitte des Turms (Fuß, Höhe des Meeresspiegels)
}

-- base: Mitte der Insel auf Höhe des Meeresspiegels; front: Richtung, in die die Tür schaut
-- open: auf dieser Seite fehlt ein Stück Geländer (der Blick auf die Sternenkinder bleibt frei)
function Set.lighthouse(kit: Fx.Kit, base: Vector3, front: Vector3, open: Vector3?): Lighthouse
	local random = Random.new(41)
	local parts: { Instance } = {}
	local function add(part: Instance): any
		table.insert(parts, part)
		return part
	end
	local frontAngle = math.atan2(front.Z, front.X)

	-- Felsinsel: Brocken, nach außen hin tiefer, am Wasser dunkel und nass
	for _ = 1, Fx.count(26, 16) do
		local angle = random:NextNumber(0, math.pi * 2)
		local radius = random:NextNumber(0, 1) ^ 0.7 * 22
		local outer = radius / 22
		local size = V(random:NextNumber(7, 16), random:NextNumber(6, 13), random:NextNumber(7, 16))
			* (1.25 - outer * 0.45)
		local y = 9 - outer * 11 + random:NextNumber(-1.5, 1.5)
		local wet = y < 1.5
		local rock = add(
			piece(
				kit,
				Enum.PartType.Block,
				size,
				vary(random, if wet then rgb(52, 54, 70) else rgb(92, 88, 104), 0.08),
				Enum.Material.Rock,
				"SF_Rock"
			)
		)
		rock.CFrame = CFrame.new(
			base + V(math.cos(angle) * radius, y - size.Y / 2 + 1, math.sin(angle) * radius)
		) * CFrame.Angles(
			random:NextNumber(-0.35, 0.35),
			random:NextNumber(0, math.pi * 2),
			random:NextNumber(-0.35, 0.35)
		)
	end
	-- Sockel unter dem Turm (eine runde Steinstufe)
	local plinth = add(
		piece(
			kit,
			Enum.PartType.Cylinder,
			V(2.2, 20, 20),
			rgb(110, 104, 118),
			Enum.Material.Slate,
			"SF_Stone"
		)
	)
	plinth.CFrame = CFrame.new(base + V(0, 9.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	-- ein wenig Moos auf den Steinen
	for _ = 1, 8 do
		local angle = random:NextNumber(0, math.pi * 2)
		local radius = random:NextNumber(9, 16)
		local moss = add(
			piece(
				kit,
				Enum.PartType.Block,
				V(random:NextNumber(3, 6), 0.6, random:NextNumber(3, 6)),
				vary(random, rgb(52, 84, 62), 0.1),
				Enum.Material.Grass,
				"SF_Grass"
			)
		)
		moss.CFrame = CFrame.new(
			base + V(math.cos(angle) * radius, 8.6 - (radius - 9) * 0.6, math.sin(angle) * radius)
		) * CFrame.Angles(random:NextNumber(-0.2, 0.2), angle, random:NextNumber(-0.2, 0.2))
	end
	-- Gischt am Fels
	for i = 1, 6 do
		local angle = i / 6 * math.pi * 2
		local holder =
			add(Fx.holder(kit, base + V(math.cos(angle) * 21, 0.5, math.sin(angle) * 21), V(10, 1, 10)))
		Fx.emitter(holder, {
			Texture = PUFF,
			Color = ColorSequence.new(rgb(210, 240, 255)),
			LightEmission = 0.3,
			LightInfluence = 0.5,
			Size = sequence({ { 0, 2 }, { 1, 5 } }),
			Transparency = sequence({ { 0, 0.4 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1, 1.8),
			Speed = NumberRange.new(2, 5),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(35, 35),
			Acceleration = V(0, -5, 0),
			Rate = 3 * Fx.amount(),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		})
	end

	-- Turm: Ringe aus Steinblöcken, nach oben schmaler, rot-weiß gebändert
	local foot, top = 10, 60
	local rings = 12
	local perRing = Fx.count(13, 10)
	local ringHeight = (top - foot) / rings
	local function radiusAt(y: number): number
		return 8 - 2.4 * (y - foot) / (top - foot)
	end
	for ring = 0, rings - 1 do
		local y = foot + (ring + 0.5) * ringHeight
		local r = radiusAt(y)
		local band = math.floor((ring - 1) / 2) % 2
		local color: Color3
		local material: Enum.Material
		local variant: string
		if ring == 0 then
			color, material, variant = rgb(124, 118, 128), Enum.Material.Slate, "SF_Stone"
		elseif band == 0 then
			color, material, variant = rgb(232, 224, 206), Enum.Material.Plaster, "SF_Plaster"
		else
			color, material, variant = rgb(176, 66, 60), Enum.Material.Plaster, "SF_Plaster"
		end
		-- (unten verwittert: etwas dunkler)
		color = color:Lerp(rgb(70, 66, 74), 0.18 * (1 - ring / rings))
		for k = 0, perRing - 1 do
			local angle = (k + (ring % 2) * 0.5) / perRing * math.pi * 2 + random:NextNumber(-0.02, 0.02)
			local out = V(math.cos(angle), 0, math.sin(angle))
			local width = 2 * math.pi * r / perRing * 1.07
			local block = add(
				piece(
					kit,
					Enum.PartType.Block,
					V(width * random:NextNumber(0.97, 1.03), ringHeight * random:NextNumber(1.0, 1.05), 1.6),
					vary(random, color, 0.05),
					material,
					variant
				)
			)
			local position = V(base.X, base.Y + y, base.Z) + out * (r - 0.6 + random:NextNumber(-0.06, 0.06))
			block.CFrame = CFrame.lookAt(position, position + out)
				* CFrame.Angles(0.048, 0, random:NextNumber(-0.012, 0.012))
		end
	end
	-- Kern (dunkel, schließt die Fugen)
	for index, segment in { { foot, 26.7, 5.9 }, { 26.7, 43.4, 5.1 }, { 43.4, top, 4.3 } } do
		local h = segment[2] - segment[1]
		local core = add(
			piece(
				kit,
				Enum.PartType.Cylinder,
				V(h + 0.2, segment[3] * 2, segment[3] * 2),
				rgb(58, 52, 62),
				Enum.Material.Slate
			)
		)
		core.Name = "Core" .. index
		core.CFrame = CFrame.new(base + V(0, (segment[1] + segment[2]) / 2, 0))
			* CFrame.Angles(0, 0, math.pi / 2)
	end
	-- Tür (Bogen aus Planken) mit Stufen, darüber kleine Fenster
	local doorOut = V(math.cos(frontAngle), 0, math.sin(frontAngle))
	local doorSide = V(-doorOut.Z, 0, doorOut.X)
	for i = -1, 1 do
		local plank = add(
			piece(
				kit,
				Enum.PartType.Block,
				V(1.15, 5.6, 0.5),
				vary(random, rgb(70, 46, 34), 0.08),
				Enum.Material.Wood,
				"SF_Wood"
			)
		)
		local position = base + V(0, foot + 2.8, 0) + doorOut * 7.95 + doorSide * i * 1.18
		plank.CFrame = CFrame.lookAt(position, position + doorOut)
	end
	local arch = add(
		piece(kit, Enum.PartType.Cylinder, V(0.6, 3.6, 3.6), rgb(62, 40, 30), Enum.Material.Wood, "SF_Wood")
	)
	arch.CFrame = CFrame.lookAt(
		base + V(0, foot + 5.6, 0) + doorOut * 7.92,
		base + V(0, foot + 5.6, 0) + doorOut * 9
	) * CFrame.Angles(0, math.pi / 2, 0)
	for step = 0, 1 do
		local stone = add(
			piece(
				kit,
				Enum.PartType.Block,
				V(5.2 - step, 0.8, 2.4),
				rgb(120, 114, 124),
				Enum.Material.Slate,
				"SF_Stone"
			)
		)
		local position = base + V(0, foot - 0.15 - step * 0.75, 0) + doorOut * (10.6 + step * 1.6)
		stone.CFrame = CFrame.lookAt(position, position + doorOut)
	end
	for index, y in { 24, 36, 48 } do
		local angle = frontAngle + (index - 2) * 0.55
		local out = V(math.cos(angle), 0, math.sin(angle))
		local r = radiusAt(y)
		local window = add(
			piece(kit, Enum.PartType.Block, V(1.5, 2.3, 0.5), rgb(22, 20, 34), Enum.Material.SmoothPlastic)
		)
		local position = base + V(0, y, 0) + out * (r + 0.05)
		window.CFrame = CFrame.lookAt(position, position + out)
		local lintel = add(
			piece(
				kit,
				Enum.PartType.Block,
				V(2.3, 0.45, 0.7),
				rgb(140, 132, 140),
				Enum.Material.Slate,
				"SF_Stone"
			)
		)
		lintel.CFrame = CFrame.lookAt(position + V(0, 1.4, 0) + out * 0.15, position + V(0, 1.4, 0) + out * 2)
	end

	-- Galerie: Plattform, Konsolen, Geländer
	local gallery = top + 0.5
	local platform = add(
		piece(kit, Enum.PartType.Cylinder, V(1, 17.6, 17.6), rgb(54, 50, 60), Enum.Material.Metal, "SF_Iron")
	)
	platform.CFrame = CFrame.new(base + V(0, gallery - 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	for k = 0, 9 do
		local angle = k / 10 * math.pi * 2
		local out = V(math.cos(angle), 0, math.sin(angle))
		local bracket = add(Instance.new("WedgePart"))
		bracket.Anchored = true
		bracket.CanCollide = false
		bracket.CanQuery = false
		bracket.CanTouch = false
		bracket.CastShadow = false
		bracket.Material = Enum.Material.Metal
		bracket.MaterialVariant = "SF_Iron"
		bracket.Color = rgb(48, 44, 54)
		bracket.Size = V(0.6, 3, 3.2)
		local position = base + V(0, gallery - 2.6, 0) + out * 7.1
		bracket.CFrame = CFrame.lookAt(position, position - out) * CFrame.Angles(0, 0, math.pi)
		bracket.Parent = kit.folder
	end
	local posts = 16
	local railRadius = 8.3
	local function gap(angle: number): boolean
		if not open then
			return false
		end
		local direction = V(math.cos(angle), 0, math.sin(angle))
		return direction:Dot(V(open.X, 0, open.Z).Unit) > math.cos(math.rad(42))
	end
	for k = 0, posts - 1 do
		local angle = k / posts * math.pi * 2
		local out = V(math.cos(angle), 0, math.sin(angle))
		local step = math.pi * 2 / posts
		local missing = gap(angle + step / 2)
		if not (missing and gap(angle - step / 2)) then
			local post = add(
				piece(
					kit,
					Enum.PartType.Block,
					V(0.32, 3, 0.32),
					rgb(40, 38, 46),
					Enum.Material.Metal,
					"SF_Iron"
				)
			)
			post.Position = base + V(0, gallery + 1.5, 0) + out * railRadius
		end
		local nextAngle = (k + 1) / posts * math.pi * 2
		local a = base + out * railRadius
		local b = base + V(math.cos(nextAngle), 0, math.sin(nextAngle)) * railRadius
		for _, h in if missing then {} else { 2.9, 1.5 } do
			local rail = add(
				piece(
					kit,
					Enum.PartType.Block,
					V(0.24, 0.24, (b - a).Magnitude + 0.2),
					rgb(40, 38, 46),
					Enum.Material.Metal,
					"SF_Iron"
				)
			)
			rail.CFrame = CFrame.lookAt((a + b) / 2 + V(0, gallery + h, 0), b + V(0, gallery + h, 0))
		end
	end

	-- Laternenhaus: Sockel, Glas, Sprossen, gestufte Kuppel, Kugel und Spitze
	local wall = add(
		piece(kit, Enum.PartType.Cylinder, V(1.8, 9.6, 9.6), rgb(150, 54, 50), Enum.Material.Metal, "SF_Iron")
	)
	wall.CFrame = CFrame.new(base + V(0, gallery + 0.9, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	local paneCount = 8
	for k = 0, paneCount - 1 do
		local angle = (k + 0.5) / paneCount * math.pi * 2
		local out = V(math.cos(angle), 0, math.sin(angle))
		local pane = add(Fx.part(kit, Enum.PartType.Block, V(3.5, 6.2, 0.2), rgb(190, 225, 245), 0.6))
		pane.Material = Enum.Material.Glass
		local position = base + V(0, gallery + 4.9, 0) + out * 4.25
		pane.CFrame = CFrame.lookAt(position, position + out)
		local cornerAngle = k / paneCount * math.pi * 2
		local corner = V(math.cos(cornerAngle), 0, math.sin(cornerAngle))
		local mullion = add(
			piece(
				kit,
				Enum.PartType.Block,
				V(0.36, 6.4, 0.36),
				rgb(36, 34, 42),
				Enum.Material.Metal,
				"SF_Iron"
			)
		)
		mullion.Position = base + V(0, gallery + 4.9, 0) + corner * 4.55
	end
	local roofY = gallery + 8.2
	for index, step in { { 5.6, 0.8 }, { 4.6, 0.9 }, { 3.5, 0.9 }, { 2.4, 0.9 }, { 1.3, 0.8 } } do
		local disc = add(
			piece(
				kit,
				Enum.PartType.Cylinder,
				V(step[2], step[1] * 2, step[1] * 2),
				rgb(130, 48, 44):Lerp(rgb(70, 30, 34), index / 6),
				Enum.Material.Metal,
				"SF_Iron"
			)
		)
		disc.CFrame = CFrame.new(base + V(0, roofY + step[2] / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		roofY += step[2]
	end
	local ball = add(
		piece(kit, Enum.PartType.Ball, V(1.6, 1.6, 1.6), rgb(196, 150, 70), Enum.Material.Metal, "SF_Brass")
	)
	ball.Position = base + V(0, roofY + 0.6, 0)
	local spike = add(
		piece(kit, Enum.PartType.Block, V(0.25, 2.4, 0.25), rgb(40, 38, 46), Enum.Material.Metal, "SF_Iron")
	)
	spike.Position = base + V(0, roofY + 2.4, 0)

	-- Leuchtfeuer
	local lamp = base + V(0, gallery + 4.4, 0)
	local brazier =
		add(piece(kit, Enum.PartType.Cylinder, V(1.2, 3, 3), rgb(46, 42, 50), Enum.Material.Metal, "SF_Iron"))
	brazier.CFrame = CFrame.new(lamp - V(0, 1.6, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	local stand = add(
		piece(kit, Enum.PartType.Block, V(0.6, 2.4, 0.6), rgb(40, 38, 46), Enum.Material.Metal, "SF_Iron")
	)
	stand.Position = lamp - V(0, 3.2, 0)
	local core = add(Fx.part(kit, Enum.PartType.Ball, V(2, 2, 2), rgb(40, 32, 30), 0))
	core.Position = lamp - V(0, 0.6, 0)
	local holder = add(Fx.holder(kit, lamp - V(0, 0.4, 0), V(1.6, 0.5, 1.6)))
	local glow = Fx.glow(holder, GLOW, 30, rgb(255, 214, 140), 1)
	local glowImage = Fx.image(glow)
	local fireLight = light(holder, rgb(255, 200, 130), 80, 0)
	local flame = Fx.emitter(holder, {
		Texture = FLAME,
		Color = ColorSequence.new(rgb(255, 236, 160), rgb(255, 140, 60)),
		LightEmission = 1,
		Size = sequence({ { 0, 1.4 }, { 0.5, 2.2 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(12, 12),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	local sparks = Fx.emitter(holder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(rgb(255, 230, 170)),
		LightEmission = 1,
		Size = sequence({ { 0, 0.4 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(40, 40),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V(0, 2, 0),
	})
	local smoke = Fx.emitter(holder, {
		Texture = PUFF,
		Color = ColorSequence.new(rgb(120, 116, 130), rgb(60, 58, 70)),
		LightEmission = 0,
		LightInfluence = 0.6,
		Size = sequence({ { 0, 0.8 }, { 1, 4 } }),
		Transparency = sequence({ { 0, 0.6 }, { 1, 1 } }),
		Lifetime = NumberRange.new(2, 3.2),
		Speed = NumberRange.new(1, 2),
		SpreadAngle = Vector2.new(10, 10),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V(0.4, 0.6, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-20, 20),
	})
	-- zwei Lichtkegel, die kreisen
	type Cone = { tip: Attachment, beam: Beam, offset: number }
	local cones: { Cone } = {}
	local origin = Fx.point(kit, lamp)
	for i = 0, 1 do
		local tip = Fx.point(kit, lamp + V(0, 0, 200))
		local beam = Fx.beam(origin, tip, 1, rgb(255, 232, 180), sequence({ { 0, 0.35 }, { 1, 1 } }))
		beam.Texture = GLOW
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Segments = 10
		beam.Width0 = 2.5
		beam.Width1 = 46
		beam.Enabled = false
		table.insert(cones, { tip = tip, beam = beam, offset = i * math.pi })
	end

	local self = {
		fire = 0,
		flicker = 0,
		beams = 0,
		smoke = 1,
		lamp = lamp,
		gallery = base.Y + gallery,
		axis = base,
	} :: any
	self.kidSpot = function(angle: number): Vector3
		return base + V(math.cos(angle) * 6.6, gallery + 1, math.sin(angle) * 6.6)
	end
	local shownCones = -1
	self.update = function(t: number, _dt: number)
		local flicker = self.flicker
		local wobble = 1
		if flicker > 0 then
			-- stockendes Feuer: kurze Aussetzer, dann wieder auf
			local n = math.noise(t * 11, 7.7)
			wobble = if n > 0.15 - flicker * 0.3 then 0.25 else 1
			wobble *= 0.85 + 0.15 * math.sin(t * 31)
		end
		local fire = math.clamp(self.fire * wobble, 0, 1.4)
		core.Color = rgb(40, 32, 30):Lerp(rgb(255, 210, 130), math.clamp(fire, 0, 1))
		glowImage.ImageTransparency = 1 - math.clamp(fire, 0, 1) * 0.7
		glow.Size = UDim2.fromScale(18 + fire * 18, 18 + fire * 18)
		fireLight.Brightness = fire * 5
		flame.Rate = 34 * Fx.amount() * math.clamp(fire, 0, 1)
		sparks.Rate = 10 * Fx.amount() * math.clamp(fire, 0, 1)
		smoke.Rate = 5 * Fx.amount() * self.smoke
		local strength = self.beams
		for _, cone in cones do
			cone.beam.Enabled = strength > 0.01
			if strength > 0.01 then
				local angle = t * 0.9 + cone.offset
				cone.tip.Position = lamp + V(math.cos(angle) * 230, -18, math.sin(angle) * 230)
			end
		end
		if math.abs(strength - shownCones) > 0.01 then
			shownCones = strength
			for _, cone in cones do
				cone.beam.Transparency =
					sequence({ { 0, 1 - strength * 0.65 }, { 0.6, 1 - strength * 0.2 }, { 1, 1 } })
			end
		end
	end
	self.destroy = function()
		for _, part in parts do
			part:Destroy()
		end
		origin:Destroy()
		for _, cone in cones do
			cone.tip:Destroy()
		end
	end
	return self :: Lighthouse
end

---------------------------------------------------------------------------
-- Das Schattenschiff
---------------------------------------------------------------------------

export type Ship = Fx.Effect & {
	cframe: CFrame, -- Lage: Mitte auf der Wasserlinie, Bug zeigt nach -Z
	billow: number, -- 0..1.6 wie sehr sich die Segel blähen
	lantern: number, -- 0..1 violette Laternen
	wheel: number, -- Drehung des Steuerrads (Bogenmaß)
	swing: number, -- Pendeln des Käfigs (Bogenmaß)
	wake: number, -- 0..1 Bug- und Heckwelle
	active: boolean, -- false: nichts bewegen (nicht im Bild)
	point: (localPosition: Vector3) -> Vector3,
	cage: () -> CFrame, -- Mitte des Käfigs (Welt)
	helm: Vector3, -- Platz am Steuer (Schiff)
	cageTip: Vector3, -- Spitze des Bugspriets (Schiff)
}

local HALF = 42

local function halfWidth(u: number): number
	if u < 0 then
		return 11 * math.sqrt(math.max(0, 1 - u * u))
	end
	return 11 * (1 - 0.45 * u * u * u)
end

local function gunwale(u: number): number
	return 6 + 2.6 * u * u
end

local function keel(u: number): number
	return -5 + 3.5 * u ^ 4
end

-- Punkt der Bordwand: u = -1 (Bug) .. 1 (Heck), f = 0 (Kiel) .. 1 (Reling), side = -1 / 1
local function hull(u: number, f: number, side: number): Vector3
	local g = math.sin(f * math.pi / 2) ^ 0.55 * (1 + 0.05 * f)
	return V(side * halfWidth(u) * g, keel(u) + f * (gunwale(u) - keel(u)), u * HALF)
end

function Set.ship(kit: Fx.Kit): Ship
	local random = Random.new(53)
	type Entry = { part: BasePart, offset: CFrame }
	local entries: { Entry } = {}
	-- Teile, deren Lage am Schiff sich jedes Bild ändert (Segel, Fetzen, Zeichen, Steuerrad)
	local dynamic: { [BasePart]: CFrame } = {}

	local root = Fx.holder(kit, V(0, -5000, 0))
	root.Name = "ShipRoot"
	table.insert(entries, { part = root, offset = CFrame.identity })

	local function place(part: BasePart, offset: CFrame)
		table.insert(entries, { part = part, offset = offset })
	end
	local function block(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		variant: string?
	): Part
		local part = piece(kit, Enum.PartType.Block, size, color, material or Enum.Material.Wood, variant)
		place(part, offset)
		return part
	end
	local function cylinder(
		length: number,
		diameter: number,
		offset: CFrame,
		color: Color3,
		variant: string?
	): Part
		local part = piece(
			kit,
			Enum.PartType.Cylinder,
			V(length, diameter, diameter),
			color,
			Enum.Material.Wood,
			variant or "SF_Wood"
		)
		place(part, offset)
		return part
	end
	local function between(
		a: Vector3,
		b: Vector3,
		thickness: Vector2,
		color: Color3,
		material: Enum.Material?,
		variant: string?
	): Part
		local length = (b - a).Magnitude
		return block(
			V(thickness.X, thickness.Y, length),
			CFrame.lookAt((a + b) / 2, b),
			color,
			material,
			variant
		)
	end

	local HULL = rgb(40, 28, 52)
	local WALE = rgb(62, 38, 88)
	local DARK = rgb(26, 18, 34)
	local DECK = rgb(58, 44, 52)
	local VIOLET = rgb(170, 90, 255)

	-- Rumpf: Plankengänge entlang der Spantenkurve
	local strakes = 6
	local segments = 12
	for side = -1, 1, 2 do
		for k = 0, strakes - 1 do
			local f0, f1 = k / strakes, (k + 1) / strakes
			for i = 0, segments - 1 do
				local u0, u1 = -1 + 2 * i / segments, -1 + 2 * (i + 1) / segments
				local a, b = hull(u0, f0, side), hull(u1, f0, side)
				local c, d = hull(u0, f1, side), hull(u1, f1, side)
				local along = ((b + d) - (a + c)) / 2
				local up = ((c + d) - (a + b)) / 2
				if along.Magnitude < 0.05 or up.Magnitude < 0.05 then
					continue
				end
				local x = along.Unit
				local y = (up - x * up:Dot(x)).Unit
				local center = (a + b + c + d) / 4
				local color = vary(random, if k == strakes - 1 then WALE else HULL, 0.09)
				block(
					V(along.Magnitude * 1.05 + 0.3, up.Magnitude * 1.14, 0.7),
					CFrame.fromMatrix(center, x, y),
					color,
					Enum.Material.Wood,
					"SF_Wood"
				)
			end
			-- Reling oben drauf und die violette Naht darunter
		end
		for i = 0, segments - 1 do
			local u0, u1 = -1 + 2 * i / segments, -1 + 2 * (i + 1) / segments
			local a, b = hull(u0, 1, side), hull(u1, 1, side)
			between(
				a + V(0, 0.35, 0),
				b + V(0, 0.35, 0),
				Vector2.new(1.3, 0.7),
				vary(random, DARK, 0.05),
				Enum.Material.Wood,
				"SF_Wood"
			)
			local outward = V(side * 0.55, -0.9, 0)
			local seam =
				between(a + outward, b + outward, Vector2.new(0.24, 0.24), VIOLET, Enum.Material.Neon)
			seam.Name = "Seam"
		end
	end
	-- Kiel
	between(
		V(0, keel(-0.95) - 0.3, -HALF * 0.97),
		V(0, keel(0.95) - 0.3, HALF * 0.97),
		Vector2.new(1, 1.2),
		DARK,
		Enum.Material.Wood,
		"SF_Wood"
	)

	-- Deck: Planken längs, je Bahn in Stücken (folgen dem Sprung des Decks)
	local function deckY(u: number): number
		return gunwale(u) - 1.4
	end
	for lane = -4, 4 do
		local x = lane * 2
		for s = 0, 3 do
			local u0 = -0.82 + s * (1.32 / 4)
			local u1 = u0 + 1.32 / 4
			local limit = math.min(halfWidth(u0), halfWidth(u1)) * 0.92
			if math.abs(x) + 1 > limit then
				continue
			end
			local a = V(x, deckY(u0), u0 * HALF)
			local b = V(x, deckY(u1), u1 * HALF)
			between(a, b, Vector2.new(1.95, 0.4), vary(random, DECK, 0.08), Enum.Material.Wood, "SF_Wood")
		end
	end
	-- Achterdeck (erhöht) mit Stirnwand
	local quarterTop = gunwale(0.75) + 1
	for lane = -3, 3 do
		local x = lane * 2.6
		local zEnd = if math.abs(lane) <= 2 then 41 else 31
		block(
			V(2.5, 0.45, zEnd - 21),
			CFrame.new(x, quarterTop, (21 + zEnd) / 2),
			vary(random, DECK, 0.08),
			Enum.Material.Wood,
			"SF_Wood"
		)
	end
	for row = 0, 2 do
		block(
			V(19.6, 1.2, 0.5),
			CFrame.new(0, deckY(0.5) + 0.6 + row * 1.15, 21),
			vary(random, HULL, 0.07),
			Enum.Material.Wood,
			"SF_Wood"
		)
	end
	-- Reling des Achterdecks
	for side = -1, 1, 2 do
		local last: Vector3? = nil
		for i = 0, 4 do
			local z = 21 + i * 5
			local post = V(side * (halfWidth(z / HALF) - 0.8), quarterTop + 1.2, z)
			block(V(0.4, 2.4, 0.4), CFrame.new(post), DARK)
			if last then
				between(
					last + V(0, 1.2, 0),
					post + V(0, 1.2, 0),
					Vector2.new(0.45, 0.45),
					DARK,
					Enum.Material.Wood,
					"SF_Wood"
				)
			end
			last = post
		end
	end
	-- Heckspiegel mit violett glimmenden Fenstern
	for row = 0, 4 do
		block(
			V(12.6 - row * 0.3, 2.6, 0.6),
			CFrame.new(0, keel(1) + 4 + row * 2.4, HALF + 0.2),
			vary(random, HULL, 0.07),
			Enum.Material.Wood,
			"SF_Wood"
		)
	end
	for i = -1, 1 do
		local window = block(
			V(1.6, 1.8, 0.3),
			CFrame.new(i * 3.2, quarterTop - 2.2, HALF + 0.6),
			VIOLET,
			Enum.Material.Neon
		)
		window.Transparency = 0.15
	end
	-- Vorschiff (kleine Back)
	local foreTop = gunwale(-0.8) + 0.6
	for lane = -2, 2 do
		block(
			V(2.4, 0.45, 10),
			CFrame.new(lane * 2.5, foreTop, -33),
			vary(random, DECK, 0.08),
			Enum.Material.Wood,
			"SF_Wood"
		)
	end
	block(
		V(13, 2.2, 0.5),
		CFrame.new(0, foreTop - 1.1, -28),
		vary(random, HULL, 0.06),
		Enum.Material.Wood,
		"SF_Wood"
	)

	-- Masten mit Eisenringen, Rahen, Ausguck
	local MASTS = {
		{
			z = -22,
			bottom = deckY(-0.52),
			top = 54,
			diameter = 1.3,
			yards = { { 22, 22, 15 }, { 37, 17, 13 } },
		},
		{ z = 0, bottom = deckY(0), top = 64, diameter = 1.6, yards = { { 25, 26, 18 }, { 45, 20, 17 } } },
	}
	local MAST = rgb(48, 34, 30)
	type SailPanel = {
		part: Part,
		yardY: number,
		z: number,
		height: number,
		k: number,
		count: number,
		phase: number,
	}
	local panels: { SailPanel } = {}
	local tatters: { { part: Part, panel: SailPanel, x: number, length: number } } = {}
	local emblemPanel: SailPanel? = nil
	for mastIndex, mast in MASTS do
		local length = mast.top - mast.bottom
		cylinder(
			length,
			mast.diameter,
			CFrame.new(0, mast.bottom + length / 2, mast.z) * CFrame.Angles(0, 0, math.pi / 2),
			MAST
		)
		for _, h in { 0.25, 0.5, 0.75 } do
			local band = piece(
				kit,
				Enum.PartType.Cylinder,
				V(0.5, mast.diameter + 0.35, mast.diameter + 0.35),
				rgb(40, 38, 46),
				Enum.Material.Metal,
				"SF_Iron"
			)
			place(band, CFrame.new(0, mast.bottom + length * h, mast.z) * CFrame.Angles(0, 0, math.pi / 2))
		end
		if mastIndex == 2 then
			-- Ausguck
			local nest = piece(kit, Enum.PartType.Cylinder, V(1.6, 5, 5), DARK, Enum.Material.Wood, "SF_Wood")
			place(nest, CFrame.new(0, 54, mast.z) * CFrame.Angles(0, 0, math.pi / 2))
		end
		for yardIndex, yard in mast.yards do
			local y, width, height = yard[1], yard[2], yard[3]
			cylinder(width, 0.7, CFrame.new(0, y, mast.z), MAST)
			-- Segel: vier Bahnen, die sich nach vorn blähen
			local count = 4
			for k = 1, count do
				local panelWidth = width * 0.92 * (1 - 0.05 * (k - 1))
				local part = piece(
					kit,
					Enum.PartType.Block,
					V(panelWidth, height / count + 0.25, 0.3),
					vary(random, rgb(26, 20, 36), 0.06),
					Enum.Material.Fabric,
					"SF_Cloth"
				)
				local panel = {
					part = part,
					yardY = y - 0.5,
					z = mast.z,
					height = height,
					k = k,
					count = count,
					phase = mastIndex * 1.3 + yardIndex * 0.7,
				}
				table.insert(panels, panel)
				place(part, CFrame.identity)
				if mastIndex == 2 and yardIndex == 1 and k == 2 then
					emblemPanel = panel
				end
				-- Fetzen am unteren Saum
				if k == count and yardIndex == 1 then
					for _, x in { -0.32, 0.05, 0.36 } do
						local tatter = piece(
							kit,
							Enum.PartType.Block,
							V(panelWidth * 0.14, 1, 0.25),
							vary(random, rgb(22, 16, 30), 0.05),
							Enum.Material.Fabric,
							"SF_Cloth"
						)
						local tatterLength = random:NextNumber(1.2, 2.6)
						tatter.Size = V(panelWidth * 0.14, tatterLength, 0.25)
						place(tatter, CFrame.identity)
						table.insert(
							tatters,
							{ part = tatter, panel = panel, x = x * panelWidth, length = tatterLength }
						)
					end
				end
			end
		end
	end
	-- Zeichen auf dem Großsegel: ein violetter Mond (beidseitig)
	local emblem: Part? = nil
	local moon = Icons.Moon and Icons.Moon.Mono or ""
	if emblemPanel and moon ~= "" then
		local part = Fx.part(kit, Enum.PartType.Block, V(6.5, 6.5, 0.1), WHITE, 1)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.LightInfluence = 0
			gui.Brightness = 1.6
			gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			gui.CanvasSize = Vector2.new(256, 256)
			gui.Adornee = part
			local image = Instance.new("ImageLabel")
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.Image = moon
			image.ImageColor3 = VIOLET
			image.ImageTransparency = 0.15
			image.Parent = gui
			gui.Parent = part
		end
		place(part, CFrame.identity)
		emblem = part
	end

	-- Bugspriet und Klüver
	local sprietFrom = V(0, gunwale(-0.95) + 0.5, -HALF * 0.95)
	local cageTip = V(0, 19, -63)
	between(sprietFrom, cageTip, Vector2.new(1, 1), MAST, Enum.Material.Wood, "SF_Wood")
	for _, wedge in triangle(V(0, 40, -22.6), cageTip + V(0, -0.6, 3), V(0, foreTop + 1, -36), 0.3) do
		local part = Instance.new("WedgePart")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Fabric
		part.MaterialVariant = "SF_Cloth"
		part.Color = rgb(30, 22, 40)
		part.Size = wedge.size
		part.Parent = kit.folder
		place(part, wedge.cframe)
	end

	-- Steuerrad (dreht sich)
	local helmCenter = V(0, quarterTop + 2.6, 25)
	block(V(0.7, 2.4, 0.7), CFrame.new(helmCenter.X, quarterTop + 1.2, helmCenter.Z + 0.4), DARK)
	local wheelParts: { { part: Part, local_: CFrame } } = {}
	local function wheelPiece(part: Part, offset: CFrame)
		place(part, CFrame.identity)
		table.insert(wheelParts, { part = part, local_ = offset })
	end
	for k = 0, 7 do
		local angle = k / 8 * math.pi * 2
		local spoke = piece(
			kit,
			Enum.PartType.Block,
			V(0.22, 2.6, 0.22),
			rgb(96, 64, 44),
			Enum.Material.Wood,
			"SF_Wood"
		)
		wheelPiece(spoke, CFrame.Angles(0, 0, angle) * CFrame.new(0, 1.3, 0))
		local rim =
			piece(kit, Enum.PartType.Block, V(1.3, 0.3, 0.3), rgb(80, 52, 38), Enum.Material.Wood, "SF_Wood")
		wheelPiece(rim, CFrame.Angles(0, 0, angle + math.pi / 8) * CFrame.new(0, 1.6, 0))
	end
	local hub = piece(
		kit,
		Enum.PartType.Cylinder,
		V(0.6, 0.8, 0.8),
		rgb(196, 150, 70),
		Enum.Material.Metal,
		"SF_Brass"
	)
	wheelPiece(hub, CFrame.Angles(0, math.pi / 2, 0))

	-- Laternen: violettes Glimmen in einem Eisengestell
	type Lantern = { glow: ImageLabel, light: PointLight, core: Part }
	local lanterns: { Lantern } = {}
	local function lantern(at: Vector3, size: number)
		for corner = 0, 3 do
			local angle = corner / 4 * math.pi * 2 + math.pi / 4
			block(
				V(0.22, size * 1.6, 0.22),
				CFrame.new(at + V(math.cos(angle), 0, math.sin(angle)) * size * 0.55),
				rgb(30, 28, 36),
				Enum.Material.Metal,
				"SF_Iron"
			)
		end
		block(
			V(size * 1.3, 0.3, size * 1.3),
			CFrame.new(at + V(0, size * 0.85, 0)),
			rgb(30, 28, 36),
			Enum.Material.Metal,
			"SF_Iron"
		)
		block(
			V(size * 0.5, 0.5, size * 0.5),
			CFrame.new(at + V(0, size * 1.15, 0)),
			rgb(30, 28, 36),
			Enum.Material.Metal,
			"SF_Iron"
		)
		local core = block(V(size * 0.8, size * 1.2, size * 0.8), CFrame.new(at), VIOLET, Enum.Material.Neon)
		local gui = Fx.glow(core, GLOW, size * 9, rgb(180, 110, 255), 1)
		table.insert(
			lanterns,
			{ glow = Fx.image(gui), light = light(core, rgb(170, 100, 255), 46, 0), core = core }
		)
	end
	lantern(V(0, quarterTop + 6.2, 40.6), 1.6)
	block(V(0.4, 4.6, 0.4), CFrame.new(0, quarterTop + 2.6, 40.6), DARK)
	lantern(V(0, foreTop + 3.2, -36.5), 1.2)
	block(V(0.35, 2.4, 0.35), CFrame.new(0, foreTop + 1.2, -36.5), DARK)

	-- Takelage (dünne dunkle Taue, hängen am Schiff)
	local function anchorAt(position: Vector3): Attachment
		local attachment = Instance.new("Attachment")
		attachment.Position = position
		attachment.Parent = root
		return attachment
	end
	local ropes = {
		{ V(0, 63, 0), V(0, quarterTop + 2.4, 40) },
		{ V(0, 63, 0), V(0, 53, -22) },
		{ V(0, 53, -22), cageTip },
		{ V(0, 40, -22), V(0, foreTop + 1, -38) },
		{ V(0, 46, 0), V(-9.6, gunwale(0) + 0.4, 2) },
		{ V(0, 46, 0), V(9.6, gunwale(0) + 0.4, 2) },
		{ V(0, 46, 0), V(-9.3, gunwale(0.1) + 0.4, 6) },
		{ V(0, 46, 0), V(9.3, gunwale(0.1) + 0.4, 6) },
		{ V(0, 38, -22), V(-8.4, gunwale(-0.52) + 0.4, -20) },
		{ V(0, 38, -22), V(8.4, gunwale(-0.52) + 0.4, -20) },
		{ V(-13, 25, 0), V(-9.4, gunwale(0.2) + 0.4, 10) },
		{ V(13, 25, 0), V(9.4, gunwale(0.2) + 0.4, 10) },
	}
	for _, rope in ropes do
		local beam =
			Fx.beam(anchorAt(rope[1]), anchorAt(rope[2]), 0.16, rgb(34, 28, 44), NumberSequence.new(0))
		beam.LightEmission = 0
		beam.LightInfluence = 1
	end

	-- Bug- und Heckwelle
	local bowHolder = Fx.holder(kit, V(0, -5000, 0), V(6, 1, 3))
	place(bowHolder, CFrame.new(0, 0.6, -HALF + 2))
	local bowSpray = Fx.emitter(bowHolder, {
		Texture = PUFF,
		Color = ColorSequence.new(rgb(200, 220, 255), rgb(150, 120, 220)),
		LightEmission = 0.3,
		LightInfluence = 0.5,
		Size = sequence({ { 0, 1.5 }, { 1, 5 } }),
		Transparency = sequence({ { 0, 0.35 }, { 1, 1 } }),
		Lifetime = NumberRange.new(0.8, 1.5),
		Speed = NumberRange.new(3, 7),
		SpreadAngle = Vector2.new(60, 25),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V(0, -8, 0),
		Rotation = NumberRange.new(0, 360),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	local sternHolder = Fx.holder(kit, V(0, -5000, 0), V(10, 1, 4))
	place(sternHolder, CFrame.new(0, 0.4, HALF + 2))
	local sternWake = Fx.emitter(sternHolder, {
		Texture = PUFF,
		Color = ColorSequence.new(rgb(120, 80, 200), rgb(20, 12, 40)),
		LightEmission = 0.15,
		Size = sequence({ { 0, 2 }, { 1, 6 } }),
		Transparency = sequence({ { 0, 0.55 }, { 1, 1 } }),
		Lifetime = NumberRange.new(2.4, 3.6),
		Speed = NumberRange.new(0.5, 1.5),
		SpreadAngle = Vector2.new(70, 10),
		EmissionDirection = Enum.NormalId.Back,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-15, 15),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})

	-- Käfig am Bugspriet (Vorlage), sonst Schattenstäbe aus der Eröffnung
	local cageScale = 1.3
	local cageModel: Model? = nil
	local props = ReplicatedStorage:FindFirstChild("CutsceneProps")
	local template = props and props:FindFirstChild("HangingCage")
	if template and template:IsA("Model") then
		local model = template:Clone()
		model:ScaleTo(cageScale)
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				descendant.CastShadow = false
			end
		end
		model.Parent = kit.folder
		cageModel = model
	end
	local fallbackCage = if cageModel then nil else Fx.cage(kit, 3.4)
	local cageDrop = 7.285 * cageScale

	local parts: { BasePart } = table.create(#entries)
	local frames: { CFrame } = table.create(#entries)
	local self = {
		cframe = CFrame.new(0, -5000, 0),
		billow = 1,
		lantern = 1,
		wheel = 0,
		swing = 0,
		wake = 0,
		active = true,
		helm = helmCenter + V(0, -2.6, 5),
		cageTip = cageTip,
	} :: any
	self.point = function(localPosition: Vector3): Vector3
		return (self.cframe :: CFrame) * localPosition
	end
	local function cagePivot(): CFrame
		return (self.cframe :: CFrame) * CFrame.new(cageTip) * CFrame.Angles(self.swing * 0.4, 0, self.swing)
	end
	self.cage = function(): CFrame
		return cagePivot() * CFrame.new(0, -cageDrop, 0)
	end
	local wasActive = true
	self.update = function(t: number, _dt: number)
		if not self.active then
			if wasActive then
				wasActive = false
				-- (weit weg parken: nichts mehr bewegen, solange es nicht im Bild ist)
				self.cframe = CFrame.new(0, -5000, 0)
			else
				return
			end
		else
			wasActive = true
		end
		local ship: CFrame = self.cframe
		-- Segel: Bauch nach vorn (−Z), mit Atem im Wind
		for _, panel in panels do
			local belly = (1.2 + self.billow * 2.6) * (1 + 0.12 * math.sin(t * 1.4 + panel.phase))
			local s = (panel.k - 0.5) / panel.count
			local z = -belly * math.sin(math.pi * s)
			local slope = belly * math.pi * math.cos(math.pi * s) / panel.height
			local y = panel.yardY - s * panel.height
			dynamic[panel.part] = CFrame.new(0, y, panel.z + z) * CFrame.Angles(math.atan(slope), 0, 0)
		end
		for _, tatter in tatters do
			local panel = tatter.panel
			local swing = math.sin(t * 2.6 + tatter.x) * 0.25
			local panelFrame = dynamic[panel.part]
			if panelFrame then
				dynamic[tatter.part] = panelFrame
					* CFrame.new(tatter.x, -panel.height / panel.count / 2, 0)
					* CFrame.Angles(swing, 0, 0)
					* CFrame.new(0, -tatter.length / 2, 0)
			end
		end
		if emblem and emblemPanel then
			local panelFrame = dynamic[emblemPanel.part]
			if panelFrame then
				dynamic[emblem] = panelFrame * CFrame.new(0, -1.2, -0.45)
			end
		end
		local wheelBase = CFrame.new(helmCenter) * CFrame.Angles(0, 0, self.wheel)
		for _, entry in wheelParts do
			dynamic[entry.part] = wheelBase * entry.local_
		end
		table.clear(parts)
		table.clear(frames)
		for _, entry in entries do
			local own = dynamic[entry.part]
			table.insert(parts, entry.part)
			table.insert(frames, ship * (own or entry.offset))
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		local glowAmount = self.lantern * (0.85 + 0.15 * math.sin(t * 5.3))
		for _, lamp in lanterns do
			lamp.glow.ImageTransparency = 1 - glowAmount * 0.6
			lamp.light.Brightness = glowAmount * 3
			lamp.core.Transparency = 0.1 + (1 - self.lantern) * 0.6
		end
		bowSpray.Rate = 14 * Fx.amount() * self.wake
		sternWake.Rate = 8 * Fx.amount() * self.wake
		local pivot = cagePivot()
		if cageModel then
			cageModel:PivotTo(pivot)
		elseif fallbackCage then
			fallbackCage.center = (pivot * CFrame.new(0, -cageDrop, 0)).Position
			fallbackCage.close = 1
			fallbackCage.update(t, 0)
		end
	end
	self.destroy = function()
		for _, entry in entries do
			entry.part:Destroy()
		end
		if cageModel then
			cageModel:Destroy()
		end
		if fallbackCage then
			fallbackCage.destroy()
		end
	end
	return self :: Ship
end

---------------------------------------------------------------------------
-- Der Sternenwal
---------------------------------------------------------------------------

export type Whale = Fx.Effect & {
	cframe: CFrame, -- Lage der Körpermitte (Blick nach −Z)
	cascade: number, -- 0..1 Wasser, das vom Körper strömt
	visible: boolean,
	length: number, -- Länge des Körpers (Studs)
	point: (localPosition: Vector3) -> Vector3, -- Punkt am Körper (Einheiten: Studs)
}

function Set.whale(kit: Fx.Kit, scale: number): Whale
	local creatures = ReplicatedStorage:FindFirstChild("Creatures")
	local template = creatures and creatures:FindFirstChild("Starwhale")
	local model: Model
	local center: Vector3
	local length: number
	if template and template:IsA("Model") then
		model = template:Clone()
		model:ScaleTo(scale)
		local box, size = model:GetBoundingBox()
		center = model:GetPivot():PointToObjectSpace(box.Position)
		length = size.Z
	else
		-- Ersatz: ein runder Wal aus Teilen
		model = Instance.new("Model")
		local body = Fx.part(kit, Enum.PartType.Ball, V(3, 2.4, 4.3) * scale, rgb(60, 90, 160), 0)
		body.Material = Enum.Material.SmoothPlastic
		body.Parent = model
		local fin = Fx.part(kit, Enum.PartType.Block, V(3.4, 0.3, 1.2) * scale, rgb(50, 80, 150), 0)
		fin.Material = Enum.Material.SmoothPlastic
		fin.CFrame = CFrame.new(0, 0, 2.3 * scale)
		fin.Parent = model
		model.PrimaryPart = body
		center = Vector3.zero
		length = 4.3 * scale
	end
	local glowPart: BasePart? = nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = false
			if descendant.Material == Enum.Material.Neon and not glowPart then
				glowPart = descendant
			end
		end
	end
	model.Parent = kit.folder

	-- Wasser, das vom Körper strömt, und das Funkeln auf dem Rücken
	local cascadeHolder = Fx.holder(kit, V(0, -5000, 0), V(2.4, 1.6, 3.4) * scale)
	local cascade = Fx.emitter(cascadeHolder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(rgb(220, 245, 255), rgb(140, 210, 255)),
		LightEmission = 0.9,
		Size = sequence({ { 0, 0.9 }, { 1, 0.2 } }),
		Lifetime = NumberRange.new(1, 1.8),
		Speed = NumberRange.new(0, 2),
		Acceleration = V(0, -55, 0),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	local mist = Fx.emitter(cascadeHolder, {
		Texture = PUFF,
		Color = ColorSequence.new(rgb(200, 230, 255)),
		LightEmission = 0.25,
		LightInfluence = 0.5,
		Size = sequence({ { 0, 4 }, { 1, 10 } }),
		Transparency = sequence({ { 0, 0.55 }, { 1, 1 } }),
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(0, 2),
		Acceleration = V(0, -24, 0),
		Rotation = NumberRange.new(0, 360),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	if glowPart then
		Fx.emitter(glowPart, {
			Texture = STAR,
			Color = ColorSequence.new(rgb(255, 236, 170), rgb(255, 200, 120)),
			LightEmission = 1,
			Size = sequence({ { 0, 0 }, { 0.3, 1.6 }, { 1, 0 } }),
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(0.5, 2),
			SpreadAngle = Vector2.new(180, 180),
			Rate = 18 * Fx.amount(),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		})
		light(glowPart, rgb(255, 214, 140), 60, 1.6)
	end

	local self = {
		cframe = CFrame.new(0, -5000, 0),
		cascade = 0,
		visible = false,
		length = length,
	} :: any
	self.point = function(localPosition: Vector3): Vector3
		return (self.cframe :: CFrame) * localPosition
	end
	local shown = true
	self.update = function(_t: number, _dt: number)
		if not self.visible then
			if shown then
				shown = false
				model:PivotTo(CFrame.new(0, -5000, 0))
				cascade.Rate = 0
				mist.Rate = 0
			end
			return
		end
		shown = true
		local cf: CFrame = self.cframe
		model:PivotTo(cf * CFrame.new(-center))
		cascadeHolder.CFrame = cf
		cascade.Rate = 140 * Fx.amount() * self.cascade
		mist.Rate = 16 * Fx.amount() * self.cascade
	end
	self.destroy = function()
		model:Destroy()
		cascadeHolder:Destroy()
	end
	return self :: Whale
end

---------------------------------------------------------------------------
-- Die Vision: ein Sternbild aus Wellen mit einem Leuchtturm
---------------------------------------------------------------------------

export type Vision = Fx.Effect & {
	center: Vector3,
	facing: Vector3, -- Richtung zum Betrachter
	scale: number, -- Studs je Einheit
	reveal: number, -- 0..1 zeichnet die Linien nacheinander
	fade: number, -- 0..1 blendet aus
}

local VISION_POINTS: { Vector2 } = {}
local VISION_LINES: { { number } } = {}
do
	-- zwei Wellenlinien
	for row = 0, 1 do
		local first = #VISION_POINTS + 1
		for i = 0, 7 do
			local x = -4 + i * (8 / 7)
			local y = (row == 0 and 0.6 or -0.9) + math.sin(x * 1.35 + row * 1.2) * (row == 0 and 0.75 or 0.5)
			table.insert(VISION_POINTS, Vector2.new(x, y))
			if i > 0 then
				table.insert(VISION_LINES, { first + i - 1, first + i })
			end
		end
	end
	-- der Leuchtturm rechts
	local base = #VISION_POINTS
	for _, point in
		{
			Vector2.new(4.9, -1.6),
			Vector2.new(5.0, 1.2),
			Vector2.new(4.6, 1.8),
			Vector2.new(5.4, 1.8),
			Vector2.new(5.0, 2.6),
			Vector2.new(5.2, -1.6),
		}
	do
		table.insert(VISION_POINTS, point)
	end
	for _, pair in { { 1, 2 }, { 2, 3 }, { 2, 4 }, { 3, 5 }, { 4, 5 }, { 6, 2 } } do
		table.insert(VISION_LINES, { base + pair[1], base + pair[2] })
	end
	-- Lumis Stern hoch darüber
	table.insert(VISION_POINTS, Vector2.new(1.2, 3.1))
end

function Set.vision(kit: Fx.Kit): Vision
	local random = Random.new(29)
	type Point = {
		attachment: Attachment,
		gui: BillboardGui,
		label: ImageLabel,
		halo: ImageLabel,
		size: number,
		phase: number,
	}
	local points: { Point } = {}
	for index in VISION_POINTS do
		local attachment = Fx.point(kit, V(0, -5000, 0))
		local lumi = index == #VISION_POINTS
		local size = if lumi then 3.2 else random:NextNumber(1.6, 2.4)
		local color = if lumi then rgb(255, 160, 210) else rgb(190, 230, 255)
		local gui = Fx.glow(attachment, STAR, size, color, 1)
		local halo = Fx.glow(attachment, GLOW, size * 2.8, color, 1)
		table.insert(points, {
			attachment = attachment,
			gui = gui,
			label = Fx.image(gui),
			halo = Fx.image(halo),
			size = size,
			phase = random:NextNumber(0, math.pi * 2),
		})
	end
	type Line = { tip: Attachment, beam: Beam, from: number, to: number }
	local lines: { Line } = {}
	for _, pair in VISION_LINES do
		local tip = Fx.point(kit, V(0, -5000, 0))
		local beam = Fx.beam(points[pair[1]].attachment, tip, 0.25, rgb(170, 225, 255), NumberSequence.new(1))
		table.insert(lines, { tip = tip, beam = beam, from = pair[1], to = pair[2] })
	end
	local self = {
		center = V(0, -5000, 0),
		facing = V(0, 0, 1),
		scale = 1,
		reveal = 0,
		fade = 0,
	} :: any
	self.update = function(t: number, _dt: number)
		local facing: Vector3 = self.facing.Unit
		local right = facing:Cross(Vector3.yAxis).Unit
		local up = right:Cross(facing).Unit
		local center: Vector3 = self.center
		local scale: number = self.scale
		local visible = (1 - self.fade)
		local count = #lines
		local positions: { Vector3 } = {}
		for index, point in points do
			local p = VISION_POINTS[index]
			-- die Wellen laufen sacht
			local drift = if index <= 16 then math.sin(t * 1.6 + p.X * 0.9) * 0.12 else 0
			local position = center + right * p.X * scale + up * (p.Y + drift) * scale
			positions[index] = position
			point.attachment.Position = position
			local own = math.clamp(self.reveal * (count + 3) - index * 0.85, 0, 1)
			if index == #points then
				own = math.clamp((self.reveal - 0.8) / 0.2, 0, 1)
			end
			local twinkle = 0.75 + 0.25 * math.sin(t * 3 + point.phase)
			local shown = own * visible * twinkle
			point.label.ImageTransparency = 1 - shown
			point.halo.ImageTransparency = 1 - shown * 0.4
			local s = point.size * scale * 0.5 * (0.6 + 0.4 * own)
			point.gui.Size = UDim2.fromScale(s, s)
		end
		for index, line in lines do
			local a = math.clamp(self.reveal * count - (index - 1) * 0.9, 0, 1)
			local from, to = positions[line.from], positions[line.to]
			line.tip.Position = from:Lerp(to, a)
			local shown = if a > 0 then visible else 0
			line.beam.Transparency = NumberSequence.new(1 - shown * 0.7)
			line.beam.Width0 = 0.12 * scale
			line.beam.Width1 = 0.12 * scale
		end
	end
	self.destroy = function()
		for _, point in points do
			point.attachment:Destroy()
		end
		for _, line in lines do
			line.tip:Destroy()
		end
	end
	return self :: Vision
end

return Set
