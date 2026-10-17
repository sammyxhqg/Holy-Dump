--!strict
-- Nox-Raid auf dem Client (Lobby): Zustand für die Anzeige (Store) und die ganze Inszenierung.
-- Der Server (RaidService) entscheidet, was wann passiert, und schickt es über RaidState:
--   State     kompletter Stand (Beginn, Beitritt mitten im Raid) oder "kein Raid"
--   Stage     Phase, Leben, Ladung der Linse
--   Attack    ein Angriffsmuster mit Einschlag-Zeitpunkt (Server-Zeit)
--   Sparks    Lichtfunken kommen, vergehen, werden aufgenommen
--   Deliver   jemand hat Funken abgegeben          Beam    das Teleskop feuert
--   Struck    jemand wurde getroffen (Funken fliegen auseinander)
--   Line      Nox spricht                          You     eigener Beitrag
--   End / Result   Ausgang und eigene Belohnung
-- Hier entsteht alles Sichtbare im Code: Nox (vorhandene Figur, größer, mit Schattenhülle,
-- glühendem Schwachpunkt und Farbe je Phase), die Sternenlinse, Funken, Strahl und die
-- Angriffe. Jeder Angriff ist vor dem Einschlag am Boden zu sehen – rosa heißt "drüber
-- springen" (Ring, Schattenstrahl), orange heißt "rausgehen" (Meteor, Pfütze). Für die eigene
-- Figur prüft der Client selbst, ob ein Angriff trifft (wie beim Bosskampf), stößt sie weg
-- und meldet den Treffer; der Server prüft nach. Niemand scheitert: getroffen heißt
-- weggestoßen, kurz langsamer, die getragenen Funken fallen.
-- Himmel und Musik wechseln nur für Spieler, die bei der Sternwarte stehen (nicht auf der
-- Weltkarte oder einer Himmelsinsel), und am Ende wird alles restlos abgeräumt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Config = require(Shared.Config.Raid)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local InputController = require(Shared.Client.Controllers.InputController)
local MovementController = require(Shared.Client.Controllers.MovementController)
local Net = require(Shared.Net)
local RaidCore = require(Shared.Gameplay.RaidCore)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Store = require(Shared.Util.Store)

local WorldFx = require(script.Parent.Parent.WorldFx)

-- Zeile, die Nox gerade spricht (die Anzeige rechnet aus At, was schon zu sehen ist)
export type Line = { Speaker: string, Key: string, Expression: string, At: number, Hold: number }

export type Result = {
	Outcome: string, -- "Won" | "Lost"
	Tier: string, -- "None" | "Bronze" | "Silver" | "Gold"
	Delivered: number,
	Hits: number,
	Dodged: number,
	Rewards: { RewardCore.Reward },
	Claimed: boolean, -- auf einem anderen Server schon abgeholt
}

export type State = {
	active: boolean,
	near: boolean, -- die eigene Figur steht bei der Sternwarte: Anzeige zeigen
	stage: string, -- Idle | Intro | Fight | Break | Won | Lost
	phase: number,
	segments: number,
	maxSegments: number,
	left: number,
	total: number,
	charge: number,
	need: number,
	carry: number,
	delivered: number,
	hits: number,
	dodged: number,
	tier: string,
	endsAt: number, -- Server-Zeit
	announce: number, -- zählt hoch, wenn der Phasenname groß gezeigt werden soll
	line: Line?,
	result: Result?,
}

type SparkView = {
	part: Part,
	from: Vector3,
	base: Vector3,
	born: number,
	travel: number,
	arc: number,
	seed: number,
	settled: boolean,
}

type LensView = {
	model: Model,
	glass: Part,
	core: Part,
	glow: BillboardGui,
	orbit: { Part },
	circle: { Part },
	column: Part,
	center: Vector3,
}

type NoxExtras = { aura: Part, weak: Part, weakGlow: BillboardGui, highlight: Highlight }

local GROUP = "Raid"
local ATTACKS = "RaidAttack"
local CARRY_ATTRIBUTE = "SF_RaidSparks"
local NEAR_MARGIN = 40 -- so weit außerhalb der Zone gilt man noch als "bei der Sternwarte"
local MAX_ORBS = 45
local Colors = Config.Colors
local Images = WorldFx.Images

local RaidController = {}

RaidController.Store = Store.new({
	active = false,
	near = false,
	stage = "Idle",
	phase = 1,
	segments = 0,
	maxSegments = 0,
	left = 0,
	total = 0,
	charge = 0,
	need = 1,
	carry = 0,
	delivered = 0,
	hits = 0,
	dodged = 0,
	tier = "None",
	endsAt = 0,
	announce = 0,
} :: any)

local player = Players.LocalPlayer
local active = false
local origin = Vector3.zero
local stage = "Idle"
local phase = 1
local chargeNow, needNow = 0, 1
local updateConnection: RBXScriptConnection? = nil

local nox: Actor.Actor? = nil
local noxExtras: NoxExtras? = nil
local noxTarget = Vector3.zero
local noxSpeed = 1.2
local noxYaw = 0
local poseUntil = 0
local faceUntil = 0
local beamGlow = 0 -- 0..1: das Teleskop lädt gerade

local lens: LensView? = nil
local rain: Part? = nil
local sparkViews: { [number]: SparkView } = {}
local sparkPool: { Part } = {}
local carryOrbs: { Part } = {}
local orbsShown = 0
local carried: { [Player]: number } = {}

local nearApplied = false
local musicApplied: string? = nil
local lastNearCheck = 0
local graceUntil = 0
local slowUntil = 0
local lastDeliverSound = 0

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Eigene Figur relativ zum Anker: Position der Füße, Abstand, Winkel, Höhe über der Wiese
local function footing(): (Vector3?, number, number, number)
	local root = rootPart()
	if not root then
		return nil, 0, 0, 0
	end
	local offset = root.Position - origin
	local angle, flat = RaidCore.angleOf(offset)
	return root.Position - Vector3.new(0, 3, 0), flat, angle, offset.Y - 3
end

local function isLow(): boolean
	return WorldFx.detail() == "Low"
end

