--!strict
-- Werkzeugkasten für die großen Lobby-Ereignisse (Nox-Raid, Server-Momente). Alles entsteht
-- im Code aus Teilen, Partikeln und den vorhandenen Effekt-Bildern – keine eigenen Assets:
--   * leuchtende Teile aus einem Vorrat (take/give), damit Angriffe nicht ständig Instanzen
--     anlegen und wegwerfen
--   * laufende Effekte in Gruppen (run/clear): eine Schleife für alle, jede Gruppe lässt sich
--     auf einen Schlag abräumen
--   * Funkenstoß, Lichtblitz, Kamera-Wackeln
--   * Himmel färben in Schichten (setTint): jede Schicht ist eine eigene Farbkorrektur in
--     Lighting, die beim Abschalten weich zurückfährt und dann gelöscht wird – danach ist die
--     Beleuchtung exakt wie vorher, egal was dazwischen sonst an Lighting gedreht wurde
--   * gefärbter Mond (setMoon): eine Lichtscheibe genau dort, wo der Mond in die Skybox gemalt
--     ist (in der Lichtrichtung von Lighting)
-- Partikelmengen folgen der Grafik-Stufe (GraphicsController).

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)

export type Look = { Tint: Color3?, Brightness: number?, Contrast: number?, Saturation: number? }

type Running = { group: string, update: (clock: number, dt: number) -> boolean, cleanup: (() -> ())? }

type Moon = {
	part: Part,
	glow: ImageLabel,
	disc: Frame,
	alpha: number,
	target: number,
	rate: number,
}

local POOL_LIMIT = 160
local MOON_DISTANCE = 900
local WHITE = Color3.new(1, 1, 1)

local WorldFx = {}

WorldFx.Images = AssetIds.Images :: { [string]: string }

local player = Players.LocalPlayer
local folder: Folder? = nil
local pool: { Part } = {}
local running: { Running } = {}
local moons: { [string]: Moon } = {}
local closing: { [Instance]: number } = {}
local shakeStrength, shakeStart, shakeTime = 0, 0, 0

---------------------------------------------------------------------------
-- Grafik-Stufe
---------------------------------------------------------------------------

-- "Low" | "Medium" | "High"
function WorldFx.detail(): string
	return AppStore:get().quality
end

-- Faktor für Partikelmengen (0.25 .. 1)
function WorldFx.amount(): number
	local preset = GraphicsController.getPreset()
	return if preset then preset.ParticleRate else 1
end

---------------------------------------------------------------------------
-- Teile
---------------------------------------------------------------------------

function WorldFx.folder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_LobbyFx"
	created.Parent = workspace
	folder = created
	return created
end

-- Leuchtendes Teil ohne Kollision (aus dem Vorrat, wenn eins frei ist)
function WorldFx.take(shape: Enum.PartType, size: Vector3, color: Color3, transparency: number): Part
	local part = table.remove(pool)
	if not part then
		part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end
	local taken = part :: Part
	taken.Shape = shape
	taken.Material = Enum.Material.Neon
	taken.Size = size
	taken.Color = color
	taken.Transparency = transparency
	taken.Parent = WorldFx.folder()
	return taken
end

-- Teil zurück in den Vorrat (nur Teile ohne Kinder: wer Lichter oder Partikel anhängt,
-- zerstört sein Teil selbst)
function WorldFx.give(part: Part)
	if #pool >= POOL_LIMIT or #part:GetChildren() > 0 then
		part:Destroy()
		return
	end
	part.Parent = nil
	table.insert(pool, part)
end

-- Flache Scheibe am Boden (liegender Zylinder)
function WorldFx.disc(center: Vector3, radius: number, color: Color3, transparency: number): Part
	local part =
		WorldFx.take(Enum.PartType.Cylinder, Vector3.new(0.25, radius * 2, radius * 2), color, transparency)
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	return part
end

function WorldFx.setDiscRadius(part: Part, radius: number)
	part.Size = Vector3.new(part.Size.X, radius * 2, radius * 2)
end

---------------------------------------------------------------------------
-- Laufende Effekte
---------------------------------------------------------------------------

-- update läuft jeden Frame, bis es false liefert; cleanup läuft danach (oder bei clear)
function WorldFx.run(group: string, update: (clock: number, dt: number) -> boolean, cleanup: (() -> ())?)
	table.insert(running, { group = group, update = update, cleanup = cleanup })
end

-- Alle laufenden Effekte einer Gruppe sofort beenden
function WorldFx.clear(group: string)
	for index = #running, 1, -1 do
		local entry = running[index]
		if entry.group == group then
			table.remove(running, index)
			if entry.cleanup then
				entry.cleanup()
			end
		end
	end
