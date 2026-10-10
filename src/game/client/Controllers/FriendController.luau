--!strict
-- Sternbilder mit Freunden auf dem Client:
--   * Eingabe: Verbinden-Taste halten -> Wunsch an den Server (er bildet die Formen)
--   * Anzeige aller aktiven Formen aus workspace.SF_Formations:
--       Leuchtseil     schimmerndes Seil zwischen zwei Spielern, hängt durch, wenn locker
--       Schutzdreieck  leuchtende Linien und flirrende Lichtwände zwischen drei Spielern
--       Drache         Sternbild-Drache aus Sternpunkten und Linien in den Farben der
--                      vier Spieler (FriendDragon)
--   * Schwung am Leuchtseil für die eigene Figur: hängt das Seil straff und die Figur
--     ist in der Luft, pendelt sie um ihren Partner (Springen = loslassen mit Schwung)
--   * Steuerung des Drachen: jeder schickt seine Eingabe, der Server fliegt
-- Was gerade gilt, steht im Store (für HUD und Pip).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local Coop = require(Shared.Config.Coop)
local InputController = require(Shared.Client.Controllers.InputController)
local Movement = require(Shared.Config.Movement)
local MovementController = require(Shared.Client.Controllers.MovementController)
local Net = require(Shared.Net)
local Party = require(Shared.Config.Party)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)

local CameraController = require(script.Parent.CameraController)
local FriendDragon = require(script.Parent.Parent.FriendDragon)
local LevelController = require(script.Parent.LevelController)

export type FriendState = {
	linking: boolean, -- die eigene Verbinden-Taste ist gehalten
	shape: string?, -- Form, in der die eigene Figur gerade steckt
	role: string?, -- Rolle im Drachen ("Steer" | "Wings" | "Fire" | "Shield")
	started: number, -- Serverzeit des Beginns
	duration: number, -- Sekunden (0 = so lange gehalten wird)
	swinging: boolean,
	nearby: boolean, -- ein Mitspieler ist nah genug zum Verbinden
}

type Visual = {
	record: Instance,
	shape: string,
	users: { number },
	parts: { BasePart },
	dragon: FriendDragon.Dragon?,
	lastFire: number,
	detached: boolean, -- eigene Figur hat das Seil losgelassen (Server löst es gleich)
}

local FOLDER = "SF_Formations"
local ROPE_SEGMENTS = 10
local SEND_INTERVAL = 1 / 15

local FriendController = {}

FriendController.Store = Store.new({
	linking = false,
	shape = nil,
	role = nil,
	started = 0,
	duration = 0,
	swinging = false,
	nearby = false,
} :: FriendState)

-- (Form, eigene Figur ist Teil davon) – z. B. für Pip
FriendController.Formed = Signal.new() :: Signal.Signal<string, boolean>
FriendController.Ended = Signal.new() :: Signal.Signal<string, boolean>

local localPlayer = Players.LocalPlayer
local visuals: { [Instance]: Visual } = {}
local effects: Folder? = nil
local linkHeld = false
local mine: Visual? = nil -- Form, in der die eigene Figur steckt
local swinging = false
local dragonPress = 0
local lastSend = 0
local nearbyElapsed = 0

local function container(): Folder
	local existing = effects
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_FriendShapes"
	created.Parent = workspace
	effects = created
	return created
end

-- Punkt, an dem ein Mitspieler steht. Im Studio dürfen Test-Teile einspringen
-- (workspace.SF_TestMates[<UserId>]), damit sich Formen allein ausprobieren lassen.
local function anchorOf(userId: number): BasePart?
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	if RunService:IsStudio() then
		local dummies = workspace:FindFirstChild("SF_TestMates")
		local dummy = dummies and dummies:FindFirstChild(tostring(userId))
		if dummy and dummy:IsA("BasePart") then
			return dummy
		end
	end
	return nil
end

local function colorOfUser(userId: number, fallbackSlot: number): Party.StarColor
	local player = Players:GetPlayerByUserId(userId)
	return if player then Party.colorOfPlayer(player) else Party.colorOf(fallbackSlot)
end