local function prop(
	parent: Instance,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function billboard(
	parent: Instance,
	size: number,
	image: string,
	color: Color3,
	transparency: number
): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.ResetOnSpawn = false
	gui.MaxDistance = 320
	local label = Instance.new("ImageLabel")
	label.Name = "Image"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Image = image
	label.ImageColor3 = color
	label.ImageTransparency = transparency
	label.Parent = gui
	gui.Parent = parent
	return gui
end

---------------------------------------------------------------------------
-- Getroffen
---------------------------------------------------------------------------

-- Figur wegstoßen (weg von away, sonst weg von der Inselmitte), kurz ohne Steuerung, langsamer
local function knock(away: Vector3?)
	local root = rootPart()
	if not root then
		return
	end
	local clock = os.clock()
	graceUntil = clock + Config.Hit.Grace
	local direction = root.Position - (away or origin)
	direction = Vector3.new(direction.X, 0, direction.Z)
	if direction.Magnitude < 0.5 then
		direction = root.Position - origin
		direction = Vector3.new(direction.X, 0, direction.Z)
	end
	direction = if direction.Magnitude > 0.5 then direction.Unit else Vector3.zAxis
	MovementController.adopt(direction * Config.Hit.Knock + Vector3.new(0, Config.Hit.KnockUp, 0))
	InputController.block("RaidStun", true)
	task.delay(Config.Hit.Stun, InputController.block, "RaidStun", false)
	slowUntil = clock + Config.Hit.SlowTime
	MovementController.setSpeedScale(Config.Hit.Slow)
	AudioController.play("Impact")
	WorldFx.shake(0.7, 0.4)
	WorldFx.burst(root.Position, Colors.Glow, 18, 22)
	WorldFx.burst(root.Position, Colors.Shadow, 10, 12, Images.fx_puff, 3)
end

-- Ein Angriff trifft die eigene Figur: wegstoßen und dem Server melden
local function struck(attackId: number, away: Vector3?)
	if os.clock() < graceUntil or AppStore:get().phase ~= "Lobby" or not rootPart() then
		return
	end
	knock(away)
	Net.event(Net.Events.RaidAction):FireServer({ Type = "Hit", Attack = attackId })
end

---------------------------------------------------------------------------
-- Lichtfunken
---------------------------------------------------------------------------

local function sparkPart(size: number): Part
	local part = table.remove(sparkPool)
	if not part then
		part = Instance.new("Part")
		part.Name = "LightSpark"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.one
		local gui = billboard(part, size, Images.fx_glow or "", Colors.Light, 0.45)
		gui.Name = "Star"
		local star = Instance.new("ImageLabel")
		star.BackgroundTransparency = 1
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = UDim2.fromScale(0.5, 0.5)
		star.Size = UDim2.fromScale(0.55, 0.55)
		star.Image = Images.fx_star or ""
		star.ImageColor3 = Colors.LightPale
		star.Parent = gui
	end
	local taken = part :: Part
	local gui = taken:FindFirstChild("Star")
	if gui and gui:IsA("BillboardGui") then
		gui.Size = UDim2.fromScale(size, size)
	end
	taken.Parent = WorldFx.folder()
	return taken
end

local function recycleSpark(part: Part)
	if #sparkPool >= 90 then
		part:Destroy()
		return
	end
	part.Parent = nil
	table.insert(sparkPool, part)
end

-- Neuer Funke: regnet vom Himmel herab oder (from) fliegt von einer getroffenen Figur weg
local function addSpark(id: number, position: Vector3, from: Vector3?)
	if sparkViews[id] then
		return
	end
	local part = sparkPart(3.4)
	local start = from or (position + Vector3.new(0, 38, 0))
	part.Position = start
	sparkViews[id] = {
		part = part,
		from = start,
		base = position,
		born = os.clock(),
		travel = if from then 0.45 else 0.75,
		arc = if from then 5 else 0,
		seed = id * 1.7,
		settled = false,
	}
end

-- Funke verschwindet: fliegt zu dem, der ihn aufgenommen hat, sonst verglüht er
local function removeSpark(id: number, taker: Player?)
	local view = sparkViews[id]
	if not view then
		return
	end
	sparkViews[id] = nil
	local character = taker and taker.Character
	local target = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not target then
		recycleSpark(view.part)
		return
	end
	local from = view.part.Position
	local started = os.clock()
	WorldFx.run(GROUP, function(clock)
		local t = math.clamp((clock - started) / 0.22, 0, 1)
		view.part.Position = from:Lerp(target.Position + Vector3.new(0, 2, 0), t * t)
		return t < 1
	end, function()
		recycleSpark(view.part)
	end)
end

local function clearSparks(withBurst: boolean)
	local shown = 0
	for id, view in sparkViews do
		if withBurst and shown < 12 then
			shown += 1
			WorldFx.burst(view.part.Position, Colors.Light, 6, 12)
		end
		recycleSpark(view.part)
		sparkViews[id] = nil
	end
end

-- Funken und getragene Kugeln gehen gesammelt in ein BulkMoveTo (bis zu 70 + 45 Teile pro
-- Bild). Sie sind unsichtbare Träger eines BillboardGui: CFrame.new(Punkt) zeigt dasselbe wie
-- vorher das Setzen von Position.
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function flushMoves()
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end

local function queueFrame(part: BasePart, frame: CFrame)
	local index = #moveParts + 1
	moveParts[index] = part
	moveFrames[index] = frame
end

local function queueMove(part: BasePart, position: Vector3)
	queueFrame(part, CFrame.new(position))
end

local function updateSparks(clock: number)
	local low = isLow()
	for _, view in sparkViews do
		local age = clock - view.born
		if age < view.travel then
			local t = age / view.travel
			queueMove(
				view.part,
				view.from:Lerp(view.base, 1 - (1 - t) ^ 2)
					+ Vector3.new(0, math.sin(t * math.pi) * view.arc, 0)
			)
		elseif not low then
			queueMove(view.part, view.base + Vector3.new(0, math.sin(clock * 2.2 + view.seed) * 0.35, 0))
		elseif not view.settled then
			view.settled = true
			view.part.Position = view.base
		end
	end
	flushMoves()
end

-- Getragene Funken kreisen über den Köpfen (auf "Niedrig" nur über dem eigenen)
local function updateCarried(clock: number)
	local low = isLow()
	local index = 0
	for other, count in carried do
		if count <= 0 or (low and other ~= player) then
			continue
		end
		local character = other.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if not head then
			continue
		end
		for slot = 1, math.min(count, Config.Sparks.Carry) do
			if index >= MAX_ORBS then
				break
			end
			index += 1
			local orb = carryOrbs[index]
			if not orb then
				orb = sparkPart(1.5)
				orb.Parent = nil
				carryOrbs[index] = orb
			end
			if index > orbsShown then
				orb.Parent = WorldFx.folder()
			end
			local angle = clock * 3 + slot * (math.pi * 2 / Config.Sparks.Carry)
			queueMove(
				orb,
				head.Position
					+ Vector3.new(
						math.cos(angle) * 1.5,
						2.1 + math.sin(clock * 4 + slot) * 0.15,
						math.sin(angle) * 1.5
					)
			)
		end
	end
	flushMoves()
	for hidden = index + 1, orbsShown do
		carryOrbs[hidden].Parent = nil
	end
	orbsShown = index
end

local function refreshCarried()
	table.clear(carried)
	for _, other in Players:GetPlayers() do
		local count = other:GetAttribute(CARRY_ATTRIBUTE)
		if type(count) == "number" and count > 0 then
			carried[other] = count
		end
	end
end

---------------------------------------------------------------------------
-- Sternenlinse
---------------------------------------------------------------------------

local function buildLens()
	local base = origin + Config.Lens.Offset
	local model = Instance.new("Model")
	model.Name = "SF_StarLens"
	local enamel = Color3.fromRGB(29, 27, 82)
	local brass = Color3.fromRGB(240, 184, 72)
	local brassDark = Color3.fromRGB(161, 107, 34)

	-- Sockel: dunkle Scheibe mit Messingrand aus einzelnen Stücken
	local plinth =
		prop(model, Enum.PartType.Cylinder, Vector3.new(0.5, 6.4, 6.4), enamel, Enum.Material.Slate)
	plinth.CFrame = CFrame.new(base + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	for index = 1, 12 do
		local rim = prop(model, Enum.PartType.Block, Vector3.new(1.75, 0.62, 0.4), brass, Enum.Material.Metal)
		rim.CFrame = CFrame.new(base + Vector3.new(0, 0.31, 0))
			* CFrame.Angles(0, index / 12 * math.pi * 2, 0)
			* CFrame.new(0, 0, -3.2)
	end
	-- drei schräge Beine tragen den Ring mit der Linse
	local top = base + Vector3.new(0, 4.4, 0)
	for index = 1, 3 do
		local turn = CFrame.Angles(0, index / 3 * math.pi * 2, 0)
		local foot = (CFrame.new(base + Vector3.new(0, 0.5, 0)) * turn * CFrame.new(0, 0, -2.5)).Position
		local head = (CFrame.new(top) * turn * CFrame.new(0, 0, -0.9)).Position
		local leg = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(0.36, 0.36, (head - foot).Magnitude),
			brassDark,
			Enum.Material.Metal
		)
		leg.CFrame = CFrame.lookAt((foot + head) / 2, head)
		local shoe = prop(model, Enum.PartType.Ball, Vector3.one * 0.7, brass, Enum.Material.Metal)
		shoe.Position = foot
	end
	local collar = prop(model, Enum.PartType.Cylinder, Vector3.new(0.5, 2.6, 2.6), brass, Enum.Material.Metal)
	collar.CFrame = CFrame.new(top) * CFrame.Angles(0, 0, math.rad(90))

	-- die Linse: Glaskugel mit leuchtendem Kern, darum ein Kranz aus Messingsplittern
	local center = base + Vector3.new(0, 6.1, 0)
	local glass = prop(model, Enum.PartType.Ball, Vector3.one * 2.8, Colors.Light, Enum.Material.Glass)
	glass.Transparency = 0.35
	glass.Position = center
	local core = prop(model, Enum.PartType.Ball, Vector3.one * 1.1, Colors.LightPale, Enum.Material.Neon)
	core.Position = center
	local glow = billboard(core, 7, Images.fx_glow or "", Colors.Light, 0.5)
	if not isLow() then
		local light = Instance.new("PointLight")
		light.Color = Colors.Light
		light.Range = 22
		light.Brightness = 1.4
		light.Shadows = false
		light.Parent = core
	end
	local orbit: { Part } = {}
	for index = 1, 6 do
		local splinter =
			prop(model, Enum.PartType.Block, Vector3.new(0.3, 0.9, 0.3), brass, Enum.Material.Metal)
		splinter.CFrame = CFrame.new(center)
			* CFrame.Angles(0, index / 6 * math.pi * 2, 0)
			* CFrame.new(0, 0, -2.1)
		orbit[index] = splinter
	end

	-- Kreis am Boden: so nah heran, dann wandern die Funken in die Linse
	local circle: { Part } = {}
	local pieces = if isLow() then 16 else 28
	local radius = Config.Lens.Radius
	for index = 1, pieces do
		local piece = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(2 * math.pi * radius / pieces * 0.62, 0.15, 0.45),
			Colors.Light,
			Enum.Material.Neon
		)
		piece.Transparency = 0.7
		piece.CFrame = CFrame.new(base + Vector3.new(0, 0.12, 0))
			* CFrame.Angles(0, index / pieces * math.pi * 2, 0)
			* CFrame.new(0, 0, -radius)
		circle[index] = piece
	end

	-- Lichtsäule von der Linse hinauf zum Teleskop: wird mit der Ladung kräftiger
	local target = origin + Config.Lens.BeamFrom
	local column = prop(
		model,
		Enum.PartType.Block,
		Vector3.new(0.5, 0.5, (target - center).Magnitude),
		Colors.Light,
		Enum.Material.Neon
	)
	column.CFrame = CFrame.lookAt((center + target) / 2, target)
	column.Transparency = 1

	model.Parent = WorldFx.folder()
	lens = {
		model = model,
		glass = glass,
		core = core,
		glow = glow,
		orbit = orbit,
		circle = circle,
		column = column,
		center = center,
	}