end

---------------------------------------------------------------------------
-- Einzelne Effekte
---------------------------------------------------------------------------

-- Kamera wackelt; wer weiter weg steht (at), spürt weniger
function WorldFx.shake(strength: number, time: number, at: Vector3?)
	local scale = 1
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if at and root then
		scale = math.clamp(1 - ((root.Position - at).Magnitude - 30) / 160, 0.1, 1)
	end
	local value = strength * scale
	local left = math.max(0, 1 - (os.clock() - shakeStart) / math.max(shakeTime, 0.01)) * shakeStrength
	if value >= left then
		shakeStrength, shakeStart, shakeTime = value, os.clock(), time
	end
end

-- Funkenstoß (Sterne) oder, mit texture, Staub- und Schattenwolken
function WorldFx.burst(
	position: Vector3,
	color: Color3,
	count: number,
	speed: number?,
	texture: string?,
	size: number?
)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture or WorldFx.Images.fx_star or ""
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = if texture then 0.2 else 1
	emitter.LightInfluence = 0
	local s = size or 1.6
	emitter.Size = if texture
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, s * 0.5),
			NumberSequenceKeypoint.new(1, s * 1.8),
		})
		else NumberSequence.new({ NumberSequenceKeypoint.new(0, s), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if texture then 0.25 else 0),
		NumberSequenceKeypoint.new(0.6, if texture then 0.5 else 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, if texture then 1.5 else 1.1)
	emitter.Speed = NumberRange.new((speed or 26) * 0.4, speed or 26)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-90, 90)
	emitter.Drag = 2.4
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(math.max(2, math.floor(count * WorldFx.amount())))
	Debris:AddItem(holder, 2.5)
end

-- Lichtkugel, die aufblitzt und vergeht
function WorldFx.flash(group: string, center: Vector3, color: Color3, size: number, time: number)
	local sphere = WorldFx.take(Enum.PartType.Ball, Vector3.one, color, 0.1)
	sphere.Position = center
	local started = os.clock()
	WorldFx.run(group, function(clock)
		local t = math.clamp((clock - started) / time, 0, 1)
		sphere.Size = Vector3.one * math.max(0.1, size * (1 - (1 - t) ^ 3))
		sphere.Transparency = 0.1 + t * 0.9
		return t < 1
	end, function()
		WorldFx.give(sphere)
	end)
end

-- Lichtstrahlen, die aus einem Punkt schießen
function WorldFx.rays(
	group: string,
	center: Vector3,
	color: Color3,
	count: number,
	length: number,
	time: number
)
	local amount = math.max(3, math.floor(count * math.max(0.5, WorldFx.amount())))
	local parts: { Part } = table.create(amount)
	local directions: { Vector3 } = table.create(amount)
	local random = Random.new()
	for index = 1, amount do
		parts[index] = WorldFx.take(Enum.PartType.Block, Vector3.new(0.5, 0.5, 1), color, 0)
		directions[index] = random:NextUnitVector()
	end
	local started = os.clock()
	WorldFx.run(group, function(clock)
		local t = math.clamp((clock - started) / time, 0, 1)
		local reach = math.max(0.2, length * (1 - (1 - t) ^ 3))
		local thickness = math.max(0.05, 0.8 * (1 - t))
		for index, part in parts do
			local direction = directions[index]
			part.Size = Vector3.new(thickness, thickness, reach)
			part.CFrame = CFrame.lookAt(center + direction * reach / 2, center + direction * (reach + 1))
			part.Transparency = t * t
		end
		return t < 1
	end, function()
		for _, part in parts do
			WorldFx.give(part)
		end
	end)
end

---------------------------------------------------------------------------
-- Himmel
---------------------------------------------------------------------------

-- Farbschicht über das ganze Bild legen (look) oder wieder wegnehmen (nil)
function WorldFx.setTint(layer: string, look: Look?, time: number?)
	local name = "SF_Tint_" .. layer
	local found = Lighting:FindFirstChild(name)
	local effect = if found and found:IsA("ColorCorrectionEffect") then found else nil
	local duration = math.max(0, time or 1.5)
	if not look and not effect then
		return
	end
	if not effect then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = name
		created.Parent = Lighting
		effect = created
	end
	local target = effect :: ColorCorrectionEffect
	local stamp = (closing[target] or 0) + 1
	closing[target] = stamp
	local goal = {
		TintColor = (look and look.Tint) or WHITE,
		Brightness = (look and look.Brightness) or 0,
		Contrast = (look and look.Contrast) or 0,
		Saturation = (look and look.Saturation) or 0,
	}
	local function finish()
		-- abgeschaltet und inzwischen nicht wieder eingeschaltet: Schicht löschen
		if not look and closing[target] == stamp then
			closing[target] = nil
			target:Destroy()
		end
	end
	if duration <= 0 then
		for key, value in goal do
			(target :: any)[key] = value
		end
		finish()
		return
	end
	local tween = TweenService:Create(
		target,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		goal
	)
	tween.Completed:Once(finish)
	tween:Play()
