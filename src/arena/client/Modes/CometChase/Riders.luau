--!strict
-- Kometenjagd (Client): die Kometen unter allen Reitern und ihre Schweife.
--   * jeder Teilnehmer (Spieler und Bot) sitzt rittlings auf einem Kometen (Ar2Comet aus den
--     Vorlagen der Map, sonst ein Platzhalter) – die Haltung kommt vom AnimationController
--     (setRide: in die Kurve legen, beim Steigen die Nase heben)
--   * der Schweif zeigt, was einer trägt: eine Leuchtspur (Trail), die mit dem Staub länger,
--     breiter und heller wird, dazu leuchtende Kugeln entlang des geflogenen Wegs
--   * Bots: ihre Lage kommt schnell und unzuverlässig vom Server (ArenaFast "Bots"); hier wird
--     sie vorausgerechnet und weich nachgeführt – die Figur auf dem Client folgt dem
--   * Wiederholung (Replay.luau): Lage, Last und Tempo jedes Reiters werden aufgenommen; beim
--     Abspielen fahren Komet und Figur die aufgenommenen Werte (auch ohne Figur: dann nur
--     der Komet), danach steht jeder wieder, wo er am Ende war
-- Alles Bewegte geht gebündelt über workspace:BulkMoveTo; die Grafikstufe begrenzt die Kugeln.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AnimationController = require(Shared.Client.Controllers.AnimationController)
local CometCore = require(Shared.Gameplay.CometCore)
local Theme = require(Shared.Theme)

local Session = require(script.Parent.Session)
local World = require(script.Parent.World)

local Tuning = CometCore.Tuning

-- Sitz: Mitte des Kometen unter der Körpermitte der Figur (Sattel bei (0, 2.3, 0.25) über der
-- Kometenmitte, Hüfte etwa 1.2 unter der Wurzel); Schweif setzt am Ende der Flamme an
local SEAT = CFrame.new(0, -3.5, -0.25)
local TAIL_ANCHOR = Vector3.new(0, 0, 4.6)
local HISTORY = 56
local RESOLVE_EVERY = 0.5

-- Farben der Reiter nach Startplatz (der eigene ist immer Gold)
local PALETTE = {
	Theme.Colors.Cyan,
	Theme.Colors.Pink,
	Theme.Colors.Mint,
	Theme.Colors.Violet,
	Theme.Colors.Coral,
	Theme.Colors.StarPale,
	Color3.fromRGB(150, 200, 255),
	Color3.fromRGB(255, 176, 120),
}

type Rider = {
	Id: number,
	Bot: boolean,
	Comet: Model,
	Parts: { BasePart },
	Offsets: { CFrame },
	Glow: { BasePart },
	Trail: Trail,
	Sparkle: ParticleEmitter?,
	Orbs: { Part },
	Color: Color3,
	Character: Model?,
	Root: BasePart?,
	ResolvedAt: number,
	Pose: AnimationController.Ride,
	Attached: boolean, -- Bot-Figur beim AnimationController angemeldet
	History: { Vector3 },
	Head: number, -- zuletzt geschriebener Platz im Ring
	Count: number,
	Carry: number, -- geglättet (für Länge und Glanz)
	Render: CFrame?, -- Bots: weich nachgeführte Lage
	Heading: number,
	Frame: CFrame?, -- zuletzt gezeigte Lage der Figur (für die Aufnahme)
	Speed: number, -- geglättetes Tempo (Studs/s)
	Spot: Highlight?, -- Wiederholung: Umriss des gezeigten Reiters
}

local Riders = {}

local session: Session.Session? = nil
local riders: { [number]: Rider } = {}
local folder: Folder? = nil
local visible = false
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}
-- Wiederholung: aufgenommene Werte je Reiter (von Replay.luau gesetzt) und Endstand der Figuren
local replayOn = false
local replayFrames: { [number]: CFrame } = {}
local replayCarry: { [number]: number } = {}
local replaySpeed: { [number]: number } = {}
local savedRoots: { [BasePart]: CFrame } = {}
local spotId: number? = nil

local function placeholderComet(): Model
	local model = Instance.new("Model")
	local core = Instance.new("Part")
	core.Name = "CometCore"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(4.6, 4.6, 4.6)
	core.Material = Enum.Material.Glacier
	core.Color = Color3.fromRGB(190, 220, 255)
	core.Parent = model
	local glow = Instance.new("Part")
	glow.Name = "Ar2CometGlow"
	glow.Shape = Enum.PartType.Ball
	glow.Size = Vector3.new(4, 4, 4)
	glow.Material = Enum.Material.Neon
	glow.Transparency = 0.35
	glow.CFrame = CFrame.new(0, 0, 2.6)
	glow.Parent = model
	model.PrimaryPart = core
	return model
