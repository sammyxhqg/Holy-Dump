--!strict
-- Kometenjagd (Client): die lebendige Welt.
--   * Planeten ziehen ihre Bahnen und drehen sich, Asteroidengürtel kreisen, die Wirbelscheiben
--     der Schwarzen Löcher drehen sich (Lage aus der Serverzeit – wie CometCore auf dem Server)
--   * Sternenstaub-Schwärme: funkeln, schweben, verschwinden beim Einsammeln (eigene Vorhersage
--     sofort) und tauchen wieder auf; Meteorschauer-Brocken fallen als Sternschnuppen herab
--   * Ereignisse: Druckwellen des Sonnensturms, goldene Löcher bei doppelter Wertung
--   * große Zahlen über den Löchern beim Abliefern, Funkenregen beim Stibitzen und an der Sonne
--   * Wiederholung: alles Zeitgesteuerte folgt ctx.now() (= Spielzeit der Wiederholung) von
--     selbst; dazu Aufwallen der Löcher (surge) und der Sonne (sunFlare) für die Momente
-- Bewegt wird gebündelt (workspace:BulkMoveTo), ferne Schwärme ruhen; die Grafikstufe dünnt
-- Effekte aus.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometCore = require(Shared.Gameplay.CometCore)
local Theme = require(Shared.Theme)

local Session = require(script.Parent.Session)

local Tuning = CometCore.Tuning
local TEX_SPARK = "rbxassetid://99641343140020" -- Stern (wie das Konfetti der Arena)

type Mover = {
	Parts: { BasePart },
	Offsets: { CFrame },
}

type SwarmVisual = {
	Index: number,
	Model: Model,
	Base: Vector3,
	Mover: Mover,
	Shown: boolean,
	Phase: number,
}

type LooseVisual = {
	Model: Model,
	Mover: Mover,
	Meteor: BasePart?,
	Base: Vector3,
	Landed: boolean,
}

local World = {}

local session: Session.Session? = nil
local folder: Folder? = nil
local planets: { { Def: CometCore.Planet, Mover: Mover } } = {}
local rocks: { { Def: CometCore.Rock, Mover: Mover, Spin: Vector3 } } = {}
local holes: {
	{
		Def: CometCore.Hole,
		Swirl: Mover,
		Glow: { BasePart },
		Colors: { Color3 },
		Spin: number,
		Badge: BillboardGui?,
		SurgeUntil: number, -- os.clock: Wirbel dreht schneller und glüht weiß (Wiederholung)
		SurgeLength: number,
		Surged: boolean,
	}
} =
	{}
local swarms: { SwarmVisual } = {}
local looseVisuals: { [number]: LooseVisual } = {}
local swarmTemplate: Model? = nil
local stormRings: { { Start: number, Parts: { BasePart } } } = {}
local sunCorona: { BasePart } = {}
local sunFlareUntil, sunFlareLength = 0, 1
local frame = 0
-- wiederverwendete Listen für BulkMoveTo
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function moverOf(root: Instance, origin: CFrame): Mover
	local mover: Mover = { Parts = {}, Offsets = {} }
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			table.insert(mover.Parts, part)
			table.insert(mover.Offsets, origin:ToObjectSpace(part.CFrame))
		end
	end
	return mover
end

local function queue(mover: Mover, at: CFrame)
	for index, part in mover.Parts do
		table.insert(moveParts, part)
		table.insert(moveFrames, at * mover.Offsets[index])
	end
end

local function flush()
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end