end

-- Richtung, in der der Mond in die Skybox gemalt ist: die Lichtrichtung von Lighting
local function moonDirection(): Vector3
	local sun = Lighting:GetSunDirection()
	local moon = Lighting:GetMoonDirection()
	return if moon.Y > sun.Y then moon else sun
end

-- Mond färben (color) oder die Färbung wieder wegnehmen (nil). size = Durchmesser des
-- Lichtscheins in Studs auf MOON_DISTANCE (150 entspricht etwa dem gemalten Mond mit Hof).
function WorldFx.setMoon(layer: string, color: Color3?, size: number?, time: number?)
	local moon = moons[layer]
	local rate = 1 / math.max(0.05, time or 2)
	if not color then
		if moon then
			moon.target = 0
			moon.rate = rate
		end
		return
	end
	if not moon then
		local part = Instance.new("Part")
		part.Name = "SF_Moon_" .. layer
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.one
		local gui = Instance.new("BillboardGui")
		gui.Name = "Glow"
		gui.LightInfluence = 0
		gui.Brightness = 1.6
		gui.ResetOnSpawn = false
		gui.Size = UDim2.fromScale(size or 150, size or 150)
		local glow = Instance.new("ImageLabel")
		glow.BackgroundTransparency = 1
		glow.Size = UDim2.fromScale(1, 1)
		glow.Image = WorldFx.Images.fx_glow or ""
		glow.ImageTransparency = 1
		glow.Parent = gui
		-- die Scheibe liegt über dem gemalten Mond und tönt ihn (seine Zeichnung scheint durch)
		local disc = Instance.new("Frame")
		disc.AnchorPoint = Vector2.new(0.5, 0.5)
		disc.Position = UDim2.fromScale(0.5, 0.5)
		disc.Size = UDim2.fromScale(0.3, 0.3)
		disc.BorderSizePixel = 0
		disc.BackgroundTransparency = 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = disc
		disc.Parent = gui
		gui.Parent = part
		part.Parent = workspace
		moon = { part = part, glow = glow, disc = disc, alpha = 0, target = 1, rate = rate }
		moons[layer] = moon
	end
	local current = moon :: Moon
	current.target = 1
	current.rate = rate
	current.glow.ImageColor3 = color
	current.disc.BackgroundColor3 = color
end

---------------------------------------------------------------------------
-- Schleife
---------------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt)
	local clock = os.clock()
	for index = #running, 1, -1 do
		local entry = running[index]
		if not entry then
			continue
		end
		local ok, alive = pcall(entry.update, clock, dt)
		if not ok or not alive then
			-- (clear() kann die Liste inzwischen verändert haben: den Eintrag selbst suchen)
			local position = table.find(running, entry)
			if position then
				table.remove(running, position)
				if entry.cleanup then
					entry.cleanup()
				end
			end
			if not ok then
				warn("[WorldFx] Effekt abgebrochen: " .. tostring(alive))
			end
		end
	end

	local camera = workspace.CurrentCamera
	for layer, moon in moons do
		local step = moon.rate * dt
		if moon.alpha < moon.target then
			moon.alpha = math.min(moon.target, moon.alpha + step)
		elseif moon.alpha > moon.target then
			moon.alpha = math.max(moon.target, moon.alpha - step)
		end
		if moon.target <= 0 and moon.alpha <= 0 then
			moon.part:Destroy()
			moons[layer] = nil
		elseif camera then
			moon.part.Position = camera.CFrame.Position + moonDirection() * MOON_DISTANCE
			moon.glow.ImageTransparency = 1 - moon.alpha * 0.85
			moon.disc.BackgroundTransparency = 1 - moon.alpha * 0.6
		end
	end
end)

RunService:BindToRenderStep("SF_LobbyShake", Enum.RenderPriority.Camera.Value + 5, function()
	if shakeStrength <= 0 then
		return
	end
	local t = (os.clock() - shakeStart) / shakeTime
	if t >= 1 then
		shakeStrength = 0
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local amount = shakeStrength * (1 - t) ^ 2
	local clock = os.clock()
	camera.CFrame *= CFrame.new(math.noise(clock * 31, 1.7) * amount, math.noise(clock * 37, 9.3) * amount, 0) * CFrame.Angles(
		0,
		0,
		math.noise(clock * 23, 4.1) * amount * 0.03
	)
end)

return WorldFx
