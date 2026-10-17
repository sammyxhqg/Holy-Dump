--!strict
-- Leben im Stadion: die Zuschauer auf den Tribünen hüpfen und jubeln, die Lichtkegel der
-- Scheinwerfer schwenken. Rein optisch, nur auf dem Client; die Bau-Skripte markieren die
-- Teile (tools/studio/arena/arena.luau):
--   SF_ArenaFan   Model     Phase (0..1) – Zuschauer
--   SF_ArenaBeam  BasePart  Origin, Target (Vector3), Phase – Lichtkegel (Zylinder entlang X)
-- Weit entfernte Zuschauer ruhen, damit auch Handys mit acht Spielern mithalten.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AppStore = require(ReplicatedStorage:WaitForChild("Shared").Client.Stores.AppStore)

local FAN_TAG = "SF_ArenaFan"
local BEAM_TAG = "SF_ArenaBeam"
local FAN_RANGE = 260 -- weiter weg bewegt sich niemand
local FAN_BUDGET = 70 -- so viele Zuschauer höchstens pro Bild (der Rest ist im nächsten dran)
-- schwächere Grafikstufen: kleinerer Umkreis, weniger Zuschauer pro Bild ("Hoch" = Werte oben)
local FAN_DETAIL: { [string]: { Range: number, Budget: number } } = {
	Low = { Range = 110, Budget = 20 },
	Medium = { Range = 180, Budget = 40 },
}

local StadiumController = {}

type Fan = {
	Model: Model,
	Base: CFrame,
	Pose: CFrame, -- zuletzt gesetzte Lage (Base plus Hüpfer)
	Phase: number,
	Height: number,
	Connection: RBXScriptConnection,
}
type Beam = { Part: BasePart, Origin: Vector3, Target: Vector3, Phase: number, Length: number }

local fans: { Fan } = {}
local beams: { Beam } = {}
local cursor = 0
local excitement = 0 -- 0 = ruhig, 1 = Jubel
local cheerUntil = 0

local function addFan(instance: Instance)
	if instance:IsA("Model") then
		local base = instance:GetPivot()
		local fan: Fan
		-- Teile, die erst nach dem Modell ankommen (große Map, in Stücken repliziert), stehen
		-- noch in der Grundlage: in die aktuelle Lage nachziehen – sonst bliebe die Figur zerlegt
		local connection = instance.DescendantAdded:Connect(function(descendant)
			if descendant:IsA("BasePart") and fan then
				descendant.CFrame = fan.Pose * fan.Base:Inverse() * descendant.CFrame
			end
		end)
		fan = {
			Model = instance,
			Base = base,
			Pose = base,
			Phase = (instance:GetAttribute("Phase") :: number?) or math.random(),
			Height = 0,
			Connection = connection,
		}
		table.insert(fans, fan)
	end
end

local function removeFan(instance: Instance)
	for index, fan in fans do
		if fan.Model == instance then
			fan.Connection:Disconnect()
			table.remove(fans, index)
			return
		end
	end
end

local function addBeam(instance: Instance)
	local origin, target = instance:GetAttribute("Origin"), instance:GetAttribute("Target")
	if instance:IsA("BasePart") and typeof(origin) == "Vector3" and typeof(target) == "Vector3" then
		-- (die Map steht im Spiel woanders als beim Bau: Lage aus dem Teil selbst lesen)
		local length = instance.Size.X
		local direction = instance.CFrame.RightVector
		local head = instance.Position - direction * length / 2
		local tail = instance.Position + direction * length / 2
		-- der Kegel zeigt vom Scheinwerfer weg: das höhere Ende ist der Kopf
		if tail.Y > head.Y then
			head, tail = tail, head
		end
		table.insert(beams, {
			Part = instance,
			Origin = head,
			Target = tail,
			Phase = (instance:GetAttribute("Phase") :: number?) or 0,
			Length = length,
		})
	end
end

local function removeBeam(instance: Instance)
	for index, beam in beams do
		if beam.Part == instance then
			table.remove(beams, index)
			return
		end
	end
end

-- Die Zuschauer jubeln eine Weile lauter (Start, Treffer, Zieleinlauf, Siegerehrung)
function StadiumController.cheer(seconds: number?)
	cheerUntil = math.max(cheerUntil, os.clock() + (seconds or 3))
end

function StadiumController.start()
	for _, instance in CollectionService:GetTagged(FAN_TAG) do
		addFan(instance)
	end
	CollectionService:GetInstanceAddedSignal(FAN_TAG):Connect(addFan)
	CollectionService:GetInstanceRemovedSignal(FAN_TAG):Connect(removeFan)
	for _, instance in CollectionService:GetTagged(BEAM_TAG) do
		addBeam(instance)
	end
	CollectionService:GetInstanceAddedSignal(BEAM_TAG):Connect(addBeam)
	CollectionService:GetInstanceRemovedSignal(BEAM_TAG):Connect(removeBeam)

	RunService.RenderStepped:Connect(function(dt)
		local clock = os.clock()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		excitement += ((if clock < cheerUntil then 1 else 0) - excitement) * math.min(1, dt * 3)

		-- Zuschauer: reihum ein Teil pro Bild
		local count = #fans
		local detail = FAN_DETAIL[AppStore:get().quality]
		local range = if detail then detail.Range else FAN_RANGE
		local budget = if detail then detail.Budget else FAN_BUDGET
		for _ = 1, math.min(count, budget) do
			cursor = cursor % count + 1
			local fan = fans[cursor]
			local height = 0
			if (fan.Base.Position - eye).Magnitude < range then
				-- kleine Hüpfer im eigenen Takt, im Jubel höher und schneller
				local beat = clock * (2.2 + excitement * 2.4) + fan.Phase * 6.283
				height = math.max(0, math.sin(beat)) ^ 2 * (0.35 + excitement * 0.9)
			end
			if math.abs(height - fan.Height) > 0.01 then
				fan.Height = height
				fan.Pose = fan.Base
					* CFrame.new(0, height, 0)
					* CFrame.Angles(0, math.sin(clock * 1.3 + fan.Phase * 9) * 0.25, 0)
				fan.Model:PivotTo(fan.Pose)
			end
		end

		-- Lichtkegel schwenken um ihr Ziel
		for _, beam in beams do
			local swing = clock * 0.5 + beam.Phase * 6.283
			local target = beam.Target + Vector3.new(math.sin(swing) * 9, 0, math.cos(swing * 0.7) * 9)
			local look = CFrame.lookAt(beam.Origin, target)
			beam.Part.CFrame = look * CFrame.new(0, 0, -beam.Length / 2) * CFrame.Angles(0, math.rad(90), 0)
		end
	end)
end

return StadiumController
