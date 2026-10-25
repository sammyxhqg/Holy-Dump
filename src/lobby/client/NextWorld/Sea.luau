--!strict
-- Das Sternenmeer des Teasers (Client.NextWorld), alles im Code aus Teilen, Partikeln,
-- Strahlen und den Effekt-Bildern der Eröffnung (Opening.Fx):
--   surface    die Meeresoberfläche: eine weite, spiegelnde Fläche und um den Blickpunkt
--              ein Feld aus geneigten Kacheln, die dem Wellengang folgen (Facetten, die den
--              Himmel spiegeln und glitzern); dazu Ringwellen (Wal, Einschläge) und eine
--              Brecherwelle (front). Von unten leuchtet die Oberfläche sacht.
--   lights     Sternenlichter, die auf den Wellen treiben – sie erlöschen hinter der
--              Schattenfront und leuchten hinter der Lichtfront wieder auf
--   rings      flache Lichtringe auf dem Wasser (Sterne, die ins Meer fallen)
--   halos      Lichtringe im Raum, die zur Kamera schauen (Walgesang, Funken des Leuchtfeuers)
--   splash     Gischt: Spritzer, Tropfen, Dunst
--   underwater Wände und Grund der Tiefe, Lichtstrahlen von oben, sinkende Sterne, Blasen,
--              Schwebeteilchen
--   shadow     Nox' Schattenwellen: dunkle Ranken mit violetten Adern um das Schiff und eine
--              Front aus Schattenrauch, die übers Meer rollt
-- Alles hängt am Ordner der Szene (Fx.kit) und wird mit ihr gelöscht; Mengen folgen der
-- Grafikstufe (Fx.count/Fx.amount).

local Fx = require(script.Parent.Parent.Opening.Fx)

local Sea = {}

local V = Vector3.new
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

local STAR = Fx.Images.star
local SPARKLE = Fx.Images.sparkle
local GLOW = Fx.Images.glow
local PUFF = Fx.Images.puff

local sequence = Fx.sequence
local smooth = Fx.smooth

---------------------------------------------------------------------------
-- Oberfläche
---------------------------------------------------------------------------

type Swell = {
	front: boolean, -- true = gerade Brecherwelle, sonst Ringwelle
	x: number,
	z: number,
	dx: number,
	dz: number,
	at: number,
	amp: number,
	speed: number,
	width: number,
	life: number,
}

export type Surface = Fx.Effect & {
	level: number, -- Meeresspiegel (Weltkoordinate Y)
	height: (x: number, z: number, t: number) -> number,
	-- Ringwelle um (x, z), beginnt zur Szenenzeit at
	ring: (
		x: number,
		z: number,
		at: number,
		amp: number,
		speed: number?,
		width: number?,
		life: number?
	) -> (),
	-- gerade Welle, die von (x, z) aus in Richtung (dx, dz) läuft
	front: (
		x: number,
		z: number,
		dx: number,
		dz: number,
		at: number,
		amp: number,
		speed: number,
		width: number,
		life: number
	) -> (),
	focus: Vector3?, -- Mitte des Kachelfelds (nil = vor der Kamera)
	swell: number, -- Wellengang 0..1.5
	glitter: number, -- Glitzern 0..1
	visible: boolean,
}

-- (Richtung x, z – Wellenlänge – Höhe – Geschwindigkeit – Phase)
local WAVES = {
	{ 0.8, 0.6, 92, 0.7, 0.9, 0 },
	{ -0.5, 0.86, 47, 0.34, 1.4, 1.7 },
	{ 0.24, -0.97, 24, 0.2, 2.2, 4.1 },
	{ -0.93, -0.36, 13, 0.08, 3.1, 2.3 },
}

local TILE = 12