end

local function biggestPart(model: Model): BasePart?
	local best, size = nil, 0
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local volume = part.Size.X * part.Size.Y * part.Size.Z
			if volume > size then
				best, size = part, volume
			end
		end
	end
	return best
end

local function newRider(id: number, bot: boolean, color: Color3): Rider
	local template = World.template("Ar2Comet")
	local comet = if template then template:Clone() else placeholderComet()
	comet.Name = "Comet" .. id
	local pivot = comet:GetPivot()
	local parts, offsets, glow = {}, {}, {}
	for _, part in comet:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Transparency = (part:GetAttribute("ShownTransparency") :: number?) or part.Transparency
			table.insert(parts, part)
			table.insert(offsets, pivot:ToObjectSpace(part.CFrame))
			if part.Name == "Ar2CometGlow" or part.Name == "Ar2CometFlare" then
				part.Color = part.Color:Lerp(color, 0.55)
				table.insert(glow, part)
			end
		end
	end
	local anchorPart = comet.PrimaryPart or biggestPart(comet) or parts[1]
	local a0 = Instance.new("Attachment")
	local a1 = Instance.new("Attachment")
	a0.Name, a1.Name = "TailA", "TailB"
	a0.Parent, a1.Parent = anchorPart, anchorPart
	local anchorAt = anchorPart.CFrame:PointToObjectSpace(pivot:PointToWorldSpace(TAIL_ANCHOR))
	a0.Position = anchorAt + Vector3.new(0, 1.2, 0)
	a1.Position = anchorAt - Vector3.new(0, 1.2, 0)
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.MinLength = 0.3
	trail.Lifetime = 0.15
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
		ColorSequenceKeypoint.new(0.35, color),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 110, 255)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	trail.Parent = anchorPart
	local sparkleEmitter: ParticleEmitter? = nil
	local session_ = session
	if session_ and session_.ctx.quality() ~= "Low" then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxassetid://99641343140020"
		emitter.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4))
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Size =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
		emitter.Transparency = NumberSequence.new(0.2, 1)
		emitter.Lifetime = NumberRange.new(0.4, 0.9)
		emitter.Speed = NumberRange.new(0.5, 2)
		emitter.SpreadAngle = Vector2.new(60, 60)
		emitter.Rate = 0
		emitter.Parent = a0
		sparkleEmitter = emitter
	end
	comet.Parent = folder
	local history = table.create(HISTORY, Vector3.zero)
	return {
		Id = id,
		Bot = bot,
		Comet = comet,
		Parts = parts,
		Offsets = offsets,
		Glow = glow,
		Trail = trail,
		Sparkle = sparkleEmitter,
		Orbs = {},
		Color = color,
		Character = nil,
		Root = nil,
		ResolvedAt = -math.huge,
		Pose = { bank = 0, climb = 0, bump = 0 },
		Attached = false,
		History = history,
		Head = 0,
		Count = 0,
		Carry = 0,
		Render = nil,
		Heading = 0,
		Frame = nil,
		Speed = 0,
		Spot = nil,
	}
end

local function orb(color: Color3): Part
	local part = Instance.new("Part")
	part.Name = "TailOrb"
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function findCharacter(rider: Rider): (Model?, BasePart?)
	if rider.Bot then
		local bots = workspace:FindFirstChild("ArenaBots")
		if bots then
			for _, model in bots:GetChildren() do
				if model:IsA("Model") and model:GetAttribute("BotId") == rider.Id then
					return model, model:FindFirstChild("HumanoidRootPart") :: BasePart?
				end
			end
		end
		return nil, nil
	end
	local player = Players:GetPlayerByUserId(rider.Id)
	local character = player and player.Character
	return character, character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function release(rider: Rider)
	local character = rider.Character
	if character then
		AnimationController.setRide(character, nil)
		if rider.Attached then
			AnimationController.detach(character)
			rider.Attached = false
		end
	end
end

local function remove(rider: Rider)
	release(rider)
	rider.Comet:Destroy()
	for _, part in rider.Orbs do
		part:Destroy()
	end
	riders[rider.Id] = nil