local function glow(size: Vector3, color: Color3, transparency: number?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.Transparency = transparency or 0
	part.Parent = container()
	return part
end

-- Strecke als dünner Zylinder
local function span(part: BasePart, from: Vector3, to: Vector3, thickness: number)
	local length = (to - from).Magnitude
	part.Size = Vector3.new(thickness, thickness, math.max(length, 0.05))
	if length > 0.01 then
		part.CFrame = CFrame.lookAt((from + to) / 2, to)
	end
end

---------------------------------------------------------------------------
-- Anzeige: Leuchtseil
---------------------------------------------------------------------------

local function buildTether(visual: Visual)
	local a = colorOfUser(visual.users[1], 1)
	local b = colorOfUser(visual.users[2], 2)
	for index = 1, ROPE_SEGMENTS do
		local alpha = (index - 0.5) / ROPE_SEGMENTS
		table.insert(visual.parts, glow(Vector3.one * 0.4, a.Pale:Lerp(b.Pale, alpha)))
	end
	-- leuchtende Knoten an beiden Enden
	for index = 1, 2 do
		local knot = glow(Vector3.one * 1.1, if index == 1 then a.Color else b.Color)
		knot.Shape = Enum.PartType.Ball
		local light = Instance.new("PointLight")
		light.Color = knot.Color
		light.Brightness = 0.8
		light.Range = 10
		light.Parent = knot
		table.insert(visual.parts, knot)
	end
end

local function updateTether(visual: Visual)
	local a, b = anchorOf(visual.users[1]), anchorOf(visual.users[2])
	if not a or not b then
		return
	end
	local length = visual.record:GetAttribute("Length")
	local rope: number = if type(length) == "number" then length else Coop.Tether.Length
	local from, to = a.Position + Vector3.new(0, 0.4, 0), b.Position + Vector3.new(0, 0.4, 0)
	local distance = (to - from).Magnitude
	-- lockeres Seil hängt durch (Näherung einer Kettenlinie über die fehlende Länge)
	local slack = math.max(0, rope - distance)
	local sag = math.sqrt(slack * (slack + 2 * distance)) * 0.38
	local previous = from
	for index = 1, ROPE_SEGMENTS do
		local alpha = index / ROPE_SEGMENTS
		local point = from:Lerp(to, alpha) - Vector3.new(0, math.sin(alpha * math.pi) * sag, 0)
		span(visual.parts[index], previous, point, 0.42)
		previous = point
	end
	visual.parts[ROPE_SEGMENTS + 1].Position = from
	visual.parts[ROPE_SEGMENTS + 2].Position = to
end

---------------------------------------------------------------------------
-- Anzeige: Schutzdreieck
---------------------------------------------------------------------------

local function buildGuard(visual: Visual)
	for edge = 1, 3 do
		local color = colorOfUser(visual.users[edge], edge)
		-- helle Linie auf Brusthöhe, feine am Boden, flirrende Lichtwand dazwischen
		table.insert(visual.parts, glow(Vector3.one * 0.5, color.Pale))
		table.insert(visual.parts, glow(Vector3.one * 0.3, color.Color, 0.3))
		local wall = glow(Vector3.one, color.Color, 0.35)
		wall.Material = Enum.Material.ForceField
		table.insert(visual.parts, wall)
	end
	for corner = 1, 3 do
		local color = colorOfUser(visual.users[corner], corner)
		local star = glow(Vector3.one * 1.4, color.Color)
		star.Shape = Enum.PartType.Ball
		local light = Instance.new("PointLight")
		light.Color = color.Pale
		light.Brightness = 1.2
		light.Range = 14
		light.Parent = star
		table.insert(visual.parts, star)
	end
end

local function updateGuard(visual: Visual)
	local corners: { Vector3 } = {}
	for index = 1, 3 do
		local anchor = anchorOf(visual.users[index])
		if not anchor then
			return
		end
		corners[index] = anchor.Position
	end
	local height = 9
	local pulse = 0.35 + math.sin(os.clock() * 4) * 0.08
	for edge = 1, 3 do
		local from, to = corners[edge], corners[edge % 3 + 1]
		local base = (edge - 1) * 3
		span(visual.parts[base + 1], from + Vector3.new(0, 1, 0), to + Vector3.new(0, 1, 0), 0.5)
		span(visual.parts[base + 2], from - Vector3.new(0, 2.6, 0), to - Vector3.new(0, 2.6, 0), 0.3)
		local wall = visual.parts[base + 3]
		local middle = (from + to) / 2 + Vector3.new(0, height / 2 - 2.6, 0)
		local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		wall.Size = Vector3.new(0.2, height, math.max(flat.Magnitude, 0.1))
		if flat.Magnitude > 0.1 then
			wall.CFrame = CFrame.lookAt(middle, middle + flat)
		end
		wall.Transparency = pulse
	end
	for corner = 1, 3 do
		visual.parts[9 + corner].Position = corners[corner] + Vector3.new(0, 4.2, 0)
	end
end

---------------------------------------------------------------------------
-- Formen kommen und gehen
---------------------------------------------------------------------------

local function parseUsers(record: Instance): { number }
	local users = {}
	local raw = record:GetAttribute("Users")
	if type(raw) == "string" then
		for piece in string.gmatch(raw, "[^,]+") do
			local userId = tonumber(piece)
			if userId then
				table.insert(users, userId)
			end
		end
	end
	return users
end

local function roleOf(record: Instance, userId: number): string?
	local raw = record:GetAttribute("Roles")
	if type(raw) == "string" then
		for id, role in string.gmatch(raw, "(%d+):(%a+)") do
			if tonumber(id) == userId then
				return role
			end
		end
	end
	return nil
end

local function setHiddenInDragon(hide: boolean)
	local character = localPlayer.Character
	if not character then
		return
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") or part:IsA("Decal") then
			part.LocalTransparencyModifier = if hide then 1 else 0
		end
	end
end

local function releaseSwing(boost: boolean)
	if not swinging then
		return
	end
	swinging = false
	FriendController.Store:set({ swinging = false })
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Physics then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	MovementController.setEnabled(true)
	if root then
		root.AssemblyAngularVelocity = Vector3.zero
		local velocity = root.AssemblyLinearVelocity
		if boost then
			-- im richtigen Moment loslassen: der Schwung trägt weit
			velocity += Vector3.new(0, 16, 0)
		end
		MovementController.adopt(velocity)
	end
end

local function onAdded(record: Instance)
	local shape = record:GetAttribute("Shape")
	if type(shape) ~= "string" or visuals[record] then
		return
	end
	local visual: Visual = {
		record = record,
		shape = shape,
		users = parseUsers(record),
		parts = {},
		dragon = nil,
		lastFire = 0,
		detached = false,
	}
	visuals[record] = visual
	local own = table.find(visual.users, localPlayer.UserId) ~= nil
	local first = anchorOf(visual.users[1])
	local at = if first then first.Position else Vector3.zero
	if shape == "Tether" then
		buildTether(visual)
		AudioController.playAt("TetherForm", at, 1, 120)
	elseif shape == "Guard" then
		buildGuard(visual)
		AudioController.playAt("GuardForm", at, 1, 140)
	elseif shape == "Dragon" then
		local root = record:WaitForChild("Root", 3)
		if root and root:IsA("BasePart") then
			local colors = {}
			for index, userId in visual.users do
				colors[index] = colorOfUser(userId, index)
			end
			visual.dragon = FriendDragon.new(root, colors, container())
			AudioController.playAt("DragonForm", root.Position, 1, 400)
		end
	end
	if own then
		mine = visual
		local started = record:GetAttribute("Start")
		local duration = record:GetAttribute("Duration")
		FriendController.Store:set({
			shape = shape,
			role = if shape == "Dragon" then roleOf(record, localPlayer.UserId) or Store.None else Store.None,
			started = if type(started) == "number" then started else workspace:GetServerTimeNow(),
			duration = if type(duration) == "number" then duration else 0,
		})
		if shape == "Dragon" then
			MovementController.setEnabled(false)
			setHiddenInDragon(true)
			-- kurz weit hinaus (Verwandlung), dann bleibt mehr Überblick als zu Fuß
			CameraController.setDistanceScale(Coop.Dragon.ZoomOut)
			task.delay(1.6, function()
				if mine == visual then
					CameraController.setDistanceScale(1.6)
				end
			end)
		end
	end
	FriendController.Formed:Fire(shape, own)
end

local function onRemoved(record: Instance)
	local visual = visuals[record]
	if not visual then
		return
	end
	visuals[record] = nil
	for _, part in visual.parts do
		part:Destroy()
	end
	local last = anchorOf(visual.users[1])
	if visual.dragon then
		AudioController.playAt("DragonEnd", visual.dragon:position(), 1, 400)
		visual.dragon:destroy()
	elseif last then
		AudioController.playAt("FormBreak", last.Position, 1, 100)
	end
	local own = mine == visual
	if own then
		mine = nil
		if visual.shape == "Tether" then
			releaseSwing(false)
		elseif visual.shape == "Dragon" then
			CameraController.setDistanceScale(1)
			setHiddenInDragon(false)
			MovementController.setEnabled(true)
		end
		FriendController.Store:set({ shape = Store.None, role = Store.None, swinging = false })
	end
	FriendController.Ended:Fire(visual.shape, own)
end

---------------------------------------------------------------------------
-- Eigene Figur: Verbinden, Schwung am Seil, Drachen-Steuerung
---------------------------------------------------------------------------

local function setLink(value: boolean)
	if linkHeld == value then
		return
	end
	linkHeld = value
	FriendController.Store:set({ linking = value })
	Net.event(Net.Events.CoopAction):FireServer("Link", value)
	if value then
		AudioController.play("LinkStart")
	end
end

local swingParams = RaycastParams.new()
swingParams.FilterType = Enum.RaycastFilterType.Exclude
swingParams.RespectCanCollide = true

-- Pendeln am straffen Seil. Die Physik der eigenen Figur gehört dem Client: hier wird
-- ihre Geschwindigkeit so gelenkt, dass sie auf der Kugel um den Partner bleibt.
local function updateSwing(visual: Visual, dt: number)
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local partnerId = if visual.users[1] == localPlayer.UserId then visual.users[2] else visual.users[1]
	local partner = anchorOf(partnerId)
	if not root or not partner or visual.detached then
		releaseSwing(false)
		return
	end
	local length = visual.record:GetAttribute("Length")
	local rope: number = if type(length) == "number" then length else Coop.Tether.Length
	local pivot = partner.Position + Vector3.new(0, 0.4, 0)
	local offset = root.Position - pivot
	local distance = offset.Magnitude
	local grounded = MovementController.isGrounded()
	local velocity = root.AssemblyLinearVelocity

	if not swinging then
		-- einhängen: in der Luft, Seil straff, und es geht vom Partner weg oder abwärts
		local outward = distance > 0.1 and velocity:Dot(offset / distance) > 0
		if not grounded and distance >= rope - 0.3 and (outward or velocity.Y < -4) then
			swinging = true
			FriendController.Store:set({ swinging = true })
			MovementController.setEnabled(false)
			-- der Humanoid würde den Schwung sonst sofort abbremsen (er regelt die
			-- waagerechte Geschwindigkeit auf seine Laufrichtung): frei pendeln lassen
			local humanoid = (character :: Model):FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			end
			AudioController.play("Rope", 1.1)
		elseif grounded and distance > rope + 2 then
			-- am Boden hält das Seil zurück
			MovementController.setWind((pivot - root.Position).Unit * math.min(40, (distance - rope) * 9))
		end
		return
	end

	-- gelandet? (im freien Pendeln meldet der Humanoid keinen Boden: Strahl nach unten)
	swingParams.FilterDescendantsInstances = { character :: Instance }
	local ground = workspace:Raycast(root.Position, Vector3.new(0, -3.6, 0), swingParams)
	if ground and velocity.Y <= 1 then
		releaseSwing(false)
		return
	end
	local normal = if distance > 0.1 then offset / distance else Vector3.yAxis
	-- Roblox zieht mit seiner eigenen Schwerkraft; auf die des Spiels umrechnen
	velocity += Vector3.new(0, (workspace.Gravity - Movement.Gravity * 1.15) * dt, 0)
	-- mitschwingen: Eingabe gibt Schwung entlang der Bahn
	local push = InputController.getMoveVector()
	if push.Magnitude > 0.05 then
		-- nur anschieben, nie bremsen: wer die Richtung hält, schaukelt sich Schwung um
		-- Schwung höher (wie auf einer Schaukel), ohne im Takt umgreifen zu müssen
		local along = push - normal * push:Dot(normal)
		if along:Dot(velocity) >= 0 or velocity.Magnitude < 6 then
			velocity += along * 40 * dt
		end
	end
	-- das Seil lässt nicht weiter hinaus, und zieht zurück, wenn es überdehnt ist
	local radial = velocity:Dot(normal)
	if distance >= rope - 0.05 and radial > 0 then
		velocity -= normal * radial
	end
	if distance > rope then
		velocity -= normal * (distance - rope) * 14
	end
	-- nie schneller als die Figur fallen darf
	if velocity.Magnitude > Movement.MaxFallSpeed then
		velocity = velocity.Unit * Movement.MaxFallSpeed
	end
	root.AssemblyLinearVelocity = velocity
	-- aufrecht bleiben und in Schwungrichtung schauen (im freien Pendeln hält der
	-- Humanoid die Figur nicht mehr gerade)
	root.AssemblyAngularVelocity = Vector3.zero
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local facing = if flat.Magnitude > 3 then flat.Unit else root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if facing.Magnitude > 0.01 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + facing)
	end
