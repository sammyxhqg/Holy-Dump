-- Starfall – Himmelsriss-Stücke "Glühwiesen-Risse" (Studio, Edit-Mode).
-- Die Bausteine von Welt 1, aber verfremdet: nichts steht mehr auf Stützen – Inseln und
-- Blüten schweben, das Gras ist ins Violette gekippt, durch den Boden ziehen sich leuchtende
-- Risse, um die Inseln treiben Felsbrocken. Jedes Stück endet mit einem Checkpoint.
--
-- Nutzung: require(<dieses Modul>)(Chunks)   -- Chunks = rifts/chunks.luau .new(Kit, Track)
-- Die Auswahl-Daten (Schwierigkeit, Tags) stehen in Config.RiftChunks.

local CollectionService = game:GetService("CollectionService")

local V = Vector3.new
local RIFT = Color3.fromRGB(196, 120, 255)

-- Leuchtender Riss quer über ein Bodenstück: ein paar gezackte Neon-Streifen
local function crack(kit, center: Vector3, half: number, seed: number)
	local random = Random.new(seed)
	local angle = random:NextNumber(0, math.pi)
	local point = center + V(math.cos(angle), 0, math.sin(angle)) * (-half * 0.7)
	local pieces = random:NextInteger(3, 5)
	local step = half * 1.4 / pieces
	for _ = 1, pieces do
		local turn = angle + random:NextNumber(-0.7, 0.7)
		local direction = V(math.cos(turn), 0, math.sin(turn))
		local nextPoint = point + direction * step
		local part = Instance.new("Part")
		part.Name = "RiftCrack"
		part.Size = V(random:NextNumber(0.35, 0.7), 0.12, step + 0.3)
		part.CFrame = CFrame.lookAt((point + nextPoint) / 2 + V(0, 0.34, 0), nextPoint + V(0, 0.34, 0))
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = RIFT
		part.Parent = kit.folders.Deco
		point = nextPoint
	end
	local light = Instance.new("PointLight")
	light.Color = RIFT
	light.Range = half * 1.2
	light.Brightness = 0.9
	light.Shadows = false
	-- Lichtquelle an einem eigenen unsichtbaren Teil, damit sie mit dem Stück wandert
	local glow = Instance.new("Part")
	glow.Name = "RiftGlow"
	glow.Size = Vector3.one
	glow.Transparency = 1
	glow.Position = center + V(0, 2, 0)
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanQuery = false
	glow.CanTouch = false
	glow.Parent = kit.folders.Deco
	light.Parent = glow
end

-- Felsbrocken, die neben einem Bodenstück treiben und sacht wippen
local function floaters(kit, center: Vector3, half: number, seed: number)
	local random = Random.new(seed)
	for _ = 1, random:NextInteger(1, 3) do
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = half + random:NextNumber(5, 12)
		local position = center
			+ V(math.cos(angle), 0, math.sin(angle)) * distance
			+ V(0, random:NextNumber(-9, 5), 0)
		local rock = kit:deco("RockA", position, random:NextInteger(0, 359), random:NextNumber(0.6, 1.3))
		if rock then
			CollectionService:AddTag(rock, "SF_Bob")
			rock:SetAttribute("BobHeight", random:NextNumber(0.6, 1.4))
			rock:SetAttribute("BobSpeed", random:NextNumber(0.12, 0.22))
			rock.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		end
	end
end

local THEME = {
	Ground = function(kit, size, center, rotY)
		kit:islet(size, center, rotY)
		local seed = math.floor(center.X * 13 + center.Z * 7 + center.Y * 3)
		local half = if size == "S" then 7.5 elseif size == "M" then 12.2 else 18.8
		if size ~= "S" then
			crack(kit, center, half * 0.8, seed)
		end
		floaters(kit, center, half, seed + 1)
	end,
	Half = { S = 7.5, M = 12.2, L = 18.8 },
	Steps = { "CloverPlatform", "DaisyStepL", "MossStump", "DaisyStepS", "GlowShroomM" },
	StepOptions = { Float = true },
	Mover = "LilyPad",
	Faller = "PetalPlatform",
	Blinker = "BlinkLeaf",
	Rotor = "SpinBloom",
	Deco = { "DewBlade", "GrassTuftA", "GlowGrass", "MorningBloom", "GlowGrass", "StarShardPile" },
	Patrol = 14,
	Dress = function(kit, center, half, size, track)
		if size == "L" then
			kit:deco("TreeStar", center + track:r() * (half * 0.72) - track:f() * (half * 0.25), 40, 0.9)
		end
	end,
}

-- Verfremdete Farben: Gras kippt ins Blauviolette, die Leuchtspitzen ins Magenta
local OPTIONS = {
	Tint = {
		MeadowGrass = Color3.fromRGB(150, 170, 255),
		GlowTip = Color3.fromRGB(255, 130, 240),
		MornLeaf = Color3.fromRGB(170, 190, 255),
	},
}