function Sea.surface(kit: Fx.Kit, center: Vector3): Surface
	local level = center.Y
	local random = Random.new(61)
	local swells: { Swell } = {}

	-- weite Fläche (vier Platten): dunkles Nachtblau, spiegelt den Himmel
	local base: { Part } = {}
	for i = 0, 3 do
		local plate = Fx.part(kit, Enum.PartType.Block, V(2048, 0.4, 2048), rgb(14, 36, 70), 0)
		plate.Material = Enum.Material.SmoothPlastic
		plate.Reflectance = 0.22
		plate.Position = center + V((i % 2 - 0.5) * 2048, -0.8, (math.floor(i / 2) - 0.5) * 2048)
		table.insert(base, plate)
	end
	-- von unten: ein sachtes, türkisfarbenes Leuchten (von oben verdeckt die Fläche es)
	for i = 0, 3 do
		local glow = Fx.part(kit, Enum.PartType.Block, V(2048, 0.3, 2048), rgb(70, 160, 190), 0.45)
		glow.Position = center + V((i % 2 - 0.5) * 2048, -1.6, (math.floor(i / 2) - 0.5) * 2048)
		table.insert(base, glow)
	end

	-- Kachelfeld um den Blickpunkt
	local n = Fx.count(24, 14)
	local tiles: { Part } = {}
	for _ = 1, n * n do
		local shade = random:NextNumber(-0.08, 0.08)
		local color = rgb(16, 44, 82)
		color = if shade > 0
			then color:Lerp(rgb(60, 120, 160), shade * 2)
			else color:Lerp(rgb(4, 10, 26), -shade * 2)
		local tile = Fx.part(kit, Enum.PartType.Block, V(TILE * 1.07, 0.5, TILE * 1.07), color, 0)
		tile.Material = Enum.Material.SmoothPlastic
		-- (wenig Spiegelung: sonst springen die Facetten bei flachem Blick hart hell/dunkel)
		tile.Reflectance = 0.26
		tile.Position = center + V(0, -50, 0)
		table.insert(tiles, tile)
	end
	local cframes: { CFrame } = table.create(n * n)
	local heights: { number } = table.create((n + 1) * (n + 1), 0)

	-- Glitzern auf den Kämmen
	local sparkleHolder = Fx.holder(kit, center, V(n * TILE, 1.4, n * TILE))
	local glitter = Fx.emitter(sparkleHolder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(rgb(220, 245, 255), rgb(255, 236, 190)),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.45, 0.5 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.3, 0.8),
		Speed = NumberRange.new(0, 0.2),
		Rotation = NumberRange.new(0, 360),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})

	local self = {
		level = level,
		focus = nil :: Vector3?,
		swell = 1,
		glitter = 1,
		visible = true,
	} :: any

	local function height(x: number, z: number, t: number): number
		local h = 0
		local amount = self.swell
		for _, wave in WAVES do
			local k = 2 * math.pi / wave[3]
			h += wave[4] * math.sin(k * (wave[1] * x + wave[2] * z) - wave[5] * t + wave[6])
		end
		h *= amount
		for _, s in swells do
			local age = t - s.at
			if age < 0 or age > s.life then
				continue
			end
			local fade = (1 - age / s.life)
			fade *= fade
			local distance: number
			if s.front then
				distance = (x - s.x) * s.dx + (z - s.z) * s.dz
			else
				distance = math.sqrt((x - s.x) ^ 2 + (z - s.z) ^ 2)
			end
			local offset = (distance - s.speed * age) / s.width
			if math.abs(offset) < 3 then
				local spread = if s.front then 1 else 1 / math.sqrt(1 + distance / 30)
				-- (vorne steil, hinten flach: der Kamm kippt nach vorn)
				local shape = if offset > 0
					then math.exp(-offset * offset * 1.6)
					else math.exp(-offset * offset * 0.6)
				h += s.amp * shape * fade * spread
			end
		end
		return level + h
	end
	self.height = height

	self.ring = function(
		x: number,
		z: number,
		at: number,
		amp: number,
		speed: number?,
		width: number?,
		life: number?
	)
		table.insert(swells, {
			front = false,
			x = x,
			z = z,
			dx = 0,
			dz = 0,
			at = at,
			amp = amp,
			speed = speed or 22,
			width = width or 6,
			life = life or 4,
		})
	end
	self.front = function(x, z, dx, dz, at, amp, speed, width, life)
		local length = math.sqrt(dx * dx + dz * dz)
		table.insert(swells, {
			front = true,
			x = x,
			z = z,
			dx = dx / length,
			dz = dz / length,
			at = at,
			amp = amp,
			speed = speed,
			width = width,
			life = life,
		})
	end

	local shown = true
	self.update = function(t: number, _dt: number)
		if not self.visible then
			if shown then
				shown = false
				for _, tile in tiles do
					tile.Transparency = 1
				end
				glitter.Rate = 0
			end
			return
		end
		if not shown then
			shown = true
			for _, tile in tiles do
				tile.Transparency = 0
			end
		end
		-- Mitte des Felds: vorgegeben oder ein Stück vor der Kamera (auf das Raster gerastet,
		-- damit die Wellen beim Nachrücken nicht springen)
		local focus = self.focus
		if not focus then
			local camera = workspace.CurrentCamera
			local cf = camera.CFrame
			local flat = V(cf.LookVector.X, 0, cf.LookVector.Z)
			flat = if flat.Magnitude > 1e-3 then flat.Unit else V(0, 0, -1)
			local reach = math.clamp(math.abs(cf.Position.Y - level) * 2.2, 40, 110)
			focus = cf.Position + flat * reach
		end
		-- (vergangene Wellen vergessen)
		for index = #swells, 1, -1 do
			if t - swells[index].at > swells[index].life then
				table.remove(swells, index)
			end
		end
		local f = focus :: Vector3
		local x0 = math.floor(f.X / TILE) * TILE - n / 2 * TILE
		local z0 = math.floor(f.Z / TILE) * TILE - n / 2 * TILE
		local row = n + 1
		for j = 0, n do
			for i = 0, n do
				heights[j * row + i + 1] = height(x0 + i * TILE, z0 + j * TILE, t)
			end
		end
		for j = 0, n - 1 do
			for i = 0, n - 1 do
				local h00 = heights[j * row + i + 1]
				local h10 = heights[j * row + i + 2]
				local h01 = heights[(j + 1) * row + i + 1]
				local h11 = heights[(j + 1) * row + i + 2]
				local sx = ((h10 + h11) - (h00 + h01)) / (2 * TILE)
				local sz = ((h01 + h11) - (h00 + h10)) / (2 * TILE)
				local right = V(1, sx, 0).Unit
				local back = V(0, sz, 1).Unit
				local up = back:Cross(right).Unit
				local position =
					V(x0 + (i + 0.5) * TILE, (h00 + h10 + h01 + h11) / 4 - 0.2, z0 + (j + 0.5) * TILE)
				cframes[j * n + i + 1] = CFrame.fromMatrix(position, right, up)
			end
		end
		workspace:BulkMoveTo(tiles, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		sparkleHolder.Position = V(f.X, level + 0.9, f.Z)
		glitter.Rate = 110 * Fx.amount() * self.glitter
	end
	self.destroy = function()
		for _, part in base do
			part:Destroy()
		end
		for _, tile in tiles do
			tile:Destroy()
		end
		sparkleHolder:Destroy()
	end
	return self :: Surface
end

---------------------------------------------------------------------------
-- Sternenlichter auf dem Wasser
---------------------------------------------------------------------------

export type Front = { x: number, z: number, radius: number }

export type Lights = Fx.Effect & {
	dark: Front?, -- Schattenfront: was darin liegt, erlischt
	relight: Front?, -- Lichtfront: was darin liegt, leuchtet wieder
	brightness: number,
	visible: boolean,
}

local LIGHT_COLORS = {
	rgb(255, 236, 170),
	rgb(255, 250, 230),
	rgb(170, 225, 255),
	rgb(255, 214, 120),
	rgb(200, 190, 255),
}

-- Lichter zufällig im Rechteck um center (size = Breite x, Tiefe z)
function Sea.lights(kit: Fx.Kit, surface: Surface, center: Vector3, size: Vector2, count: number): Lights
	local random = Random.new(73)
	type Light = {
		point: Attachment,
		gui: BillboardGui,
		label: ImageLabel,
		halo: ImageLabel?,
		haloGui: BillboardGui?,
		x: number,
		z: number,
		size: number,
		phase: number,
		speed: number,
		life: number,
		ragged: number,
		angleSeed: number,
		shown: boolean,
	}
	local list: { Light } = {}
	for i = 1, count do
		-- dichter nahe der Mitte, ein paar weit draußen
		local spread = random:NextNumber() ^ 0.8
		local x = center.X + (random:NextNumber() - 0.5) * size.X * (0.4 + 0.6 * spread)
		local z = center.Z + (random:NextNumber() - 0.5) * size.Y * (0.4 + 0.6 * spread)
		local point = Fx.point(kit, V(x, surface.level, z))
		local starSize = random:NextNumber(1.6, 4.6)
		local color = LIGHT_COLORS[(i - 1) % #LIGHT_COLORS + 1]
		local gui = Fx.glow(point, if i % 4 == 0 then GLOW else STAR, starSize, color, 1)
		local halo: ImageLabel? = nil
		local haloGui: BillboardGui? = nil
		if i % 3 == 0 then
			local soft = Fx.glow(point, GLOW, starSize * 3.4, color, 1)
			soft.Name = "Halo"
			halo = Fx.image(soft)
			haloGui = soft
		end
		table.insert(list, {
			point = point,
			gui = gui,
			label = Fx.image(gui),
			halo = halo,
			haloGui = haloGui,
			x = x,
			z = z,
			size = starSize,
			phase = random:NextNumber(0, math.pi * 2),
			speed = random:NextNumber(1.5, 3.6),
			life = 1,
			ragged = random:NextNumber(0.85, 1.15),
			angleSeed = random:NextNumber(0, 10),
			shown = true,
		})
	end
	-- Rauchwölkchen, wenn ein Licht erlischt (ein Emitter, der zum Licht springt)
	local puffHolder = Fx.holder(kit, center)
	local puff = Fx.emitter(puffHolder, {
		Texture = PUFF,
		Color = ColorSequence.new(rgb(110, 60, 170), rgb(20, 10, 40)),
		LightEmission = 0.2,
		Size = sequence({ { 0, 1.5 }, { 1, 5 } }),
		Transparency = sequence({ { 0, 0.35 }, { 1, 1 } }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(1.5, 3),
		SpreadAngle = Vector2.new(30, 30),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
	})

	local function inside(front: Front?, light: Light): boolean
		if not front then
			return false
		end
		local dx, dz = light.x - front.x, light.z - front.z
		local distance = math.sqrt(dx * dx + dz * dz)
		local angle = math.atan2(dz, dx)
		local edge = front.radius * (1 + 0.14 * math.noise(angle * 2.5, light.angleSeed * 0.01 + 3.3))
		return distance < edge * light.ragged
	end

	local self = {
		dark = nil :: Front?,
		relight = nil :: Front?,
		brightness = 1,
		visible = true,
	} :: any
	self.update = function(t: number, dt: number)
		local visible = self.visible
		local puffs = 0
		for _, light in list do
			if not visible then
				if light.shown then
					light.shown = false
					light.gui.Enabled = false
					if light.haloGui then
						light.haloGui.Enabled = false
					end
				end
				continue
			end
			if not light.shown then
				light.shown = true
				light.gui.Enabled = true
				if light.haloGui then
					light.haloGui.Enabled = true
				end
			end
			local out = inside(self.dark, light) and not inside(self.relight, light)
			local target = if out then 0 else 1
			local before = light.life
			-- (Erlöschen schnell, Aufleuchten mit einem kleinen Funkeln)
			local rate = if target < before then 5 else 2.4
			light.life = before + (target - before) * math.min(1, dt * rate)
			if dt <= 0 then
				light.life = target
			end
			local y = surface.height(light.x, light.z, t) + 0.35
			light.point.Position = V(light.x, y, light.z)
			if before > 0.6 and light.life <= 0.6 and puffs < 6 and dt > 0 and dt < 0.2 then
				puffs += 1
				puffHolder.Position = light.point.Position
				puff:Emit(2)
			end
			local twinkle = 0.5 + 0.5 * math.sin(t * light.speed + light.phase)
			local life = light.life * self.brightness
			light.label.ImageTransparency = 1 - life * (0.4 + 0.6 * twinkle)
			local s = light.size * (0.7 + 0.35 * twinkle) * (0.5 + 0.5 * light.life)
			light.gui.Size = UDim2.fromScale(s, s)
			if light.halo then
				light.halo.ImageTransparency = 1 - life * 0.3
			end
		end
	end
	self.destroy = function()
		for _, light in list do
			light.point:Destroy()
		end
		puffHolder:Destroy()
	end
	return self :: Lights
end

---------------------------------------------------------------------------
-- Lichtringe auf dem Wasser (flach) und im Raum (zur Kamera)
---------------------------------------------------------------------------

export type Rings = {
	spawn: (position: Vector3, color: Color3, radius: number, life: number, thickness: number?) -> (),
	update: (t: number, dt: number) -> (),
	destroy: () -> (),
}

type Ring = {
	part: Part,
	stroke: UIStroke,
	inner: UIStroke,
	x: number,
	z: number,
	age: number,
	life: number,
	radius: number,
	active: boolean,
}

function Sea.rings(kit: Fx.Kit, surface: Surface, max: number): Rings
	local pool: { Ring } = {}
	for _ = 1, max do
		local part = Fx.part(kit, Enum.PartType.Block, V(2, 0.05, 2), WHITE, 1)
		part.Position = V(0, -5000, 0)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(256, 256)
		gui.LightInfluence = 0
		gui.Brightness = 2.5
		gui.ResetOnSpawn = false
		gui.Adornee = part
		gui.Enabled = false
		local function circle(scale: number, thickness: number): UIStroke
			local frame = Instance.new("Frame")
			frame.BackgroundTransparency = 1
			frame.Size = UDim2.fromScale(scale, scale)
			frame.Position = UDim2.fromScale(0.5, 0.5)
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = frame
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = thickness
			stroke.Color = WHITE
			stroke.Parent = frame
			frame.Parent = gui
			return stroke
		end
		local stroke = circle(0.96, 7)
		local inner = circle(0.66, 4)
		gui.Parent = part
		table.insert(pool, {
			part = part,
			stroke = stroke,
			inner = inner,
			x = 0,
			z = 0,
			age = 0,
			life = 1,
			radius = 1,
			active = false,
		})
	end
	local self = {} :: Rings
	self.spawn = function(position, color, radius, life, thickness)
		local ring: Ring? = nil
		for _, candidate in pool do
			if not candidate.active then
				ring = candidate
				break
			end
		end
		if not ring then
			return
		end
		ring.active = true
		ring.x, ring.z = position.X, position.Z
		ring.age = 0
		ring.life = life
		ring.radius = radius
		ring.stroke.Color = color
		ring.inner.Color = color:Lerp(WHITE, 0.4)
		ring.stroke.Thickness = thickness or 7
		ring.inner.Thickness = (thickness or 7) * 0.6
		local gui = ring.part:FindFirstChildOfClass("SurfaceGui")
		if gui then
			gui.Enabled = true
		end
	end
	self.update = function(t, dt)
		for _, ring in pool do
			if not ring.active then
				continue
			end
			ring.age += dt
			local a = ring.age / ring.life
			if a >= 1 then
				ring.active = false
				ring.part.Position = V(0, -5000, 0)
				local gui = ring.part:FindFirstChildOfClass("SurfaceGui")
				if gui then
					gui.Enabled = false
				end
				continue
			end
			local grow = 1 - (1 - a) ^ 3
			local d = math.max(0.5, ring.radius * 2 * grow)
			ring.part.Size = V(d, 0.05, d)
			ring.part.CFrame = CFrame.new(ring.x, surface.height(ring.x, ring.z, t) + 0.6, ring.z)
			ring.stroke.Transparency = a ^ 1.4
			ring.inner.Transparency = math.min(1, 0.2 + a * 1.2)
		end
	end
	self.destroy = function()
		for _, ring in pool do
			ring.part:Destroy()
		end
	end
	return self
end

export type Halos = {
	spawn: (position: Vector3, color: Color3, size: number, life: number) -> (),
	update: (dt: number) -> (),
	destroy: () -> (),
}

-- Lichtringe, die sich von einem Punkt aus weiten (BillboardGui: schauen immer zur Kamera)
function Sea.halos(kit: Fx.Kit, max: number): Halos
	type Halo = {
		point: Attachment,
		gui: BillboardGui,
		stroke: UIStroke,
		age: number,
		life: number,
		size: number,
		active: boolean,
	}
	local pool: { Halo } = {}
	for _ = 1, max do
		local point = Fx.point(kit, V(0, -5000, 0))
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(1, 1)
		gui.LightInfluence = 0
		gui.Brightness = 2
		gui.ResetOnSpawn = false
		gui.MaxDistance = 100000
		gui.Adornee = point
		gui.Enabled = false
		local frame = Instance.new("Frame")
		frame.BackgroundTransparency = 1
		frame.Size = UDim2.fromScale(0.95, 0.95)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 5
		stroke.Parent = frame
		frame.Parent = gui
		gui.Parent = point
		table.insert(
			pool,
			{ point = point, gui = gui, stroke = stroke, age = 0, life = 1, size = 1, active = false }
		)
	end
	local self = {} :: Halos
	self.spawn = function(position, color, size, life)
		for _, halo in pool do
			if not halo.active then
				halo.active = true
				halo.age = 0
				halo.life = life
				halo.size = size
				halo.point.Position = position
				halo.stroke.Color = color
				halo.gui.Enabled = true
				return
			end
		end
	end
	self.update = function(dt)
		for _, halo in pool do
			if not halo.active then
				continue
			end
			halo.age += dt
			local a = halo.age / halo.life
			if a >= 1 then
				halo.active = false
				halo.gui.Enabled = false
				continue
			end
			local s = halo.size * (0.15 + 0.85 * (1 - (1 - a) ^ 3))
			halo.gui.Size = UDim2.fromScale(s, s)
			halo.stroke.Transparency = a ^ 1.3
			halo.stroke.Thickness = 6 * (1 - a) + 1
		end
	end
	self.destroy = function()
		for _, halo in pool do
			halo.point:Destroy()
		end
	end
	return self
end

---------------------------------------------------------------------------
-- Gischt
---------------------------------------------------------------------------

-- Einmalige Gischt an einem Punkt der Oberfläche; scale ~1 (Stern) bis ~8 (Wal)
function Sea.splash(kit: Fx.Kit, position: Vector3, scale: number, tint: Color3?)
	local amount = Fx.amount()
	local color = tint or rgb(200, 236, 255)
	local holder = Fx.holder(kit, position, V(scale * 3, 1, scale * 3))
	local spray = Fx.emitter(holder, {
		Texture = PUFF,
		Color = ColorSequence.new(color, WHITE),
		LightEmission = 0.35,
		LightInfluence = 0.4,
		Size = sequence({ { 0, scale * 1.2 }, { 1, scale * 3.2 } }),
		Transparency = sequence({ { 0, 0.15 }, { 0.6, 0.5 }, { 1, 1 } }),
		Lifetime = NumberRange.new(0.9, 1.7),
		Speed = NumberRange.new(scale * 4, scale * 9),
		SpreadAngle = Vector2.new(28, 28),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V(0, -scale * 9, 0),
		Drag = 0.6,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	local drops = Fx.emitter(holder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(WHITE, color),
		LightEmission = 1,
		Size = sequence({ { 0, scale * 0.25 + 0.3 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.7, 1.4),
		Speed = NumberRange.new(scale * 4, scale * 11),
		SpreadAngle = Vector2.new(50, 50),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = V(0, -scale * 12, 0),
	})
	local mist = Fx.emitter(holder, {
		Texture = PUFF,
		Color = ColorSequence.new(color),
		LightEmission = 0.2,
		LightInfluence = 0.5,
		Size = sequence({ { 0, scale * 2 }, { 1, scale * 6 } }),
		Transparency = sequence({ { 0, 0.55 }, { 1, 1 } }),
		Lifetime = NumberRange.new(1.4, 2.4),
		Speed = NumberRange.new(scale * 0.8, scale * 2),
		SpreadAngle = Vector2.new(90, 10),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(0, 360),
	})
	spray:Emit(math.max(4, math.floor((10 + scale * 4) * amount)))
	drops:Emit(math.max(6, math.floor((14 + scale * 6) * amount)))
	mist:Emit(math.max(2, math.floor((3 + scale) * amount)))
	task.delay(3, function()
		holder:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Unter Wasser
---------------------------------------------------------------------------

export type Underwater = Fx.Effect & {
	center: Vector3, -- um diesen Punkt (Höhe egal) fallen Strahlen, Sterne, Blasen
	rays: number, -- 0..1
	stars: number, -- 0..1 sinkende Sterne
	bubbles: number, -- 0..1
	motes: number, -- 0..1 Schwebeteilchen vor der Kamera
}

function Sea.underwater(kit: Fx.Kit, surface: Surface, middle: Vector3): Underwater
	local level = surface.level
	local random = Random.new(83)
	local parts: { Instance } = {}
	-- Grund und Wände: im dichten Wassernebel nur noch Farbe (verdecken den Himmel)
	local depth = 300
	local reach = 900
	local color = rgb(8, 34, 58)
	local floor = Fx.part(kit, Enum.PartType.Block, V(2048, 2, 2048), color, 0)
	floor.Material = Enum.Material.SmoothPlastic
	floor.Position = V(middle.X, level - depth, middle.Z)
	table.insert(parts, floor)
	for i = 1, 4 do
		local alongX = i <= 2
		local side = if i % 2 == 0 then 1 else -1
		local wall = Fx.part(
			kit,
			Enum.PartType.Block,
			if alongX then V(2048, depth, 2) else V(2, depth, 2048),
			color,
			0
		)
		wall.Material = Enum.Material.SmoothPlastic
		wall.Position = V(
			middle.X + (if alongX then 0 else side * reach),
			level - depth / 2 - 2.5,
			middle.Z + (if alongX then side * reach else 0)
		)
		table.insert(parts, wall)
	end

	-- Lichtstrahlen von der Oberfläche schräg in die Tiefe
	type Ray = {
		top: Attachment,
		bottom: Attachment,
		beam: Beam,
		offset: Vector3,
		slant: Vector3,
		phase: number,
	}
	local rays: { Ray } = {}
	for i = 1, Fx.count(10, 5) do
		local offset = V(random:NextNumber(-55, 55), 0, random:NextNumber(-70, 40))
		local slant = V(random:NextNumber(-14, -4), -random:NextNumber(110, 150), random:NextNumber(-10, 10))
		local top = Fx.point(kit, V(0, -5000, 0))
		local bottom = Fx.point(kit, V(0, -5000, 0))
		local beam = Fx.beam(top, bottom, 1, rgb(170, 235, 255), NumberSequence.new(1))
		beam.Texture = GLOW
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Segments = 6
		beam.Width0 = random:NextNumber(5, 12)
		beam.Width1 = random:NextNumber(18, 34)
		table.insert(rays, {
			top = top,
			bottom = bottom,
			beam = beam,
			offset = offset,
			slant = slant,
			phase = i * 1.37,
		})
	end

	-- sinkende Sterne (wie Schneeflocken)
	local starHolder = Fx.holder(kit, middle, V(150, 40, 150))
	local stars = Fx.emitter(starHolder, {
		Texture = STAR,
		Color = ColorSequence.new(rgb(255, 236, 170), rgb(170, 230, 255)),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.1, 0.9 }, { 0.8, 0.7 }, { 1, 0 } }),
		Lifetime = NumberRange.new(9, 13),
		Speed = NumberRange.new(1.5, 3),
		EmissionDirection = Enum.NormalId.Bottom,
		SpreadAngle = Vector2.new(14, 14),
		Acceleration = V(0.6, 0, 0.2),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-30, 30),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})

	-- Blasen: kleine Ringe mit Glanzpunkt (BillboardGui), steigen wackelnd auf
	type Bubble = {
		point: Attachment,
		gui: BillboardGui,
		ring: UIStroke,
		dot: Frame,
		age: number,
		life: number,
		start: Vector3,
		size: number,
		phase: number,
		active: boolean,
	}
	local bubbles: { Bubble } = {}
	for _ = 1, Fx.count(26, 12) do
		local point = Fx.point(kit, V(0, -5000, 0))
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(1, 1)
		gui.LightInfluence = 0
		gui.Brightness = 1.5
		gui.ResetOnSpawn = false
		gui.MaxDistance = 400
		gui.Adornee = point
		gui.Enabled = false
		local frame = Instance.new("Frame")
		frame.BackgroundColor3 = rgb(160, 230, 255)
		frame.BackgroundTransparency = 0.85
		frame.Size = UDim2.fromScale(0.9, 0.9)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		local ring = Instance.new("UIStroke")
		ring.Color = rgb(220, 248, 255)
		ring.Thickness = 1.5
		ring.Parent = frame
		local dot = Instance.new("Frame")
		dot.BackgroundColor3 = WHITE
		dot.BackgroundTransparency = 0.2
		dot.Size = UDim2.fromScale(0.26, 0.26)
		dot.Position = UDim2.fromScale(0.3, 0.28)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		local dotCorner = Instance.new("UICorner")
		dotCorner.CornerRadius = UDim.new(0.5, 0)
		dotCorner.Parent = dot
		dot.Parent = frame
		frame.Parent = gui
		gui.Parent = point
		table.insert(bubbles, {
			point = point,
			gui = gui,
			ring = ring,
			dot = dot,
			age = 0,
			life = 1,
			start = Vector3.zero,
			size = 1,
			phase = 0,
			active = false,
		})
	end

	-- Schwebeteilchen vor der Kamera
	local moteHolder = Fx.holder(kit, middle, V(70, 40, 70))
	local motes = Fx.emitter(moteHolder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(rgb(190, 240, 255)),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.3, 0.28 }, { 0.7, 0.22 }, { 1, 0 } }),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(0.2, 0.8),
		SpreadAngle = Vector2.new(180, 180),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})

	local self = {
		center = middle,
		rays = 0,
		stars = 0,
		bubbles = 0,
		motes = 0,
	} :: any
	local spawnClock = 0
	local shownRays = -1
	self.update = function(t: number, dt: number)
		local center: Vector3 = self.center
		local strength = self.rays
		for _, ray in rays do
			local sway = V(math.sin(t * 0.35 + ray.phase) * 6, 0, math.cos(t * 0.28 + ray.phase) * 4)
			local top = V(center.X, level - 2, center.Z) + ray.offset + sway
			ray.top.Position = top
			ray.bottom.Position = top + ray.slant + sway * 1.6
			ray.beam.Enabled = strength > 0.01
		end
		if math.abs(strength - shownRays) > 0.01 then
			shownRays = strength
			for index, ray in rays do
				local own = strength * (0.75 + 0.25 * math.sin(index * 2.1))
				ray.beam.Transparency = sequence({
					{ 0, 1 - own * 0.55 },
					{ 0.5, 1 - own * 0.25 },
					{ 1, 1 },
				})
			end
		end
		-- (das Wogen der Strahlen: ab und zu fein nachziehen)
		if strength > 0.01 and math.random() < 0.15 then
			for index, ray in rays do
				local pulse = 0.85 + 0.15 * math.sin(t * 1.3 + index)
				local own = strength * (0.75 + 0.25 * math.sin(index * 2.1)) * pulse
				ray.beam.Transparency = sequence({
					{ 0, 1 - own * 0.55 },
					{ 0.5, 1 - own * 0.25 },
					{ 1, 1 },
				})
			end
		end
		starHolder.Position = V(center.X, level - 22, center.Z)
		stars.Rate = 24 * Fx.amount() * self.stars
		local camera = workspace.CurrentCamera
		if camera then
			moteHolder.CFrame = camera.CFrame * CFrame.new(0, 0, -30)
		end
		motes.Rate = 28 * Fx.amount() * self.motes
		-- Blasen
		spawnClock += dt * self.bubbles * 9 * Fx.amount()
		while spawnClock >= 1 do
			spawnClock -= 1
			for _, bubble in bubbles do
				if not bubble.active then
					bubble.active = true
					bubble.age = 0
					bubble.life = math.random() * 2 + 2.5
					local base = if camera
						then camera.CFrame.Position + camera.CFrame.LookVector * (14 + math.random() * 22)
						else center
					bubble.start = base
						+ V((math.random() - 0.5) * 26, -14 - math.random() * 10, (math.random() - 0.5) * 26)
					bubble.size = 0.5 + math.random() * 1.4
					bubble.phase = math.random() * 6
					bubble.gui.Enabled = true
					break
				end
			end
		end
		for _, bubble in bubbles do
			if not bubble.active then
				continue
			end
			bubble.age += dt
			local a = bubble.age / bubble.life
			local position = bubble.start
				+ V(
					math.sin(bubble.age * 3 + bubble.phase) * 0.8,
					bubble.age * 8,
					math.cos(bubble.age * 2.4 + bubble.phase) * 0.6
				)
			if a >= 1 or position.Y > level - 1.5 then
				bubble.active = false
				bubble.gui.Enabled = false
				continue
			end
			bubble.point.Position = position
			local s = bubble.size * (0.9 + 0.12 * math.sin(bubble.age * 9 + bubble.phase))
			bubble.gui.Size = UDim2.fromScale(s, s * (1 + 0.08 * math.sin(bubble.age * 7)))
			local fade = math.max(smooth(a / 0.15) * (1 - smooth((a - 0.85) / 0.15)), 0)
			bubble.ring.Transparency = 1 - fade * 0.8
			bubble.dot.BackgroundTransparency = 1 - fade * 0.8
		end
	end
	self.destroy = function()
		for _, part in parts do
			part:Destroy()
		end
		for _, ray in rays do
			ray.top:Destroy()
			ray.bottom:Destroy()
		end
		starHolder:Destroy()
		moteHolder:Destroy()
		for _, bubble in bubbles do
			bubble.point:Destroy()
		end
	end
	return self :: Underwater