end

local function updateLens(clock: number)
	local view = lens
	if not view then
		return
	end
	local fill = math.clamp(chargeNow / math.max(1, needNow), 0, 1)
	local level = math.max(fill, beamGlow)
	local pulse = 1 + math.sin(clock * (3 + level * 6)) * 0.06
	view.core.Size = Vector3.one * (1.1 + level * 1.1) * pulse
	view.glow.Size = UDim2.fromScale(6 + level * 8, 6 + level * 8)
	view.column.Transparency = 1 - (0.15 + level * 0.6) * (if level > 0 then 1 else 0)
	local thickness = 0.4 + beamGlow * 1.6
	if math.abs(view.column.Size.X - thickness) > 0.05 then
		view.column.Size = Vector3.new(thickness, thickness, view.column.Size.Z)
	end
	if not isLow() then
		for index, part in view.orbit do
			local angle = clock * (0.8 + level * 2.5) + index / #view.orbit * math.pi * 2
			part.CFrame = CFrame.new(view.center)
				* CFrame.Angles(0, angle, 0)
				* CFrame.new(0, math.sin(clock * 2 + index) * 0.25, -2.1)
		end
	end
end

-- Kreis um die Linse leuchtet kräftiger, solange man Funken trägt
local function updateLensCircle()
	local view = lens
	if not view then
		return
	end
	local carrying = (carried[player] or 0) > 0
	local transparency = if carrying then 0.25 else 0.7
	if view.circle[1] and view.circle[1].Transparency ~= transparency then
		for _, piece in view.circle do
			piece.Transparency = transparency
		end
	end
end

local function deliverEffect(userId: number, amount: number)
	local view = lens
	local other = Players:GetPlayerByUserId(userId)
	local character = other and other.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not view or not root then
		return
	end
	local from = root.Position + Vector3.new(0, 3, 0)
	local target = view.center
	for index = 1, math.min(amount, Config.Sparks.Carry) do
		local part = sparkPart(2.2)
		part.Position = from
		local started = os.clock() + (index - 1) * 0.09
		WorldFx.run(GROUP, function(clock)
			local t = math.clamp((clock - started) / 0.5, 0, 1)
			part.Position = from:Lerp(target, t * t) + Vector3.new(0, math.sin(t * math.pi) * 3, 0)
			return t < 1
		end, function()
			recycleSpark(part)
		end)
	end
	task.delay(0.5, function()
		if lens == view then
			WorldFx.burst(target, Colors.Light, 10, 14)
		end
	end)
	local clock = os.clock()
	if other == player then
		AudioController.play("ArenaStarDeliver")
	elseif clock - lastDeliverSound > 0.4 then
		lastDeliverSound = clock
		AudioController.playAt("Sparkle", target, 1.2, 110)
	end
end

---------------------------------------------------------------------------
-- Nox
---------------------------------------------------------------------------

local function noxHome(): Vector3
	return origin + Config.Nox.Offset
end

-- Schwachpunkt (Brosche auf der Brust) in der Welt
local function weakPoint(): Vector3
	local figure = nox
	if not figure then
		return noxHome() + Vector3.new(0, Config.Nox.Weak.Y * Config.Nox.Scale, 0)
	end
	return figure.position + CFrame.Angles(0, figure.yaw, 0) * (Config.Nox.Weak * figure.scale)
end

local function yawTowards(from: Vector3, target: Vector3): number
	return math.atan2(-(target.X - from.X), -(target.Z - from.Z))
end

