--!strict
-- Clientseitige Welt-Animationen (kein Netzwerk-Traffic). Objekte werden per
-- Tag angemeldet, Parameter kommen aus Attributen:
--   SF_Bob       – wippt auf und ab       (BobHeight, BobSpeed, BobTilt)
--   SF_Spin      – dreht sich             (SpinSpeed in Grad/s, SpinAxis "X"|"Y"|"Z")
--   SF_Sway      – wiegt sich im Wind     (SwayAngle in Grad, SwaySpeed)
--   SF_Twinkle   – funkelt (Licht/Neon)   (TwinkleSpeed)
--   SF_Telescope – Model mit Kind-Models "Turret" und "Tube", schwenkt langsam
--
-- Streaming (Lobby): Die Teile eines Modells können später ankommen als das Modell selbst.
-- Sie stehen dann in der Ausgangslage (der Server bewegt nichts), während das Modell hier
-- schon bewegt ist – ohne Korrektur blieben sie für immer versetzt. Darum nimmt
-- adoptLate() solche Nachzügler in die aktuelle Lage mit. Die Bau-Skripte stellen bewegte
-- Modelle zusätzlich auf ModelStreamingMode.Atomic (alle Teile kommen zusammen an).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)

type Entry = {
	instance: PVInstance,
	base: CFrame,
	seed: number,
	late: RBXScriptConnection?,
	-- Parameter aus den Attributen, zwischengespeichert (Attribute jeden Frame zu lesen kostet
	-- bei einigen hundert Objekten spürbar; sie werden alle paar Sekunden neu gelesen):
	-- Bob = Höhe, Tempo, Neigung · Spin = Tempo (rad/s) und axis · Sway = Winkel, Tempo
	a: number,
	b: number,
	c: number,
	axis: Vector3,
}

type TelescopeEntry = {
	model: Model,
	turret: Model,
	tube: Model,
	turretBase: CFrame,
	tubeOffset: CFrame,
	seed: number,
	late: { RBXScriptConnection },
}

type TwinkleEntry = {
	instance: Instance,
	base: number,
	seed: number,
	speed: number, -- TwinkleSpeed, zwischengespeichert wie oben
	position: Vector3?, -- Ort in der Welt (nil: nicht bestimmbar, funkelt immer)
	kind: number, -- 1 = Licht, 2 = Teil, 3 = Bild (einmal bestimmt statt jedes Bild IsA)
}

-- Auf schwächeren Grafikstufen bewegt sich nur, was in diesem Umkreis um die Kamera liegt
-- (Studs); der Rest ruht in seiner letzten Lage. "Hoch" bewegt alles.
local RANGE: { [string]: number } = { Low = 220, Medium = 450 }
local REFRESH = 3 -- Sekunden zwischen zwei Durchgängen, die die Attribute neu lesen

local WorldAnimationController = {}

local bobbing: { [Instance]: Entry } = {}
local spinning: { [Instance]: Entry } = {}
local swaying: { [Instance]: Entry } = {}
local twinkling: { [Instance]: TwinkleEntry } = {}
local telescopes: { [Instance]: TelescopeEntry } = {}

