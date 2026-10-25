--!strict
-- Effekte der Eröffnung, alle im Code aus Teilen, Partikeln, Strahlen (Beam) und den
-- vorhandenen Effekt-Bildern (fx_star, fx_sparkle, fx_glow, fx_puff):
--   Nebel und Sternenfeld hoch über den Wolken, Wolkenschleier, Wolkenmeer, Himmelslaternen,
--   Mondlicht-Strahlen mit Staub darin, Sternschnuppen mit Schweif (Vorrat), das große
--   Sternbild über Lumi, Schattennebel um Nox, das Himmelszelt mit Rissen, das zerspringt,
--   der Schattenkäfig, Sternenstaub-Wirbel, Leuchten am Weltentor und an den Stationen.
-- Jeder Effekt hängt an einem Ordner der Szene (wird mit ihr gelöscht) und hat update(t, dt);
-- Mengen folgen der Grafikstufe (detail/amount), damit es auch auf Handys flüssig bleibt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)

local Fx = {}

local IMAGES = AssetIds.Images :: { [string]: string }
local STAR = IMAGES.fx_star or ""
local SPARKLE = IMAGES.fx_sparkle or ""
local GLOW = IMAGES.fx_glow or ""
local PUFF = IMAGES.fx_puff or ""

local WHITE = Color3.new(1, 1, 1)

Fx.Images = table.freeze({ star = STAR, sparkle = SPARKLE, glow = GLOW, puff = PUFF })

---------------------------------------------------------------------------
-- Grafikstufe
---------------------------------------------------------------------------

-- "Low" | "Medium" | "High"
function Fx.detail(): string
	return AppStore:get().quality
end

-- Faktor für Partikel und Mengen (0.25 .. 1)
function Fx.amount(): number
	local preset = GraphicsController.getPreset()
	return if preset then preset.ParticleRate else 1
end

-- Menge je Stufe: high auf "Hoch", sonst anteilig (mindestens low)
function Fx.count(high: number, low: number): number
	local detail = Fx.detail()
	if detail == "High" then
		return high
	elseif detail == "Medium" then
		return math.max(low, math.floor(high * 0.65))
	end
	return low
end

---------------------------------------------------------------------------
-- Bausteine
---------------------------------------------------------------------------

export type Kit = {
	folder: Folder,
	anchor: Part, -- Träger für Attachments mit Weltposition (liegt im Ursprung)
}

function Fx.kit(folder: Folder): Kit
	local anchor = Instance.new("Part")
	anchor.Name = "FxAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.identity
	anchor.Parent = folder
	return { folder = folder, anchor = anchor }
end

function Fx.part(kit: Kit, shape: Enum.PartType, size: Vector3, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Shape = shape
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.Color = color
	part.Transparency = transparency
	part.Parent = kit.folder
	return part
end

-- unsichtbarer Träger (für Emitter, Lichter, Billboards)
function Fx.holder(kit: Kit, position: Vector3, size: Vector3?): Part
	local part = Fx.part(kit, Enum.PartType.Block, size or Vector3.one, WHITE, 1)
	part.Position = position
	return part
end

function Fx.point(kit: Kit, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = kit.anchor
	return attachment
end

local function sequence(points: { { number } }): NumberSequence
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end
Fx.sequence = sequence

function Fx.emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.LightInfluence = 0
	emitter.Rate = 0
	for key, value in props do
		(emitter :: any)[key] = value
	end
	emitter.Parent = parent
	return emitter
end

-- Leuchtbild an einem Teil oder Attachment (Größe in Studs)
function Fx.glow(
	adornee: Instance,
	image: string,
	size: number,
	color: Color3,
	transparency: number
): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.ResetOnSpawn = false
	gui.MaxDistance = 100000
	gui.Adornee = adornee
	local label = Instance.new("ImageLabel")
	label.Name = "Image"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Image = image
	label.ImageColor3 = color
	label.ImageTransparency = transparency
	label.Parent = gui
	gui.Parent = adornee
	return gui
end

local function image(gui: BillboardGui): ImageLabel
	return gui:FindFirstChild("Image") :: ImageLabel
end
Fx.image = image

function Fx.beam(
	a: Attachment,
	b: Attachment,
	width: number,
	color: Color3,
	transparency: NumberSequence
): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a
	beam.Attachment1 = b
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = width
	beam.Width1 = width
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(color)
	beam.Transparency = transparency
	beam.Parent = a
	return beam
end

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end
Fx.smooth = smooth

-- 0..1 eines Abschnitts der Zeit
local function span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 1e-3), 0, 1)
end
Fx.span = span

---------------------------------------------------------------------------
-- Hoch über den Wolken: Nebel und Sternenfeld
---------------------------------------------------------------------------

export type Effect = { update: (t: number, dt: number) -> (), destroy: () -> () }

local NEBULA_COLORS = {
	Color3.fromRGB(120, 90, 255),
	Color3.fromRGB(255, 120, 200),
	Color3.fromRGB(90, 160, 255),
	Color3.fromRGB(190, 110, 255),
}