end

local function sendDragon(force: boolean)
	local now = os.clock()
	if not force and now - lastSend < SEND_INTERVAL then
		return
	end
	lastSend = now
	local move = InputController.getRawMove()
	Net.event(Net.Events.CoopAction):FireServer("Dragon", {
		X = move.X,
		Y = move.Y,
		Hold = InputController.isHeld("Jump"),
		Press = dragonPress,
	})
end

-- Wer die Verbinden-Taste hält, steht in einem pulsierenden Lichtring in seiner
-- Sternfarbe – so sehen alle, wer bereit ist (Attribut SF_Linking vom Server).
local linkRings: { [Player]: Part } = {}

local function updateLinkRings()
	local clock = os.clock()
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local wants = character ~= nil
			and root ~= nil
			and root:IsA("BasePart")
			and character:GetAttribute(Coop.Attributes.Linking) == true
			and character:GetAttribute("SF_InDragon") ~= true
		local ring = linkRings[other]
		if wants and not ring then
			local color = Party.colorOfPlayer(other)
			ring = glow(Vector3.new(0.25, 6, 6), color.Pale, 0.45)
			ring.Name = "LinkRing"
			ring.Shape = Enum.PartType.Cylinder
			local light = Instance.new("PointLight")
			light.Color = color.Color
			light.Brightness = 1.2
			light.Range = 12
			light.Parent = ring
			linkRings[other] = ring
		elseif not wants and ring then
			ring:Destroy()
			linkRings[other] = nil
			ring = nil
		end
		if ring and root and root:IsA("BasePart") then
			-- Wellen laufen nach außen
			local wave = (clock * 1.4) % 1
			local size = 5 + wave * 7
			ring.Size = Vector3.new(0.25, size, size)
			ring.Transparency = 0.35 + wave * 0.6
			ring.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.8, 0))
				* CFrame.Angles(0, 0, math.rad(90))
		end
	end
	for other, ring in linkRings do
		if not other.Parent then
			ring:Destroy()
			linkRings[other] = nil
		end
	end
