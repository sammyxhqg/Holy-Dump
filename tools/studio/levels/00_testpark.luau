-- Grau-Testparcours zum Feintunen der Steuerung (Gameplay-Place, Edit-Mode).
-- Legt ServerStorage.Levels.TestPark an. Für schnelle Tests in
-- Config.Places.StudioTestLevel = "TestPark" setzen (oder "1-1", sobald gebaut).

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local levels = ServerStorage:FindFirstChild("Levels") or Instance.new("Folder")
levels.Name = "Levels"
levels.Parent = ServerStorage
local old = levels:FindFirstChild("TestPark")
if old then
	old:Destroy()
end

local model = Instance.new("Model")
model.Name = "TestPark"
model:SetAttribute("VoidHeight", -40)

local GREY = Color3.fromRGB(150, 145, 200)
local function block(name, size, position, color, tag)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = position
	p.Color = color or GREY
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	if tag then
		CollectionService:AddTag(p, tag)
	end
	return p
end

local function marker(name, position, tag, attrs)
	local p = block(name, Vector3.new(4, 4, 4), position, Color3.fromRGB(255, 220, 90), tag)
	p.CanCollide = false
	p.Transparency = 0.3
	p.Shape = Enum.PartType.Ball
	for k, v in attrs or {} do
		p:SetAttribute(k, v)
	end
	return p
end

-- Start
block("StartPad", Vector3.new(24, 2, 24), Vector3.new(0, 0, 0))
local start = block(
	"Start",
	Vector3.new(4, 1, 4),
	Vector3.new(0, 1.5, 0),
	Color3.fromRGB(120, 255, 160),
	"SF_LevelStart"
)
start.CanCollide = false
start.Transparency = 0.5
start.CFrame = CFrame.lookAt(start.Position, start.Position + Vector3.new(0, 0, -1))

-- Sternbild-Test rechts vom Start: Brücke über die Lücke, auf der Insel
-- Dreieck (Schild) bzw. Pfeil S1 -> S3 -> S2 auf das Ziel dahinter
local function starPoint(id, position)
	local p = block(
		"StarPoint_" .. id,
		Vector3.new(1.6, 1.6, 1.6),
		position,
		Color3.fromRGB(255, 236, 170),
		"SF_StarPoint"
	)
	p.Shape = Enum.PartType.Ball
	p.CanCollide = false
	p:SetAttribute("PointId", id)
	return p
end
starPoint("B1", Vector3.new(10, 5, 0))
starPoint("B2", Vector3.new(50, 5, 0))
block("StarIsland", Vector3.new(24, 2, 24), Vector3.new(60, 0, 0))
starPoint("S1", Vector3.new(54, 5, -6))
starPoint("S2", Vector3.new(66, 5, -6))
starPoint("S3", Vector3.new(60, 5, 8))
block("TargetPillar", Vector3.new(6, 2, 6), Vector3.new(60, 0, 34))
block(
	"ShadowBarrier",
	Vector3.new(6, 8, 2),
	Vector3.new(60, 5, 34),
	Color3.fromRGB(60, 30, 90),
	"SF_ShadowBarrier"
)

-- Laufstrecke mit Sternenstaub
block("Run", Vector3.new(14, 2, 70), Vector3.new(0, 0, -45))
for i = 1, 6 do
	marker("Dust" .. i, Vector3.new(0, 4, -20 - i * 8), "SF_Stardust")
end

-- Lücken: klein (Antippen reicht), groß (halten)
block("GapA", Vector3.new(14, 2, 12), Vector3.new(0, 0, -95))
block("GapB", Vector3.new(14, 2, 12), Vector3.new(0, 0, -122))
-- Stufen
block("Step1", Vector3.new(10, 2, 10), Vector3.new(0, 5, -140))
block("Step2", Vector3.new(10, 2, 10), Vector3.new(0, 10, -155))
-- Hohe Kante: nur mit Doppelsprung
block("HighLedge", Vector3.new(20, 2, 20), Vector3.new(0, 22, -175))
marker("Shard A", Vector3.new(6, 26, -180), "SF_Shard", { ShardId = "A" })
local cp = block(
	"Checkpoint1",
	Vector3.new(6, 1, 6),
	Vector3.new(0, 23.5, -170),
	Color3.fromRGB(255, 200, 80),
	"SF_Checkpoint"
)
cp:SetAttribute("Order", 1)
cp.CanCollide = false