local function sparkle(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEX_SPARK
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(1, 4)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Rate = rate
	emitter.Parent = parent
	-- (GraphicsController passt die Rate an die Grafikstufe an)
	CollectionService:AddTag(emitter, "SF_Particle")
	return emitter
end

-- unsichtbarer Träger für Effekte an einem Ort
local function holder(position: Vector3, name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.one
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = CFrame.new(position)
	part.Parent = folder
	return part
end

-- Funkenstoß an einem Ort (räumt sich selbst auf)
function World.burst(position: Vector3, color: Color3, count: number, speed: number?)
	local current = session
	if not current or not folder then
		return
	end
	local part = holder(position, "Burst")
	local emitter = sparkle(part, color, 0)
	emitter.Speed = NumberRange.new((speed or 18) * 0.5, speed or 18)
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Drag = 3
	emitter:Emit(current.ctx.budget(count))
	task.delay(1.4, function()
		part:Destroy()
	end)
end

-- große Zahl, die aufsteigt und verblasst (Abliefern, Verlust)
function World.pop(position: Vector3, text: string, color: Color3, big: boolean?)
	if not folder then
		return
	end
	local part = holder(position, "Pop")
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromOffset(if big then 260 else 160, if big then 110 else 70)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	gui.MaxDistance = 700
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.Fonts.Title
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = color
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = 3
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label
	TweenService
		:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	TweenService:Create(gui, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(0, 26, 0),
	}):Play()
	task.delay(1.0, function()
		TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end)
	task.delay(1.7, function()
		part:Destroy()
	end)
end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------

local function findTemplate(level: Model, name: string): Model?
	local templates = level:FindFirstChild("CometTemplates")
	local found = templates and templates:FindFirstChild(name)
	return if found and found:IsA("Model") then found else nil
end

function World.template(name: string): Model?
	local current = session
	return current and findTemplate(current.level, name)
end

local function newSwarm(base: Vector3, scale: number): (Model, Mover)
	local template = swarmTemplate
	local model: Model
	if template then
		model = template:Clone()
		if scale ~= 1 then
			model:ScaleTo(scale)
		end
	else
		model = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Name = "Ar2DustGlow"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * 3 * scale
		ball.Material = Enum.Material.Neon
		ball.Color = Color3.fromRGB(255, 235, 168)
		ball.Parent = model
		model.PrimaryPart = ball
	end
	model:PivotTo(CFrame.new(base))
	-- (die Vorlage in der Map ist unsichtbar: ShownTransparency ist ihr eigentlicher Wert)
	for _, part in model:GetDescendants() do
		local shown = part:GetAttribute("ShownTransparency")
		if part:IsA("BasePart") and type(shown) == "number" then
			part.Transparency = shown
		end
	end
	-- Lichthof: von weitem gut zu sehen (ein Teil, sehr durchsichtig)
	local halo = Instance.new("Part")
	halo.Name = "SwarmHalo"
	halo.Shape = Enum.PartType.Ball
	halo.Size = Vector3.one * 11 * scale
	halo.Material = Enum.Material.Neon
	halo.Color = Color3.fromRGB(255, 214, 120)
	halo.Transparency = 0.82
	halo.CastShadow = false
	halo.CFrame = CFrame.new(base)
	halo.Parent = model
	local mover = moverOf(model, CFrame.new(base))
	local first = mover.Parts[1]
	if first then
		sparkle(first, Color3.fromRGB(255, 236, 160), 6 * scale)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 220, 140)
		light.Range = 14 * scale
		light.Brightness = 1.2
		light.Parent = first
		CollectionService:AddTag(light, "SF_DecorLight")
	end
	return model, mover
end

