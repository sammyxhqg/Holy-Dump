--!strict
-- Sternbilder auf dem Server: prüft gezeichnete Punktfolgen, erkennt die Form
-- und erzeugt den Effekt (Brücke, Schild, Sternenschuss). Alle Clients
-- bekommen ConstellationCast für Linien, Funken und Sound.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConstellationShapes = require(Shared.Gameplay.ConstellationShapes)
local Constellations = require(Shared.Config.Constellations)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local StarPoints = require(Shared.Gameplay.StarPoints)

local CreatureService = require(game:GetService("ServerScriptService"):WaitForChild("Shared").CreatureService)
local LevelService = require(script.Parent.LevelService)

-- (owner: Spieler oder – in der Arena – die Figur eines Bots)
type Shield = { part: BasePart, center: Vector3, radius: number, owner: any }

local ConstellationService = {}

-- Sternenschuss hat etwas getroffen (Instanz mit Tag, Schütze). Gegner-Logik hört zu.
ConstellationService.Hit = Signal.new() :: Signal.Signal<Instance, Player>
-- Wettkampf (Arena): der Sternenschuss hat eine Figur getroffen (Figur eines Spielers oder
-- Bots, Kennung des Schützen – Bots haben negative –, Schussrichtung)
ConstellationService.VersusHit = Signal.new() :: Signal.Signal<Model, number, Vector3>
-- Wettkampf: jeder Sternenschuss (Spieler und Bots), noch bevor er etwas trifft – Kennung des
-- Schützen, Spitze, Richtung (Einheitsvektor), Reichweite. Für Ziele, die keine Figuren sind
-- (z. B. der Mond im Mondball).
ConstellationService.VersusShot = Signal.new() :: Signal.Signal<number, Vector3, Vector3, number>
-- Ziele für den Sternenschuss: Tag -> true (von anderen Services registriert)
local arrowTargets: { [string]: boolean } = {}

local MAX_POINTS = 6
local RANGE_SLACK = 10

local folder: Folder? = nil
local cooldowns: { [Player]: { [string]: number } } = {}
-- Schattenkäfig: wer die beiden Käfigsterne verbindet, öffnet ihn (CageService)
local cageHandler: ((player: Player) -> boolean)? = nil
local bridges: { [string]: { part: BasePart, owner: Player, token: number } } = {}
local shields: { [any]: Shield } = {}
-- Wettkampf (Arena): Sternenschüsse treffen andere Figuren; Dauer und Abklingzeit sind für
-- alle gleich (nil = Abenteuer-Regeln)
local versus: { BridgeTime: number, ShieldTime: number, ArrowCooldown: number }? = nil
local BOT_TAG = "SF_ArenaBot"

-- Figur (Spieler oder Bot), zu der dieses Teil gehört
local function fighterOf(instance: Instance): Model?
	local current: Instance? = instance
	while current and current ~= workspace do
		if current:IsA("Model") and (Players:GetPlayerFromCharacter(current) or current:HasTag(BOT_TAG)) then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function effectsFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "Constellations"
	created.Parent = workspace
	folder = created
	return created
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function broadcast(payload: { [string]: any })
	Net.event(Net.Events.ConstellationCast):FireAllClients(payload)
end