local function attr(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local function seedFor(instance: Instance): number
	-- Stabile Phase pro Objekt, damit nicht alles im Gleichtakt wippt
	local position = (instance :: any):GetPivot().Position
	return (position.X * 0.137 + position.Z * 0.071) % (math.pi * 2)
end

-- Teile, die erst nach dem Anmelden in owner ankommen (Streaming), aus der Ausgangslage
-- (base = Pivot beim Anmelden) in die aktuelle Lage des Modells setzen. except: Teile
-- darunter gehören einem eigenen, anders bewegten Modell.
local function adoptLate(owner: Model, base: CFrame, except: Instance?): RBXScriptConnection
	return owner.DescendantAdded:Connect(function(part: Instance)
		if part:IsA("BasePart") and not (except and part:IsDescendantOf(except)) then
			part.CFrame = owner:GetPivot() * base:ToObjectSpace(part.CFrame)
		end
	end)
end

local AXES: { [string]: Vector3 } = { X = Vector3.xAxis, Y = Vector3.yAxis, Z = Vector3.zAxis }

-- Attribute eines Eintrags (neu) lesen
local function readBob(entry: Entry)
	entry.a = attr(entry.instance, "BobHeight", 1.2)
	entry.b = attr(entry.instance, "BobSpeed", 0.25)
	entry.c = math.rad(attr(entry.instance, "BobTilt", 1.5))
end

local function readSpin(entry: Entry)
	entry.a = math.rad(attr(entry.instance, "SpinSpeed", 20))
	local axisName = entry.instance:GetAttribute("SpinAxis")
	entry.axis = AXES[if type(axisName) == "string" then axisName else "Y"] or Vector3.yAxis
end

local function readSway(entry: Entry)
	entry.a = math.rad(attr(entry.instance, "SwayAngle", 4))
	entry.b = attr(entry.instance, "SwaySpeed", 0.5)
end

local function track(tag: string, registry: { [Instance]: Entry }, read: (Entry) -> ())
	local function add(instance: Instance)
		if instance:IsA("PVInstance") then
			local base = instance:GetPivot()
			local entry: Entry = {
				instance = instance,
				base = base,
				seed = seedFor(instance),
				late = if instance:IsA("Model") then adoptLate(instance, base) else nil,
				a = 0,
				b = 0,
				c = 0,
				axis = Vector3.yAxis,
			}
			read(entry)
			registry[instance] = entry
		end
	end
	for _, instance in CollectionService:GetTagged(tag) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		local entry = registry[instance]
		if entry and entry.late then
			entry.late:Disconnect()
		end
		registry[instance] = nil
	end)
end

local function twinkleValue(instance: Instance): number?
	if instance:IsA("Light") then
		return instance.Brightness
	elseif instance:IsA("BasePart") then
		return instance.Transparency
	elseif instance:IsA("ImageLabel") or instance:IsA("ImageButton") then
		return instance.ImageTransparency
	end
	return nil
end