end

---------------------------------------------------------------------------
-- Schattenwellen
---------------------------------------------------------------------------

export type Shadow = Fx.Effect & {
	x: number,
	z: number,
	reach: number, -- Länge der Ranken um die Mitte (Studs)
	front: number, -- Radius der Rauchfront (Studs; 0 = keine)
	strength: number, -- 0..1
}

function Sea.shadow(kit: Fx.Kit, surface: Surface): Shadow
	local random = Random.new(97)
	local arms = Fx.count(22, 12)
	type Arm = { parts: { Part }, vein: Part, angle: number, seed: number, length: number, width: number }
	local list: { Arm } = {}
	local all: { BasePart } = {}
	for i = 1, arms do
		local parts = {}
		for s = 1, 3 do
			local part = Fx.part(kit, Enum.PartType.Block, V(1, 0.3, 1), rgb(12, 6, 24), 1)
			part.Material = Enum.Material.SmoothPlastic
			part.Reflectance = 0.1
			part.Name = "Shadow" .. s
			table.insert(parts, part)
			table.insert(all, part)
		end
		local vein = Fx.part(kit, Enum.PartType.Block, V(0.35, 0.32, 1), rgb(160, 80, 255), 1)
		table.insert(all, vein)
		table.insert(list, {
			parts = parts,
			vein = vein,
			angle = i / arms * math.pi * 2 + random:NextNumber(-0.15, 0.15),
			seed = random:NextNumber(0, 50),
			length = random:NextNumber(0.75, 1.15),
			width = random:NextNumber(0.8, 1.3),
		})
	end
	-- Rauch auf der Front
	local smokeCount = Fx.count(14, 8)
	type Smoke = { holder: Part, emitter: ParticleEmitter, angle: number }
	local smokes: { Smoke } = {}
	for i = 1, smokeCount do
		local holder = Fx.holder(kit, V(0, -5000, 0), V(18, 2, 18))
		local emitter = Fx.emitter(holder, {
			Texture = PUFF,
			Color = ColorSequence.new(rgb(70, 36, 120), rgb(14, 8, 30)),
			LightEmission = 0.12,
			Size = sequence({ { 0, 4 }, { 1, 11 } }),
			Transparency = sequence({ { 0, 1 }, { 0.25, 0.5 }, { 0.8, 0.72 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1.6, 2.6),
			Speed = NumberRange.new(2, 6),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(40, 40),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-30, 30),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		})
		table.insert(smokes, { holder = holder, emitter = emitter, angle = i / smokeCount * math.pi * 2 })
	end

	local self = { x = 0, z = 0, reach = 0, front = 0, strength = 0 } :: any
	local frames: { CFrame } = table.create(#all)
	local hidden = true
	self.update = function(t: number, _dt: number)
		local strength = self.strength
		if strength <= 0.01 then
			if not hidden then
				hidden = true
				for _, part in all do
					part.Transparency = 1
				end
				for _, smoke in smokes do
					smoke.emitter.Rate = 0
				end
			end
			return
		end
		if hidden then
			hidden = false
			for _, arm in list do
				for _, part in arm.parts do
					part.Transparency = 0.12
				end
				arm.vein.Transparency = 0.15
			end
		end
		table.clear(frames)
		local reach = self.reach
		for _, arm in list do
			local angle = arm.angle + math.noise(t * 0.3, arm.seed) * 0.35
			local length = math.max(1, reach * arm.length * (0.85 + 0.25 * math.noise(t * 0.5, arm.seed + 9)))
			local direction = V(math.cos(angle), 0, math.sin(angle))
			local side = V(-direction.Z, 0, direction.X)
			local start = 0
			for s, part in arm.parts do
				local share = ({ 0.45, 0.33, 0.22 })[s]
				local segment = length * share
				local wiggle = math.noise(t * 0.8 + s, arm.seed + s * 3) * length * 0.08
				local middle = V(self.x, 0, self.z) + direction * (start + segment / 2) + side * wiggle
				local width = (({ 9, 6, 3 })[s] :: number) * arm.width * (0.4 + 0.6 * strength)
				part.Size = V(width, 0.3, segment + 1)
				local y = surface.height(middle.X, middle.Z, t) + 0.5
				table.insert(
					frames,
					CFrame.lookAt(V(middle.X, y, middle.Z), V(middle.X, y, middle.Z) + direction)
				)
				start += segment
			end
			-- violette Ader in der Mitte der Ranke
			local veinLength = length * 0.7
			local veinMiddle = V(self.x, 0, self.z) + direction * veinLength / 2
			arm.vein.Size = V(0.35, 0.32, veinLength)
			local vy = surface.height(veinMiddle.X, veinMiddle.Z, t) + 0.62
			table.insert(
				frames,
				CFrame.lookAt(
					V(veinMiddle.X, vy, veinMiddle.Z),
					V(veinMiddle.X, vy, veinMiddle.Z) + direction
				)
			)
		end
		-- (Reihenfolge wie all: je Ranke drei Stücke, dann die Ader)
		workspace:BulkMoveTo(all, frames, Enum.BulkMoveMode.FireCFrameChanged)
		local front = self.front
		for _, smoke in smokes do
			if front > 1 then
				local angle = smoke.angle + math.noise(t * 0.2, smoke.angle) * 0.3
				local radius = front * (1 + 0.1 * math.noise(angle * 2, t * 0.3))
				local x = self.x + math.cos(angle) * radius
				local z = self.z + math.sin(angle) * radius
				smoke.holder.Position = V(x, surface.level + 2, z)
				smoke.holder.Size = V(math.max(18, radius * 0.4), 2, 18)
				smoke.holder.CFrame =
					CFrame.lookAt(smoke.holder.Position, V(self.x, surface.level + 2, self.z))
				-- (nie direkt vor der Kamera: dort wären es nur große dunkle Flecken)
				local camera = workspace.CurrentCamera
				local near = (camera.CFrame.Position - smoke.holder.Position).Magnitude < 60
				smoke.emitter.Rate = if near then 0 else 6 * Fx.amount() * strength
			else
				smoke.emitter.Rate = 0
			end
		end
	end
	self.destroy = function()
		for _, part in all do
			part:Destroy()
		end
		for _, smoke in smokes do
			smoke.holder:Destroy()
		end
	end
	return self :: Shadow
end

return Sea