-- Haltung für eine Weile (danach wieder drohend)
local function noxPose(name: string, time: number)
	local figure = nox
	if figure and not figure.destroyed then
		figure:pose(name)
		poseUntil = os.clock() + math.max(0.2, time)
	end
end

-- Nox schaut dorthin, wo sein Angriff landet
local function noxFace(target: Vector3, time: number)
	noxYaw = yawTowards(noxHome(), target)
	faceUntil = os.clock() + time
end

local function colorNox()
	local extras = noxExtras
	local def = Config.Phases[phase]
	if not extras or not def then
		return
	end
	extras.weak.Color = def.Color
	extras.aura.Color = Colors.Shadow:Lerp(def.Color, 0.3)
	extras.highlight.OutlineColor = def.Color
	extras.highlight.FillColor = def.Color
	local label = extras.weakGlow:FindFirstChild("Image")
	if label and label:IsA("ImageLabel") then
		label.ImageColor3 = def.Color
	end
end

local function spawnNox(rising: boolean)
	if nox or not Actor.exists(Config.Actor) then
		return
	end
	local home = noxHome()
	local start = if rising then home + Vector3.new(0, Config.Nox.RiseFrom, 0) else home
	local figure = Actor.new(Config.Actor, start, 0)
	if not figure then
		return
	end
	figure:setScale(Config.Nox.Scale)
	figure.bobAmount = 0.45
	figure.bobSpeed = 1.3
	figure:setEffect("Shadow", true)
	figure:pose("Menace")
	noxYaw = yawTowards(home, origin + Config.Lens.Offset)
	figure.yaw = noxYaw
	noxTarget = home
	noxSpeed = 1.1

	-- Erweiterungen für den Kampf: Schattenhülle, glühender Schwachpunkt, Farbe je Phase
	local aura = WorldFx.take(Enum.PartType.Ball, Vector3.one * Config.Nox.AuraSize, Colors.Shadow, 0.88)
	local weak = prop(
		WorldFx.folder(),
		Enum.PartType.Ball,
		Vector3.one * Config.Nox.WeakSize,
		Colors.Glow,
		Enum.Material.Neon
	)
	weak.Name = "NoxWeak"
	local weakGlow = billboard(weak, Config.Nox.WeakSize * 4, Images.fx_glow or "", Colors.Glow, 0.35)
	if not isLow() then
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 2
		light.Shadows = false
		light.Parent = weak
	end
	local highlight = Instance.new("Highlight")
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillTransparency = 0.85
	highlight.OutlineTransparency = 0.15
	highlight.Parent = figure.model

	nox = figure
	noxExtras = { aura = aura, weak = weak, weakGlow = weakGlow, highlight = highlight }
	colorNox()
	if rising then
		AudioController.play("NoxRoar")
		WorldFx.shake(0.6, 1.4)
	end
end

local function destroyNox()
	local figure = nox
	if figure then
		figure:destroy()
		nox = nil
	end
	local extras = noxExtras
	if extras then
		WorldFx.give(extras.aura)
		extras.weak:Destroy()
		noxExtras = nil
	end
end

-- Treffer des Teleskops: kurzer Stopp, Schütteln, überraschtes Gesicht, weißes Aufblitzen
local function noxHurt()
	local figure = nox
	local extras = noxExtras
	if not figure or figure.destroyed then
		return
	end
	figure.timeScale = 0
	task.delay(0.15, function()
		if not figure.destroyed then
			figure.timeScale = 1
		end
	end)
	figure:play("Shake", 0.9)
	figure:setExpression("surprised")
	task.delay(1.8, function()
		if nox == figure and not figure.destroyed and (stage == "Fight" or stage == "Break") then
			figure:setExpression(Config.Phases[phase].Expression)
		end
	end)
	if extras then
		local highlight = extras.highlight
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.1
		local started = os.clock()
		WorldFx.run(GROUP, function(clock)
			local t = math.clamp((clock - started) / 0.5, 0, 1)
			highlight.FillTransparency = 0.1 + t * 0.75
			return t < 1
		end, function()
			if noxExtras == extras then
				colorNox()
				highlight.FillTransparency = 0.85
			end
		end)
	end
end

local function updateNox(dt: number, clock: number)
	local figure = nox
	local extras = noxExtras
	if not figure or figure.destroyed or not extras then
		return
	end
	figure.position = figure.position:Lerp(noxTarget, 1 - math.exp(-dt * noxSpeed))
	if faceUntil > 0 and clock > faceUntil then
		faceUntil = 0
		noxYaw = yawTowards(noxHome(), origin + Config.Lens.Offset)
	end
	figure.yaw += RaidCore.wrap(noxYaw - figure.yaw) * (1 - math.exp(-dt * 2.5))
	if poseUntil > 0 and clock > poseUntil then
		poseUntil = 0
		figure:pose("Menace")
	end
	local fill = math.clamp(chargeNow / math.max(1, needNow), 0, 1)
	local pulse = 1 + math.sin(clock * (4 + fill * 8)) * (0.06 + fill * 0.1)
	extras.weak.Position = weakPoint()
	extras.weak.Size = Vector3.one * Config.Nox.WeakSize * pulse
	extras.aura.Position = figure.position + Vector3.new(0, 6 * figure.scale, 0)
	extras.aura.Transparency = 0.88 + math.sin(clock * 1.6) * 0.03
end

---------------------------------------------------------------------------
-- Der Strahl des Teleskops
---------------------------------------------------------------------------

local function beamEffect(at: number)
	if now() > at + 1 then
		return
	end
	local from = origin + Config.Lens.BeamFrom
	if nearApplied then
		AudioController.play("Charge", 1.25)
	end
	local core: Part? = nil
	local halo: Part? = nil
	local firedAt = 0
	local length = 1
	WorldFx.run(GROUP, function(clock)
		local time = now()
		if time < at then
			beamGlow = 1 - math.clamp((at - time) / Config.BeamDelay, 0, 1)
			return true
		end
		if not core then
			firedAt = clock
			local target = weakPoint()
			length = (target - from).Magnitude
			local frame = CFrame.lookAt((from + target) / 2, target)
			local inner =
				WorldFx.take(Enum.PartType.Block, Vector3.new(2.4, 2.4, length), Colors.LightPale, 0)
			inner.CFrame = frame
			core = inner
			local outer = WorldFx.take(Enum.PartType.Block, Vector3.new(6, 6, length), Colors.Light, 0.6)
			outer.CFrame = frame
			halo = outer
			WorldFx.flash(GROUP, target, Color3.new(1, 1, 1), 46, 0.4)
			WorldFx.rays(GROUP, target, Colors.Light, 12, 60, 0.5)
			WorldFx.burst(target, Colors.Light, 70, 60)
			WorldFx.burst(target, Colors.Shadow, 20, 26, Images.fx_puff, 6)
			WorldFx.flash(GROUP, from, Colors.Light, 18, 0.3)
			noxHurt()
			if nearApplied then
				WorldFx.shake(1.1, 0.7)
				AudioController.play("Reflect")
				AudioController.play("BossHurt")
				AudioController.play("Fanfare", 1.2)
			end
		end
		local t = math.clamp((clock - firedAt) / 0.9, 0, 1)
		beamGlow = 1 - t
		local thin = 1 - t * t
		if core then
			core.Size = Vector3.new(math.max(0.05, 2.4 * thin), math.max(0.05, 2.4 * thin), length)
			core.Transparency = t * t
		end
		if halo then
			halo.Size = Vector3.new(math.max(0.05, 6 * thin), math.max(0.05, 6 * thin), length)
			halo.Transparency = 0.6 + t * 0.4
		end
		return t < 1
	end, function()
		beamGlow = 0
		if core then
			WorldFx.give(core)
		end
		if halo then
			WorldFx.give(halo)
		end
	end)