-- center: Mitte des Felds, size: Ausdehnung
function Fx.starfield(kit: Kit, center: Vector3, size: Vector3): Effect
	local random = Random.new(42)
	local parts: { Instance } = {}
	-- Nebelbänke: große, weiche, farbige Wolken (vorgefüllt, ziehen kaum)
	local banks = Fx.count(7, 4)
	for i = 1, banks do
		local position = center
			+ Vector3.new(
				random:NextNumber(-0.5, 0.5) * size.X,
				random:NextNumber(-0.3, 0.5) * size.Y,
				random:NextNumber(-0.5, 0.5) * size.Z
			)
		local holder = Fx.holder(kit, position, Vector3.new(80, 30, 80))
		local color = NEBULA_COLORS[(i - 1) % #NEBULA_COLORS + 1]
		local emitter = Fx.emitter(holder, {
			Texture = PUFF,
			Color = ColorSequence.new(color, color:Lerp(WHITE, 0.25)),
			LightEmission = 0.75,
			Size = sequence({ { 0, 70 }, { 1, 120 } }),
			Transparency = sequence({ { 0, 1 }, { 0.25, 0.82 }, { 0.75, 0.86 }, { 1, 1 } }),
			Lifetime = NumberRange.new(16, 22),
			Speed = NumberRange.new(0.5, 1.6),
			SpreadAngle = Vector2.new(180, 180),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-3, 3),
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Rate = 0.3,
		})
		emitter:Emit(math.max(3, math.floor(7 * Fx.amount())))
		table.insert(parts, holder)
	end
	-- Sterne: funkelnde Lichtpunkte in der Tiefe
	local stars: { { gui: BillboardGui, label: ImageLabel, size: number, phase: number, speed: number } } = {}
	for _ = 1, Fx.count(46, 22) do
		local position = center
			+ Vector3.new(
				random:NextNumber(-0.5, 0.5) * size.X * 1.4,
				random:NextNumber(-0.2, 0.7) * size.Y * 1.4,
				random:NextNumber(-0.5, 0.5) * size.Z * 1.4
			)
		local point = Fx.point(kit, position)
		local starSize = random:NextNumber(2.5, 7.5)
		local tint = Color3.fromRGB(255, 244, 210):Lerp(Color3.fromRGB(190, 210, 255), random:NextNumber())
		local gui = Fx.glow(point, STAR, starSize, tint, 1)
		table.insert(stars, {
			gui = gui,
			label = image(gui),
			size = starSize,
			phase = random:NextNumber(0, math.pi * 2),
			speed = random:NextNumber(1.2, 3.2),
		})
	end
	return {
		update = function(t, _dt)
			-- Sterne blenden ab t = 0.6 auf und funkeln
			local reveal = smooth(span(t, 0.6, 3.2))
			for _, star in stars do
				local twinkle = 0.5 + 0.5 * math.sin(t * star.speed + star.phase)
				star.label.ImageTransparency = 1 - reveal * (0.35 + 0.65 * twinkle)
				local s = star.size * (0.75 + 0.35 * twinkle)
				star.gui.Size = UDim2.fromScale(s, s)
			end
		end,
		destroy = function()
			for _, part in parts do
				part:Destroy()
			end
			for _, star in stars do
				local parent = star.gui.Parent
				if parent then
					parent:Destroy()
				end
			end
		end,
	}
end

-- Feiner Staub, der vor der Kamera mitschwebt (Tiefe beim Fahren)
function Fx.cameraDust(kit: Kit, color: Color3): Effect
	local holder = Fx.holder(kit, Vector3.zero, Vector3.new(90, 50, 90))
	local emitter = Fx.emitter(holder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(color),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.2, 0.35 }, { 0.8, 0.3 }, { 1, 0 } }),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(0.2, 1),
		SpreadAngle = Vector2.new(180, 180),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = 26 * Fx.amount(),
	})
	emitter:Emit(math.floor(40 * Fx.amount()))
	return {
		update = function(_t, _dt)
			local camera = workspace.CurrentCamera
			if camera then
				holder.CFrame = camera.CFrame * CFrame.new(0, 0, -40)
			end
		end,
		destroy = function()
			emitter.Enabled = false
			holder:Destroy()
		end,
	}
end

---------------------------------------------------------------------------
-- Wolken
---------------------------------------------------------------------------

-- Wolkenschicht (Kasten): weiche Ballen, vorgefüllt. dark = 0..1 tönt sie ins Violette
function Fx.clouds(
	kit: Kit,
	center: Vector3,
	size: Vector3,
	count: number,
	color: Color3,
	puffSize: NumberRange,
	transparency: number
): Effect & { emitter: ParticleEmitter }
	local holder = Fx.holder(kit, center, size)
	local emitter = Fx.emitter(holder, {
		Texture = PUFF,
		Color = ColorSequence.new(color),
		LightEmission = 0.12,
		LightInfluence = 0.55,
		Size = sequence({ { 0, puffSize.Min }, { 1, puffSize.Max } }),
		Transparency = sequence({
			{ 0, 1 },
			{ 0.2, transparency },
			{ 0.8, transparency + 0.05 },
			{ 1, 1 },
		}),
		Lifetime = NumberRange.new(26, 34),
		Speed = NumberRange.new(0.4, 1.4),
		SpreadAngle = Vector2.new(180, 20),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-2, 2),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = count / 30,
		ZOffset = -2,
	})
	emitter:Emit(count)
	return {
		emitter = emitter,
		update = function(_t, _dt) end,
		destroy = function()
			holder:Destroy()
		end,
	}
end

---------------------------------------------------------------------------
-- Himmelslaternen
---------------------------------------------------------------------------

local LANTERN_COLORS = {
	Color3.fromRGB(255, 196, 120),
	Color3.fromRGB(255, 170, 120),
	Color3.fromRGB(255, 214, 150),
	Color3.fromRGB(255, 160, 190),
}

