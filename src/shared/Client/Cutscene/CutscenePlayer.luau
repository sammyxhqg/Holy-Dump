--!strict
-- Spielt Cutscenes aus Config.Cutscenes ab: Kamera, Figuren, Dialoge, Effekte.
-- Alles läuft lokal auf dem Client. Schritte werden der Reihe nach ausgeführt;
-- Gedrückthalten (Leertaste / Enter / Controller B / Knopf in der UI) überspringt.
-- Die UI dazu liegt in UI/Screens/CutsceneOverlay (liest den CutsceneStore; Sprechzeilen
-- zeigt die gemeinsame Dialog-Anzeige UI/Components/Dialogue).
--
-- Places melden ihre Ankerpunkte an (registerAnchor) und reagieren auf
-- Started/Finished: sie sperren die Steuerung (die Figur bleibt stehen und
-- spielt ihre Idle-Animation weiter).
--
-- Szenen mit eigenem Regisseur (registerRunner, z. B. die Eröffnung "Opening" im Lobby-Place):
-- statt der Schritte aus Config.Cutscenes läuft runner(scene) – Abblende, Überspringen,
-- gesperrte Steuerung, "gesehen"-Meldung und Musik-Freigabe übernimmt weiter dieser Player.
-- Der Regisseur führt die Kamera selbst (scene.ownCamera), legt seine Teile in scene.folder
-- und meldet Aufräumarbeiten mit scene.onCleanup an: sie laufen erst, wenn das Bild verdeckt
-- ist (auch nach Überspringen oder einem Fehler). Liefert er "White", endet die Szene in
-- einer Weißblende statt im Schwarz.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AnimationController = require(Shared.Client.Controllers.AnimationController)
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Cutscenes = require(Shared.Config.Cutscenes)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Sounds = require(Shared.Config.Sounds)
local StandIns = require(Shared.Client.StandIns)
local Store = require(Shared.Util.Store)

local STAGE = CFrame.new(0, 1600, -6000)
local SKIP_HOLD = 0.9 -- Sekunden gedrückt halten zum Überspringen
local CHARS_PER_SECOND = 36
local DEFAULT_HOLD = 1.5 -- Sekunden, die fertiger Text stehen bleibt

local SKIP_KEYS = {
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.ButtonB] = true,
}
local ADVANCE_KEYS = {
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.Return] = true,
	[Enum.KeyCode.E] = true,
	[Enum.KeyCode.ButtonA] = true,
}

-- Schnittstelle für Szenen mit eigenem Regisseur (registerRunner)
export type Scene = {
	id: string,
	replay: boolean, -- aus dem Erinnerungen-Menü
	folder: Folder, -- Ablage für alles, was die Szene baut (wird am Ende gelöscht)
	skipped: () -> boolean,
	ownCamera: () -> (), -- ab jetzt setzt der Regisseur die Kamera selbst
	onCleanup: (fn: () -> ()) -> (),
	-- schon jetzt als gesehen melden (z. B. bevor aus der Szene heraus eine Reise beginnt)
	markSeen: () -> (),
}
export type Ending = "Black" | "White"
export type Runner = (scene: Scene) -> Ending?

type Context = {
	def: Cutscenes.CutsceneDef,
	folder: Folder,
	space: CFrame,
	actors: { [string]: Actor.Actor },
	groups: { [string]: { any } },
	skipped: boolean,
	advance: boolean,
	camPos: Vector3,
	camLook: Vector3 | string,
	camFov: number,
	shakeUntil: number,
	shakeStrength: number,
	pending: number, -- noch laufende Nebenläufer (Wait = false)
	standIn: Model?, -- Kopie der Spielfigur, wenn die echte woanders steht
	loops: { [string]: boolean }, -- laufende Dauer-Sounds (werden am Ende gestoppt)
	-- Überspringen-Tasten, die erst während der Szene gedrückt wurden (wer beim Start schon
	-- Leertaste hält – z. B. vom Sprung ins Ziel –, überspringt nicht aus Versehen)
	skipKeys: { [Enum.KeyCode]: boolean },
	customCamera: boolean, -- ein Regisseur (registerRunner) führt die Kamera selbst
	cleanups: { () -> () },
	seen: boolean, -- "gesehen" ist schon gemeldet
}

local CutscenePlayer = {}

CutscenePlayer.Started = Signal.new() :: Signal.Signal<string>
CutscenePlayer.Finished = Signal.new() :: Signal.Signal<string, boolean> -- (id, übersprungen)
-- Die Kamera fährt gleich zurück ins Spiel (Places richten ihre Kamera aus)
CutscenePlayer.Returning = Signal.new() :: Signal.Signal<string>

-- Rückfahrt der Kamera am Ende einer Szene (wie in einem Film, der ins Spiel übergeht)
local RETURN_TIME = 1.7
-- weiter weg (z. B. Szene auf der fernen Bühne) wird stattdessen über Schwarz geschnitten
local RETURN_MAX_DISTANCE = 140

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local anchors: { [string]: () -> CFrame? } = {}
local current: Context? = nil
-- zählt jedes Abspielen: das Aufblenden einer beendeten Szene stört die nächste nicht
local playSerial = 0
local holdStart: number? = nil
local gameplayCamera: (() -> (CFrame?, number?))? = nil
local uiHold = false
local runners: { [string]: Runner } = {}
local sayCount = 0 -- Sprechzeilen (Dialog-Anzeige erkennt daran eine neue Zeile)

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

function CutscenePlayer.registerAnchor(name: string, resolver: () -> CFrame?)
	anchors[name] = resolver
end

-- Eigener Regisseur für eine Szene aus Config.Cutscenes (siehe oben)
function CutscenePlayer.registerRunner(id: string, runner: Runner)
	runners[id] = runner
end

function CutscenePlayer.hasRunner(id: string): boolean
	return runners[id] ~= nil
end

-- Places mit eigener Kamera melden, wo sie im Spiel gerade stehen würde
-- (CFrame, optional FOV). Ohne Meldung (Roblox-Standardkamera) fährt die
-- Kamera hinter die Spielfigur.
function CutscenePlayer.setGameplayCamera(provider: (() -> (CFrame?, number?))?)
	gameplayCamera = provider
end