end

---------------------------------------------------------------------------
-- Angriffe
---------------------------------------------------------------------------

local function segmentCount(): number
	local detail = WorldFx.detail()
	return if detail == "High" then 44 elseif detail == "Medium" then 30 else 20
end

-- Schattenring: blinkt erst an der Plateau-Mauer, dann läuft er nach außen
local function ringAttack(id: number, at: number, waves: number)
	local def = Config.Attacks.Ring
	local count = segmentCount()
	local frames: { CFrame } = table.create(count)
	for index = 1, count do
		frames[index] = CFrame.new(origin) * CFrame.Angles(0, index / count * math.pi * 2, 0)
	end
	local function ring(
		radius: number,
		color: Color3,
		height: number,
		depth: number,
		transparency: number
	): { Part }
		local parts: { Part } = table.create(count)
		local length = 2 * math.pi * radius / count * 1.06
		for index = 1, count do
			local part =
				WorldFx.take(Enum.PartType.Block, Vector3.new(length, height, depth), color, transparency)
			part.CFrame = frames[index] * CFrame.new(0, height / 2 + 0.1, -radius)
			parts[index] = part
		end
		return parts
	end
	local function release(parts: { Part }?)
		if parts then
			for _, part in parts do
				WorldFx.give(part)
			end
		end
	end

	local warning: { Part }? = if now() < at then ring(def.From, Colors.Jump, 0.3, 1.4, 0.4) else nil
	local list: { { start: number, parts: { Part }? } } = {}
	for index = 1, waves do
		list[index] = { start = at + (index - 1) * def.Gap, parts = nil }
	end
	if warning then
		if nearApplied then
			AudioController.play("GuardianWarn")
		end
		noxPose("Raise", at - now())
	end
	local slammed = false
	WorldFx.run(ATTACKS, function(clock)
		local time = now()
		if time < at then
			if warning then
				local urgency = 1 - math.clamp((at - time) / def.Warn, 0, 1)
				local alpha = 0.25 + (math.sin(clock * (8 + urgency * 14)) * 0.5 + 0.5) * 0.5
				for _, part in warning do
					part.Transparency = alpha
				end
			end
			return true
		end
		if not slammed then
			slammed = true
			release(warning)
			warning = nil
			if time < at + 0.6 then
				noxPose("Slam", 1.1)
				AudioController.playAt("Slam", origin, nil, 420)
				WorldFx.shake(0.7, 0.5, origin)
			end
		end
		local busy = false
		local position, flat, _, feet = footing()
		for _, wave in list do
			if time < wave.start then
				busy = true
				continue
			end
			local radius = RaidCore.ringRadius(time - wave.start)
			if radius then
				busy = true
				local parts = wave.parts
				if not parts then
					parts = ring(radius, Colors.Glow, 1.5, 0.9, 0.05)
					wave.parts = parts
				end
				local length = 2 * math.pi * radius / count * 1.06
				local fade = (radius - def.From) / (def.To - def.From)
				local size = Vector3.new(length, 1.5, 0.9)
				local offset = CFrame.new(0, 0.85, -radius)
				local transparency = 0.05 + fade * 0.65
				for index, part in parts :: { Part } do
					part.Size = size
					part.Transparency = transparency
					queueFrame(part, frames[index] * offset)
				end
				flushMoves()
				if position and RaidCore.hitsRing(radius, flat, feet) then
					struck(id, origin)
				end
			elseif wave.parts then
				release(wave.parts)
				wave.parts = nil
			end
		end
		return busy
	end, function()
		release(warning)
		for _, wave in list do
			release(wave.parts)
		end
	end)
end

-- Meteore: der Kreis füllt sich, dann schlägt der Schattenbrocken ein
local function meteorAttack(id: number, at: number, spots: { Vector3 })
	local def = Config.Attacks.Meteor
	if now() > at + 0.2 then
		return
	end
	local warn = math.max(0.1, at - now())
	local marks: { { spot: Vector3, rim: Part, fill: Part, rock: Part } } = {}
	local center = Vector3.zero
	for index, spot in spots do
		local rim = WorldFx.disc(spot + Vector3.new(0, 0.2, 0), def.Radius, Colors.Leave, 0.78)
		local fill = WorldFx.disc(spot + Vector3.new(0, 0.3, 0), 0.5, Colors.Leave, 0.45)
		local rock = WorldFx.take(Enum.PartType.Ball, Vector3.one * def.Radius * 0.9, Colors.Shadow, 1)
		marks[index] = { spot = spot, rim = rim, fill = fill, rock = rock }
		center += spot / #spots
	end
	if nearApplied then
		AudioController.play("MeteorWarn")
	end
	noxPose("Raise", warn)
	noxFace(center, warn + 1)
	local started = os.clock()
	local landed = false
	local landedAt = 0
	local high = Vector3.new(0, 120, 0)
	WorldFx.run(ATTACKS, function(clock)
		local time = now()
		if time < at then
			local t = math.clamp((clock - started) / warn, 0, 1)
			local fall = math.clamp((time - (at - 0.45)) / 0.45, 0, 1)
			local blink = 0.4 + (math.sin(clock * (8 + t * 16)) * 0.5 + 0.5) * 0.25
			for _, mark in marks do
				WorldFx.setDiscRadius(mark.fill, math.max(0.5, def.Radius * t))
				mark.fill.Transparency = blink
				if fall > 0 then
					mark.rock.Transparency = 0.05
					mark.rock.Position = mark.spot + high * (1 - fall * fall)
				end
			end
			return true
		end
		if not landed then
			landed = true
			landedAt = clock
			local feet = footing()
			local nearest = math.huge
			local hitSpot: Vector3? = nil
			for index, mark in marks do
				mark.rock.Transparency = 1
				mark.fill.Color = Colors.Glow
				WorldFx.setDiscRadius(mark.fill, def.Radius)
				if index <= 6 or not isLow() then
					WorldFx.burst(mark.spot + Vector3.new(0, 1, 0), Colors.Glow, 14, 30)
					WorldFx.burst(mark.spot + Vector3.new(0, 1, 0), Colors.Shadow, 8, 14, Images.fx_puff, 4)
				end
				if feet then
					nearest = math.min(nearest, (feet - mark.spot).Magnitude)
					if RaidCore.hitsCircle(def.Radius, def.Height, feet - mark.spot) then
						hitSpot = mark.spot
					end
				end
			end
			noxPose("Slam", 1)
			if feet and nearest < 140 then
				AudioController.play("MeteorHit")
				WorldFx.shake(0.9 * math.clamp(1 - nearest / 140, 0.15, 1), 0.45)
			end
			if hitSpot then
				struck(id, hitSpot)
			end
		end
		local t = math.clamp((clock - landedAt) / 0.45, 0, 1)
		for _, mark in marks do
			mark.fill.Transparency = 0.3 + t * 0.7
			mark.rim.Transparency = 0.78 + t * 0.22
		end
		return t < 1
	end, function()
		for _, mark in marks do
			WorldFx.give(mark.rim)
			WorldFx.give(mark.fill)
			WorldFx.give(mark.rock)
		end
	end)