-- Blinken vor dem Verschwinden, dann entfernen
local function fadeAndDestroy(part: BasePart, after: number, fadeTime: number, isCurrent: () -> boolean)
	task.delay(math.max(0, after - fadeTime), function()
		if not isCurrent() then
			return
		end
		local base = part.Transparency
		local blinks = 6
		for i = 1, blinks do
			if not isCurrent() then
				return
			end
			part.Transparency = if i % 2 == 1 then 0.85 else base
			task.wait(fadeTime / blinks)
		end
		if isCurrent() then
			part:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Effekte
---------------------------------------------------------------------------

local tokenCounter = 0

local function makeBridge(player: Player, ids: { string }, positions: { Vector3 }, duration: number)
	local config = Constellations.Bridge
	local a = positions[1] - Vector3.new(0, config.Drop, 0)
	local b = positions[2] - Vector3.new(0, config.Drop, 0)
	local key = if ids[1] < ids[2] then ids[1] .. "|" .. ids[2] else ids[2] .. "|" .. ids[1]

	local existing = bridges[key]
	if existing and existing.part.Parent then
		existing.part:Destroy()
	end

	local length = (b - a).Magnitude
	local part = Instance.new("Part")
	part.Name = "StarBridge"
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = false
	part.Material = Enum.Material.Glass
	part.Color = Constellations.Colors.Bridge
	part.Transparency = 0.2
	part.CastShadow = false
	part.Size = Vector3.new(config.Width, config.Thickness, length + 2)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
	part:SetAttribute("Owner", player.UserId)

	-- leuchtende Mittellinie
	local core = Instance.new("Part")
	core.Name = "Core"
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	-- dunkles Neon: leuchtet warm, ohne vom Bloom überstrahlt zu werden
	core.Material = Enum.Material.Neon
	core.Color = Color3.fromRGB(128, 112, 84)
	core.CastShadow = false
	core.Size = Vector3.new(0.6, 0.2, length + 1)
	core.CFrame = part.CFrame * CFrame.new(0, config.Thickness / 2 + 0.05, 0)
	core.Parent = part

	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Bottom
	light.Color = Constellations.Colors.Bridge
	light.Brightness = 1.5
	light.Range = 12
	light.Parent = part

	part.Parent = effectsFolder()

	tokenCounter += 1
	local token = tokenCounter
	bridges[key] = { part = part, owner = player, token = token }
	fadeAndDestroy(part, duration, config.FadeTime, function()
		local entry = bridges[key]
		return entry ~= nil and entry.token == token and part.Parent ~= nil
	end)
	task.delay(duration + 0.1, function()
		local entry = bridges[key]
		if entry and entry.token == token then
			bridges[key] = nil
		end
	end)
	return { From = a, To = b }
end

-- Sternenseil: hängt am höheren der beiden Seilsterne. Der Sitz (ein großer
-- Stern) schwingt als Pendel; an einem Umkehrpunkt liegt er genau unter dem
-- tieferen Stern (dort steigt man auf), am anderen spiegelbildlich drüben.
-- Die Bewegung macht der Client (Tag SF_Swing, wie die Level-Pendel).
local function makeRope(
	player: Player,
	starA: BasePart,
	starB: BasePart,
	duration: number
): { [string]: any }?
	local config = Constellations.Rope
	local upper, lower = starA, starB
	if starB.Position.Y > starA.Position.Y then
		upper, lower = starB, starA
	end
	local pivot = upper.Position
	local target = lower.Position - Vector3.new(0, config.Drop, 0)
	local delta = target - pivot
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude < 4 or delta.Y > -6 then
		return nil
	end
	local length = delta.Magnitude
	local amplitude = math.atan2(flat.Magnitude, -delta.Y)
	local direction = flat.Unit
	local period = math.clamp(2 * math.pi * math.sqrt(length / 60), config.MinPeriod, config.MaxPeriod)
	-- lokales +X zeigt zum tieferen Stern: dort beginnt die Schwingung
	local rest = CFrame.fromMatrix(pivot - Vector3.new(0, length, 0), direction, Vector3.yAxis)

	local model = Instance.new("Model")
	model.Name = "StarRope"
	local seat = Instance.new("Part")
	seat.Name = "Seat"
	seat.Shape = Enum.PartType.Cylinder
	seat.Size = Vector3.new(1, config.SeatRadius * 2, config.SeatRadius * 2)
	seat.CFrame = rest * CFrame.new(0, -0.5, 0) * CFrame.Angles(0, 0, math.rad(90))
	seat.Anchored = true
	seat.Material = Enum.Material.Glass
	seat.Color = Constellations.Colors.Rope
	seat.Transparency = 0.25
	seat.CastShadow = false
	seat.Parent = model
	local glow = Instance.new("Part")
	glow.Name = "Glow"
	glow.Shape = Enum.PartType.Cylinder
	glow.Size = Vector3.new(0.2, config.SeatRadius * 1.3, config.SeatRadius * 1.3)
	glow.CFrame = rest * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, 0, math.rad(90))
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanQuery = false
	glow.CanTouch = false
	glow.Material = Enum.Material.Neon
	glow.Color = Color3.fromRGB(70, 132, 122)
	glow.CastShadow = false
	glow.Parent = model
	local light = Instance.new("PointLight")
	light.Color = Constellations.Colors.Rope
	light.Brightness = 1.6
	light.Range = 16
	light.Parent = seat

	-- das Seil: Lichtstrahl vom Sitz zum Stern
	local anchor = Instance.new("Part")
	anchor.Name = "RopeAnchor"
	anchor.Size = Vector3.one * 0.2
	anchor.Position = pivot
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	local top = Instance.new("Attachment")
	top.Parent = anchor
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0.5, 0, 0)
	bottom.Parent = seat
	local beam = Instance.new("Beam")
	beam.Attachment0 = bottom
	beam.Attachment1 = top
	beam.Width0, beam.Width1 = 0.45, 0.45
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(Constellations.Colors.Rope)
	beam.Parent = seat

	model.WorldPivot = rest
	model:SetAttribute("Pivot", pivot)
	model:SetAttribute("Amplitude", math.deg(amplitude))
	model:SetAttribute("Period", period)
	-- Start am Umkehrpunkt beim tieferen Stern: sin(...) = 1 im Moment des Zeichnens
	model:SetAttribute("Phase", (0.25 - workspace:GetServerTimeNow() / period) % 1)
	model:SetAttribute("Owner", player.UserId)

	local level = workspace:FindFirstChild("Level")
	local parent = level or effectsFolder()
	anchor.Parent = parent
	model.Parent = parent
	CollectionService:AddTag(model, LevelTags.Swing)

	task.delay(duration, function()
		model:Destroy()
		anchor:Destroy()
	end)
	return { From = pivot, To = target }