end

function Riders.start(current: Session.Session)
	session = current
	local created = Instance.new("Folder")
	created.Name = "SF_CometRiders"
	created.Parent = workspace
	folder = created
	current.ctx.cleanup(created)
	visible = false
end

function Riders.stop()
	for _, rider in riders do
		release(rider)
	end
	table.clear(riders)
	session = nil
	folder = nil
	visible = false
	replayOn = false
	spotId = nil
	table.clear(replayFrames)
	table.clear(replayCarry)
	table.clear(replaySpeed)
	table.clear(savedRoots)
end

-- Kometen zeigen (Countdown/Runde) oder alle abnehmen (Siegerehrung)
function Riders.setVisible(value: boolean)
	visible = value
	if not value then
		for _, rider in riders do
			remove(rider)
		end
	end
end

function Riders.isVisible(): boolean
	return visible
end

-- weg entlang des geflogenen Weges: Punkt in distance Studs hinter dem Kopf
local function along(rider: Rider, head: Vector3, distance: number): Vector3
	local remaining = distance
	local previous = head
	local count = rider.Count
	for step = 0, count - 1 do
		local index = (rider.Head - step - 1) % HISTORY + 1
		local point = rider.History[index]
		local segment = (point - previous).Magnitude
		if segment >= remaining and segment > 0 then
			return previous:Lerp(point, remaining / segment)
		end
		remaining -= segment
		previous = point
	end
	return previous
end

-- Lage, an der ein Reiter gerade ist (für Effekte; in der Wiederholung die aufgenommene)
function Riders.positionOf(id: number): Vector3?
	if replayOn then
		local frame = replayFrames[id]
		return frame and frame.Position
	end
	local rider = riders[id]
	if rider and rider.Root and rider.Root.Parent then
		return rider.Root.Position
	end
	local current = session
	local snap = current and current.bots[id]
	return snap and snap.Position
end

-- Umriss um den Kometen, um den es im Moment geht
local function setSpot(id: number?)
	for riderId, rider in riders do
		local wanted = id ~= nil and riderId == id
		local spot = rider.Spot
		if wanted and not spot then
			local created = Instance.new("Highlight")
			created.Name = "ReplaySpot"
			created.FillColor = Theme.Colors.Star
			created.FillTransparency = 0.88
			created.OutlineColor = Theme.Colors.StarPale
			created.OutlineTransparency = 0.15
			created.DepthMode = Enum.HighlightDepthMode.Occluded
			created.Parent = rider.Comet
			rider.Spot = created
		elseif not wanted and spot then
			spot:Destroy()
			rider.Spot = nil
		end
	end
end

