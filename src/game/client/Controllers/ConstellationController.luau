--!strict
-- Sternbilder auf dem Client: Sternpunkte in Reichweite leuchten auf, der
-- Spieler zieht Linien von Stern zu Stern (Maus gedrückt halten, Finger
-- ziehen oder am Controller Y halten und mit dem rechten Stick zielen).
-- Beim Loslassen geht die Punktfolge an den Server; der erkennt die Form.
-- ConstellationCast vom Server zeigt Linien, Funken und Formname für alle.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local ConstellationShapes = require(Shared.Gameplay.ConstellationShapes)
local Constellations = require(Shared.Config.Constellations)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local Party = require(Shared.Config.Party)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)
local Signal = require(Shared.Util.Signal)
local StarPoints = require(Shared.Gameplay.StarPoints)
local Theme = require(Shared.Theme)
local useViewport = require(Shared.UI.Hooks.useViewport)

local CameraController = require(script.Parent.CameraController)
local LevelController = require(script.Parent.LevelController)

type Visual = {
	part: BasePart,
	attachment: Attachment,
	gui: BillboardGui,
	glow: ImageLabel,
	star: ImageLabel,
	burst: ParticleEmitter,
	lit: boolean,
	pulse: number,
	-- zuletzt Gesetztes: Eigenschaften nur anfassen, wenn sich etwas ändert (ein Level hat
	-- viele Sternpunkte, die meisten stehen still und sind weit weg)
	size: number,
	look: number, -- 0 = fern, 1 = in Reichweite, 2 = Teil der Zeichnung; -1 = noch nichts gesetzt
}

type Line = { core: Beam, glow: Beam }

type Source = "Mouse" | "Touch" | "Gamepad"

local ConstellationController = {}

-- Für UI/Tutorial-Hinweise: (ShapeId)
ConstellationController.Cast = Signal.new() :: Signal.Signal<string>

local player = Players.LocalPlayer

-- Farbe der gezeichneten Linien: allein das gewohnte Sternenlicht, gemeinsam die
-- eigene Sternfarbe (so sieht jeder, wer gerade zeichnet)
local function lineColor(): Color3
	if #Players:GetPlayers() > 1 then
		return Party.colorOfPlayer(player).Pale
	end
	-- Saison-Belohnung: eigene Sternbild-Farbe
	local own = player:GetAttribute("SF_StarColor")
	return if typeof(own) == "Color3" then own else Constellations.Colors.Line
end
local camera = workspace.CurrentCamera

local visuals: { [BasePart]: Visual } = {}
local enabled = true

-- aktuelle Zeichnung
local drawing = false
local source: Source? = nil
local touchInput: InputObject? = nil
local cursor = Vector2.zero -- Viewport-Pixel
local ids: { string } = {}
local lines: { Line } = {}
local rubber: Line? = nil
local cursorPart: BasePart? = nil
local cursorAttachment: Attachment? = nil

local MAX_POINTS = 6

-- Hinweis-Linien (Attribut HintTo am Sternpunkt): blasse, pulsierende Linie,
-- bis der Spieler dieses Paar einmal selbst verbunden hat
type Hint = { line: Line, from: Attachment, to: Attachment }
local hints: { [string]: Hint } = {}
local doneHints: { [string]: boolean } = {}
local hintLevel: Instance? = nil

-- Die Liste der Sternpunkte neu einzusammeln kostet (je Punkt eine Tabelle und Zeichenketten):
-- beim Zeichnen jeden Frame, sonst nur einige Male pro Sekunde
local POINTS_REFRESH = 0.1
local NO_POINTS: { StarPoints.Point } = {}
local cachedPoints: { StarPoints.Point } = NO_POINTS
local pointsAt = 0

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

local function uiScale(): number
	return useViewport.scaleFor(camera.ViewportSize)
end