return function(Chunks): string
	-- In Rissen gibt es keinen Grund, auf dem ein Gerüst stehen könnte: Pendel und obere
	-- Seilsterne hängen an einem treibenden Felsen
	local Kit = Chunks.Kit
	local gantry = Kit.gantry
	Kit.gantry = function(self, pivot: Vector3, _halfWidth, _postRadius, rotY: number?)
		self:deco("FloatRock", pivot + V(0, 5.4, 0), rotY, 0.7)
	end

	Chunks:theme("Meadow", THEME, OPTIONS)

	Chunks:build("M_Start", "Meadow", function(t, b)
		t:start("L")
		b:deco("StoneArch", V(0, 0, -15), 0, 0.9)
		t:steps(2, { Zig = 0 })
		t:checkpoint("M")
	end)

	Chunks:build("M_End", "Meadow", function(t, b)
		t:steps(3, { Rise = 1 })
		local center = Chunks.chest(b, t)
		b:deco("TreeRound", center + t:r() * 13 - t:f() * 4, 60)
	end)

	-- 1 ------------------------------------------------------------------------------
	Chunks:build("M_Petals", "Meadow", function(t)
		t:steps(4, { Rise = 1 })
		t:ground("S")
		t:steps(3, { Zig = 4 })
		t:checkpoint("M")
	end)

	Chunks:build("M_Drift", "Meadow", function(t)
		t:movers(2, { Span = 12, Period = 5 })
		t:ground("S")
		t:movers(1, { Mode = "Along", Span = 20, Period = 5 })
		t:checkpoint("M")
	end)

	Chunks:build("M_Shrooms", "Meadow", function(t)
		t:ground("M")
		t:bounceUp(16, "M")
		t:steps(2)
		t:ground("M")
		t:bounceUp(22, "S")
		t:steps(2, { Rise = -2 })
		t:checkpoint("M")
	end)

	-- 2 ------------------------------------------------------------------------------
	Chunks:build("M_Bridge", "Meadow", function(t)
		t:ground("M")
		t:bridge(34, "M")
		t:steps(2)
		t:ground("M")
		t:bridge(42, "M", { Rise = 6 })
		t:steps(2)
		t:checkpoint("M")
	end)

	Chunks:build("M_Crumble", "Meadow", function(t)
		t:fallers(4)
		t:ground("S")
		t:fallers(5, { Rise = 1.5, Delay = 0.5 })
		t:checkpoint("M")
	end)

	Chunks:build("M_Patrol", "Meadow", function(t, b, gate)
		t:enemies(2, "L")
		t:steps(3)
		local center = t:enemies(1, "M")
		gate.from(4, function()
			b:spitter(center + t:r() * 8, t.heading + 180, 2.4, 0.5)
		end)
		t:steps(2)
		t:checkpoint("M")
	end)

	-- 3 ------------------------------------------------------------------------------
	Chunks:build("M_Blink", "Meadow", function(t)
		t:blinkers(4)
		t:ground("S")
		t:blinkers(4, { Period = 3.2, Rise = 1 })
		t:checkpoint("M")
	end)

	Chunks:build("M_Rope", "Meadow", function(t)
		t:ground("M")
		t:rope(46, "M")
		t:steps(2)
		t:ground("M")
		t:rope(54, "M")
		t:checkpoint("M")
	end)

	Chunks:build("M_Spin", "Meadow", function(t)
		t:rotors(3)
		t:ground("S")
		t:sweeper(70)
		t:rotors(2, { Speed = 44 })
		t:checkpoint("M")
	end)

	-- 4 ------------------------------------------------------------------------------
	Chunks:build("M_Volley", "Meadow", function(t)
		t:steps(2)
		t:crossfire()
		t:steps(3, { Zig = 4 })
		t:crossfire({ Interval = 2.8 })
		t:checkpoint("M")
	end)

	Chunks:build("M_Gale", "Meadow", function(t)
		t:ground("M")
		t:tailwind(3)
		t:ground("S")
		t:steps(5, { Zig = 5 })
		t:gusts(62, 10)
		t:checkpoint("M")
	end)

	-- 5 ------------------------------------------------------------------------------
	Chunks:build("M_Gauntlet", "Meadow", function(t)
		t:barrier()
		t:enemies(3, "L")
		t:steps(2)
		t:ground("L")
		t:guard(44)
		t:checkpoint("M")
	end)

	Chunks:build("M_Chaos", "Meadow", function(t)
		t:blinkers(3, { Period = 3 })
		t:ground("S")
		t:movers(3, { Span = 16, Period = 3.6 })
		t:fallers(4, { Delay = 0.45 })
		t:rotors(2, { Speed = 50 })
		t:checkpoint("M")
	end)

	Kit.gantry = gantry
	return Chunks:summary()
end