function Riders.update(dt: number, ownFrame: CFrame?)
	local current = session
	if not current or not folder or not visible then
		return
	end
	local state = current.ctx.state()
	local now = current.ctx.now()
	local clock = os.clock()
	local playing = state.phase == "Playing" or state.phase == "Ending"
	local low = current.ctx.quality() == "Low"
	local maxOrbs = if low then 5 else 10

	-- wer reitet: alle Teilnehmer, die nicht gegangen sind
	for id, member in state.members do
		if not member.Left and not riders[id] then
			local color = if id == current.ctx.You
				then Theme.Colors.Star
				else PALETTE[(member.Slot - 1) % #PALETTE + 1]
			riders[id] = newRider(id, member.Bot, color)
			if replayOn then
				setSpot(spotId)
			end
		end
	end
	for id, rider in riders do
		local member = state.members[id]
		if not member or member.Left then
			remove(rider)
		end
	end

	for id, rider in riders do
		-- Figur finden (kann nachkommen: Laden, Wiedereinstieg)
		if (not rider.Root or not rider.Root.Parent) and clock - rider.ResolvedAt > RESOLVE_EVERY then
			rider.ResolvedAt = clock
			release(rider)
			rider.Character, rider.Root = findCharacter(rider)
			local character = rider.Character
			if character then
				if rider.Bot then
					AnimationController.attach(character, AnimationController.idleState, false)
					rider.Attached = true
				end
				AnimationController.setRide(character, rider.Pose)
			end
		end
		local root = rider.Root
		if root and not root.Parent then
			root = nil
		end
		local recorded = if replayOn then replayFrames[id] else nil
		-- (ohne Figur kein Komet – außer in der Wiederholung: da reicht die Aufnahme)
		if (replayOn and not recorded) or (not replayOn and not root) then
			rider.Comet.Parent = nil
			continue
		end
		if rider.Comet.Parent ~= folder then
			rider.Comet.Parent = folder
		end

		-- Lage der Figur
		local frame: CFrame
		if recorded then
			-- Wiederholung: die Figur sitzt, wo sie damals war
			frame = recorded
			if root then
				if not savedRoots[root] then
					savedRoots[root] = root.CFrame
				end
				root.CFrame = frame
			end
		elseif not root then
			continue
		elseif id == current.ctx.You and ownFrame then
			frame = ownFrame
		elseif rider.Bot and playing and current.bots[id] then
			local snap = current.bots[id]
			local ahead = math.clamp(now - snap.At, 0, 0.25)
			local target = snap.Position + CometCore.forward(snap.Heading) * snap.Speed * ahead
			local render = rider.Render
			local alpha = 1 - math.exp(-14 * dt)
			local position = if render and (render.Position - target).Magnitude < 40
				then render.Position:Lerp(target, alpha)
				else target
			rider.Heading += CometCore.angleTo(rider.Heading, snap.Heading) * alpha
			frame = CFrame.new(position)
				* CFrame.Angles(0, rider.Heading, 0)
				* CFrame.Angles(0, 0, -snap.Steer * 0.45)
			rider.Render = frame
			-- (die Figur auf dem Client folgt; der Server setzt sie nur grob)
			root.CFrame = frame
		else
			frame = root.CFrame
		end
		-- Tempo (für die Aufnahme und die Länge der Leuchtspur)
		local before = rider.Frame
		if recorded then
			rider.Speed = replaySpeed[id] or rider.Speed
		elseif before and dt > 0 then
			local moved = (frame.Position - before.Position).Magnitude / math.max(dt, 1 / 240)
			if moved < 400 then
				rider.Speed += (moved - rider.Speed) * (1 - math.exp(-6 * dt))
			end
		end
		rider.Frame = frame

		-- Reithaltung aus der Lage
		local pose = rider.Pose
		local bankTarget = math.clamp(-frame.RightVector.Y / 0.43, -1, 1)
		local climbTarget = math.clamp(frame.LookVector.Y / 0.3, -1, 1)
		local alpha = 1 - math.exp(-8 * dt)
		pose.bank += (bankTarget - pose.bank) * alpha
		pose.climb += (climbTarget - pose.climb) * alpha
		pose.bump = math.max(0, pose.bump - dt * 2.5)

		-- Komet unter der Figur (wackelt leicht im Fahrtwind)
		local buzz = math.sin(clock * 21 + id) * 0.015
		local cometFrame = frame * SEAT * CFrame.Angles(buzz, 0, math.sin(clock * 1.7 + id) * 0.03)
		for index, part in rider.Parts do
			table.insert(moveParts, part)
			table.insert(moveFrames, cometFrame * rider.Offsets[index])
		end

		-- Weg merken (für die Kugeln des Schweifs)
		local head = cometFrame.Position
		local last = if rider.Count > 0 then rider.History[rider.Head] else nil
		if not last or (head - last).Magnitude > 1.2 then
			if last and (head - last).Magnitude > 40 then
				rider.Count = 0 -- Sprung (Wiedereinstieg): neu beginnen
			end
			rider.Head = rider.Head % HISTORY + 1
			rider.History[rider.Head] = head
			rider.Count = math.min(HISTORY, rider.Count + 1)
		end

		-- Schweif: Länge, Breite und Glanz aus der Last
		local carry: number
		if recorded then
			-- (aufgenommen ist schon der geglättete Wert)
			carry = replayCarry[id] or 0
			rider.Carry = carry
		else
			carry = if id == current.ctx.You then Session.ownCarry(current) else (current.carry[id] or 0)
			rider.Carry += (carry - rider.Carry) * (1 - math.exp(-5 * dt))
		end
		local length = CometCore.tailLength(rider.Carry)
		local fill = math.clamp(rider.Carry / Tuning.Cap, 0, 1)
		-- (die Leuchtspur ist so lang wie der Schweif: Lebenszeit = Länge / Tempo; mit Schub
		-- sprühen mehr Funken)
		local boost = math.clamp((rider.Speed - Tuning.Fast) / 40, 0, 1)
		rider.Trail.Lifetime = math.clamp(length / math.max(rider.Speed, 40), 0.1, 0.75)
		local attachment0, attachment1 = rider.Trail.Attachment0, rider.Trail.Attachment1
		if attachment0 and attachment1 then
			local width = 1 + fill * 2.6
			local middle = (attachment0.Position + attachment1.Position) / 2
			local wanted = middle + Vector3.new(0, width, 0)
			if (attachment0.Position - wanted).Magnitude > 0.05 then
				attachment0.Position = wanted
				attachment1.Position = middle - Vector3.new(0, width, 0)
			end
		end
		local emitter = rider.Sparkle
		if emitter then
			emitter.Rate = (if carry > 0 then 4 + fill * 30 else 0) + boost * 24
		end
		local wantedOrbs = if carry > 0 then math.min(maxOrbs, 1 + math.floor(rider.Carry / 6)) else 0
		while #rider.Orbs < wantedOrbs do
			table.insert(rider.Orbs, orb(rider.Color:Lerp(Theme.Colors.StarPale, 0.4)))
		end
		while #rider.Orbs > wantedOrbs do
			(table.remove(rider.Orbs) :: Part):Destroy()
		end
		local orbs = #rider.Orbs
		for index, part in rider.Orbs do
			local t = index / (orbs + 1)
			local size = (1.9 - 1.3 * t) * (0.7 + fill * 0.6)
			if math.abs(part.Size.X - size) > 0.05 then
				part.Size = Vector3.one * size
			end
			local wobble = Vector3.new(math.sin(clock * 5 + index), math.cos(clock * 4 + index * 1.3), 0)
				* 0.5
			table.insert(moveParts, part)
			table.insert(moveFrames, CFrame.new(along(rider, head, 4 + (length - 4) * t) + wobble))
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end

-- Treffer an einem Reiter: wirft die Figur kurz zurück
function Riders.bump(id: number)
	local rider = riders[id]
	if rider then
		rider.Pose.bump = 1
	end
end

-- Kugeln des Schweifs (für die Spirale ins Schwarze Loch)
function Riders.orbs(id: number): { Part }
	local rider = riders[id]
	return if rider then rider.Orbs else {}
end

-- Punkt auf dem Schweif: distance Studs hinter dem Kometen (für den Schweif-Raub)
function Riders.tailPoint(id: number, distance: number): Vector3?
	local rider = riders[id]
	local frame = rider and rider.Frame
	if not rider or not frame then
		return Riders.positionOf(id)
	end
	return along(rider, (frame * SEAT).Position, distance)
end

---------------------------------------------------------------------------
-- Wiederholung
---------------------------------------------------------------------------

-- Aufnahme: was ein Reiter gerade zeigt (Lage nil = kein Komet), Last und Tempo gerundet
function Riders.sample(id: number): (CFrame?, number, number)
	local rider = riders[id]
	if not rider or not visible or not rider.Frame or rider.Comet.Parent == nil then
		return nil, 0, 0
	end
	return rider.Frame, math.floor(rider.Carry * 10 + 0.5) / 10, math.floor(rider.Speed + 0.5)
end

-- Abspielen: aufgenommene Werte (jedes Bild, interpoliert)
function Riders.applyFrame(id: number, frame: any)
	replayFrames[id] = if typeof(frame) == "CFrame" then frame else nil
end

function Riders.applyCarry(id: number, carry: any)
	replayCarry[id] = if type(carry) == "number" then carry else 0
end

function Riders.applySpeed(id: number, speed: any)
	replaySpeed[id] = if type(speed) == "number" then speed else 0
end

local function freshTrails()
	-- (sonst zieht die Leuchtspur einen Strich vom Ende quer zum Anfang der Aufnahme)
	for _, rider in riders do
		rider.Trail:Clear()
		rider.Count = 0
		rider.Render = nil
		rider.Frame = nil
	end
end

-- Wiederholung an/aus (focus = Reiter mit Umriss). Aus: jede Figur zurück an ihren Platz vom
-- Ende, die Leuchtspuren frisch
function Riders.replay(on: boolean, focus: number?)
	if on == replayOn then
		return
	end
	replayOn = on
	if on then
		spotId = focus
		table.clear(savedRoots)
	else
		spotId = nil
		for root, frame in savedRoots do
			if root.Parent then
				root.CFrame = frame
			end
		end
		table.clear(savedRoots)
		table.clear(replayFrames)
		table.clear(replayCarry)
		table.clear(replaySpeed)
	end
	freshTrails()
	setSpot(spotId)
end

return Riders