function World.start(current: Session.Session)
	session = current
	frame = 0
	local level = current.level
	local created = Instance.new("Folder")
	created.Name = "SF_CometWorld"
	created.Parent = workspace
	folder = created
	current.ctx.cleanup(created)
	swarmTemplate = findTemplate(level, "Ar2DustSwarm")

	-- Planeten: Model mit Kern (CometPlanet = Nummer); Lage im Bau = Serverzeit 0
	local byIndex: { [number]: CometCore.Planet } = {}
	for _, planet in current.space.Planets do
		byIndex[planet.Index] = planet
	end
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") and item.Name == "Core" then
			local model = item.Parent
			local index = item:GetAttribute("CometPlanet")
			local rockIndex = item:GetAttribute("CometRock")
			local holeIndex = item:GetAttribute("CometHole")
			if type(index) == "number" and byIndex[index] and model then
				table.insert(planets, { Def = byIndex[index], Mover = moverOf(model, item.CFrame) })
			elseif type(rockIndex) == "number" and model then
				local def = current.space.Rocks[rockIndex]
				if def and def.Index == rockIndex then
					local random = Random.new(rockIndex)
					table.insert(rocks, {
						Def = def,
						Mover = moverOf(model, item.CFrame),
						Spin = Vector3.new(
							random:NextNumber(-0.6, 0.6),
							random:NextNumber(-0.6, 0.6),
							random:NextNumber(-0.4, 0.4)
						),
					})
				end
			elseif type(holeIndex) == "number" and model then
				local def = current.space.Holes[holeIndex]
				if def then
					local parts = {}
					for _, part in model:GetDescendants() do
						if
							part:IsA("BasePart")
							and (
								part.Name == "Ar2HoleSwirl"
								or (part.Parent and part.Parent.Name == "Ar2HoleSwirl")
							)
						then
							table.insert(parts, part)
						end
					end
					local swirl: Mover = { Parts = parts, Offsets = {} }
					local colors = {}
					for _, part in parts do
						table.insert(swirl.Offsets, CFrame.new(def.Position):ToObjectSpace(part.CFrame))
						table.insert(colors, part.Color)
					end
					-- "x2" über dem Loch bei doppelter Wertung
					local badge = Instance.new("BillboardGui")
					badge.Name = "Double"
					badge.AlwaysOnTop = true
					badge.LightInfluence = 0
					badge.Size = UDim2.fromOffset(120, 64)
					badge.StudsOffsetWorldSpace = Vector3.new(0, 22, 0)
					badge.MaxDistance = 900
					badge.Enabled = false
					badge.Adornee = item
					badge.Parent = created
					local label = Instance.new("TextLabel")
					label.BackgroundTransparency = 1
					label.Size = UDim2.fromScale(1, 1)
					label.FontFace = Theme.Fonts.Title
					label.Text = "x2"
					label.TextScaled = true
					label.TextColor3 = Theme.Colors.Star
					label.Parent = badge
					local stroke = Instance.new("UIStroke")
					stroke.Color = Theme.Colors.Outline
					stroke.Thickness = 3
					stroke.Parent = label
					sparkle(item, Color3.fromRGB(200, 160, 255), 10)
					table.insert(holes, {
						Def = def,
						Swirl = swirl,
						Glow = parts,
						Colors = colors,
						Spin = 0,
						Badge = badge,
						SurgeUntil = 0,
						SurgeLength = 1,
						Surged = false,
					})
				end
			end
		end
	end
	local sunModel = level:FindFirstChild("Ar2Sun", true)
	if sunModel then
		for _, part in sunModel:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "Ar2SunCorona" then
				table.insert(sunCorona, part)
			end
		end
	end

	-- Schwärme
	for _, spot in current.space.Swarms do
		local model, mover = newSwarm(spot.Position, if spot.Big then 1.5 else 1)
		model.Name = "Swarm" .. spot.Index
		model.Parent = created
		table.insert(swarms, {
			Index = spot.Index,
			Model = model,
			Base = spot.Position,
			Mover = mover,
			Shown = true,
			Phase = spot.Index * 1.7,
		})
	end
end

function World.stop()
	session = nil
	folder = nil
	table.clear(planets)
	table.clear(rocks)
	table.clear(holes)
	table.clear(swarms)
	table.clear(looseVisuals)
	table.clear(stormRings)
	table.clear(sunCorona)
	sunFlareUntil = 0
	swarmTemplate = nil
end

---------------------------------------------------------------------------
-- Staub (Meteorschauer, verlorene Last)
---------------------------------------------------------------------------