end

-- Schattenstrahl: steht erst blass an seiner Startstelle, dann fegt er um die Sternwarte
local function sweepAttack(id: number, at: number, start: number, arc: number, arms: number)
	local def = Config.Attacks.Sweep
	local duration = RaidCore.sweepTime()
	if now() > at + duration then
		return
	end
	local length = def.Outer - def.Inner
	local middle = (def.Outer + def.Inner) / 2
	local beams: { { shadow: Part, edge: Part, offset: number } } = {}
	for index = 1, arms do
		beams[index] = {
			shadow = WorldFx.take(
				Enum.PartType.Block,
				Vector3.new(def.HalfWidth * 2, 1.7, length),
				Colors.Shadow,
				0.6
			),
			edge = WorldFx.take(
				Enum.PartType.Block,
				Vector3.new(def.HalfWidth * 2 + 0.6, 0.3, length),
				Colors.Jump,
				0.5
			),
			offset = (index - 1) * (math.pi * 2 / arms),
		}
	end
	-- Vorschau: blasse Abbilder zeigen, wohin er gleich läuft
	local ghosts: { Part } = {}
	if now() < at then
		for index = 1, 4 do
			local heading = start + arc * index * 0.06
			local ghost = WorldFx.take(
				Enum.PartType.Block,
				Vector3.new(0.6, 0.25, length),
				Colors.Jump,
				0.55 + index * 0.09
			)
			local forward = RaidCore.polar(heading, 1)
			ghost.CFrame = CFrame.lookAt(
				origin + forward * middle + Vector3.new(0, 0.25, 0),
				origin + forward * def.Outer + Vector3.new(0, 0.25, 0)
			)
			ghosts[index] = ghost
		end
		if nearApplied then
			AudioController.play("Charge", 0.8)
		end
		noxPose("Raise", at - now())
	end
	noxFace(origin + RaidCore.polar(start + arc * 0.5, middle), (at - now()) + duration)
	local live = false
	WorldFx.run(ATTACKS, function(clock)
		local time = now()
		local running = time >= at
		if running and not live then
			live = true
			for _, ghost in ghosts do
				WorldFx.give(ghost)
			end
			table.clear(ghosts)
			noxPose("Swat", 1.4)
			if nearApplied then
				AudioController.play("Wave")
			end
		end
		local heading = RaidCore.sweepHeading(start, arc, time - at)
		local blink = 0.5 + (math.sin(clock * 16) * 0.5 + 0.5) * 0.3
		local position, flat, angle, feet = footing()
		for _, beam in beams do
			local own = heading + beam.offset
			local forward = RaidCore.polar(own, 1)
			local frame = CFrame.lookAt(
				origin + forward * middle + Vector3.new(0, 0.95, 0),
				origin + forward * def.Outer + Vector3.new(0, 0.95, 0)
			)
			beam.shadow.CFrame = frame
			beam.edge.CFrame = frame * CFrame.new(0, 0.95, 0)
			beam.shadow.Transparency = if running then 0.08 else blink + 0.1
			beam.edge.Transparency = if running then 0.15 else blink
			if running and position and RaidCore.hitsSweep(own, angle, flat, feet) then
				-- in Laufrichtung des Strahls wegstoßen: so überholt er einen in der Schonfrist
				local tangent = RaidCore.polar(own + (if arc >= 0 then 1 else -1) * math.pi / 2, 1)
				struck(id, position - tangent * 6)
			end
		end
		return time < at + duration
	end, function()
		for _, ghost in ghosts do
			WorldFx.give(ghost)
		end
		for _, beam in beams do
			WorldFx.give(beam.shadow)
			WorldFx.give(beam.edge)
		end
	end)
end

-- Schattenpfützen: der Kreis füllt sich, dann bleibt die Pfütze eine Weile liegen
local function puddleAttack(id: number, at: number, spots: { Vector3 }, linger: number)
	local def = Config.Attacks.Puddle
	if now() > at + linger then
		return
	end
	local marks: { { spot: Vector3, rim: Part, pool: Part, smoke: Attachment? } } = {}
	for index, spot in spots do
		marks[index] = {
			spot = spot,
			rim = WorldFx.disc(spot + Vector3.new(0, 0.2, 0), def.Radius, Colors.Leave, 0.75),
			pool = WorldFx.disc(spot + Vector3.new(0, 0.32, 0), 0.5, Colors.Leave, 0.45),
			smoke = nil,
		}
	end
	if now() < at then
		if nearApplied then
			AudioController.play("Charge", 0.7)
		end
		noxPose("Raise", at - now())
	end
	local live = false
	WorldFx.run(ATTACKS, function(clock)
		local time = now()
		if time < at then
			local t = 1 - math.clamp((at - time) / def.Warn, 0, 1)
			local blink = 0.4 + (math.sin(clock * (8 + t * 16)) * 0.5 + 0.5) * 0.25
			for _, mark in marks do
				WorldFx.setDiscRadius(mark.pool, math.max(0.5, def.Radius * t))
				mark.pool.Transparency = blink
			end
			return true
		end
		if not live then
			live = true
			noxPose("Slam", 1)
			if nearApplied then
				AudioController.play("DarkZap")
			end
			for _, mark in marks do
				WorldFx.setDiscRadius(mark.pool, def.Radius)
				mark.pool.Color = Colors.Shadow
				mark.rim.Color = Colors.Glow
				-- Schattenblasen steigen aus der Pfütze
				local holder = Instance.new("Attachment")
				holder.WorldPosition = mark.spot + Vector3.new(0, 0.6, 0)
				local emitter = Instance.new("ParticleEmitter")
				emitter.Texture = Images.fx_puff or ""
				emitter.Color = ColorSequence.new(Colors.Glow, Colors.Shadow)
				emitter.LightInfluence = 0
				emitter.Size = NumberSequence.new(1.2, 3.4)
				emitter.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.3),
					NumberSequenceKeypoint.new(0.6, 0.55),
					NumberSequenceKeypoint.new(1, 1),
				})
				emitter.Lifetime = NumberRange.new(0.8, 1.4)
				emitter.Speed = NumberRange.new(2, 5)
				emitter.SpreadAngle = Vector2.new(40, 40)
				emitter.Shape = Enum.ParticleEmitterShape.Disc
				emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
				emitter.EmissionDirection = Enum.NormalId.Top
				emitter.Rate = 9 * WorldFx.amount()
				emitter.Parent = holder
				holder.Parent = workspace.Terrain
				mark.smoke = holder
			end
		end
		local remaining = at + linger - time
		local fade = math.clamp(remaining / 0.8, 0, 1)
		local pulse = math.sin(clock * 5) * 0.5 + 0.5
		local feet = footing()
		for _, mark in marks do
			mark.pool.Transparency = 1 - fade * 0.85
			mark.rim.Transparency = 1 - fade * (0.35 + pulse * 0.25)
			if
				feet
				and remaining > 0.3
				and RaidCore.hitsCircle(def.Radius - 0.6, def.Height, feet - mark.spot)
			then
				struck(id, mark.spot)
			end
		end
		return remaining > 0
	end, function()
		for _, mark in marks do
			WorldFx.give(mark.rim)
			WorldFx.give(mark.pool)
			if mark.smoke then
				mark.smoke:Destroy()
			end
		end
	end)