-- Ziel der Rückfahrt: Kamera des Places, sonst schräg hinter der Spielfigur
local function returnTarget(zoom: number): (CFrame?, number?)
	if gameplayCamera then
		local cframe, fov = gameplayCamera()
		if cframe then
			return cframe, fov
		end
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, nil
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local direction = (flat * math.cos(math.rad(16)) - Vector3.yAxis * math.sin(math.rad(16))).Unit
	local focus = root.Position + Vector3.new(0, 2, 0)
	return CFrame.lookAt(focus - direction * zoom, focus), nil
end

function CutscenePlayer.isPlaying(): boolean
	return current ~= nil
end

-- Koop: darf diese Szene gerade übersprungen werden? Liefert die Funktion false,
-- läuft die Szene weiter (z. B. weil erst alle zustimmen müssen).
local skipGate: ((id: string) -> boolean)? = nil

function CutscenePlayer.setSkipGate(gate: ((id: string) -> boolean)?)
	skipGate = gate
end

-- Laufende Szene sofort überspringen (Abstimmung der Gruppe ist durch)
function CutscenePlayer.forceSkip(id: string?)
	local ctx = current
	if ctx and (id == nil or ctx.def.Id == id) then
		ctx.skipped = true
	end
end

-- Koop: Figuren der Mitspieler, die in Szenen mit der Spielfigur neben ihr stehen
local companions: (() -> { Model })? = nil

function CutscenePlayer.setCompanions(provider: (() -> { Model })?)
	companions = provider
end

-- UI-Knopf "Überspringen" gedrückt/losgelassen
function CutscenePlayer.setSkipHeld(held: boolean)
	uiHold = held
end

-- UI: Tippen auf den Dialog blättert weiter
function CutscenePlayer.advance()
	if current then
		current.advance = true
	end
end

local function resolveSpace(name: string?): CFrame
	if name and name ~= "Stage" then
		local resolver = anchors[name]
		local cframe = resolver and resolver()
		if cframe then
			return cframe
		end
	end
	return STAGE
end

local function world(ctx: Context, point: Vector3): Vector3
	return ctx.space:PointToWorldSpace(point)
end

local function playerPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

-- Ziel eines Blicks: Vector3 (im Raum), Figur oder "Player"
local function resolveTarget(ctx: Context, target: any): Vector3?
	if typeof(target) == "Vector3" then
		return world(ctx, target)
	elseif target == "Player" then
		local position = if ctx.standIn then ctx.standIn:GetPivot().Position else playerPosition()
		return position and position + Vector3.new(0, 1.5, 0)
	elseif type(target) == "string" then
		local actor = ctx.actors[target]
		return actor and actor.position
	end
	return nil
end

local function ease(alpha: number, step: { [string]: any }): number
	local style = (Enum.EasingStyle :: any)[step.Ease or "Sine"] or Enum.EasingStyle.Sine
	local direction = (Enum.EasingDirection :: any)[step.EaseDirection or "InOut"]
		or Enum.EasingDirection.InOut
	return TweenService:GetValue(alpha, style, direction)
end

-- Wartet t Sekunden (bricht beim Überspringen sofort ab)
local function sleep(ctx: Context, seconds: number)
	local deadline = os.clock() + seconds
	while os.clock() < deadline and not ctx.skipped do
		RunService.RenderStepped:Wait()
	end
end

-- Ruft fn(alpha 0..1) jeden Frame über die Dauer auf
local function animate(ctx: Context, duration: number, fn: (alpha: number) -> ())
	if duration <= 0 then
		fn(1)
		return
	end
	local start = os.clock()
	while not ctx.skipped do
		local alpha = math.clamp((os.clock() - start) / duration, 0, 1)
		fn(alpha)
		if alpha >= 1 then
			return
		end
		RunService.RenderStepped:Wait()
	end
	fn(1)
end

local function ambience(): ColorCorrectionEffect
	local effect = Lighting:FindFirstChild("SF_Cutscene") :: ColorCorrectionEffect?
	if not effect then
		effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "SF_Cutscene"
		effect.Parent = Lighting
	end
	return effect :: ColorCorrectionEffect
end

---------------------------------------------------------------------------
-- Kulissen
---------------------------------------------------------------------------