end

local function makeShield(
	player: any,
	ownerId: number,
	positions: { Vector3 },
	duration: number,
	grow: number
)
	local config = Constellations.Shield
	local center = ConstellationShapes.centroid(positions)
	local radius = config.MinRadius
	for _, p in positions do
		radius = math.max(radius, (p - center).Magnitude + config.Padding)
	end
	-- Sternwesen können den Schild vergrößern
	radius *= 1 + grow

	local previous = shields[player]
	if previous and previous.part.Parent then
		previous.part:Destroy()
	end

	local part = Instance.new("Part")
	part.Name = "StarShield"
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.ForceField
	part.Color = Constellations.Colors.Shield
	part.CastShadow = false
	part.Size = Vector3.one * 0.5
	part.CFrame = CFrame.new(center)
	part:SetAttribute("Owner", ownerId)
	part.Parent = effectsFolder()
	TweenService:Create(part, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = Vector3.one * radius * 2,
	}):Play()

	local shield: Shield = { part = part, center = center, radius = radius, owner = player }
	shields[player] = shield
	fadeAndDestroy(part, duration, 1.2, function()
		return shields[player] == shield and part.Parent ~= nil
	end)
	task.delay(duration + 0.1, function()
		if shields[player] == shield then
			shields[player] = nil
		end
	end)
	return { Center = center, Radius = radius }
end

local function findTargetRoot(instance: Instance): Instance?
	local current: Instance? = instance
	while current and current ~= workspace do
		for tag in arrowTargets do
			if current:HasTag(tag) then
				return current
			end
		end
		current = current.Parent
	end
	return nil
end

-- shooter = Figur des Schützen (wird nicht getroffen), casterId = seine Kennung,
-- player = der Spieler dahinter (nil bei Bots)
local function shootArrow(
	shooter: Instance?,
	casterId: number,
	player: Player?,
	positions: { Vector3 },
	reach: number,
	pierce: number
)
	local config = Constellations.Arrow
	local range = config.Range * (1 + reach)
	local pierced = 0
	local tip, direction = ConstellationShapes.arrowRay(positions)
	local level = LevelService.getLevel()
	if versus then
		ConstellationService.VersusShot:Fire(casterId, tip, direction, range)
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { effectsFolder() }
	if versus then
		-- Wettkampf: nur der Schütze selbst ist ausgenommen
		if shooter then
			table.insert(exclude, shooter)
		end
	else
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(exclude, other.Character)
			end
		end
	end
	params.FilterDescendantsInstances = exclude

	local to = tip + direction * range
	local hitTarget: Instance? = nil
	local origin = tip
	local remaining = range
	-- Durch nicht-Ziele (Deko, Gras) hindurch bis zum ersten Ziel oder festen Boden
	for _ = 1, 8 do
		local result = workspace:Spherecast(origin, config.Radius, direction * remaining, params)
		if not result then
			break
		end
		local fighter = if versus then fighterOf(result.Instance) else nil
		if fighter then
			-- Wettkampf: die erste getroffene Figur fängt den Schuss ab
			ConstellationService.VersusHit:Fire(fighter, casterId, direction)
			to = result.Position
			pierced += 1
			break
		end
		local target = if level and result.Instance:IsDescendantOf(level)
			then findTargetRoot(result.Instance)
			else nil
		if target then
			hitTarget = target
			to = result.Position
			if pierced >= pierce or not player then
				break
			end
			-- durchschlagen: dieses Ziel treffen und weiterfliegen
			pierced += 1
			ConstellationService.Hit:Fire(target, player)
			hitTarget = nil
			table.insert(exclude, target)
		end
		if result.Instance.CanCollide and result.Instance.Transparency < 0.5 then
			to = result.Position
			break
		end
		table.insert(exclude, result.Instance)
		params.FilterDescendantsInstances = exclude
		local travelled = (result.Position - origin).Magnitude + 0.1
		origin = result.Position + direction * 0.1
		remaining -= travelled
		if remaining <= 0 then
			break
		end
	end

	if hitTarget and player then
		ConstellationService.Hit:Fire(hitTarget, player)
	end
	return { From = tip, To = to, Hit = hitTarget ~= nil or pierced > 0 }