-- Laternen steigen langsam auf und wiegen sich; wind (0..1) treibt sie nach +X und lässt sie
-- flackern, gone (0..1) bläst sie fort
function Fx.lanterns(kit: Kit, center: Vector3, spread: Vector3): Effect & { wind: number, gone: number }
	local random = Random.new(9)
	type Lantern = {
		part: Part,
		glow: ImageLabel,
		light: PointLight?,
		base: Vector3,
		rise: number,
		phase: number,
		drift: Vector3,
	}
	local list: { Lantern } = {}
	local lights = Fx.count(4, 2)
	for i = 1, Fx.count(16, 8) do
		local color = LANTERN_COLORS[(i - 1) % #LANTERN_COLORS + 1]
		local part = Fx.part(kit, Enum.PartType.Block, Vector3.new(0.9, 1.2, 0.9), color, 0)
		part.Material = Enum.Material.Neon
		local gui = Fx.glow(part, GLOW, 7, color, 0.35)
		local light: PointLight? = nil
		if i <= lights then
			local created = Instance.new("PointLight")
			created.Color = color
			created.Range = 16
			created.Brightness = 1.4
			created.Shadows = false
			created.Parent = part
			light = created
		end
		table.insert(list, {
			part = part,
			glow = image(gui),
			light = light,
			base = center + Vector3.new(
				random:NextNumber(-0.5, 0.5) * spread.X,
				random:NextNumber(0, 1) * spread.Y,
				random:NextNumber(-0.5, 0.5) * spread.Z
			),
			rise = random:NextNumber(0.5, 1.1),
			phase = random:NextNumber(0, math.pi * 2),
			drift = Vector3.new(random:NextNumber(0.6, 1), 0, random:NextNumber(-0.3, 0.3)),
		})
	end
	local self = { wind = 0, gone = 0, update = nil :: any, destroy = nil :: any }
	local blown = Vector3.zero
	self.update = function(t: number, dt: number)
		local wind = self.wind
		blown += Vector3.new(1, 0.15, 0) * (wind * wind * 26 + self.gone * 90) * dt
		for _, lantern in list do
			local sway = 0.6 + wind * 2.5
			local position = lantern.base
				+ Vector3.new(
					math.sin(t * 0.7 + lantern.phase) * sway,
					t * lantern.rise,
					math.cos(t * 0.55 + lantern.phase) * sway
				)
				+ lantern.drift * blown.X
				+ Vector3.new(0, blown.Y, 0)
			lantern.part.CFrame = CFrame.new(position)
				* CFrame.Angles(math.sin(t * 1.3 + lantern.phase) * (0.08 + wind * 0.4), t * 0.3, 0)
			local flicker = 1 - wind * 0.45 * (0.5 + 0.5 * math.noise(t * 6, lantern.phase))
			local fade = 1 - self.gone
			lantern.glow.ImageTransparency = 1 - (0.65 * flicker * fade)
			lantern.part.Transparency = 1 - fade
			if lantern.light then
				lantern.light.Brightness = 1.4 * flicker * fade
			end
		end
	end
	self.destroy = function()
		for _, lantern in list do
			lantern.part:Destroy()
		end
	end
	return self
end

---------------------------------------------------------------------------
-- Mondlicht-Strahlen mit Staub
---------------------------------------------------------------------------

-- Breite, schräge Lichtbahnen aus Richtung des Monds auf die Punkte am Boden
function Fx.shafts(
	kit: Kit,
	grounds: { Vector3 },
	from: Vector3,
	color: Color3
): Effect & { strength: number }
	local beams: { Beam } = {}
	for index, ground in grounds do
		local top = Fx.point(kit, ground + from * 170)
		local bottom = Fx.point(kit, ground)
		local beam = Fx.beam(top, bottom, 1, color, sequence({ { 0, 1 }, { 1, 1 } }))
		beam.Width0 = 26 + index * 3
		beam.Width1 = 11 + index * 2
		beam.Texture = GLOW
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.Segments = 8
		table.insert(beams, beam)
	end
	-- Staub, der im Licht tanzt
	local dust = Fx.holder(kit, grounds[1] + Vector3.new(0, 12, 0), Vector3.new(60, 24, 60))
	local emitter = Fx.emitter(dust, {
		Texture = SPARKLE,
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 210)),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.3, 0.32 }, { 0.7, 0.26 }, { 1, 0 } }),
		Lifetime = NumberRange.new(4, 7),
		Speed = NumberRange.new(0.2, 0.8),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0.3, 0.15, 0),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = 0,
	})
	local self = { strength = 0, update = nil :: any, destroy = nil :: any }
	local shown = -1
	self.update = function(t: number, _dt: number)
		local s = self.strength
		if math.abs(s - shown) > 0.004 then
			shown = s
			for index, beam in beams do
				local breathe = 0.04 * math.sin(t * 0.8 + index)
				local top = 1 - s * (0.16 + breathe)
				beam.Transparency = sequence({ { 0, 1 }, { 0.15, top }, { 0.75, 1 - s * 0.1 }, { 1, 1 } })
			end
		end
		emitter.Rate = 22 * Fx.amount() * s
	end
	self.destroy = function()
		dust:Destroy()
		for _, beam in beams do
			local a = beam.Attachment0
			local b = beam.Attachment1
			beam:Destroy()
			if a then
				a:Destroy()
			end
			if b then
				b:Destroy()
			end
		end
	end
	return self
end

---------------------------------------------------------------------------
-- Sternschnuppen (Vorrat): heller Kopf, Schweif als Strahl
---------------------------------------------------------------------------

type Streak = {
	head: Attachment,
	tail: Attachment,
	beam: Beam,
	glow: BillboardGui,
	label: ImageLabel,
	position: Vector3,
	velocity: Vector3,
	gravity: number,
	age: number,
	life: number,
	length: number,
	width: number,
	size: number,
	active: boolean,
	follow: (() -> Vector3?)?, -- Kopf folgt einem Punkt (z. B. einer Figur)
	last: Vector3,
	fade: number, -- zuletzt gesetztes Verglühen (nur Änderungen schreiben)
}

export type Streaks = {
	spawn: (
		from: Vector3,
		velocity: Vector3,
		life: number,
		color: Color3,
		width: number?,
		length: number?,
		gravity: number?
	) -> (),
	follow: (point: () -> Vector3?, life: number, color: Color3, width: number?, length: number?) -> (),
	update: (dt: number) -> (),
	clear: () -> (),
	destroy: () -> (),
	active: () -> number,
}

