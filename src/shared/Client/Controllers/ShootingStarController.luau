--!strict
-- Gelegentliche Sternschnuppen am Himmel, immer im Blickfeld der Kamera.
-- Häufigkeit kommt aus dem Grafik-Preset; im Title Screen etwas öfter.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GraphicsPresets = require(Shared.Config.GraphicsPresets)
local Theme = require(Shared.Theme)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)

local TITLE_FREQUENCY_BOOST = 0.55
local TRAVEL_DISTANCE = NumberRange.new(220, 360)
local TRAVEL_TIME = NumberRange.new(1.1, 1.8)

local ShootingStarController = {}

local container: Folder

local function random(range: NumberRange): number
	return range.Min + math.random() * (range.Max - range.Min)
end

local function makeStar(): (BasePart, Attachment, Attachment)
	local star = Instance.new("Part")
	star.Name = "ShootingStar"
	star.Shape = Enum.PartType.Ball
	star.Size = Vector3.one * 1.6
	star.Material = Enum.Material.Neon
	star.Color = Theme.Colors.StarPale
	star.Anchored = true
	star.CanCollide = false
	star.CanQuery = false
	star.CanTouch = false
	star.CastShadow = false

	local head = Instance.new("Attachment")
	head.Position = Vector3.new(0, 0.7, 0)
	head.Parent = star
	local tail = Instance.new("Attachment")
	tail.Position = Vector3.new(0, -0.7, 0)
	tail.Parent = star

	local trail = Instance.new("Trail")
	trail.Attachment0 = head
	trail.Attachment1 = tail
	trail.Lifetime = 0.55
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Theme.Colors.StarWhite, Theme.Colors.Star)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Parent = star

	return star, head, tail
end

local function launch()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cf = camera.CFrame
	local flat = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	local forward = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local right = forward:Cross(Vector3.yAxis)
	local side = if math.random() < 0.5 then -1 else 1

	local start = cf.Position
		+ forward * random(NumberRange.new(320, 460))
		+ right * random(NumberRange.new(-260, 260))
		+ Vector3.yAxis * random(NumberRange.new(140, 260))
	local direction = (right * side + Vector3.new(0, -0.45, 0) + forward * 0.15).Unit
	local finish = start + direction * random(TRAVEL_DISTANCE)

	local star = makeStar()
	star.CFrame = CFrame.lookAt(start, finish)
	star.Parent = container

	local time = random(TRAVEL_TIME)
	local tween = TweenService:Create(
		star,
		TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = CFrame.lookAt(finish, finish + direction), Size = Vector3.one * 0.4 }
	)
	tween:Play()
	Debris:AddItem(star, time + 1)
end

function ShootingStarController.start()
	container = Instance.new("Folder")
	container.Name = "ShootingStars"
	container.Parent = workspace

	task.spawn(function()
		while true do
			local state = AppStore:get()
			local preset = GraphicsPresets[state.quality] or GraphicsPresets.High
			local wait = random(preset.ShootingStarInterval)
			if state.phase == "Title" then
				wait *= TITLE_FREQUENCY_BOOST
			end
			task.wait(wait)
			launch()
		end
	end)
end

return ShootingStarController