end

---------------------------------------------------------------------------
-- Zeichnung prüfen
---------------------------------------------------------------------------

local function onDraw(player: Player, raw: unknown)
	if type(raw) ~= "table" then
		return
	end
	local ids: { string } = {}
	for index, value in raw :: { any } do
		if type(index) ~= "number" or type(value) ~= "string" or #value > 64 then
			return
		end
		ids[index] = value
	end
	if #ids < 2 or #ids > MAX_POINTS + 1 then
		return
	end

	local session = LevelService.getSession(player)
	local root = rootOf(player)
	-- (in der Sternblase und im Sturz wird nicht gezeichnet)
	if
		not session
		or session.finished
		or session.pausedAt
		or session.out
		or not root
		or LevelService.isBubbled(player)
	then
		return
	end

	local list, closed = ConstellationShapes.normalize(ids)
	if not list then
		return
	end

	-- Punkte auflösen und Reichweiten prüfen
	local positions: { Vector3 } = {}
	local instances: { BasePart? } = {}
	for i, id in list do
		local point = StarPoints.resolve(id)
		if not point then
			return
		end
		if (point.Position - root.Position).Magnitude > Constellations.ActivationRange + RANGE_SLACK then
			return
		end
		positions[i] = point.Position
		instances[i] = point.Instance
	end
	for i = 1, #positions do
		local nextIndex = if i < #positions then i + 1 elseif closed then 1 else nil
		if nextIndex and (positions[nextIndex] - positions[i]).Magnitude > Constellations.MaxLinkLength then
			return
		end
	end

	local match = ConstellationShapes.recognize(positions, closed)
	local payload: { [string]: any } = {
		Caster = player.UserId,
		Points = ids,
	}
	-- Käfigsterne: ihre Verbindung ist keine Brücke, sondern sprengt den Schattenkäfig
	local cageStars = 0
	for _, instance in instances do
		if instance and instance:GetAttribute("Cage") == true then
			cageStars += 1
		end
	end
	if cageStars > 0 then
		local handler = cageHandler
		payload.Shape = if cageStars == #positions
				and #positions == 2
				and handler
				and handler(player)
			then "Cage"
			else "Fizzle"
		broadcast(payload)
		return
	end
	if not match then
		payload.Shape = "Fizzle"
		broadcast(payload)
		return
	end

	local shape = match.Shape
	local playerCooldowns = cooldowns[player]
	if not playerCooldowns then
		playerCooldowns = {}
		cooldowns[player] = playerCooldowns
	end
	local now = os.clock()
	if now < (playerCooldowns[shape.Id] or 0) then
		return
	end
	playerCooldowns[shape.Id] = now
		+ (if versus and shape.Id == "Arrow" then versus.ArrowCooldown else shape.Cooldown)

	-- Boni der ausgerüsteten Sternwesen: Formen halten länger, Schild größer, Schuss weiter
	local bonus = CreatureService.bonuses(player)
	local extra = if shape.Id == "Bridge"
		then bonus.BridgeTime or 0
		elseif shape.Id == "Shield" then bonus.ShieldTime or 0
		else 0
	-- Himmelsriss "Gläserne Sternbilder": alles hält nur einen Teil der Zeit
	local level = workspace:FindFirstChild("Level")
	local glass = level and level:GetAttribute("ConstellationTime")
	local timeFactor = if type(glass) == "number" then glass else 1
	local duration = shape.Duration * (1 + extra) * timeFactor
	if versus then
		duration = if shape.Id == "Bridge"
			then versus.BridgeTime
			elseif shape.Id == "Shield" then versus.ShieldTime
			else duration
	end
	payload.Shape = shape.Id
	payload.Duration = duration
	local first, second = instances[1], instances[2]
	if
		shape.Id == "Bridge"
		and first
		and second
		and first:GetAttribute("Rope") == true
		and second:GetAttribute("Rope") == true
	then
		-- zwei Seilsterne: Sternenseil statt Brücke
		local rope = Constellations.ById.Rope
		local ropeDuration = rope.Duration * (1 + (bonus.RopeTime or 0)) * timeFactor
		local data = makeRope(player, first, second, ropeDuration)
		if not data then
			payload.Shape = "Fizzle"
			broadcast(payload)
			return
		end
		payload.Shape = "Rope"
		payload.Duration = ropeDuration
		payload.Data = data
	elseif shape.Id == "Bridge" then
		payload.Data = makeBridge(player, list, positions, duration)
	elseif shape.Id == "Shield" then
		payload.Data = makeShield(player, player.UserId, positions, duration, bonus.ShieldSize or 0)
	elseif shape.Id == "Arrow" then
		payload.Data = shootArrow(
			player.Character,
			player.UserId,
			player,
			positions,
			bonus.ArrowRange or 0,
			math.floor(bonus.ArrowPierce or 0)
		)
	end
	broadcast(payload)