end

local function startAttack(payload: { [string]: any })
	local id, at, kind = payload.Id, payload.At, payload.Kind
	if type(id) ~= "number" or type(at) ~= "number" then
		return
	end
	if kind == "Ring" then
		ringAttack(id, at, math.clamp(tonumber(payload.Waves) or 1, 1, 4))
	elseif kind == "Meteor" and type(payload.Spots) == "table" then
		meteorAttack(id, at, payload.Spots)
	elseif kind == "Sweep" and type(payload.Start) == "number" and type(payload.Arc) == "number" then
		sweepAttack(id, at, payload.Start, payload.Arc, math.clamp(tonumber(payload.Arms) or 1, 1, 3))
	elseif kind == "Puddle" and type(payload.Spots) == "table" then
		puddleAttack(id, at, payload.Spots, tonumber(payload.Linger) or Config.Attacks.Puddle.Linger)
	end
end

---------------------------------------------------------------------------
-- Nähe, Himmel, Musik
---------------------------------------------------------------------------

local function applyMusic()
	if CutsceneStore:get().active then
		-- eine Cutscene übernimmt die Musik und gibt sie am Ende frei: danach neu setzen
		musicApplied = "?"
		return
	end
	local wanted: string? = nil
	if active and nearApplied and (stage == "Intro" or stage == "Fight" or stage == "Break") then
		local def = Config.Phases[phase]
		wanted = if def then def.Music else nil
	end
	if wanted ~= musicApplied then
		musicApplied = wanted
		AudioController.setMusicOverride(wanted, 1.2)
	end
end

local function applyNear(near: boolean)
	if near == nearApplied then
		return
	end
	nearApplied = near
	RaidController.Store:set({ near = near })
	if near then
		WorldFx.setTint("Raid", Config.Sky :: any, 2)
		WorldFx.setMoon("Raid", Config.Sky.Moon, Config.Sky.MoonSize, 3)
	else
		WorldFx.setTint("Raid", nil, 1.5)
		WorldFx.setMoon("Raid", nil, nil, 1.5)
	end
end

local function checkNear()
	local root = rootPart()
	local near = false
	if active and root and AppStore:get().phase == "Lobby" then
		local offset = root.Position - origin
		local _, flat = RaidCore.angleOf(offset)
		near = flat < Config.Zone.Radius + NEAR_MARGIN
			and math.abs(offset.Y) < Config.Zone.Height + NEAR_MARGIN
	end
	applyNear(near)
	applyMusic()
end

---------------------------------------------------------------------------
-- Aufbau und Abbau
---------------------------------------------------------------------------

local function update(dt: number)
	local clock = os.clock()
	if clock - lastNearCheck > 0.25 then
		lastNearCheck = clock
		checkNear()
		refreshCarried()
		updateLensCircle()
	end
	if slowUntil > 0 and clock > slowUntil then
		slowUntil = 0
		MovementController.setSpeedScale(1)
	end
	updateNox(dt, clock)
	updateLens(clock)
	updateSparks(clock)
	updateCarried(clock)
end

local function stopRain()
	if rain then
		rain:Destroy()
		rain = nil
	end
end

local function teardown()
	if not active then
		return
	end
	active = false
	stage = "Idle"
	WorldFx.clear(ATTACKS)
	WorldFx.clear(GROUP)
	if updateConnection then
		updateConnection:Disconnect()
		updateConnection = nil
	end
	clearSparks(false)
	for _, orb in carryOrbs do
		orb:Destroy()
	end
	table.clear(carryOrbs)
	table.clear(carried)
	orbsShown = 0
	-- auch der Vorrat an Funken-Teilen geht: nach dem Raid bleibt nichts zurück
	for _, part in sparkPool do
		part:Destroy()
	end
	table.clear(sparkPool)
	destroyNox()
	stopRain()
	local view = lens
	if view then
		view.model:Destroy()
		lens = nil
	end
	beamGlow = 0
	applyNear(false)
	applyMusic()
	slowUntil = 0
	MovementController.setSpeedScale(1)
	InputController.block("RaidStun", false)
	RaidController.Store:set({ active = false, near = false, stage = "Idle", line = Store.None })
end