local function makeLine(a: Attachment, b: Attachment, color: Color3, parent: Instance): Line
	local core = Instance.new("Beam")
	core.Attachment0 = a
	core.Attachment1 = b
	core.Width0 = 0.35
	core.Width1 = 0.35
	core.FaceCamera = true
	core.LightEmission = 1
	core.LightInfluence = 0
	core.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5))
	core.Transparency = NumberSequence.new(0)
	core.Segments = 1
	core.Parent = parent

	local glow = Instance.new("Beam")
	glow.Attachment0 = a
	glow.Attachment1 = b
	glow.Width0 = 1.8
	glow.Width1 = 1.8
	glow.FaceCamera = true
	glow.LightEmission = 1
	glow.LightInfluence = 0
	glow.Color = ColorSequence.new(color)
	glow.Transparency = NumberSequence.new(0.55)
	glow.Segments = 1
	glow.Parent = parent
	return { core = core, glow = glow }
end

local function destroyLine(line: Line)
	line.core:Destroy()
	line.glow:Destroy()
end

-- Linie ausblenden und entfernen
local function fadeLine(line: Line, time: number)
	local start = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - start) / time, 0, 1)
		if not line.core.Parent or t >= 1 then
			connection:Disconnect()
			destroyLine(line)
			return
		end
		line.core.Transparency = NumberSequence.new(t)
		line.glow.Transparency = NumberSequence.new(0.55 + 0.45 * t)
	end)
end

local function effectsParent(): Instance
	return camera
end

local function ensureCursor(): Attachment
	if cursorAttachment and cursorAttachment.Parent then
		return cursorAttachment
	end
	local part = Instance.new("Part")
	part.Name = "SF_ConstellationCursor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.Parent = effectsParent()
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	cursorPart = part
	cursorAttachment = attachment
	return attachment
end

---------------------------------------------------------------------------
-- Sternpunkt-Optik
---------------------------------------------------------------------------

local function createVisual(part: BasePart): Visual
	local attachment = Instance.new("Attachment")
	attachment.Name = "SF_Link"
	attachment.Parent = part

	local gui = Instance.new("BillboardGui")
	gui.Name = "SF_StarGlow"
	gui.Size = UDim2.fromScale(7, 7)
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.ResetOnSpawn = false
	gui.Adornee = part
	gui.Parent = part

	local glow = Instance.new("ImageLabel")
	glow.Name = "Glow"
	glow.BackgroundTransparency = 1
	glow.Image = AssetIds.Images.fx_glow or ""
	glow.ImageColor3 = Theme.Colors.Star
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(1, 1)
	glow.Parent = gui

	local star = Instance.new("ImageLabel")
	star.Name = "Star"
	star.BackgroundTransparency = 1
	star.Image = AssetIds.Images.fx_star or ""
	star.AnchorPoint = Vector2.new(0.5, 0.5)
	star.Position = UDim2.fromScale(0.5, 0.5)
	star.Size = UDim2.fromScale(0.55, 0.55)
	star.Parent = gui

	local burst = Instance.new("ParticleEmitter")
	burst.Name = "SF_Burst"
	burst.Texture = AssetIds.Images.fx_sparkle or ""
	burst.Color = ColorSequence.new(Theme.Colors.StarPale)
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(1, 0),
	})
	burst.Lifetime = NumberRange.new(0.4, 0.8)
	burst.Speed = NumberRange.new(10, 22)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Drag = 4
	burst.Rate = 0
	burst.Parent = attachment

	return {
		part = part,
		attachment = attachment,
		gui = gui,
		glow = glow,
		star = star,
		burst = burst,
		lit = false,
		pulse = math.random() * math.pi * 2,
		size = 7,
		look = -1,
	}
end

local function visualFor(point: StarPoints.Point): Visual?
	local part = point.Instance
	if not part then
		return nil
	end
	local visual = visuals[part]
	if not visual then
		if not part.Parent then
			return nil -- inzwischen entfernt (die Punktliste ist bis zu POINTS_REFRESH alt)
		end
		visual = createVisual(part)
		visuals[part] = visual
		part.Destroying:Connect(function()
			visuals[part] = nil
		end)
	end
	return visual