end

-- Wettkampf: ein Bot zeichnet ein Sternbild (nur Sternenschuss und Schild). body = seine
-- Figur, casterId = seine (negative) Kennung. Liefert die Form oder nil.
function ConstellationService.botCast(casterId: number, body: Model, ids: { string }): string?
	local settings = versus
	local list, closed = ConstellationShapes.normalize(ids)
	if not settings or not list then
		return nil
	end
	local positions: { Vector3 } = {}
	for index, id in list do
		local point = StarPoints.resolve(id)
		if not point then
			return nil
		end
		positions[index] = point.Position
	end
	local match = ConstellationShapes.recognize(positions, closed)
	if not match then
		return nil
	end
	local payload: { [string]: any } = { Caster = casterId, Points = ids, Shape = match.Shape.Id }
	if match.Shape.Id == "Arrow" then
		payload.Duration = 0
		payload.Data = shootArrow(body, casterId, nil, positions, 0, 0)
	elseif match.Shape.Id == "Shield" then
		payload.Duration = settings.ShieldTime
		payload.Data = makeShield(body, casterId, positions, settings.ShieldTime, 0)
	else
		return nil
	end
	broadcast(payload)
	return match.Shape.Id
end

-- Wettkampf-Regeln ein- oder ausschalten (ArenaService)
function ConstellationService.setVersus(
	settings: { BridgeTime: number, ShieldTime: number, ArrowCooldown: number }?
)
	versus = settings
end

local function clearFor(player: Player)
	for key, bridge in bridges do
		if bridge.owner == player then
			bridge.part:Destroy()
			bridges[key] = nil
		end
	end
	local shield = shields[player]
	if shield then
		shield.part:Destroy()
		shields[player] = nil
	end
end

---------------------------------------------------------------------------
-- API für andere Services
---------------------------------------------------------------------------

-- Weitere Schutz-Quellen (Schutzdreieck der Freunde, Schild des Drachen)
local shieldChecks: { (position: Vector3) -> boolean } = {}

function ConstellationService.setCageHandler(handler: (player: Player) -> boolean)
	cageHandler = handler
end

function ConstellationService.addShieldCheck(check: (position: Vector3) -> boolean)
	table.insert(shieldChecks, check)
end

-- Liegt die Position in einem Schild?
function ConstellationService.isShielded(position: Vector3): boolean
	for _, shield in shields do
		if shield.part.Parent and (position - shield.center).Magnitude <= shield.radius then
			return true
		end
	end
	for _, check in shieldChecks do
		if check(position) then
			return true
		end
	end
	return false
end

-- Instanzen mit diesem Tag können vom Sternenschuss getroffen werden
function ConstellationService.addArrowTarget(tag: string)
	arrowTargets[tag] = true
end

function ConstellationService.start()
	Net.on(Net.Events.Constellation, onDraw)
	LevelService.RunStarted:Connect(clearFor)
	Players.PlayerRemoving:Connect(function(player)
		clearFor(player)
		cooldowns[player] = nil
	end)
end

return ConstellationService