local function meteor(target: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = "Meteor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 2.4
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 214, 120)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(target + Vector3.new(60, 220, 30))
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.9, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.9, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 240, 180), Color3.fromRGB(255, 120, 60))
	trail.Transparency = NumberSequence.new(0, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part
	part.Parent = folder
	return part
end

-- neuer Stand der losen Brocken (aus rules.state); quiet = ohne Funken (Wiederholung)
function World.syncLoose(now: number, quiet: boolean?)
	local current = session
	if not current or not folder then
		return
	end
	for id, dust in current.loose do
		if not looseVisuals[id] and now < dust.Until then
			local model, mover = newSwarm(dust.Position, 0.6)
			model.Name = "Dust" .. id
			model.Parent = folder
			local visual: LooseVisual = {
				Model = model,
				Mover = mover,
				Meteor = nil,
				Base = dust.Position,
				Landed = now >= dust.From - 0.05,
			}
			-- fällt noch: Sternschnuppe von oben (Meteorschauer)
			if not visual.Landed and dust.From - now > 0.3 then
				visual.Meteor = meteor(dust.Position)
				model.Parent = nil
			elseif not visual.Landed then
				model.Parent = nil
			elseif not quiet then
				World.burst(dust.Position, Color3.fromRGB(255, 220, 140), 10, 12)
			end
			looseVisuals[id] = visual
		end
	end
	for id, visual in looseVisuals do
		if not current.loose[id] then
			visual.Model:Destroy()
			if visual.Meteor then
				visual.Meteor:Destroy()
			end
			looseVisuals[id] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Sonnensturm: Druckwellen
---------------------------------------------------------------------------

function World.stormWave(start: number)
	local current = session
	if not current or not folder then
		return
	end
	local count = math.max(12, current.ctx.budget(36))
	local parts = {}
	for index = 1, count do
		local part = Instance.new("Part")
		part.Name = "StormWave"
		part.Size = Vector3.new(4, 3, 9)
		part.Material = Enum.Material.Neon
		part.Color = if index % 2 == 0 then Color3.fromRGB(255, 170, 70) else Color3.fromRGB(255, 120, 50)
		part.Transparency = 0.25
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = folder
		table.insert(parts, part)
	end
	table.insert(stormRings, { Start = start, Parts = parts })
end

-- alle Druckwellen weg (Wiederholung: die der Aufnahme kommen aus dem Schnappschuss neu)
function World.clearStorm()
	for _, ring in stormRings do
		for _, part in ring.Parts do
			part:Destroy()
		end
	end
	table.clear(stormRings)
end

---------------------------------------------------------------------------
-- Momente der Wiederholung
---------------------------------------------------------------------------

-- Schwarzes Loch wallt auf: Wirbel dreht rasend, die Scheibe glüht weiß und klingt ab
function World.surge(index: number, seconds: number)
	for _, hole in holes do
		if hole.Def.Index == index then
			hole.SurgeUntil = os.clock() + seconds
			hole.SurgeLength = seconds
		end
	end
end

-- die Sonne flammt auf (Korona hell, klingt ab)
function World.sunFlare(seconds: number)
	sunFlareUntil = os.clock() + seconds
	sunFlareLength = seconds
end

-- nächstes Schwarzes Loch zu einem Ort (oder nach Nummer)
function World.hole(index: number?, near: Vector3?): CometCore.Hole?
	local current = session
	if not current then
		return nil
	end
	if index and current.space.Holes[index] then
		return current.space.Holes[index]
	end
	local best, distance = nil, math.huge
	if near then
		for _, hole in current.space.Holes do
			local d = (hole.Position - near).Magnitude
			if d < distance then
				best, distance = hole, d
			end
		end
	end
	return best
end

function World.sun(): Vector3?
	local current = session
	return current and current.space.Sun
end

---------------------------------------------------------------------------
-- Jedes Bild
---------------------------------------------------------------------------

function World.update(dt: number)
	local current = session
	if not current or not folder then
		return
	end
	frame += 1
	local t = current.ctx.now()
	local clock = os.clock()
	local space = current.space
	local low = current.ctx.quality() == "Low"
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else space.Sun

	-- Planeten
	for _, planet in planets do
		local at = CometCore.planetAt(planet.Def, t)
		queue(planet.Mover, CFrame.new(at) * CFrame.Angles(0, t * 0.12, 0))
	end
	-- Asteroiden (auf "Niedrig" nur jedes zweite Bild)
	if not low or frame % 2 == 0 then
		for _, rock in rocks do
			local def = rock.Def
			local at = CometCore.rockAt(def, t, space.Plane)
			local turn = CometCore.rockAngle(def, t) - def.Angle
			local spin = rock.Spin * t
			queue(
				rock.Mover,
				CFrame.new(at) * CFrame.Angles(0, -turn, 0) * CFrame.Angles(spin.X, spin.Y, spin.Z)
			)
		end
	end
	-- Wirbelscheiben: schneller und golden bei doppelter Wertung
	local double = current.multiplier > 1 or t < current.doubleUntil or current.finale
	for _, hole in holes do
		local surge = math.clamp((hole.SurgeUntil - clock) / hole.SurgeLength, 0, 1)
		hole.Spin += dt * (if double then 2.4 else 1.1) * (1 + surge * surge * 6)
		queue(hole.Swirl, CFrame.new(hole.Def.Position) * CFrame.Angles(0, hole.Spin, 0))
		local badge = hole.Badge
		local recolor = surge > 0 or hole.Surged
		if badge and badge.Enabled ~= double then
			badge.Enabled = double
			recolor = true
		end
		if recolor then
			hole.Surged = surge > 0
			for index, part in hole.Glow do
				local base = if double
					then hole.Colors[index]:Lerp(Theme.Colors.Star, 0.7)
					else hole.Colors[index]
				part.Color = base:Lerp(Theme.Colors.StarWhite, surge * 0.85)
			end
		end
	end

	-- Schwärme: da oder nicht; nahe schweben und drehen sich
	for _, swarm in swarms do
		local alive = Session.swarmAlive(current, swarm.Index)
		if alive ~= swarm.Shown then
			swarm.Shown = alive
			swarm.Model.Parent = if alive then folder else nil
			if alive then
				World.burst(swarm.Base, Color3.fromRGB(255, 236, 160), 8, 8)
			end
		end
		if alive and (swarm.Base - eye).Magnitude < 260 and (not low or frame % 2 == 0) then
			local bob = math.sin(clock * 1.6 + swarm.Phase) * 1.2
			queue(
				swarm.Mover,
				CFrame.new(swarm.Base + Vector3.new(0, bob, 0))
					* CFrame.Angles(0, clock * 0.9 + swarm.Phase, 0)
			)
		end
	end
	-- lose Brocken: Sternschnuppen fallen, gelandete funkeln
	for id, visual in looseVisuals do
		local dust = current.loose[id]
		if not dust then
			continue
		end
		local shown = Session.looseVisible(current, dust, t)
		if not visual.Landed and t >= dust.From then
			visual.Landed = true
			if visual.Meteor then
				visual.Meteor:Destroy()
				visual.Meteor = nil
			end
			World.burst(dust.Position, Color3.fromRGB(255, 200, 110), 14, 20)
		end
		local meteorPart = visual.Meteor
		if meteorPart then
			local alpha = math.clamp(1 - (dust.From - t) / Tuning.RainFall, 0, 1)
			local from = dust.Position + Vector3.new(60, 220, 30)
			meteorPart.CFrame = CFrame.lookAt(from:Lerp(dust.Position, alpha), dust.Position)
		end
		local parent = if shown then folder else nil
		if visual.Model.Parent ~= parent then
			visual.Model.Parent = parent
		end
		if shown and (visual.Base - eye).Magnitude < 220 then
			queue(visual.Mover, CFrame.new(visual.Base) * CFrame.Angles(0, clock * 1.4, 0))
		end
	end

	-- Druckwellen des Sonnensturms
	for index = #stormRings, 1, -1 do
		local ring = stormRings[index]
		local radius = (t - ring.Start) * Tuning.StormSpeed + space.SunRadius
		if t < ring.Start then
			continue
		end
		if radius > space.Bound + 20 then
			for _, part in ring.Parts do
				part:Destroy()
			end
			table.remove(stormRings, index)
			continue
		end
		local count = #ring.Parts
		for i, part in ring.Parts do
			local angle = i / count * math.pi * 2 + (t - ring.Start) * 0.2
			local offset = Vector3.new(
				math.cos(angle) * radius,
				4 + math.sin(angle * 3 + t * 4) * 3,
				math.sin(angle) * radius
			)
			table.insert(moveParts, part)
			table.insert(moveFrames, CFrame.lookAt(space.Sun + offset, space.Sun + offset * 2))
		end
	end
	-- im Sturm glüht die Sonne heller
	local storming = t < current.stormUntil
	local flare = math.clamp((sunFlareUntil - clock) / sunFlareLength, 0, 1)
	for _, part in sunCorona do
		local wanted = if storming then 0.15 + 0.1 * math.sin(clock * 9) else 0.7
		if flare > 0 then
			wanted = math.min(wanted, 0.7 - flare * 0.68)
		end
		if math.abs(part.Transparency - wanted) > 0.02 and part.Size.X > 20 then
			part.Transparency = wanted
		end
	end

	flush()
end

return World