-- Weitsprung-Lücke
block("LongJumpRunway", Vector3.new(14, 2, 40), Vector3.new(0, 22, -205))
block("LongJumpLanding", Vector3.new(16, 2, 20), Vector3.new(0, 22, -268))

-- Bewegliche Plattform
local mover = block(
	"Mover",
	Vector3.new(10, 2, 10),
	Vector3.new(0, 22, -295),
	Color3.fromRGB(110, 200, 255),
	"SF_MovingPlatform"
)
mover:SetAttribute("Offset", Vector3.new(24, 0, 0))
mover:SetAttribute("Period", 4)
block("AfterMover", Vector3.new(14, 2, 14), Vector3.new(24, 22, -320))

-- Fallende Plattformen
for i = 1, 3 do
	local f = block(
		"Faller" .. i,
		Vector3.new(8, 2, 8),
		Vector3.new(24, 22, -335 - i * 11),
		Color3.fromRGB(255, 160, 120),
		"SF_FallingPlatform"
	)
	f:SetAttribute("Delay", 0.6)
	f:SetAttribute("Respawn", 3)
end

-- Sprungpilz zu einer hohen Insel
block("BouncePad", Vector3.new(16, 2, 16), Vector3.new(24, 22, -385))
local bouncer = block(
	"Bouncer",
	Vector3.new(6, 2, 6),
	Vector3.new(24, 24, -385),
	Color3.fromRGB(255, 90, 160),
	"SF_Bouncer"
)
bouncer:SetAttribute("Height", 22)
block("SkyIsland", Vector3.new(18, 2, 18), Vector3.new(24, 44, -405))
marker("Shard B", Vector3.new(24, 48, -410), "SF_Shard", { ShardId = "B" })

-- Gefahr
local spikes = block(
	"Spikes",
	Vector3.new(14, 1, 6),
	Vector3.new(24, 45.5, -420),
	Color3.fromRGB(80, 30, 60),
	"SF_KillZone"
)
spikes.CanCollide = false

-- Ziel
block("GoalPad", Vector3.new(20, 2, 20), Vector3.new(24, 44, -440))
local goal =
	block("Goal", Vector3.new(6, 10, 2), Vector3.new(24, 50, -445), Color3.fromRGB(255, 230, 120), "SF_Goal")
goal.CanCollide = false
goal.Transparency = 0.4
marker("Message", Vector3.new(34, 48, -440), "SF_Message")
marker("Shard C", Vector3.new(14, 48, -440), "SF_Shard", { ShardId = "C" })

-- Schatten-Platzhalter (bis die Blender-Modelle da sind)
local function shadowCreature(name, position, patrol)
	local m = Instance.new("Model")
	m.Name = name
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(4.4, 4.4, 4.4)
	body.Color = Color3.fromRGB(38, 22, 66)
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.Position = position
	body.Parent = m
	for i, x in { -0.8, 0.8 } do
		local eye = Instance.new("Part")
		eye.Name = "Eye" .. i
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(0.8, 0.8, 0.8)
		eye.Color = Color3.fromRGB(255, 120, 190)
		eye.Material = Enum.Material.Neon
		eye.Anchored = true
		eye.CanCollide = false
		eye.Position = position + Vector3.new(x, 0.6, -2)
		eye.Parent = m
	end
	m.PrimaryPart = body
	m:SetAttribute("Patrol", patrol)
	CollectionService:AddTag(m, "SF_Enemy")
	m.Parent = model
	return m
end
shadowCreature("Shadow1", Vector3.new(0, 3.2, -50), 14)

local spitter = block(
	"Spitter",
	Vector3.new(3, 3, 3),
	Vector3.new(60, 3.5, -40),
	Color3.fromRGB(38, 22, 66),
	"SF_ShadowSpitter"
)
spitter.CFrame = CFrame.lookAt(spitter.Position, spitter.Position + Vector3.new(0, 0, 1))
spitter:SetAttribute("Interval", 3)

model.Parent = levels

-- Standard-Baseplate/SpawnLocation des leeren Place entfernen
for _, name in { "Baseplate", "SpawnLocation" } do
	local inst = workspace:FindFirstChild(name)
	if inst then
		inst:Destroy()
	end
end

return "TestPark gebaut: " .. #model:GetChildren() .. " Teile"