local function trackTwinkle()
	local function add(instance: Instance)
		local base = twinkleValue(instance)
		if base then
			local kind = if instance:IsA("Light") then 1 elseif instance:IsA("BasePart") then 2 else 3
			-- Ort: das Teil selbst bzw. das Teil, an dem das Licht hängt
			local holder = if instance:IsA("BasePart") then instance else instance.Parent
			twinkling[instance] = {
				instance = instance,
				base = base,
				seed = math.random() * math.pi * 2,
				speed = attr(instance, "TwinkleSpeed", 1),
				kind = kind,
				position = if holder and holder:IsA("BasePart")
					then holder.Position
					elseif holder and holder:IsA("Attachment") then holder.WorldPosition
					else nil,
			}
		end
	end
	for _, instance in CollectionService:GetTagged("SF_Twinkle") do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal("SF_Twinkle"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("SF_Twinkle"):Connect(function(instance)
		twinkling[instance] = nil
	end)
end

local function trackTelescopes()
	local function add(instance: Instance)
		if not instance:IsA("Model") then
			return
		end
		local turret = instance:WaitForChild("Turret", 10)
		local tube = turret and turret:WaitForChild("Tube", 10)
		if not (turret and tube and turret:IsA("Model") and tube:IsA("Model")) then
			warn(`[WorldAnimation] Teleskop {instance:GetFullName()} braucht Turret/Tube`)
			return
		end
		local turretBase = turret:GetPivot()
		local tubeBase = tube:GetPivot()
		telescopes[instance] = {
			model = instance,
			turret = turret,
			tube = tube,
			turretBase = turretBase,
			tubeOffset = turretBase:ToObjectSpace(tubeBase),
			seed = math.random() * 10,
			-- Kuppel und Rohr schwenken verschieden: jedes nimmt seine eigenen Nachzügler mit
			late = { adoptLate(turret, turretBase, tube), adoptLate(tube, tubeBase) },
		}
	end
	for _, instance in CollectionService:GetTagged("SF_Telescope") do
		task.spawn(add, instance)
	end
	CollectionService:GetInstanceAddedSignal("SF_Telescope"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("SF_Telescope"):Connect(function(instance)
		local entry = telescopes[instance]
		if entry then
			for _, connection in entry.late do
				connection:Disconnect()
			end
		end
		telescopes[instance] = nil
	end)
end

-- reread: Attribute neu lesen · eye/range: nur was so nah an der Kamera liegt, bewegt sich
local function step(t: number, full: boolean, reread: boolean, eye: Vector3, range: number)
	for _, entry in bobbing do
		if reread then
			readBob(entry)
		end
		if (entry.base.Position - eye).Magnitude <= range then
			local height, speed, tilt = entry.a, entry.b, entry.c
			local phase = t * speed * math.pi * 2 + entry.seed
			local offset = CFrame.new(0, math.sin(phase) * height, 0)
				* CFrame.Angles(math.sin(phase * 0.5) * tilt, 0, math.cos(phase * 0.7) * tilt)
			entry.instance:PivotTo(entry.base * offset)
		end
	end

	for _, entry in spinning do
		if reread then
			readSpin(entry)
		end
		if (entry.base.Position - eye).Magnitude <= range then
			entry.instance:PivotTo(entry.base * CFrame.fromAxisAngle(entry.axis, t * entry.a + entry.seed))
		end
	end

	for _, entry in telescopes do
		-- Langsames Schwenken über den Himmel, wie auf der Suche nach Sternen
		local yaw = math.sin(t * 0.045 + entry.seed) * math.rad(55)
		local pitch = math.rad(24) + math.sin(t * 0.07 + entry.seed * 2) * math.rad(10)
		local turretCFrame = entry.turretBase * CFrame.Angles(0, yaw, 0)
		entry.turret:PivotTo(turretCFrame)
		-- Rohr zeigt entlang +Z; negative X-Drehung hebt es zum Himmel
		entry.tube:PivotTo(turretCFrame * entry.tubeOffset * CFrame.Angles(-pitch, 0, 0))
	end

	if not full then
		return
	end

	for _, entry in swaying do
		if reread then
			readSway(entry)
		end
		if (entry.base.Position - eye).Magnitude <= range then
			local angle, speed = entry.a, entry.b
			local phase = t * speed * math.pi * 2 + entry.seed
			entry.instance:PivotTo(
				entry.base * CFrame.Angles(math.sin(phase) * angle, 0, math.sin(phase * 0.8 + 1) * angle)
			)
		end
	end

	for instance, entry in twinkling do
		if reread then
			entry.speed = attr(instance, "TwinkleSpeed", 1)
		end
		local position = entry.position
		if position and (position - eye).Magnitude > range then
			continue
		end
		local wave = (math.sin(t * entry.speed * math.pi * 2 + entry.seed) + 1) / 2
		local kind = entry.kind
		if kind == 1 then
			(instance :: Light).Brightness = entry.base * (0.55 + 0.45 * wave)
		elseif kind == 2 then
			(instance :: BasePart).Transparency = math.clamp(entry.base + (1 - wave) * 0.5, 0, 1)
		else
			(instance :: ImageLabel).ImageTransparency = math.clamp(entry.base + (1 - wave) * 0.6, 0, 1)
		end
	end
end

function WorldAnimationController.start()
	track("SF_Bob", bobbing, readBob)
	track("SF_Spin", spinning, readSpin)
	track("SF_Sway", swaying, readSway)
	trackTwinkle()
	trackTelescopes()

	local frame = 0
	local rereadAt = 0
	RunService.RenderStepped:Connect(function()
		local quality = AppStore:get().quality
		local reduced = quality == "Low"
		frame += 1
		-- Auf "Niedrig" nur jeden zweiten Frame und ohne Sway/Twinkle
		if reduced and frame % 2 == 1 then
			return
		end
		local now = os.clock()
		local reread = now >= rereadAt
		if reread then
			rereadAt = now + REFRESH
		end
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		step(now, not reduced, reread, eye, RANGE[quality] or math.huge)
	end)
end

return WorldAnimationController