end

local function step(dt: number)
	-- Anzeige aller Formen
	for _, visual in visuals do
		if visual.shape == "Tether" then
			updateTether(visual)
		elseif visual.shape == "Guard" then
			updateGuard(visual)
		elseif visual.dragon then
			local dragon = visual.dragon
			local root = visual.record:FindFirstChild("Root")
			if root then
				local fire = root:GetAttribute("Fire")
				if type(fire) == "number" and fire ~= visual.lastFire then
					visual.lastFire = fire
					dragon:fire(Coop.Dragon.FireRange)
					AudioController.playAt("DragonFire", dragon:position(), 1, 400)
				end
				local shielded = root:GetAttribute("Shield") == true
				if shielded and not dragon.shieldOn then
					AudioController.playAt("DragonShield", dragon:position(), 1, 300)
				end
				dragon:setShield(shielded)
				dragon:setWings(root:GetAttribute("Wings") == true)
			end
			dragon:update(dt)
		end
	end

	updateLinkRings()

	-- eigene Figur
	local current = mine
	if current and current.shape == "Tether" then
		updateSwing(current, dt)
	elseif current and current.shape == "Dragon" then
		sendDragon(false)
	end

	-- ist jemand zum Verbinden in der Nähe? (für den Hinweis im HUD)
	nearbyElapsed += dt
	if nearbyElapsed >= 0.3 then
		nearbyElapsed = 0
		local character = localPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local nearby = false
		if root and not current then
			for _, other in Players:GetPlayers() do
				local otherCharacter = other.Character
				local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
				if
					other ~= localPlayer
					and otherRoot
					and otherRoot:IsA("BasePart")
					and otherCharacter:GetAttribute(Coop.Attributes.Bubble) ~= true
					and (otherRoot.Position - root.Position).Magnitude
						<= Coop.Link.Shapes[#Coop.Link.Shapes].Range
				then
					nearby = true
					break
				end
			end
		end
		if FriendController.Store:get().nearby ~= nearby then
			FriendController.Store:set({ nearby = nearby })
		end
	end
end

function FriendController.start()
	InputController.Pressed:Connect(function(action)
		local current = mine
		if action == "Link" and not Coop.Link.Enabled then
			return
		elseif action == "Link" then
			-- (allein passiert nichts: der Server findet niemanden zum Verbinden)
			if not LevelController.Store:get().bubble and not LevelController.Store:get().result then
				setLink(true)
			end
		elseif current and current.shape == "Dragon" and (action == "Action" or action == "Jump") then
			-- Feuer und Schild lösen mit Springen oder Aktion aus (die Flügel halten Springen)
			local role = FriendController.Store:get().role
			if role == "Fire" or role == "Shield" then
				dragonPress += 1
				sendDragon(true)
			end
		elseif current and current.shape == "Tether" and swinging and action == "Jump" then
			-- loslassen mit Schwung: Seil lösen, die Figur fliegt weiter
			current.detached = true
			releaseSwing(true)
			setLink(false)
		end
	end)
	InputController.Released:Connect(function(action)
		if action == "Link" then
			setLink(false)
		end
	end)

	-- der Server hat die Form gelöst: Taste gilt als losgelassen (neu drücken zum Verbinden)
	local function watch(folder: Instance)
		folder.ChildAdded:Connect(function(record)
			-- Attribute kommen mit dem Eintrag; einen Moment warten, bis alles da ist
			task.defer(onAdded, record)
		end)
		folder.ChildRemoved:Connect(function(record)
			onRemoved(record)
			if linkHeld and not mine then
				linkHeld = false
				FriendController.Store:set({ linking = false })
			end
		end)
		for _, record in folder:GetChildren() do
			task.defer(onAdded, record)
		end
	end
	task.spawn(function()
		watch(workspace:WaitForChild(FOLDER))
	end)

	Net.event(Net.Events.CoopState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Type == "DragonEnd" then
			-- sanft herabgleiten statt zu stürzen
			setHiddenInDragon(false)
			MovementController.setEnabled(true)
			MovementController.launch(3, true)
		end
	end)

	-- Neustart, Scheitern: nichts festhalten
	LevelController.Event:Connect(function(kind)
		if kind == "Start" or kind == "Died" or kind == "Result" then
			releaseSwing(false)
			if linkHeld then
				setLink(false)
			end
		end
	end)

	RunService:BindToRenderStep("SF_Friends", Enum.RenderPriority.Camera.Value - 5, step)
end

return FriendController