function Fx.streaks(kit: Kit, max: number): Streaks
	local pool: { Streak } = {}
	local function make(): Streak
		local head = Fx.point(kit, Vector3.zero)
		local tail = Fx.point(kit, Vector3.zero)
		local beam = Fx.beam(tail, head, 1, WHITE, sequence({ { 0, 1 }, { 1, 0 } }))
		beam.Enabled = false
		local glow = Fx.glow(head, STAR, 3, WHITE, 0)
		glow.Enabled = false
		return {
			head = head,
			tail = tail,
			beam = beam,
			glow = glow,
			label = image(glow),
			position = Vector3.zero,
			velocity = Vector3.zero,
			gravity = 0,
			age = 0,
			life = 1,
			length = 10,
			width = 1,
			size = 3,
			active = false,
			follow = nil,
			last = Vector3.zero,
			fade = -1,
		}
	end
	-- (alle gleich anlegen, im Schwarz vor dem Start: beim großen Sternenfall auf einen Schlag
	-- hundert neue Instanzen wären ein spürbarer Ruckler)
	for _ = 1, max do
		table.insert(pool, make())
	end
	local function free(): Streak?
		for _, streak in pool do
			if not streak.active then
				return streak
			end
		end
		if #pool < max then
			local streak = make()
			table.insert(pool, streak)
			return streak
		end
		return nil
	end
	local function start(
		streak: Streak,
		position: Vector3,
		life: number,
		color: Color3,
		width: number,
		length: number
	)
		streak.position = position
		streak.last = position
		streak.age = 0
		streak.life = life
		streak.width = width
		streak.length = length
		streak.size = width * 3.2
		streak.active = true
		streak.beam.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(120, 140, 255), 0.35), color)
		streak.label.ImageColor3 = color:Lerp(WHITE, 0.5)
		streak.head.Position = position
		streak.tail.Position = position
		streak.beam.Enabled = true
		streak.glow.Enabled = true
		streak.fade = -1
	end
	local self = {} :: Streaks
	self.spawn = function(from, velocity, life, color, width, length, gravity)
		local streak = free()
		if not streak then
			return
		end
		start(streak, from, life, color, width or 1, length or 14)
		streak.velocity = velocity
		streak.gravity = gravity or 0
		streak.follow = nil
	end
	self.follow = function(point, life, color, width, length)
		local streak = free()
		local at = point()
		if not streak or not at then
			return
		end
		start(streak, at, life, color, width or 1.2, length or 12)
		streak.velocity = Vector3.zero
		streak.gravity = 0
		streak.follow = point
	end
	self.update = function(dt)
		for _, streak in pool do
			if not streak.active then
				continue
			end
			streak.age += dt
			local life = streak.age / streak.life
			if life >= 1 then
				streak.active = false
				streak.beam.Enabled = false
				streak.glow.Enabled = false
				continue
			end
			local direction: Vector3
			if streak.follow then
				local at = streak.follow()
				if at then
					streak.position = at
				end
				local moved = streak.position - streak.last
				direction = if moved.Magnitude > 1e-3 then moved.Unit else Vector3.yAxis
				streak.last = streak.position
			else
				streak.velocity += Vector3.new(0, -streak.gravity * dt, 0)
				streak.position += streak.velocity * dt
				direction = if streak.velocity.Magnitude > 1e-3 then streak.velocity.Unit else -Vector3.yAxis
			end
			-- Schweif wächst erst heraus, am Ende verglüht alles
			local grow = math.min(1, streak.age / 0.25)
			local fade = if life > 0.7 then (life - 0.7) / 0.3 else 0
			streak.head.Position = streak.position
			streak.tail.Position = streak.position - direction * streak.length * grow
			-- (Breite, Transparenz und Größe nur, wenn sich das Verglühen merklich ändert)
			local stepped = math.floor(fade * 20) / 20
			if stepped ~= streak.fade then
				streak.fade = stepped
				streak.beam.Width0 = 0
				streak.beam.Width1 = streak.width * (1 - stepped * 0.6)
				streak.beam.Transparency = NumberSequence.new(1, stepped * 0.9)
				streak.label.ImageTransparency = stepped
				local s = streak.size * (1 - stepped * 0.5)
				streak.glow.Size = UDim2.fromScale(s, s)
			end
		end
	end
	self.clear = function()
		for _, streak in pool do
			streak.active = false
			streak.beam.Enabled = false
			streak.glow.Enabled = false
		end
	end
	self.destroy = function()
		for _, streak in pool do
			streak.head:Destroy()
			streak.tail:Destroy()
		end
		table.clear(pool)
	end
	self.active = function()
		local n = 0
		for _, streak in pool do
			if streak.active then
				n += 1
			end
		end
		return n
	end
	return self
end

---------------------------------------------------------------------------
-- Das große Sternbild über Lumi: die Hüterin mit erhobenen Armen
---------------------------------------------------------------------------

local FIGURE: { Vector2 } = {
	Vector2.new(0, 4.3), -- 1 Stern über dem Kopf
	Vector2.new(0, 2.7), -- 2 Kopf
	Vector2.new(0, 1.9), -- 3 Hals
	Vector2.new(-1.5, 2.4), -- 4 Ellbogen links
	Vector2.new(-2.5, 3.6), -- 5 Hand links
	Vector2.new(1.5, 2.4), -- 6 Ellbogen rechts
	Vector2.new(2.5, 3.6), -- 7 Hand rechts
	Vector2.new(0, 0.3), -- 8 Mitte
	Vector2.new(-1.4, -1.7), -- 9 Saum links
	Vector2.new(1.4, -1.7), -- 10 Saum rechts
	Vector2.new(0, -1.2), -- 11 Saum Mitte
}
local LINES = {
	{ 2, 1 },
	{ 3, 2 },
	{ 3, 4 },
	{ 4, 5 },
	{ 3, 6 },
	{ 6, 7 },
	{ 3, 8 },
	{ 8, 9 },
	{ 8, 10 },
	{ 9, 11 },
	{ 11, 10 },
}