local function setPart(ctx: Context, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = ctx.folder
	return part
end

local function group(ctx: Context, name: string?): { any }?
	if not name then
		return nil
	end
	local list = ctx.groups[name]
	if not list then
		list = {}
		ctx.groups[name] = list
	end
	return list
end

local function buildSet(ctx: Context, items: { { [string]: any } })
	local random = Random.new(7)
	for _, item in items do
		local at = world(ctx, item.At or Vector3.zero)
		if item.Kind == "Cloud" then
			-- Wolke aus weichen Ballen: ein breiter Kern, darum kleinere Puffer
			local size: Vector3 = item.Size
			local tint = Color3.fromRGB(240, 234, 255)
				:Lerp(Color3.fromRGB(255, 214, 238), random:NextNumber(0, 0.5))
			for i = 1, 8 do
				local spread = if i == 1 then 0 else 0.42
				local offset = Vector3.new(
					random:NextNumber(-spread, spread) * size.X,
					random:NextNumber(-0.1, 0.3) * size.Y * (if i == 1 then 0 else 1),
					random:NextNumber(-spread, spread) * size.Z
				)
				local scale = if i == 1 then 0.9 else random:NextNumber(0.34, 0.6)
				setPart(ctx, {
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(size.X * scale, size.Y * (0.55 + scale * 0.5), size.Z * scale),
					Position = at + offset,
					Color = tint,
				})
			end
		elseif item.Kind == "Lantern" then
			local lantern = setPart(ctx, {
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 1.6,
				Position = at,
				Material = Enum.Material.Neon,
				Color = (item.Color :: Color3):Lerp(Color3.new(0, 0, 0), 0.45),
			})
			local light = Instance.new("PointLight")
			light.Color = item.Color
			light.Brightness = 1.2
			light.Range = 18
			light.Parent = lantern
		elseif item.Kind == "Dome" then
			-- Himmelszelt: Kuppel aus dreieckigen, leuchtenden Glasscherben (lückenlos,
			-- je Feld zwei Keile). Darauf funkeln Sterne, verbunden zu Sternbildern.
			-- Alles hängt an den Scherben und fällt beim Zerbrechen mit herunter.
			local list = group(ctx, item.Group)
			local radius: number = item.Radius
			local bands: number = item.Bands or 9
			local from, to = math.rad(item.From or 10), math.rad(item.To or 87)
			local low: Color3 = item.Low or Color3.fromRGB(52, 74, 190)
			local high: Color3 = item.High or Color3.fromRGB(196, 120, 235)
			local starImage = (AssetIds.Images :: any).fx_star or ""
			local starPoints: { Attachment } = {}
			for band = 1, bands do
				local e0 = from + (to - from) * (band - 1) / bands
				local e1 = from + (to - from) * band / bands
				local mid = (e0 + e1) / 2
				local segments = math.max(5, math.round((item.Segments or 36) * math.cos(mid)))
				local height = radius * (e1 - e0) * 1.03
				local width = 2 * math.pi * radius * math.cos(e0) / segments * 1.03
				for segment = 1, segments do
					local azimuth = (segment + (band % 2) * 0.5) / segments * math.pi * 2
					local cosMid, sinMid = math.cos(mid), math.sin(mid)
					local radial = Vector3.new(cosMid * math.cos(azimuth), sinMid, cosMid * math.sin(azimuth))
					local up = Vector3.new(-sinMid * math.cos(azimuth), cosMid, -sinMid * math.sin(azimuth))
					local base = CFrame.fromMatrix(at + radial * radius, radial, up, radial:Cross(up))
					for half = 1, 2 do
						local shade = random:NextNumber(-0.14, 0.14)
						local color = low:Lerp(high, (band - 0.5) / bands)
						color = if shade > 0
							then color:Lerp(Color3.new(1, 1, 1), shade)
							else color:Lerp(Color3.new(0, 0, 0), -shade)
						local shard = Instance.new("WedgePart")
						shard.Anchored = true
						shard.CanCollide = false
						shard.CanQuery = false
						shard.CanTouch = false
						shard.CastShadow = false
						shard.Material = Enum.Material.Neon
						shard.Color = color
						-- am Horizont fast durchsichtig, zum Scheitel hin kräftiger
						shard.Transparency = 0.97 - 0.42 * (band - 0.5) / bands
						shard.Size = Vector3.new(0.5, height, width)
						shard.CFrame = if half == 1 then base else base * CFrame.Angles(math.pi, 0, 0)
						shard.Parent = ctx.folder
						if list then
							table.insert(list, shard)
						end
						-- Sterne auf einem Teil der Scherben
						if half == 1 and band > 1 and random:NextNumber() < (item.Stars or 0.2) then
							local size = random:NextNumber(3.5, 8)
							local star = Instance.new("BillboardGui")
							star.Name = "Star"
							star.Size = UDim2.fromScale(size, size)
							star.LightInfluence = 0
							star.Brightness = 1.6
							star.ResetOnSpawn = false
							star.Adornee = shard
							local image = Instance.new("ImageLabel")
							image.BackgroundTransparency = 1
							image.Size = UDim2.fromScale(1, 1)
							image.Image = starImage
							image.ImageColor3 = Color3.fromRGB(255, 244, 200)
							image.Parent = star
							star.Parent = shard
							local attachment = Instance.new("Attachment")
							attachment.Parent = shard
							-- Sternbild: Linie zum nächsten schon gesetzten Stern in der Nähe
							local nearest: Attachment? = nil
							local nearestDistance = 62
							for _, other in starPoints do
								local distance = (other.WorldPosition - shard.Position).Magnitude
								if distance > 18 and distance < nearestDistance then
									nearest, nearestDistance = other, distance
								end
							end
							table.insert(starPoints, attachment)
							if nearest and random:NextNumber() < 0.75 then
								local beam = Instance.new("Beam")
								beam.Attachment0 = nearest
								beam.Attachment1 = attachment
								beam.FaceCamera = true
								beam.Width0, beam.Width1 = 0.55, 0.55
								beam.LightEmission = 1
								beam.LightInfluence = 0
								beam.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150))
								beam.Transparency = NumberSequence.new(0.35)
								beam.Parent = shard
							end
						end
					end
				end
			end
		elseif item.Kind == "Actor" then
			-- (fehlt die Figur, springt eine einfache Ersatzfigur ein – Shared.Client.StandIns)
			StandIns.ensure(item.Model)
			local actor = Actor.new(item.Model, at)
			if actor then
				if item.Scale then
					actor:setScale(item.Scale)
				end
				if item.Tint then
					actor:setTint(item.Tint)
				end
				if item.LookAt then
					actor:lookAt(world(ctx, item.LookAt))
				end
				if item.Expression then
					actor:setExpression(item.Expression)
				end
				ctx.actors[item.Name] = actor
				local list = group(ctx, item.Group)
				if list then
					table.insert(list, actor)
				end
			end
		elseif item.Kind == "Prop" then
			-- Requisite aus ReplicatedStorage.CutsceneProps (tools/studio/07_build_cutscene_props)
			local source = ReplicatedStorage:FindFirstChild("CutsceneProps")
			local template = source and source:FindFirstChild(item.Model)
			if template and template:IsA("Model") then
				local model = template:Clone()
				if item.Scale then
					model:ScaleTo(item.Scale)
				end
				model:PivotTo(
					CFrame.new(at) * ctx.space.Rotation * CFrame.Angles(0, math.rad(item.Yaw or 0), 0)
				)
				model.Parent = ctx.folder
				local list = group(ctx, item.Group)
				if list then
					table.insert(list, model)
				end
			else
				warn(`[Cutscene] Requisite fehlt in ReplicatedStorage.CutsceneProps: {tostring(item.Model)}`)
			end
		elseif item.Kind == "Part" then
			local props = table.clone(item.Props or {})
			props.Position = at
			local part = setPart(ctx, props)
			local list = group(ctx, item.Group)
			if list then
				table.insert(list, part)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Schritte
---------------------------------------------------------------------------

local Handlers: { [string]: (ctx: Context, step: { [string]: any }) -> () } = {}

function Handlers.Space(ctx, step)
	ctx.space = resolveSpace(step.In)
	-- Orte in der Welt können noch nicht gestreamt sein. Das hier lädt sie nur
	-- an; steht die Spielfigur weit weg, streamt Roblox sie nach Sekunden wieder
	-- aus. Schauplätze, die aus der Ferne bespielt werden (Weltkarte), müssen
	-- deshalb im Place als Persistent markiert sein (ModelStreamingMode).
	if step.In ~= "Stage" and workspace.StreamingEnabled then
		pcall(player.RequestStreamAroundAsync, player, ctx.space.Position, 4)
	end