end

local function attachmentFor(id: string): Attachment?
	local point = StarPoints.resolve(id)
	local visual = point and visualFor(point)
	return visual and visual.attachment
end

local function popVisual(visual: Visual)
	visual.burst:Emit(GraphicsController.particles(10))
	visual.gui.Size = UDim2.fromScale(11, 11)
	visual.size = 11
end

local function pairKey(a: string, b: string): string
	return if a < b then a .. "|" .. b else b .. "|" .. a
end

local function clearHints()
	for _, hint in hints do
		destroyLine(hint.line)
	end
	table.clear(hints)
end

-- fresh: die Punktliste ist neu – nur dann nach neuen Hinweisen suchen (Attribut lesen und
-- Schlüssel bauen kostet je Punkt; die Linien selbst pulsieren weiter jeden Frame)
local function updateHints(points: { StarPoints.Point }, fresh: boolean)
	local level = workspace:FindFirstChild("Level")
	if level ~= hintLevel then
		-- neues Level (oder Neustart des Places): Hinweise neu aufbauen
		hintLevel = level
		clearHints()
		table.clear(doneHints)
		fresh = true
	end
	for _, point in if fresh then points else NO_POINTS do
		local part = point.Instance
		local target = part and part:GetAttribute("HintTo")
		if part and type(target) == "string" then
			local otherId = "level:" .. target
			local key = pairKey(point.Id, otherId)
			if not hints[key] and not doneHints[key] then
				local from = attachmentFor(point.Id)
				local to = attachmentFor(otherId)
				if from and to then
					local line = makeLine(from, to, Constellations.Colors.Line, effectsParent())
					line.core.Width0, line.core.Width1 = 0.15, 0.15
					line.glow.Width0, line.glow.Width1 = 0.8, 0.8
					hints[key] = { line = line, from = from, to = to }
				end
			end
		end
	end
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 2.4)
	for key, hint in hints do
		if not hint.from.Parent or not hint.to.Parent then
			destroyLine(hint.line)
			hints[key] = nil
		else
			hint.line.core.Transparency = NumberSequence.new(0.55 + 0.3 * pulse)
			hint.line.glow.Transparency = NumberSequence.new(0.85 + 0.1 * pulse)
		end
	end
end

local function finishHints(pointIds: { string })
	for i = 1, #pointIds - 1 do
		local key = pairKey(pointIds[i], pointIds[i + 1])
		doneHints[key] = true
		local hint = hints[key]
		if hint then
			destroyLine(hint.line)
			hints[key] = nil
		end
	end
end

-- fresh: die Punktliste ist in diesem Frame neu eingesammelt worden
local function updateVisuals(dt: number, points: { StarPoints.Point }, origin: Vector3?, fresh: boolean)
	local reduceMotion = SettingsStore.get("ReduceMotion") == true
	local drawn = #ids > 0
	local blend = 1 - math.exp(-12 * dt)
	for _, point in points do
		local visual = visualFor(point)
		if visual then
			local lit = origin ~= nil
				and (point.Position - origin).Magnitude <= Constellations.ActivationRange
			visual.lit = lit
			visual.pulse += dt * (if lit then 3 else 1)
			local wobble = if reduceMotion then 0 else math.sin(visual.pulse) * 0.08
			local selected = drawn and table.find(ids, point.Id) ~= nil
			local target = if selected then 8.5 elseif lit then 7 + wobble * 7 else 4.5
			local size = visual.size + (target - visual.size) * blend
			if math.abs(size - target) < 0.002 then
				size = target
			end
			if size ~= visual.size then
				visual.size = size
				visual.gui.Size = UDim2.fromScale(size, size)
			end
			local look = if selected then 2 elseif lit then 1 else 0
			if look ~= visual.look then
				visual.look = look
				visual.glow.ImageTransparency = if selected then 0 elseif lit then 0.25 else 0.75
				visual.glow.ImageColor3 = if selected then Theme.Colors.StarWhite else Theme.Colors.Star
				visual.star.ImageTransparency = if lit or selected then 0 else 0.55
			end
			-- ferne Sterne drehen sich kaum merklich: dort reicht es einige Male pro Sekunde
			if look > 0 or fresh then
				visual.star.Rotation = if reduceMotion then 0 else visual.pulse * 8
			end
		end
	end