-- center: Mitte am Himmel, facing: Richtung zum Betrachter, scale: Studs je Einheit.
-- reveal (0..1) zeichnet die Linien nacheinander, flicker (0..1) lässt sie stocken, fade blendet aus.
function Fx.constellation(
	kit: Kit,
	center: Vector3,
	facing: Vector3,
	scale: number
): Effect & { reveal: number, flicker: number, fade: number }
	local right = facing:Cross(Vector3.yAxis).Unit
	local up = right:Cross(facing).Unit
	local random = Random.new(5)
	type Point = { attachment: Attachment, gui: BillboardGui, label: ImageLabel, size: number, phase: number }
	local points: { Point } = {}
	local function addStar(position: Vector3, size: number)
		local attachment = Fx.point(kit, position)
		local gui = Fx.glow(attachment, STAR, size, Color3.fromRGB(255, 240, 190), 1)
		-- weicher Hof um jeden Stern
		local halo = Fx.glow(attachment, GLOW, size * 2.6, Color3.fromRGB(255, 200, 140), 1)
		halo.Name = "Halo"
		table.insert(points, {
			attachment = attachment,
			gui = gui,
			label = image(gui),
			size = size,
			phase = random:NextNumber(0, math.pi * 2),
		})
	end
	for index, point in FIGURE do
		addStar(center + right * point.X * scale + up * point.Y * scale, if index == 1 then 11 else 7.5)
	end
	-- verstreute kleine Sterne drumherum
	for _ = 1, Fx.count(12, 6) do
		local offset = Vector2.new(random:NextNumber(-4.2, 4.2), random:NextNumber(-2.6, 5.2))
		addStar(center + right * offset.X * scale + up * offset.Y * scale, random:NextNumber(2.5, 4.5))
	end
	local lines: { Beam } = {}
	for _, pair in LINES do
		local a, b = points[pair[1]], points[pair[2]]
		-- (die Linie wächst: ein eigenes Ende wandert von a nach b)
		local tip = Fx.point(kit, a.attachment.Position)
		local beam = Fx.beam(a.attachment, tip, 0.9, Color3.fromRGB(255, 226, 150), NumberSequence.new(1))
		beam:SetAttribute("To", b.attachment.Position)
		table.insert(lines, beam)
	end
	local self = { reveal = 0, flicker = 0, fade = 0, update = nil :: any, destroy = nil :: any }
	self.update = function(t: number, _dt: number)
		local reveal = self.reveal
		local fade = self.fade
		local count = #lines
		for index, beam in lines do
			local a = math.clamp(reveal * count - (index - 1), 0, 1)
			local from = (beam.Attachment0 :: Attachment).Position
			local to = beam:GetAttribute("To") :: Vector3
			local tip = beam.Attachment1 :: Attachment
			tip.Position = from:Lerp(to, smooth(a))
			local on = 1
			if self.flicker > 0 then
				-- stockendes Licht: Linien setzen kurz aus
				on = if math.noise(t * 9, index * 1.7) > 0.25 - self.flicker * 0.5
					then 1 - self.flicker
					else 1
			end
			local visible = if a > 0 then (1 - fade) * on else 0
			beam.Transparency = NumberSequence.new(1 - visible * 0.75)
			beam.Width0 = 0.9 + visible * 0.4
			beam.Width1 = beam.Width0
		end
		for index, point in points do
			local own = if index <= #FIGURE
				then math.clamp(reveal * count * 1.1 - (index - 1) * 0.9, 0, 1)
				else math.clamp(reveal * 1.4 - 0.2, 0, 1)
			local twinkle = 0.75 + 0.25 * math.sin(t * 2.6 + point.phase)
			local on = 1
			if self.flicker > 0 and math.noise(t * 7, index * 0.9) > 0.3 - self.flicker * 0.6 then
				on = 0.2
			end
			local visible = own * (1 - fade) * twinkle * on
			point.label.ImageTransparency = 1 - visible
			local s = point.size * (0.6 + 0.4 * own) * (0.9 + 0.2 * twinkle)
			point.gui.Size = UDim2.fromScale(s, s)
			local halo = point.attachment:FindFirstChild("Halo") :: BillboardGui?
			if halo then
				(halo:FindFirstChild("Image") :: ImageLabel).ImageTransparency = 1 - visible * 0.45
			end
		end
	end
	self.destroy = function()
		for _, point in points do
			point.attachment:Destroy()
		end
		for _, beam in lines do
			local tip = beam.Attachment1
			if tip then
				tip:Destroy()
			end
		end
	end
	return self
end

---------------------------------------------------------------------------
-- Das Himmelszelt: Risse laufen darüber, dann zerspringt es
---------------------------------------------------------------------------

export type Dome = Effect & {
	crack: number, -- 0..1 wie weit die Risse gelaufen sind
	tension: number, -- 0..1 Scherben flimmern schon sichtbar
	shatterAt: number?, -- Szenenzeit des Zerspringens
	shards: () -> { BasePart },
}

