--!strict
-- Rollkürbis (Tag PumpkinRoller): eine Rutsche schickt im Takt Kürbisse eine Bahn hinab
-- (P1 … Pn, Höhe = Kürbismitte). Kürbis k startet zur Server-Zeit Phase + k · Interval –
-- jeder Client rechnet dieselben Positionen, im Koop rollen sie also bei allen gleich.
--   berühren          = getroffen (wie ein Hindernis)
--   von oben/stampfen = zerschmettert: Abprall, Sternenstaub (Server prüft), für alle weg
-- Gezeichnet werden die Kürbisse aus einem kleinen Vorrat je Rutsche (Kopien der Vorlage
-- im Level), der jeden Frame nur neu gesetzt wird.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local HollowCore = require(Shared.Gameplay.HollowCore)
local HollowMechanics = require(Shared.Config.HollowMechanics)
local MovementController = require(Shared.Client.Controllers.MovementController)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Roller
local HIDDEN = CFrame.new(0, -5000, 0)

type Slot = { model: Model, index: number?, loop: Sound? }
type Roller = {
	model: Model,
	path: HollowCore.Path,
	interval: number,
	speed: number,
	phase: number,
	radius: number,
	middle: Vector3,
	reach: number, -- halbe Ausdehnung der Bahn (für die Sichtweite)
	slots: { Slot },
	smashed: { [number]: boolean },
}

local Rollers = {}

local rollers: { [Instance]: Roller } = {}

-- Vorlage: Kind-Model "Template" (Baukasten), sonst eine orange Kugel
local function newPumpkin(roller: Model, radius: number): Model
	local template = roller:FindFirstChild("Template")
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
		Common.showTemplate(model)
	else
		model = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Name = "Pumpkin"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * radius * 2
		ball.Color = Color3.fromRGB(235, 110, 30)
		ball.Material = Enum.Material.SmoothPlastic
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanQuery = false
		ball.CanTouch = false
		ball.Parent = model
		model.PrimaryPart = ball
	end
	model.Name = "RollPumpkin"
	model:PivotTo(HIDDEN)
	model.Parent = Common.folder()
	return model
end

local function burst(position: Vector3)
	local holder = Common.ghost("PumpkinSmash", Vector3.one, CFrame.new(position))
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 150, 50), Color3.fromRGB(255, 220, 120))
	emitter.LightEmission = 0.6
	emitter.Size = NumberSequence.new(0.7, 0)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(10, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, -40, 0)
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(18)
	task.delay(1.2, function()
		holder:Destroy()
	end)
end

function Rollers.add(instance: Instance)
	if not instance:IsA("Model") or rollers[instance] then
		return
	end
	local path = HollowCore.path(HollowCore.readPoints(instance))
	if #path.points < 2 then
		return
	end
	local interval = math.max(0.5, Common.attr(instance, "Interval", Config.Interval))
	local speed = math.max(1, Common.attr(instance, "Speed", Config.Speed))
	local radius = Common.attr(instance, "Radius", Config.Radius)
	local life = path.length / speed + Config.EndFade
	local slots = {}
	for _ = 1, math.ceil(life / interval) + 1 do
		local model = newPumpkin(instance, radius)
		local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		local loop = primary and AudioController.loopAt("HwPumpkinRoll", primary, 60)
		if loop then
			loop:Pause()
		end
		table.insert(slots, { model = model, index = nil, loop = loop })
	end
	local first, last = path.points[1], path.points[#path.points]
	rollers[instance] = {
		model = instance,
		path = path,
		interval = interval,
		speed = speed,
		phase = Common.attr(instance, "Phase", 0),
		radius = radius,
		middle = (first + last) * 0.5,
		reach = path.length * 0.5,
		slots = slots,
		smashed = {},
	}
end

local function dropSlots(roller: Roller)
	for _, slot in roller.slots do
		slot.model:Destroy()
	end
	table.clear(roller.slots)
end

function Rollers.remove(instance: Instance)
	local roller = rollers[instance]
	if roller then
		dropSlots(roller)
		rollers[instance] = nil
	end
end

function Rollers.clear()
	for _, roller in rollers do
		dropSlots(roller)
	end
	table.clear(rollers)
end

function Rollers.reset()
	for _, roller in rollers do
		table.clear(roller.smashed)
	end
end

-- Server meldet: jemand hat diesen Kürbis zerschmettert
function Rollers.onSmash(instance: Instance, index: number)
	local roller = rollers[instance]
	if roller and not roller.smashed[index] then
		roller.smashed[index] = true
		for _, slot in roller.slots do
			if slot.index == index then
				burst(slot.model:GetPivot().Position)
			end
		end
	end
end

local function hide(slot: Slot)
	if slot.index ~= nil then
		slot.index = nil
		slot.model:PivotTo(HIDDEN)
		if slot.loop then
			slot.loop:Pause()
		end
	end
end

local function smash(roller: Roller, slot: Slot, index: number, position: Vector3)
	roller.smashed[index] = true
	hide(slot)
	burst(position)
	AudioController.playAt("HwPumpkinSmash", position, 1, 90)
	HapticsController.pulse(0.45, 0.1)
	MovementController.launch(Config.StompBounce)
	Common.send("Smash", roller.model, index)
end

function Rollers.update(frame: Common.Frame)
	local now = frame.now
	local eye = frame.camera.Position
	for _, roller in rollers do
		local slots = roller.slots
		local count = #slots
		if count == 0 or not roller.model.Parent then
			continue
		end
		local far = (roller.middle - eye).Magnitude > Config.AnimateRange + roller.reach
		local first, last = HollowCore.rollerRange(
			now,
			roller.interval,
			roller.phase,
			roller.speed,
			roller.path.length,
			Config.EndFade
		)
		-- jeder Platz im Vorrat gehört dem Kürbis mit index % count
		for slotIndex = 1, count do
			local slot = slots[slotIndex]
			local wanted: number? = nil
			if not far then
				for index = first, last do
					if (index % count) + 1 == slotIndex and not roller.smashed[index] then
						wanted = index
						break
					end
				end
			end
			if wanted == nil then
				hide(slot)
				continue
			end
			local index = wanted :: number
			local distance =
				HollowCore.rollerDistance(now, index, roller.interval, roller.phase, roller.speed)
			if distance < 0 then
				hide(slot)
				continue
			end
			local length = roller.path.length
			local position, direction = HollowCore.at(roller.path, distance)
			local radius = roller.radius
			if distance > length then
				-- am Ende kullert er über die Kante und verschwindet nach unten
				local over = (distance - length) / roller.speed
				position += direction * (distance - length) - Vector3.new(0, over * over * 60, 0)
			end
			if slot.index ~= index then
				slot.index = index
				if slot.loop then
					slot.loop:Resume()
				end
			end
			local spin = distance / radius
			slot.model:PivotTo(CFrame.lookAt(position, position + direction) * CFrame.Angles(-spin, 0, 0))

			-- Berührung mit der eigenen Figur
			if frame.alive and frame.root and not frame.riding and distance <= length then
				local offset = frame.position - position
				if offset.Magnitude < radius + Config.HitRadius + 1 then
					local fromAbove = frame.feet > position.Y + Config.StompMargin and frame.velocity.Y < 4
					if fromAbove or frame.pounding then
						smash(roller, slot, index, position)
					else
						Common.hurt("Hazard")
					end
				end
			end
		end
	end
end

return Rollers