end

-- Die Spielfigur gehört an diese Stelle. Steht sie schon dort (erstes
-- Abspielen), passiert nichts; sonst (Erinnerungen-Menü) vertritt sie eine
-- eingefrorene Kopie.
-- Eingefrorene Kopie einer Figur für die Bühne (atmet, kollidiert mit nichts)
local function freezeCopy(character: Model): Model?
	local archivable = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = archivable
	if not copy then
		return nil
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = descendant.Name == "HumanoidRootPart"
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.LocalTransparencyModifier = 0
		elseif descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") then
			descendant:Destroy()
		elseif descendant:IsA("Humanoid") then
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			descendant.EvaluateStateMachine = false
		end
	end
	return copy
end

-- Koop: die Mitspieler stehen als Kopien links und rechts neben der Spielfigur
local function placeCompanions(ctx, at: Vector3, yaw: number)
	local old = ctx.folder:FindFirstChild("Companions")
	if old then
		old:Destroy()
	end
	local provider = companions
	if not provider then
		return
	end
	local holder = Instance.new("Folder")
	holder.Name = "Companions"
	holder.Parent = ctx.folder
	local frame = CFrame.new(at) * CFrame.Angles(0, yaw, 0)
	local offsets = { Vector3.new(-3.6, 0, 1.6), Vector3.new(3.6, 0, 1.6), Vector3.new(0, 0, 3.8) }
	for index, character in provider() do
		local offset = offsets[index]
		local copy = if offset then freezeCopy(character) else nil
		if copy and offset then
			copy.Name = "Companion" .. index
			copy:PivotTo(frame * CFrame.new(offset))
			copy.Parent = holder
			AnimationController.attach(copy, AnimationController.idleState)
		end
	end
end

function Handlers.Player(ctx, step)
	local at = world(ctx, step.At or Vector3.zero)
	local position = playerPosition()
	local character = player.Character
	local _, stageYaw = ctx.space:ToOrientation()
	placeCompanions(ctx, at, stageYaw + math.rad(step.Face or 0))
	if not character or not position or (position - at).Magnitude <= (step.Radius or 30) then
		return
	end
	if ctx.standIn then
		ctx.standIn:Destroy()
		ctx.standIn = nil
	end
	-- (nur die Wurzel bleibt fest: die Glieder hängen an ihren Gelenken und lassen sich so
	-- animieren; eine in der Ich-Ansicht ausgeblendete Figur wird wieder sichtbar)
	local copy = freezeCopy(character)
	if not copy then
		return
	end
	local _, spaceYaw = ctx.space:ToOrientation()
	copy.Name = "StandIn"
	copy:PivotTo(CFrame.new(at) * CFrame.Angles(0, spaceYaw + math.rad(step.Face or 0), 0))
	copy.Parent = ctx.folder
	ctx.standIn = copy
	-- steht ruhig da und atmet, wie die echte Figur im Spiel
	AnimationController.attach(copy, AnimationController.idleState)
end

function Handlers.Set(ctx, step)
	local sets = ctx.def.Sets
	local items = sets and sets[step.Name]
	if items then
		buildSet(ctx, items)
	end
end

function Handlers.Wait(ctx, step)
	sleep(ctx, step.Time or 1)
end

function Handlers.Fade(ctx, step)
	local from = CutsceneStore:get().fade
	local to: number = step.To
	animate(ctx, step.Time or 0.5, function(alpha)
		-- (übersprungen: das Ende blendet selbst ab – kein Aufblitzen der Szene dazwischen)
		if ctx.skipped then
			return
		end
		CutsceneStore:set({ fade = from + (to - from) * alpha })
	end)
end

function Handlers.Bars(_, step)
	CutsceneStore:set({ bars = step.On == true })
end

function Handlers.Flash(ctx, step)
	animate(ctx, step.Time or 0.5, function(alpha)
		CutsceneStore:set({ flash = 1 - alpha })
	end)
	CutsceneStore:set({ flash = 0 })
end

function Handlers.Shake(ctx, step)
	ctx.shakeStrength = step.Strength or 0.5
	ctx.shakeUntil = os.clock() + (step.Time or 0.5)
	sleep(ctx, step.Time or 0.5)
end

function Handlers.Sound(ctx, step)
	local def = (Sounds :: any)[step.Name]
	if def and def.Looped then
		ctx.loops[step.Name] = true
	end
	AudioController.play(step.Name, step.Pitch)
end

function Handlers.StopSound(ctx, step)
	ctx.loops[step.Name] = nil
	AudioController.stop(step.Name, step.Fade)
end

-- Musik der Szene: Name aus Config.Sounds, "" = Stille. Am Ende der Cutscene
-- läuft automatisch wieder die Musik des Ortes.
function Handlers.Music(_, step)
	if step.Release then
		AudioController.setMusicOverride(nil, step.Fade)
	else
		AudioController.setMusicOverride(step.Name or "", step.Fade)
	end
end

-- Namensbanner (großer Auftritt): Titel und Untertitel aus Locale
function Handlers.Banner(ctx, step)
	local language = AppStore:get().language
	CutsceneStore:set({
		banner = {
			Title = Locale.get(language, step.Title),
			Subtitle = if step.Subtitle then Locale.get(language, step.Subtitle) else "",
		},
	})
	sleep(ctx, step.Time or 3)
	CutsceneStore:set({ banner = Store.None })
end