end

---------------------------------------------------------------------------
-- Zeichnen
---------------------------------------------------------------------------

-- Nächster leuchtender Punkt nahe dem Zeiger (Viewport-Pixel)
local function pointNear(screen: Vector2, points: { StarPoints.Point }): StarPoints.Point?
	local radius = Constellations.SnapRadius * uiScale()
	local best: StarPoints.Point? = nil
	local bestDistance = radius
	for _, point in points do
		local visual = point.Instance and visuals[point.Instance]
		if visual and visual.lit then
			local projected, onScreen = camera:WorldToViewportPoint(point.Position)
			if onScreen and projected.Z > 0 then
				local distance = (Vector2.new(projected.X, projected.Y) - screen).Magnitude
				if distance < bestDistance then
					best = point
					bestDistance = distance
				end
			end
		end
	end
	return best
end

local function clearDrawing()
	for _, line in lines do
		destroyLine(line)
	end
	table.clear(lines)
	if rubber then
		destroyLine(rubber)
		rubber = nil
	end
	table.clear(ids)
end

local function addPoint(point: StarPoints.Point)
	local attachment = attachmentFor(point.Id)
	if not attachment then
		return
	end
	local previousId = ids[#ids]
	if previousId then
		local previous = StarPoints.resolve(previousId)
		if not previous or (previous.Position - point.Position).Magnitude > Constellations.MaxLinkLength then
			return
		end
		local previousAttachment = attachmentFor(previousId)
		if previousAttachment then
			table.insert(lines, makeLine(previousAttachment, attachment, lineColor(), effectsParent()))
		end
	end
	table.insert(ids, point.Id)
	local visual = point.Instance and visuals[point.Instance]
	if visual then
		popVisual(visual)
	end
	AudioController.play("Snap", 1 + (#ids - 1) * 0.12)

	-- Gummiband vom letzten Punkt zum Zeiger
	if rubber then
		destroyLine(rubber)
	end
	rubber = makeLine(attachment, ensureCursor(), lineColor(), effectsParent())
	rubber.core.Transparency = NumberSequence.new(0.3)
	rubber.glow.Transparency = NumberSequence.new(0.8)
end

local function finish()
	if not drawing then
		return
	end
	drawing = false
	if source == "Gamepad" then
		CameraController.setStickLocked(false)
	end
	source = nil
	touchInput = nil
	if #ids >= 2 then
		Net.event(Net.Events.Constellation):FireServer(table.clone(ids))
	end
	clearDrawing()
end

local function begin(kind: Source, screen: Vector2): boolean
	if drawing or not enabled or AppStore:get().phase ~= "Playing" or AppStore:get().modal ~= nil then
		return false
	end
	-- in der Sternblase und im Sturz zählt keine Zeichnung (der Server lehnt sie ab)
	local level = LevelController.Store:get()
	if level.bubble or level.fading or level.result then
		return false
	end
	local points = StarPoints.all()
	local first = pointNear(screen, points)
	-- Maus/Touch müssen auf einem Stern beginnen, sonst gehört die Geste der Kamera
	if not first and kind ~= "Gamepad" then
		return false
	end
	drawing = true
	source = kind
	cursor = screen
	clearDrawing()
	if first then
		addPoint(first)
	end
	if kind == "Gamepad" then
		CameraController.setStickLocked(true)
	end
	return true
end

local function updateDrawing(dt: number, points: { StarPoints.Point })
	if not drawing then
		return
	end
	if AppStore:get().modal ~= nil or AppStore:get().phase ~= "Playing" then
		drawing = false
		if source == "Gamepad" then
			CameraController.setStickLocked(false)
		end
		source = nil
		clearDrawing()
		return
	end

	if source == "Mouse" then
		cursor = UserInputService:GetMouseLocation()
	elseif source == "Gamepad" then
		for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
			if state.KeyCode == Enum.KeyCode.Thumbstick2 and state.Position.Magnitude > 0.15 then
				local move = Vector2.new(state.Position.X, -state.Position.Y)
				cursor += move * Constellations.GamepadCursorSpeed * uiScale() * dt
			end
		end
		local size = camera.ViewportSize
		cursor = Vector2.new(math.clamp(cursor.X, 0, size.X), math.clamp(cursor.Y, 0, size.Y))
	end

	-- Zeiger in die Welt projizieren (auf Höhe des letzten Punkts)
	local lastId = ids[#ids]
	local last = lastId and StarPoints.resolve(lastId)
	if last and cursorPart then
		local ray = camera:ViewportPointToRay(cursor.X, cursor.Y)
		local depth = (last.Position - ray.Origin).Magnitude
		cursorPart.CFrame = CFrame.new(ray.Origin + ray.Direction * depth)
	end

	local candidate = pointNear(cursor, points)
	if not candidate or candidate.Id == lastId then
		return
	end
	if #ids >= 3 and candidate.Id == ids[1] then
		-- Form schließen und sofort auslösen
		local attachment = attachmentFor(candidate.Id)
		local lastAttachment = attachmentFor(lastId)
		if attachment and lastAttachment then
			table.insert(lines, makeLine(lastAttachment, attachment, lineColor(), effectsParent()))
		end
		table.insert(ids, candidate.Id)
		AudioController.play("Snap", 1 + #ids * 0.12)
		finish()
	elseif #ids < MAX_POINTS and not table.find(ids, candidate.Id) then
		addPoint(candidate)
	end
end

---------------------------------------------------------------------------
-- Effekte für alle (ConstellationCast)
---------------------------------------------------------------------------

local function floatingText(position: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = effectsParent()

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(320, 80)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	gui.Parent = player:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.Fonts.Logo
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = 3
	stroke.Parent = label

	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = Vector3.new(0, 7, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(1.2, function()
		gui:Destroy()
		anchor:Destroy()
	end)
end

local function shootBeam(from: Vector3, to: Vector3, hit: boolean)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(214, 168, 60)
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 1.6
	part.CFrame = CFrame.new(from)
	part.Parent = effectsParent()

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.6, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.6, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.35
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Constellations.Colors.Arrow)
	trail.Transparency = NumberSequence.new(0, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = part

	local distance = (to - from).Magnitude
	local time = math.max(0.08, distance / Constellations.Arrow.Speed)
	TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) })
		:Play()
	task.delay(time, function()
		part.Transparency = 1
		local burst = Instance.new("ParticleEmitter")
		burst.Texture = AssetIds.Images.fx_sparkle or ""
		burst.Color = ColorSequence.new(Constellations.Colors.Arrow)
		burst.LightEmission = 1
		burst.Size = NumberSequence.new(1.6, 0)
		burst.Lifetime = NumberRange.new(0.3, 0.7)
		burst.Speed = NumberRange.new(14, 30)
		burst.SpreadAngle = Vector2.new(180, 180)
		burst.Rate = 0
		burst.Parent = a0
		burst:Emit(GraphicsController.particles(if hit then 30 else 12))
		if hit then
			AudioController.play("Poof")
		end
		task.delay(0.8, function()
			part:Destroy()
		end)
	end)
end

local function onCast(payload: { [string]: any })
	local shape = payload.Shape
	local pointIds = payload.Points
	if type(shape) ~= "string" or type(pointIds) ~= "table" then
		return
	end
	local fizzle = shape == "Fizzle"
	local color = (Constellations.Colors :: any)[shape] or Constellations.Colors.Line
	local mine = payload.Caster == player.UserId

	-- Linien der fertigen Form kurz hell aufleuchten lassen
	local positions: { Vector3 } = {}
	local previous: Attachment? = nil
	for _, id in pointIds do
		local attachment = attachmentFor(id)
		local point = StarPoints.resolve(id)
		if attachment and point then
			table.insert(positions, point.Position)
			if previous then
				local line = makeLine(previous, attachment, color, effectsParent())
				fadeLine(line, if fizzle then 0.35 else 0.9)
			end
			local visual = point.Instance and visuals[point.Instance]
			if visual and not fizzle then
				popVisual(visual)
			end
			previous = attachment
		end
	end

	if fizzle then
		if mine then
			AudioController.play("Close")
		end
		return
	end

	if shape == "Cage" then
		-- der Schattenkäfig zerspringt
		AudioController.play("CageBreak")
	else
		AudioController.play(if shape == "Rope" then "Rope" else "Snap", if shape == "Rope" then 1 else 0.7)
	end
	AudioController.play("Sparkle")
	-- (Sternpunkte nicht gefunden – z. B. Level gerade gewechselt: kein Schriftzug im Nirgendwo)
	if #positions > 0 then
		local language = AppStore:get().language
		local center = ConstellationShapes.centroid(positions)
		floatingText(center, Locale.get(language, "constellation." .. shape), color)
	end

	local data = payload.Data
	if shape == "Arrow" and type(data) == "table" then
		shootBeam(data.From, data.To, data.Hit == true)
	end
	if mine then
		finishHints(pointIds)
		ConstellationController.Cast:Fire(shape)
	end
end

---------------------------------------------------------------------------
-- Eingaben
---------------------------------------------------------------------------

local function viewportFromTouch(input: InputObject): Vector2
	local inset = GuiService:GetGuiInset()
	return Vector2.new(input.Position.X, input.Position.Y) + inset
end

function ConstellationController.setEnabled(value: boolean)
	enabled = value
	if not value and drawing then
		drawing = false
		clearDrawing()
	end
end

function ConstellationController.isDrawing(): boolean
	return drawing
end

-- Wo gerade gezeichnet wird (Zeiger in der Welt bzw. der erste Stern) – dort
-- schwebt Pip, damit die Linien sichtbar von ihm ausgehen. nil = es wird nicht gezeichnet.
function ConstellationController.getDrawPosition(): Vector3?
	if not drawing or #ids == 0 then
		return nil
	end
	local last = StarPoints.resolve(ids[#ids])
	-- der Zeiger liegt bis zum ersten Update noch im Ursprung
	if cursorPart and cursorPart.Parent and cursorPart.Position.Magnitude > 1 then
		return cursorPart.Position
	end
	return last and last.Position
end

function ConstellationController.start()
	Net.event(Net.Events.ConstellationCast).OnClientEvent:Connect(onCast)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			begin("Mouse", UserInputService:GetMouseLocation())
		elseif input.UserInputType == Enum.UserInputType.Touch then
			if begin("Touch", viewportFromTouch(input)) then
				touchInput = input
				CameraController.claimTouch(input)
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonY then
			begin("Gamepad", camera.ViewportSize / 2)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if drawing and source == "Touch" and input == touchInput then
			cursor = viewportFromTouch(input)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if not drawing then
			return
		end
		if
			(source == "Mouse" and input.UserInputType == Enum.UserInputType.MouseButton1)
			or (source == "Touch" and input == touchInput)
			or (source == "Gamepad" and input.KeyCode == Enum.KeyCode.ButtonY)
		then
			finish()
		end
	end)

	RunService:BindToRenderStep("SF_Constellation", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local clock = os.clock()
		local fresh = drawing or clock - pointsAt >= POINTS_REFRESH
		if fresh then
			pointsAt = clock
			cachedPoints = StarPoints.all()
		end
		local points = cachedPoints
		updateVisuals(dt, points, rootPosition(), fresh)
		updateHints(points, fresh)
		updateDrawing(dt, points)
	end)
end

return ConstellationController