local function applyStage(payload: { [string]: any }, first: boolean)
	local previousPhase, previousStage = phase, stage
	stage = if type(payload.Stage) == "string" then payload.Stage else stage
	phase = math.clamp(tonumber(payload.Phase) or phase, 1, #Config.Phases)
	chargeNow = tonumber(payload.Charge) or chargeNow
	needNow = math.max(1, tonumber(payload.Need) or needNow)
	local store = RaidController.Store
	local changed = first or phase ~= previousPhase
	store:set({
		stage = stage,
		phase = phase,
		segments = tonumber(payload.Segments) or store:get().segments,
		maxSegments = tonumber(payload.MaxSegments) or store:get().maxSegments,
		left = tonumber(payload.Left) or store:get().left,
		total = tonumber(payload.Total) or store:get().total,
		charge = chargeNow,
		need = needNow,
		announce = if changed then store:get().announce + 1 else store:get().announce,
	})
	if changed then
		colorNox()
	end
	if not first and stage == "Break" and previousStage ~= "Break" then
		-- neue Phase: Nox bäumt sich auf
		if nearApplied then
			AudioController.play("Roar")
			WorldFx.shake(0.8, 1.2)
		end
		local figure = nox
		if figure and not figure.destroyed then
			figure:setExpression(Config.Phases[phase].Expression)
			WorldFx.burst(weakPoint(), Colors.Shadow, 30, 30, Images.fx_puff, 6)
		end
	end
	applyMusic()
end

local function applyYou(you: unknown)
	if type(you) ~= "table" then
		return
	end
	local data = you :: { [string]: any }
	RaidController.Store:set({
		delivered = tonumber(data.Delivered) or 0,
		hits = tonumber(data.Hits) or 0,
		dodged = tonumber(data.Dodged) or 0,
		carry = tonumber(data.Carry) or 0,
		tier = if type(data.Tier) == "string" then data.Tier else "None",
	})
end

local function setup(payload: { [string]: any })
	if active then
		teardown()
	end
	if typeof(payload.Origin) ~= "Vector3" then
		return
	end
	active = true
	origin = payload.Origin
	graceUntil = 0
	RaidController.Store:set({
		active = true,
		endsAt = tonumber(payload.EndsAt) or (now() + Config.Duration),
		carry = 0,
		delivered = 0,
		hits = 0,
		dodged = 0,
		tier = "None",
		result = Store.None,
		line = Store.None,
	})
	applyStage(payload, true)
	applyYou(payload.You)
	buildLens()
	-- (kommt jemand erst nach dem Ende dazu, ist Nox schon fort)
	if stage == "Intro" or stage == "Fight" or stage == "Break" then
		spawnNox(stage == "Intro")
	end
	if type(payload.Sparks) == "table" then
		for _, spark in payload.Sparks do
			if
				type(spark) == "table"
				and type(spark.Id) == "number"
				and typeof(spark.Position) == "Vector3"
			then
				addSpark(spark.Id, spark.Position, nil)
			end
		end
	end
	if type(payload.Attacks) == "table" then
		for _, attack in payload.Attacks do
			if type(attack) == "table" then
				startAttack(attack)
			end
		end
	end
	lastNearCheck = 0
	updateConnection = RunService.RenderStepped:Connect(update)
end

-- Sieg: Licht bricht aus Nox heraus, er verschwindet, Sterne regnen
local function playVictory()
	WorldFx.clear(ATTACKS)
	clearSparks(true)
	if nearApplied then
		AudioController.play("Defeat")
		WorldFx.shake(1.2, 1.5)
	end
	local figure = nox
	if figure and not figure.destroyed then
		figure:setExpression("surprised")
		figure:setEffect("Shadow", false)
		figure:play("Shake", 1.7)
		for wave = 0, 3 do
			task.delay(wave * 0.35, function()
				if nox == figure and not figure.destroyed then
					local center = weakPoint()
					WorldFx.rays(GROUP, center, Colors.Light, 12, 70, 0.5)
					WorldFx.burst(center, Colors.Light, 50, 70)
				end
			end)
		end
		task.delay(1.6, function()
			if nox ~= figure or figure.destroyed then
				return
			end
			local center = weakPoint()
			WorldFx.flash(GROUP, center, Color3.new(1, 1, 1), 130, 0.9)
			WorldFx.burst(center, Color3.new(1, 1, 1), 110, 110)
			if nearApplied then
				AudioController.play("Fanfare")
			end
			destroyNox()
		end)
	end
	-- Sternenregen über der Sternwarte
	stopRain()
	local part = Instance.new("Part")
	part.Name = "SF_RaidStarRain"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(150, 1, 150)
	part.Position = origin + Vector3.new(0, 70, 20)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Images.fx_star or ""
	emitter.Color = ColorSequence.new(Colors.Light, Color3.new(1, 1, 1))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(1.5, 0.4)
	emitter.Lifetime = NumberRange.new(3, 4.5)
	emitter.Speed = NumberRange.new(18, 30)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Rate = 70 * WorldFx.amount()
	emitter.Parent = part
	part.Parent = workspace
	rain = part
end

-- Zeit um: Nox lacht und sinkt zurück in die Tiefe
local function playRetreat()
	WorldFx.clear(ATTACKS)
	clearSparks(false)
	local figure = nox
	if figure and not figure.destroyed then
		figure:setExpression("smug")
		figure:pose("Laugh")
		poseUntil = 0
		task.delay(2.6, function()
			if nox == figure then
				noxSpeed = 0.5
				noxTarget = noxHome() + Vector3.new(0, Config.Nox.RiseFrom, 0)
			end
		end)
	end
	if nearApplied then
		AudioController.play("NoxRoar", 1.15)
	end
end

local function onLine(payload: { [string]: any })
	if type(payload.Key) ~= "string" then
		return
	end
	local expression = if type(payload.Expression) == "string" then payload.Expression else "angry"
	local hold = tonumber(payload.Hold) or 3.5
	RaidController.Store:set({
		line = {
			Speaker = "Nox",
			Key = payload.Key,
			Expression = expression,
			At = tonumber(payload.At) or now(),
			Hold = hold,
		},
	})
	local figure = nox
	if figure and not figure.destroyed and stage ~= "Won" and stage ~= "Lost" then
		figure:setExpression(expression)
		noxPose(if expression == "smug" then "Laugh" else "Menace", hold)
	end
end

local function onStruck(payload: { [string]: any })
	local position = payload.Position
	if typeof(position) ~= "Vector3" then
		return
	end
	local own = payload.UserId == player.UserId
	if own and payload.Forced == true then
		-- der Server hat den Treffer nachgeholt
		knock(nil)
	elseif not own and nearApplied and not isLow() then
		WorldFx.burst(position, Colors.Glow, 10, 18)
	end
	if type(payload.Sparks) == "table" then
		for _, spark in payload.Sparks do
			if
				type(spark) == "table"
				and type(spark.Id) == "number"
				and typeof(spark.Position) == "Vector3"
			then
				addSpark(spark.Id, spark.Position, position)
			end
		end
	end
end

local function onSparks(payload: { [string]: any })
	if type(payload.Add) == "table" then
		for _, spark in payload.Add do
			if
				type(spark) == "table"
				and type(spark.Id) == "number"
				and typeof(spark.Position) == "Vector3"
			then
				addSpark(spark.Id, spark.Position, nil)
			end
		end
	end
	if type(payload.Remove) == "table" then
		for _, id in payload.Remove do
			if type(id) == "number" then
				removeSpark(id, nil)
			end
		end
	end
	if type(payload.Taken) == "table" then
		local mine = 0
		for _, entry in payload.Taken do
			if type(entry) == "table" and type(entry.Id) == "number" then
				local taker = Players:GetPlayerByUserId(tonumber(entry.UserId) or 0)
				removeSpark(entry.Id, taker)
				if taker == player then
					mine += 1
				end
			end
		end
		if mine > 0 then
			local count = (player:GetAttribute(CARRY_ATTRIBUTE) :: number?) or mine
			AudioController.play("ArenaStarPick", 0.9 + math.clamp(count, 1, 3) * 0.12)
		end
	end
end

local function onMessage(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local message = payload :: { [string]: any }
	local kind = message.Type
	if kind == "State" then
		if message.Active == true then
			setup(message)
		else
			teardown()
		end
		return
	elseif kind == "Result" then
		RaidController.Store:set({
			result = {
				Outcome = if message.Outcome == "Won" then "Won" else "Lost",
				Tier = if type(message.Tier) == "string" then message.Tier else "None",
				Delivered = tonumber(message.Delivered) or 0,
				Hits = tonumber(message.Hits) or 0,
				Dodged = tonumber(message.Dodged) or 0,
				Rewards = if type(message.Rewards) == "table" then message.Rewards else {},
				Claimed = message.Claimed == true,
			},
		})
		return
	end
	if not active then
		return
	end
	if kind == "Stage" then
		applyStage(message, false)
	elseif kind == "Attack" then
		startAttack(message)
	elseif kind == "Sparks" then
		onSparks(message)
	elseif kind == "Deliver" then
		chargeNow = tonumber(message.Charge) or chargeNow
		needNow = math.max(1, tonumber(message.Need) or needNow)
		RaidController.Store:set({ charge = chargeNow, need = needNow })
		deliverEffect(tonumber(message.UserId) or 0, tonumber(message.Amount) or 1)
	elseif kind == "Beam" then
		if type(message.At) == "number" then
			beamEffect(message.At)
		end
	elseif kind == "Struck" then
		onStruck(message)
	elseif kind == "You" then
		applyYou(message)
	elseif kind == "Line" then
		onLine(message)
	elseif kind == "End" then
		stage = if message.Outcome == "Won" then "Won" else "Lost"
		RaidController.Store:set({ stage = stage, left = tonumber(message.Left) or 0, carry = 0 })
		applyMusic()
		if stage == "Won" then
			RaidController.Store:set({ segments = 0, left = 0 })
			playVictory()
		else
			playRetreat()
		end
	end
end

-- Ergebnis-Karte schließen
function RaidController.dismissResult()
	RaidController.Store:set({ result = Store.None })
end

function RaidController.start()
	Net.event(Net.Events.RaidState).OnClientEvent:Connect(onMessage)
	Net.event(Net.Events.RaidAction):FireServer({ Type = "Sync" })
end

return RaidController