function Handlers.Ghost(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:setGhost(step.Transparency or 0.5, step.Color)
	end
end

-- Alle Bauteile einer Gruppe (Requisiten, Kulissenteile)
local function groupParts(ctx: Context, name: string): { BasePart }
	local parts = {}
	for _, item in ctx.groups[name] or {} do
		if typeof(item) == "Instance" then
			if item:IsA("BasePart") then
				table.insert(parts, item)
			end
			for _, descendant in item:GetDescendants() do
				if descendant:IsA("BasePart") then
					table.insert(parts, descendant)
				end
			end
		end
	end
	return parts
end

-- Gruppe umfärben (z. B. Blumen verlieren ihr Licht). Amount 0..1 mischt zur
-- Zielfarbe; Lights = false schaltet am Ende Lichter und Partikel der Gruppe aus.
function Handlers.PropTint(ctx, step)
	local parts = groupParts(ctx, step.Group)
	local from = {}
	for index, part in parts do
		from[index] = part.Color
	end
	local amount: number = step.Amount or 1
	animate(ctx, step.Time or 1, function(alpha)
		for index, part in parts do
			part.Color = from[index]:Lerp(step.Color, alpha * amount)
		end
	end)
	if step.Lights == false then
		for _, part in parts do
			if part.Material == Enum.Material.Neon then
				part.Material = Enum.Material.SmoothPlastic
			end
			for _, child in part:GetDescendants() do
				if child:IsA("Light") or child:IsA("ParticleEmitter") then
					(child :: any).Enabled = false
				end
			end
		end
	end
end

function Handlers.PropFade(ctx, step)
	local parts = groupParts(ctx, step.Group)
	local from = {}
	for index, part in parts do
		from[index] = part.Transparency
	end
	local to: number = step.To
	animate(ctx, step.Time or 1, function(alpha)
		for index, part in parts do
			part.Transparency = from[index] + (to - from[index]) * alpha
		end
	end)
end

-- Gruppe verschieben (By im aktuellen Raum)
function Handlers.PropMove(ctx, step)
	local offset = ctx.space:VectorToWorldSpace(step.By)
	local items = {}
	for _, item in ctx.groups[step.Group] or {} do
		if typeof(item) == "Instance" and item:IsA("PVInstance") then
			table.insert(items, { instance = item, from = item:GetPivot() })
		end
	end
	animate(ctx, step.Time or 1, function(alpha)
		local t = ease(alpha, step)
		for _, entry in items do
			entry.instance:PivotTo(entry.from + offset * t)
		end
	end)
end

function Handlers.Pose(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:pose(step.Name)
	end
end

function Handlers.Pop(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:pop(step.Size, step.Color)
	end
end

function Handlers.Ambience(ctx, step)
	local effect = ambience()
	local b0, s0, t0 = effect.Brightness, effect.Saturation, effect.TintColor
	local b1 = step.Brightness or 0
	local s1 = step.Saturation or 0
	local t1 = step.Tint or Color3.new(1, 1, 1)
	animate(ctx, step.Time or 0, function(alpha)
		effect.Brightness = b0 + (b1 - b0) * alpha
		effect.Saturation = s0 + (s1 - s0) * alpha
		effect.TintColor = t0:Lerp(t1, alpha)
	end)
end

function Handlers.Camera(ctx, step)
	if step.Pos then
		ctx.camPos = world(ctx, step.Pos)
	end
	if step.Look ~= nil then
		ctx.camLook = if typeof(step.Look) == "Vector3" then world(ctx, step.Look) else step.Look
	end
	if step.Fov then
		ctx.camFov = step.Fov
	end
	if not step.ToPos and not step.ToLook and not step.ToFov then
		return
	end
	local fromPos = ctx.camPos
	local toPos = if step.ToPos then world(ctx, step.ToPos) else fromPos
	local fromLook = resolveTarget(ctx, if typeof(ctx.camLook) == "Vector3" then nil else ctx.camLook)
		or (if typeof(ctx.camLook) == "Vector3" then ctx.camLook else fromPos + Vector3.new(0, 0, -1))
	local toLook: (Vector3 | string)? = nil
	if step.ToLook ~= nil then
		toLook = if typeof(step.ToLook) == "Vector3" then world(ctx, step.ToLook) else step.ToLook
	end
	local fromFov = ctx.camFov
	local toFov = step.ToFov or fromFov
	animate(ctx, step.Time or 1, function(alpha)
		local t = ease(alpha, step)
		ctx.camPos = fromPos:Lerp(toPos, t)
		ctx.camFov = fromFov + (toFov - fromFov) * t
		if typeof(toLook) == "Vector3" then
			ctx.camLook = (fromLook :: Vector3):Lerp(toLook, t)
		end
	end)
	if type(toLook) == "string" then
		ctx.camLook = toLook
	end
end

function Handlers.Spawn(ctx, step)
	StandIns.ensure(step.Model or step.Actor)
	local actor = Actor.new(step.Model or step.Actor, world(ctx, step.At or Vector3.zero))
	if not actor then
		return
	end
	-- (dieselbe Figur ein zweites Mal: die alte nicht verwaist stehen lassen)
	local previous = ctx.actors[step.Actor]
	if previous then
		previous:destroy()
	end
	-- Blickrichtung relativ zum Raum
	local _, spaceYaw = ctx.space:ToOrientation()
	actor.yaw = spaceYaw + math.rad(step.Face or 0)
	if step.Scale then
		actor:setScale(step.Scale)
	end
	if step.Expression then
		actor:setExpression(step.Expression)
	end
	if step.Hidden then
		actor:setVisible(false)
	end
	ctx.actors[step.Actor] = actor
end

function Handlers.Move(ctx, step)
	local actor = ctx.actors[step.Actor]
	if not actor then
		return
	end
	local from = actor.position
	local to = world(ctx, step.To)
	local arc: number = step.Arc or 0
	if step.Turn ~= false and (to - from).Magnitude > 0.5 and (step.Time or 0) > 0 then
		actor:lookAt(to)
	end
	animate(ctx, step.Time or 1, function(alpha)
		local t = ease(alpha, step)
		actor.position = from:Lerp(to, t) + Vector3.new(0, math.sin(t * math.pi) * arc, 0)
	end)
end

function Handlers.Look(ctx, step)
	local actor = ctx.actors[step.Actor]
	local target = resolveTarget(ctx, step.At)
	if actor and target then
		actor:lookAt(target)
	end
end

function Handlers.Expression(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:setExpression(step.Value)
	end
end

function Handlers.Animate(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:play(step.Name, step.Time)
	end
end

function Handlers.Scale(ctx, step)
	local actor = ctx.actors[step.Actor]
	if not actor then
		return
	end
	local from: number = step.From or actor.scale
	local to: number = step.To
	animate(ctx, step.Time or 0.5, function(alpha)
		actor:setScale(from + (to - from) * ease(alpha, { Ease = "Back", EaseDirection = "Out" }))
	end)
end

function Handlers.Effect(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:setEffect(step.Name, step.On == true)
	end
end

function Handlers.Burst(ctx, step)
	local actor = step.Actor and ctx.actors[step.Actor]
	if actor then
		actor:burst(step.Count, step.Color)
	end
end

function Handlers.Show(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:setVisible(true)
	end
end

function Handlers.Hide(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor then
		actor:setVisible(false)
	end
end

function Handlers.Say(ctx, step)
	local actor = ctx.actors[step.Actor]
	if actor and step.Expression then
		actor:setExpression(step.Expression)
	end
	local text = Locale.get(AppStore:get().language, step.Key)
	local total = utf8.len(text) or #text
	local faceSet = if actor then actor.faceSet else "face_"
	local expression = string.lower(step.Expression or (actor and actor.expression) or "happy")
	local face = (AssetIds.Images :: any)[faceSet .. expression] or ""
	local voice = "Voice" .. step.Actor

	ctx.advance = false
	sayCount += 1
	local serial = sayCount
	local start = os.clock()
	local lastBlip = 0
	local shown = 0
	while shown < total and not ctx.skipped do
		if ctx.advance then
			-- Tippen während des Aufbaus zeigt den ganzen Text
			ctx.advance = false
			shown = total
		else
			-- (mit Bruchteil: die UI blendet die vordersten Buchstaben weich ein)
			shown = math.min(total, (os.clock() - start) * CHARS_PER_SECOND)
		end
		if shown - lastBlip >= 3 then
			lastBlip = math.floor(shown)
			AudioController.play(voice, 0.9 + math.random() * 0.22)
		end
		CutsceneStore:set({
			dialogue = {
				Serial = serial,
				Speaker = step.Actor,
				Text = text,
				Visible = shown,
				Face = face,
				Expression = expression,
				Done = shown >= total,
			},
		})
		RunService.RenderStepped:Wait()
	end
	CutsceneStore:set({
		dialogue = {
			Serial = serial,
			Speaker = step.Actor,
			Text = text,
			Visible = total,
			Face = face,
			Expression = expression,
			Done = true,
		},
	})
	-- stehen lassen, bis Zeit um ist oder weitergetippt wird
	local deadline = os.clock() + (step.Hold or DEFAULT_HOLD) + total * 0.03
	ctx.advance = false
	while os.clock() < deadline and not ctx.advance and not ctx.skipped do
		RunService.RenderStepped:Wait()
	end
	ctx.advance = false
	CutsceneStore:set({ dialogue = Store.None })
end

function Handlers.Shatter(ctx, step)
	local list = ctx.groups[step.Group]
	if not list or #list == 0 then
		return
	end
	local random = Random.new(3)
	-- Einschlagpunkt: von dort breiten sich Risse und Bruch wellenförmig aus
	local origin = world(ctx, step.From or Vector3.new(0, 60, -40))
	local farthest = 1
	for _, shard in list do
		farthest = math.max(farthest, ((shard :: BasePart).Position - origin).Magnitude)
	end
	local spread: number = step.Spread or 1.1
	local pieces = {}
	for _, shard in list do
		local part = shard :: BasePart
		local away = part.Position - origin
		local distance = away.Magnitude / farthest
		away = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
		table.insert(pieces, {
			part = part,
			base = part.CFrame,
			color = part.Color,
			transparency = part.Transparency,
			distance = distance,
			delay = distance * spread + random:NextNumber(0, 0.15),
			velocity = away * random:NextNumber(10, 30) + Vector3.new(0, random:NextNumber(-8, 12), 0),
			spin = Vector3.new(random:NextNumber(-4, 4), random:NextNumber(-4, 4), random:NextNumber(-4, 4)),
			jitter = Vector3.new(
				random:NextNumber(-1, 1),
				random:NextNumber(-1, 1),
				random:NextNumber(-1, 1)
			),
		})
	end

	-- 1) Risse: eine helle Welle läuft über die Kuppel, die Scherben lockern sich
	AudioController.play(step.CrackSound or "SkyCrack")
	local white = Color3.new(1, 1, 1)
	animate(ctx, step.Crack or 0.9, function(alpha)
		local front = alpha * 1.25
		for _, piece in pieces do
			local passed = front - piece.distance
			if passed > 0 then
				local flash = math.clamp(1 - passed / 0.22, 0, 1)
				piece.part.Color = piece.color:Lerp(white, 0.22 + flash * 0.7)
				piece.part.CFrame = piece.base + piece.jitter * (0.25 + flash * 0.5)
			end
		end
	end)

	-- 2) Bruch: Sternbilder reißen, die Scherben fliegen und fallen
	if ctx.skipped then
		return
	end
	AudioController.play(step.Sound or "SkyShatter")
	for _, piece in pieces do
		for _, child in piece.part:GetChildren() do
			if child:IsA("Beam") then
				child.Enabled = false
			end
		end
	end
	local duration = step.Time or 3
	animate(ctx, duration, function(alpha)
		local elapsed = alpha * duration
		for _, piece in pieces do
			local t = math.max(0, elapsed - piece.delay)
			if t > 0 then
				local offset = piece.velocity * t + Vector3.new(0, -38 * t * t, 0)
				piece.part.CFrame = (piece.base + offset)
					* CFrame.Angles(piece.spin.X * t, piece.spin.Y * t, piece.spin.Z * t)
				local fade = math.clamp(t / 1.7, 0, 1)
				piece.part.Transparency = piece.transparency + (1 - piece.transparency) * fade
				if fade > 0.75 then
					local star = piece.part:FindFirstChild("Star") :: BillboardGui?
					if star then
						star.Enabled = false
					end
				end
			end
		end
	end)
	for _, piece in pieces do
		piece.part.Transparency = 1
		local star = piece.part:FindFirstChild("Star") :: BillboardGui?
		if star then
			star.Enabled = false
		end
	end
end

function Handlers.Fall(ctx, step)
	local list = ctx.groups[step.Group]
	if not list then
		return
	end
	local random = Random.new(11)
	local fallers = {}
	for _, item in list do
		local actor = item :: Actor.Actor
		actor:setExpression("scared")
		actor:play("Shake", 0.6)
		table.insert(fallers, { actor = actor, from = actor.position, delay = random:NextNumber(0, 0.7) })
	end
	local distance: number = step.Distance or 60
	local duration: number = step.Time or 2.5
	animate(ctx, duration, function(alpha)
		local elapsed = alpha * duration
		for _, faller in fallers do
			local t = math.clamp((elapsed - faller.delay) / (duration - 0.7), 0, 1)
			faller.actor.position = faller.from - Vector3.new(0, distance * t * t, 0)
			faller.actor.tilt = t * 2.5
		end
	end)
end

function Handlers.Group(ctx, step)
	local remaining = #step.Steps
	for _, child in step.Steps do
		task.spawn(function()
			local handler = Handlers[child.Type]
			if handler then
				-- (ein fehlerhafter Schritt darf die Gruppe nicht ewig warten lassen)
				local ok, err = pcall(handler, ctx, child)
				if not ok then
					warn(`[Cutscene] {ctx.def.Id} Gruppe, Schritt {child.Type}: {err}`)
				end
			end
			remaining -= 1
		end)
	end
	while remaining > 0 and not ctx.skipped do
		RunService.RenderStepped:Wait()
	end
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function applyCamera(ctx: Context)
	local look: Vector3
	if typeof(ctx.camLook) == "Vector3" then
		look = ctx.camLook
	else
		look = resolveTarget(ctx, ctx.camLook) or (ctx.camPos + Vector3.new(0, 0, -1))
	end
	local position = ctx.camPos
	local now = os.clock()
	if now < ctx.shakeUntil then
		local s = ctx.shakeStrength
		position += Vector3.new(
			math.noise(now * 31, 1) * s,
			math.noise(now * 29, 2) * s,
			math.noise(now * 27, 3) * s
		)
	end
	if (look - position).Magnitude < 0.01 then
		look = position + Vector3.new(0, 0, -1)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position, look)
	-- Blickpunkt merken: darauf stellt die Tiefenschärfe scharf (DepthOfFieldController)
	camera.Focus = CFrame.new(look)
	camera.FieldOfView = ctx.camFov
end

local function updateSkip(ctx: Context)
	local held = uiHold
	for key in ctx.skipKeys do
		if
			UserInputService:IsKeyDown(key)
			or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, key)
		then
			held = true
		end
	end
	if held then
		holdStart = holdStart or os.clock()
		local progress = math.clamp((os.clock() - (holdStart :: number)) / SKIP_HOLD, 0, 1)
		CutsceneStore:set({ skip = progress })
		if progress >= 1 then
			if skipGate and not skipGate(ctx.def.Id) then
				-- noch nicht: Stimme ist abgegeben, der Balken beginnt von vorn
				holdStart = nil
				uiHold = false
				CutsceneStore:set({ skip = 0 })
			else
				ctx.skipped = true
			end
		end
	elseif holdStart then
		holdStart = nil
		CutsceneStore:set({ skip = 0 })
	end
end

-- Spielt eine Cutscene ab (blockiert bis zum Ende). replay = aus dem
-- Erinnerungen-Menü: wird nicht erneut als "gesehen" gemeldet.
function CutscenePlayer.play(id: string, replay: boolean?): boolean
	local def = Cutscenes.ById[id]
	if not def or current then
		return false
	end

	local folder = Instance.new("Folder")
	folder.Name = "SF_Cutscene"
	folder.Parent = workspace

	local ctx: Context = {
		def = def,
		folder = folder,
		space = STAGE,
		actors = {},
		groups = {},
		skipped = false,
		advance = false,
		camPos = camera.CFrame.Position,
		camLook = camera.CFrame.Position + camera.CFrame.LookVector * 10,
		camFov = 55,
		shakeUntil = 0,
		shakeStrength = 0,
		pending = 0,
		standIn = nil,
		loops = {},
		skipKeys = {},
		customCamera = false,
		cleanups = {},
		seen = false,
	}
	current = ctx
	playSerial += 1
	holdStart = nil
	uiHold = false

	local previousFov = camera.FieldOfView
	local previousZoom = math.clamp((camera.CFrame.Position - camera.Focus.Position).Magnitude, 8, 28)

	CutsceneStore:set({
		active = id,
		fade = 1,
		flash = 0,
		bars = false,
		dialogue = Store.None,
		skip = 0,
		outro = false,
	})
	CutscenePlayer.Started:Fire(id)

	RunService:BindToRenderStep("SF_CutsceneCamera", Enum.RenderPriority.Camera.Value + 20, function()
		if not ctx.customCamera then
			applyCamera(ctx)
		end
		updateSkip(ctx)
	end)
	local inputConnection = UserInputService.InputBegan:Connect(function(input, processed)
		-- (Tippen im Chat zählt nicht – Controller-Tasten gelten auch bei Menü-Auswahl)
		local typing = processed and input.UserInputType == Enum.UserInputType.Keyboard
		if SKIP_KEYS[input.KeyCode] and not typing then
			ctx.skipKeys[input.KeyCode] = true
		end
		-- Klick/Tippen auf einen Knopf (Überspringen) blättert nicht weiter
		local pointer = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if (ADVANCE_KEYS[input.KeyCode] and not typing) or (pointer and not processed) then
			ctx.advance = true
		end
	end)
	local releaseConnection = UserInputService.InputEnded:Connect(function(input)
		ctx.skipKeys[input.KeyCode] = nil
	end)

	local runner = runners[id]
	local ending: Ending? = nil
	if runner then
		local scene: Scene = {
			id = id,
			replay = replay == true,
			folder = folder,
			skipped = function()
				return ctx.skipped
			end,
			ownCamera = function()
				ctx.customCamera = true
			end,
			onCleanup = function(fn: () -> ())
				table.insert(ctx.cleanups, fn)
			end,
			markSeen = function()
				if not replay and not ctx.seen then
					ctx.seen = true
					Net.event(Net.Events.CutsceneSeen):FireServer(id)
				end
			end,
		}
		-- (ein Fehler im Regisseur beendet die Szene – der Spieler bleibt nie hängen)
		local ok, result = pcall(runner, scene)
		if not ok then
			warn(`[Cutscene] {id}: {result}`)
		elseif result == "White" and not ctx.skipped then
			ending = "White"
		end
	end
	for _, step in if runner then {} else def.Steps do
		if ctx.skipped then
			break
		end
		local handler = Handlers[step.Type]
		if handler then
			if step.Wait == false then
				ctx.pending += 1
				task.spawn(function()
					local ok, err = pcall(handler, ctx, step)
					if not ok then
						warn(`[Cutscene] {id} Schritt {step.Type}: {err}`)
					end
					ctx.pending -= 1
				end)
			else
				local ok, err = pcall(handler, ctx, step)
				if not ok then
					warn(`[Cutscene] {id} Schritt {step.Type}: {err}`)
				end
			end
		else
			warn(`[Cutscene] Unbekannter Schritt: {tostring(step.Type)}`)
		end
	end

	-- Ende. Normalfall: die Kamera fährt aus der letzten Einstellung weich zurück
	-- ins Spiel, dann bekommt der Spieler die Steuerung wieder. Wurde
	-- übersprungen, endet die Szene im Schwarz oder spielt sie weit weg vom
	-- Spieler, wird stattdessen kurz über Schwarz geschnitten.
	-- (ctx.skipped bleibt gesetzt: Nebenläufer mit Wait = false hören damit auf, statt nach dem
	-- Überspringen weiterzuspielen – das Abblenden unten läuft ohne animate)
	local skipped = ctx.skipped
	local seenSent = false
	local target = returnTarget(previousZoom)
	local returning = not skipped
		and runner == nil
		and CutsceneStore:get().fade < 0.5
		and ctx.standIn == nil
		and target ~= nil
		and (target.Position - ctx.camPos).Magnitude < RETURN_MAX_DISTANCE

	RunService:UnbindFromRenderStep("SF_CutsceneCamera")
	if returning then
		-- jetzt schon melden: so ist z. B. der Begleiter bereit, wenn das Spiel übernimmt
		if not replay then
			seenSent = true
			Net.event(Net.Events.CutsceneSeen):FireServer(id)
		end
		CutscenePlayer.Returning:Fire(id)
		CutsceneStore:set({ bars = false, dialogue = Store.None, skip = 0, outro = true })
		local fromCFrame, fromFov = camera.CFrame, camera.FieldOfView
		local effect = ambience()
		local b0, s0, t0 = effect.Brightness, effect.Saturation, effect.TintColor
		local start = os.clock()
		-- nach der Kamera des Places rechnen und deren Bild überblenden
		RunService:BindToRenderStep("SF_CutsceneReturn", Enum.RenderPriority.Camera.Value + 20, function()
			local alpha = math.clamp((os.clock() - start) / RETURN_TIME, 0, 1)
			local t = TweenService:GetValue(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			local goal, goalFov = returnTarget(previousZoom)
			goal = goal or target
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = fromCFrame:Lerp(goal :: CFrame, t)
			camera.FieldOfView = fromFov + ((goalFov or previousFov) - fromFov) * t
			effect.Brightness = b0 * (1 - t)
			effect.Saturation = s0 * (1 - t)
			effect.TintColor = t0:Lerp(Color3.new(1, 1, 1), t)
		end)
		while os.clock() - start < RETURN_TIME do
			RunService.RenderStepped:Wait()
		end
		RunService:UnbindFromRenderStep("SF_CutsceneReturn")
		local goal = returnTarget(previousZoom)
		if goal then
			camera.CFrame = goal
		end
	elseif ending == "White" then
		-- Weißblende: der Regisseur hat schon aufs Weiß geblendet – es bleibt stehen
		CutsceneStore:set({ flash = 1, fade = 0, bars = false, dialogue = Store.None, skip = 0 })
	else
		local from = CutsceneStore:get().fade
		local duration = 0.35 * (1 - from)
		local start = os.clock()
		while os.clock() - start < duration do
			CutsceneStore:set({ fade = from + (1 - from) * (os.clock() - start) / duration })
			RunService.RenderStepped:Wait()
		end
		CutsceneStore:set({ fade = 1 })
	end
	ctx.skipped = true -- Nebenläufer beenden

	inputConnection:Disconnect()
	releaseConnection:Disconnect()
	for name in ctx.loops do
		AudioController.stop(name, 0.4)
	end
	AudioController.setMusicOverride(nil, 1.2)
	for _, actor in ctx.actors do
		actor:destroy()
	end
	folder:Destroy()
	-- Aufräumen des Regisseurs (das Bild ist verdeckt); ein Fehler darin hält nichts auf
	for _, cleanup in ctx.cleanups do
		local ok, err = pcall(cleanup)
		if not ok then
			warn(`[Cutscene] {id} Aufräumen: {err}`)
		end
	end
	local effect = ambience()
	effect.Brightness, effect.Saturation, effect.TintColor = 0, 0, Color3.new(1, 1, 1)
	camera.FieldOfView = previousFov
	-- Kamera zurückgeben: Places mit eigener Kamera setzen sie ohnehin jeden
	-- Frame; sonst übernimmt wieder die Roblox-Standardkamera
	local scripted = gameplayCamera ~= nil and gameplayCamera() ~= nil
	camera.CameraType = if scripted then Enum.CameraType.Scriptable else Enum.CameraType.Custom
	current = nil
	CutsceneStore:set({
		dialogue = Store.None,
		banner = Store.None,
		bars = false,
		flash = if ending == "White" then 1 else 0,
		skip = 0,
	})
	if not replay and not seenSent and not ctx.seen then
		Net.event(Net.Events.CutsceneSeen):FireServer(id)
	end
	CutscenePlayer.Finished:Fire(id, skipped)

	if returning then
		-- kein Schwarz dazwischen: das Spiel läuft direkt weiter
		CutsceneStore:set({ fade = 0, active = Store.None, outro = false })
		return true
	end

	-- wieder aufblenden (die Szene dahinter gehört jetzt dem Place). Beginnt inzwischen
	-- schon die nächste Szene, hört das Aufblenden auf (sonst schlösse es deren Overlay).
	local serial = playSerial
	-- (nach einer Weißblende verblasst das Weiß, sonst das Schwarz)
	local cover = if ending == "White" then "flash" else "fade"
	local revealTime = if ending == "White" then 0.8 else 0.45
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < revealTime do
			if playSerial ~= serial then
				return
			end
			CutsceneStore:set({ [cover] = 1 - (os.clock() - start) / revealTime })
			RunService.RenderStepped:Wait()
		end
		if playSerial == serial then
			CutsceneStore:set({ fade = 0, flash = 0, active = Store.None, outro = false })
		end
	end)
	return true
end

return CutscenePlayer