-- Kuppel aus dreieckigen Scherben um center (unsichtbar, bis es reißt). impact: Richtung
-- des Einschlags vom Mittelpunkt aus.
function Fx.dome(
	kit: Kit,
	center: Vector3,
	radius: number,
	impact: Vector3,
	starfall: (Vector3, Vector3) -> ()
): Dome
	local random = Random.new(17)
	local bands = Fx.count(8, 5)
	local segmentsBase = Fx.count(34, 18)
	local from, to = math.rad(6), math.rad(84)
	local low = Color3.fromRGB(40, 50, 150)
	local high = Color3.fromRGB(120, 70, 190)
	type Piece = {
		part: WedgePart,
		base: CFrame,
		color: Color3,
		distance: number, -- Abstand zum Einschlag (0..1)
		shown: number, -- zuletzt gesetzte Transparenz (nur Änderungen schreiben)
		velocity: Vector3,
		spin: Vector3,
		delay: number,
		star: boolean,
	}
	local pieces: { Piece } = {}
	local impactUnit = impact.Unit
	for band = 1, bands do
		local e0 = from + (to - from) * (band - 1) / bands
		local e1 = from + (to - from) * band / bands
		local mid = (e0 + e1) / 2
		local segments = math.max(5, math.round(segmentsBase * math.cos(mid)))
		local height = radius * (e1 - e0) * 1.03
		local width = 2 * math.pi * radius * math.cos(e0) / segments * 1.03
		for segment = 1, segments do
			local azimuth = (segment + (band % 2) * 0.5) / segments * math.pi * 2
			local cosMid, sinMid = math.cos(mid), math.sin(mid)
			local radial = Vector3.new(cosMid * math.cos(azimuth), sinMid, cosMid * math.sin(azimuth))
			local upVector = Vector3.new(-sinMid * math.cos(azimuth), cosMid, -sinMid * math.sin(azimuth))
			local base = CFrame.fromMatrix(center + radial * radius, radial, upVector, radial:Cross(upVector))
			for half = 1, 2 do
				local shade = random:NextNumber(-0.12, 0.12)
				local color = low:Lerp(high, (band - 0.5) / bands)
				color = if shade > 0 then color:Lerp(WHITE, shade) else color:Lerp(Color3.new(), -shade)
				local shard = Instance.new("WedgePart")
				shard.Anchored = true
				shard.CanCollide = false
				shard.CanQuery = false
				shard.CanTouch = false
				shard.CastShadow = false
				shard.Material = Enum.Material.Neon
				shard.Color = color
				shard.Transparency = 1
				shard.Size = Vector3.new(0.6, height, width)
				local cframe = if half == 1 then base else base * CFrame.Angles(math.pi, 0, 0)
				shard.CFrame = cframe
				shard.Parent = kit.folder
				-- Winkelabstand zum Einschlag (0 = dort, 1 = gegenüber)
				local distance = math.acos(math.clamp(radial:Dot(impactUnit), -1, 1)) / math.pi
				local outward = (radial + Vector3.new(0, -0.35, 0)).Unit
				table.insert(pieces, {
					part = shard,
					base = cframe,
					color = color,
					distance = distance,
					shown = 1,
					velocity = outward * random:NextNumber(25, 70)
						+ Vector3.new(0, random:NextNumber(-20, 10), 0),
					spin = Vector3.new(
						random:NextNumber(-2, 2),
						random:NextNumber(-2, 2),
						random:NextNumber(-2, 2)
					),
					delay = distance * 0.9 + random:NextNumber(0, 0.18),
					star = half == 1 and random:NextNumber() < 0.28,
				})
			end
		end
	end

	-- Risse: verzweigte Linien über die Kuppel, vom Einschlag aus
	type Crack = { a: Attachment, b: Attachment, beam: Beam, at: number, from: Vector3, to: Vector3 }
	local cracks: { Crack } = {}
	local function onSphere(direction: Vector3): Vector3
		return center + direction.Unit * (radius - 2)
	end
	local function branch(
		direction: Vector3,
		heading: Vector3,
		steps: number,
		start: number,
		width: number,
		depth: number
	)
		local current = direction.Unit
		local ahead = (heading - current * heading:Dot(current)).Unit
		local reach = start
		for _ = 1, steps do
			local turn = random:NextNumber(-0.55, 0.55)
			local side = current:Cross(ahead).Unit
			ahead = (ahead + side * turn).Unit
			local step = random:NextNumber(0.07, 0.12)
			local nextDir = (current + ahead * step).Unit
			local a = Fx.point(kit, onSphere(current))
			local b = Fx.point(kit, onSphere(current))
			local beam = Fx.beam(a, b, width, Color3.fromRGB(240, 220, 255), NumberSequence.new(1))
			beam.Enabled = false
			table.insert(
				cracks,
				{ a = a, b = b, beam = beam, at = reach, from = onSphere(current), to = onSphere(nextDir) }
			)
			reach += step
			-- Zweige
			if depth < 2 and random:NextNumber() < 0.28 then
				branch(
					nextDir,
					side * (if random:NextNumber() < 0.5 then 1 else -1) + ahead * 0.4,
					math.floor(steps * 0.5),
					reach,
					width * 0.6,
					depth + 1
				)
			end
			ahead = (ahead - nextDir * ahead:Dot(nextDir)).Unit
			current = nextDir
		end
	end
	local arms = Fx.count(7, 5)
	for i = 1, arms do
		local angle = i / arms * math.pi * 2 + random:NextNumber(-0.3, 0.3)
		local side = impactUnit:Cross(Vector3.yAxis).Unit
		local upish = side:Cross(impactUnit).Unit
		local heading = side * math.cos(angle) + upish * math.sin(angle)
		branch(impactUnit, heading, Fx.count(14, 9), 0, 3.4, 0)
	end
	local maxReach = 0
	for _, crack in cracks do
		maxReach = math.max(maxReach, crack.at)
	end

	local self = {
		crack = 0,
		tension = 0,
		shatterAt = nil :: number?,
		update = nil :: any,
		destroy = nil :: any,
		shards = nil :: any,
	}
	local shattered = false
	local moveParts: { BasePart } = table.create(#pieces)
	local moveFrames: { CFrame } = table.create(#pieces)
	self.update = function(t: number, _dt: number)
		-- Risse laufen
		local front = self.crack * maxReach
		for _, crack in cracks do
			local grow = math.clamp((front - crack.at) / 0.1, 0, 1)
			if grow > 0 and not shattered then
				crack.beam.Enabled = true
				crack.b.Position = crack.from:Lerp(crack.to, grow)
				crack.a.Position = crack.from
				local pulse = 0.65 + 0.35 * math.sin(t * 13 + crack.at * 20)
				crack.beam.Transparency = NumberSequence.new(1 - pulse * (0.55 + self.tension * 0.4))
			else
				crack.beam.Enabled = false
			end
		end
		local shatter = self.shatterAt
		if not shatter or t < shatter then
			-- Spannung: die Scherben am Einschlag schimmern schon und zittern
			local tension = self.tension
			if tension > 0 then
				table.clear(moveParts)
				table.clear(moveFrames)
				for _, piece in pieces do
					local near = math.clamp(1 - piece.distance * 2.2 + tension * 0.6, 0, 1) * tension
					local transparency = 1 - near * 0.35
					if math.abs(transparency - piece.shown) > 0.01 then
						piece.shown = transparency
						piece.part.Transparency = transparency
					end
					if near > 0.05 then
						local jitter = math.noise(t * 17, piece.distance * 40) * near * 1.6
						table.insert(moveParts, piece.part)
						table.insert(moveFrames, piece.base + piece.base.RightVector * jitter)
					end
				end
				if #moveParts > 0 then
					workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
				end
			end
			return
		end
		-- Zerspringen: Welle vom Einschlag aus; die Scherben fliegen, drehen sich, verglühen
		if not shattered then
			shattered = true
			for _, crack in cracks do
				crack.beam.Enabled = false
			end
		end
		local elapsed = t - shatter
		table.clear(moveParts)
		table.clear(moveFrames)
		for _, piece in pieces do
			local age = elapsed - piece.delay
			if age < 0 then
				-- die Welle ist noch nicht da: der Himmel hält noch, hell gerandet
				if piece.shown ~= 0.72 then
					piece.shown = 0.72
					piece.part.Transparency = 0.72
					piece.part.Color = piece.color:Lerp(WHITE, 0.3)
				end
			elseif age < 3.4 then
				if piece.star then
					piece.star = false
					-- aus jeder zweiten Scherbe stürzt ein Stern
					starfall(piece.base.Position, piece.velocity * 1.8)
				end
				local offset = piece.velocity * age + Vector3.new(0, -26 * age * age, 0)
				table.insert(moveParts, piece.part)
				table.insert(
					moveFrames,
					(piece.base + offset)
						* CFrame.Angles(piece.spin.X * age, piece.spin.Y * age, piece.spin.Z * age)
				)
				if age < 0.4 then
					local flash = math.clamp(1 - age / 0.35, 0, 1)
					piece.part.Color = piece.color:Lerp(WHITE, 0.15 + flash * 0.6)
				end
				local transparency = 0.25 + 0.75 * smooth(age / 3.4)
				if math.abs(transparency - piece.shown) > 0.01 then
					piece.shown = transparency
					piece.part.Transparency = transparency
				end
			elseif piece.shown < 1 then
				piece.shown = 1
				piece.part.Transparency = 1
			end
		end
		if #moveParts > 0 then
			workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	self.shards = function()
		local list = {}
		for _, piece in pieces do
			table.insert(list, piece.part)
		end
		return list
	end
	self.destroy = function()
		for _, piece in pieces do
			piece.part:Destroy()
		end
		for _, crack in cracks do
			crack.a:Destroy()
			crack.b:Destroy()
		end
	end
	return self :: any
end

---------------------------------------------------------------------------
-- Schattenkäfig (Lumi)
---------------------------------------------------------------------------

-- Gebogene Schattenstäbe, die sich um einen Punkt schließen. close 0..1, center wird von außen
-- gesetzt (der Käfig wird fortgezogen).
function Fx.cage(kit: Kit, radius: number): Effect & { close: number, center: Vector3, glow: number }
	local bars = 8
	local segments = 4
	local color = Color3.fromRGB(70, 30, 120)
	type Bar = { parts: { Part } }
	local list: { Bar } = {}
	for _ = 1, bars do
		local parts = {}
		for _ = 1, segments do
			local part = Fx.part(kit, Enum.PartType.Block, Vector3.new(0.4, 1, 0.4), color, 1)
			part.Material = Enum.Material.Neon
			table.insert(parts, part)
		end
		table.insert(list, { parts = parts })
	end
	local core = Fx.holder(kit, Vector3.zero)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 90, 255)
	light.Range = 16
	light.Brightness = 0
	light.Shadows = false
	light.Parent = core
	local smoke = Fx.emitter(core, {
		Texture = PUFF,
		Color = ColorSequence.new(Color3.fromRGB(90, 50, 160), Color3.fromRGB(30, 16, 60)),
		Size = sequence({ { 0, 2 }, { 1, 5 } }),
		Transparency = sequence({ { 0, 0.4 }, { 0.6, 0.55 }, { 1, 1 } }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		LightEmission = 0.1,
	})
	local self = {
		close = 0,
		center = Vector3.zero,
		glow = 0,
		update = nil :: any,
		destroy = nil :: any,
	}
	self.update = function(t: number, _dt: number)
		local close = self.close
		core.Position = self.center
		light.Brightness = close * 2.4 + self.glow
		smoke.Rate = if close > 0.02 then 26 * Fx.amount() else 0
		for index, bar in list do
			local azimuth = index / bars * math.pi * 2 + t * 0.6
			-- Stäbe wachsen vom unteren Pol nach oben (Krallen, die sich schließen)
			for s, part in bar.parts do
				local a0 = (s - 1) / segments
				local a1 = s / segments
				local reach = math.clamp(close * segments - (s - 1), 0, 1)
				if reach <= 0 then
					part.Transparency = 1
					continue
				end
				local function at(a: number): Vector3
					local polar = math.pi * (1 - a) -- unten = pi, oben = 0
					local r = radius * math.sin(polar) * (0.75 + 0.25 * close)
					return self.center
						+ Vector3.new(
							math.cos(azimuth) * r,
							math.cos(polar) * radius * 1.15,
							math.sin(azimuth) * r
						)
				end
				local p0 = at(a0)
				local p1 = at(a0 + (a1 - a0) * reach)
				local length = (p1 - p0).Magnitude
				if length < 0.05 then
					part.Transparency = 1
					continue
				end
				part.Size = Vector3.new(0.38, 0.38, math.max(0.05, length + 0.3))
				part.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
				part.Transparency = 0.05
			end
		end
	end
	self.destroy = function()
		for _, bar in list do
			for _, part in bar.parts do
				part:Destroy()
			end
		end
		core:Destroy()
	end
	return self
end

---------------------------------------------------------------------------
-- Sternenstaub-Wirbel
---------------------------------------------------------------------------

-- Funken, die in einer Spirale um eine senkrechte Achse aufsteigen. amount 0..1
function Fx.swirl(
	kit: Kit,
	count: number,
	color: Color3
): Effect & { center: Vector3, amount: number, radius: number }
	local random = Random.new(23)
	type Mote = {
		point: Attachment,
		label: ImageLabel,
		gui: BillboardGui,
		phase: number,
		height: number,
		speed: number,
		size: number,
	}
	local motes: { Mote } = {}
	for _ = 1, count do
		local point = Fx.point(kit, Vector3.zero)
		local size = random:NextNumber(0.6, 1.5)
		local gui = Fx.glow(point, SPARKLE, size, color:Lerp(WHITE, random:NextNumber(0, 0.5)), 1)
		table.insert(motes, {
			point = point,
			label = image(gui),
			gui = gui,
			phase = random:NextNumber(0, math.pi * 2),
			height = random:NextNumber(0, 1),
			speed = random:NextNumber(0.8, 1.5),
			size = size,
		})
	end
	local self = { center = Vector3.zero, amount = 0, radius = 5, update = nil :: any, destroy = nil :: any }
	self.update = function(t: number, _dt: number)
		local amount = self.amount
		for _, mote in motes do
			if amount <= 0.01 then
				mote.gui.Enabled = false
				continue
			end
			mote.gui.Enabled = true
			local h = (mote.height + t * 0.18 * mote.speed) % 1
			local angle = mote.phase + t * 2.4 * mote.speed
			local r = self.radius * (1.1 - h * 0.6)
			mote.point.Position = self.center
				+ Vector3.new(math.cos(angle) * r, h * 9 - 1, math.sin(angle) * r)
			local edge = math.sin(h * math.pi)
			mote.label.ImageTransparency = 1 - edge * amount
		end
	end
	self.destroy = function()
		for _, mote in motes do
			mote.point:Destroy()
		end
	end
	return self
end

---------------------------------------------------------------------------
-- Leuchten (Weltentor, Stationen)
---------------------------------------------------------------------------

-- Weicher Schein mit Funken und Licht an einem Punkt; strength 0..1
function Fx.beacon(kit: Kit, position: Vector3, color: Color3, size: number): Effect & { strength: number }
	local holder = Fx.holder(kit, position, Vector3.new(size * 0.6, size * 0.6, size * 0.6))
	local glow = Fx.glow(holder, GLOW, size * 2, color, 1)
	local label = image(glow)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = size * 2.2
	light.Brightness = 0
	light.Shadows = false
	light.Parent = holder
	local sparks = Fx.emitter(holder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(color:Lerp(WHITE, 0.4)),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.2, 0.7 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.9, 1.6),
		Speed = NumberRange.new(1.5, 4),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 2, 0),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	local self = { strength = 0, update = nil :: any, destroy = nil :: any }
	self.update = function(t: number, _dt: number)
		local s = self.strength
		local pulse = 0.85 + 0.15 * math.sin(t * 3.1)
		label.ImageTransparency = math.clamp(1 - s * 0.45 * pulse, 0.05, 1)
		light.Brightness = s * 2.2 * pulse
		sparks.Rate = 24 * Fx.amount() * s
	end
	self.destroy = function()
		holder:Destroy()
	end
	return self
end

-- Langsam fallende Sterne um einen Punkt (Zeitlupe)
function Fx.slowRain(kit: Kit, center: Vector3, size: Vector3): Effect & { rate: number }
	local holder = Fx.holder(kit, center, size)
	local emitter = Fx.emitter(holder, {
		Texture = STAR,
		Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), Color3.fromRGB(180, 200, 255)),
		LightEmission = 1,
		Size = sequence({ { 0, 0 }, { 0.15, 0.9 }, { 0.85, 0.7 }, { 1, 0 } }),
		Lifetime = NumberRange.new(7, 10),
		Speed = NumberRange.new(1.2, 2.6),
		EmissionDirection = Enum.NormalId.Bottom,
		SpreadAngle = Vector2.new(12, 12),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-25, 25),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	local self = { rate = 0, update = nil :: any, destroy = nil :: any }
	self.update = function(_t: number, _dt: number)
		emitter.Rate = 30 * Fx.amount() * self.rate
	end
	self.destroy = function()
		holder:Destroy()
	end
	return self
end

-- Einmaliger Funkenstoß an einem Punkt
function Fx.burst(kit: Kit, position: Vector3, color: Color3, count: number, speed: number?)
	local holder = Fx.holder(kit, position)
	local emitter = Fx.emitter(holder, {
		Texture = SPARKLE,
		Color = ColorSequence.new(color),
		LightEmission = 1,
		Size = sequence({ { 0, 1.2 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new((speed or 16) * 0.4, speed or 16),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
	})
	emitter:Emit(GraphicsController.particles(count))
	task.delay(1.5, function()
		holder:Destroy()
	end)
end

return Fx
