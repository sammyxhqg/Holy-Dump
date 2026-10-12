-- Starfall – Himmelsriss-Stücke "Zwischenhimmel" und die Arenen der Riss-Wächter (Studio, Edit-Mode).
-- Ein Thema, das es nur in den Rissen gibt: schwebende Inseln aus Mondstein im
-- violett-blauen Nichts, gläserne Sternbrücken, Sternenstaub-Fälle, die nach oben fließen,
-- zerbrochene Sternbilder als Kulisse. Assets: assets/blender/build_between.py.
-- Hier leben auch die Riss-Gegner: Rissgeister (gleiten durch alles hindurch) und
-- Sternenfresser (verschlucken Sternpunkte, wenn man trödelt).
--
-- Nutzung: require(<dieses Modul>)(Chunks)   -- Chunks = rifts/chunks.luau .new(Kit, Track)
-- Die Auswahl-Daten (Schwierigkeit, Tags) stehen in Config.RiftChunks.

local CollectionService = game:GetService("CollectionService")

local V = Vector3.new
local HALF = { S = 7.5, M = 12.2, L = 18.8 }
local FALL = Color3.fromRGB(150, 220, 255)

-- Splitter, die neben einem Bodenstück treiben und sacht wippen
local function floaters(kit, center: Vector3, half: number, seed: number)
	local random = Random.new(seed)
	for index = 1, random:NextInteger(2, 4) do
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = half + random:NextNumber(4, 13)
		local position = center
			+ V(math.cos(angle), 0, math.sin(angle)) * distance
			+ V(0, random:NextNumber(-10, 7), 0)
		local shard = kit:deco(
			if index % 2 == 0 then "FloatShardB" else "FloatShardA",
			position,
			random:NextInteger(0, 359),
			random:NextNumber(0.8, 1.5)
		)
		CollectionService:AddTag(shard, "SF_Bob")
		shard:SetAttribute("BobHeight", random:NextNumber(0.6, 1.6))
		shard:SetAttribute("BobSpeed", random:NextNumber(0.1, 0.2))
		shard.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end
end

-- Sternenstaub steigt in einer Säule nach oben (über einem Aufwind)
local function fallParticles(kit, foot: Vector3, height: number)
	local part = Instance.new("Part")
	part.Name = "StardustRise"
	part.Size = V(4, 1, 4)
	part.Position = foot + V(0, 1, 0)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = kit.folders.Deco
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxassetid://99641343140020"
	emitter.Color = ColorSequence.new(FALL, Color3.fromRGB(255, 230, 170))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.4, 0.9),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(height / 16, height / 12)
	emitter.Speed = NumberRange.new(12, 16)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.SpreadAngle = Vector2.new(6, 6)
	emitter.Rate = 26
	emitter.Parent = part
	CollectionService:AddTag(emitter, "SF_Particle")
end

local THEME = {
	Ground = function(kit, size, center, rotY)
		local radius = HALF[size]
		kit:asset(
			"BetweenIslet" .. size,
			CFrame.new(center) * CFrame.Angles(0, math.rad(rotY or 0), 0),
			kit.folders.Ground
		)
		kit:collider(
			Enum.PartType.Cylinder,
			V(3, radius * 2 * 0.95, radius * 2 * 0.95),
			CFrame.new(center - V(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		)
		floaters(kit, center, radius, math.floor(center.X * 11 + center.Z * 5 + center.Y * 3))
		kit:count("Islet")
	end,
	Half = HALF,
	Steps = { "GlassStep", "StarTile", "ShardStep", "PrismBlock" },
	StepOptions = { Float = true },
	Mover = "OrbitDisc",
	Faller = "FractureSlab",
	Blinker = "PhaseTile",
	Rotor = "RingWheel",
	Patrol = 14,
	-- Sprunghilfe: Kristallknospe (Ursprung = Oberkante, sie ragt 3.2 unter die Kante)
	Bouncer = function(kit, spot, height)
		kit:bouncer("NovaBud", spot + V(0, 3.2, 0), height, { Float = true })
	end,
	Dress = function(kit, center, half, size, track)
		local index = #track.grounds
		if size == "L" then
			kit:deco("CrystalTree", center + track:r() * (half * 0.68) - track:f() * (half * 0.2), index * 50)
			kit:deco("BetweenRuin", center - track:r() * (half * 0.72) + track:f() * (half * 0.1), index * 70)
		elseif size == "M" then
			if index % 2 == 0 then
				kit:lamp("VoidLamp", center - track:r() * (half * 0.74), index * 60, FALL, 20, 0.9)
			else
				kit:deco("BetweenSpire", center + track:r() * (half * 0.72), index * 40, 0.7)
			end
		end
	end,
}

-- Kulisse in der Ferne: Kristallnadeln auf treibenden Splittern, ab und zu ein zerbrochenes Sternbild
local function scenery(t, b)
	t:backdrop(120, 74, function(position, index, side)
		if index % 3 == 1 then
			b:backdrop(
				"BrokenConstellation",
				position + V(0, 26 + (index % 2) * 10, 0) + t:r() * side * 40,
				90 * side,
				1.3
			)
		else
			local far = position + V(0, -8 + (index % 3) * 6, 0)
			b:backdrop("FloatShardB", far, index * 70, 3.4)
			b:deco("BetweenSpire", far + V(0, 5.5, 0), index * 40, 1.4)
		end
	end)
end

return function(Chunks): string
	local Kit = Chunks.Kit
	-- kein Grund für Gerüste: Pendel und obere Seilsterne hängen an einem treibenden Splitter
	local gantry = Kit.gantry
	Kit.gantry = function(self, pivot: Vector3, _halfWidth, _postRadius, rotY: number?)
		self:deco("FloatShardB", pivot + V(0, 4.6, 0), rotY, 1.6)
	end

	Chunks:theme("Between", THEME, {})

	local function build(id: string, define)
		Chunks:build(id, "Between", function(t, b, gate)
			define(t, b, gate)
			scenery(t, b)
		end)
	end

	build("B_Start", function(t, b)
		t:start("L")
		b:deco("RiftArchway", V(0, 0, -15), 0)
		t:steps(2, { Zig = 0 })
		t:checkpoint("M")
	end)

	build("B_End", function(t, b)
		t:steps(3, { Rise = 1 })
		Chunks.chest(b, t)
	end)

	-- 1 ------------------------------------------------------------------------------
	build("B_Shards", function(t)
		t:steps(5, { Names = { "ShardStep", "GlassStep" }, Zig = 4, Rise = 1 })
		t:ground("S")
		t:steps(3)
		t:checkpoint("M")
	end)

	build("B_Glass", function(t)
		t:ground("M")
		-- gläserne Sternbrücke: ein langer fester Steg, dann eine, die man selbst zieht
		t:steps(1, { Names = { "GlassBridge" }, Zig = 0, Gap = 3 })
		t:ground("M", { Gap = 3 })
		t:bridge(36, "M")
		t:steps(2)
		t:checkpoint("M")
	end)

	build("B_Falls", function(t, b)
		t:ground("M")
		local foot = t:at(-3.5)
		t:updraftUp(18, "M")
		b:deco("StardustFall", foot, t.heading)
		fallParticles(b, foot, 24)
		t:steps(2)
		t:ground("M")
		foot = t:at(-3.5)
		t:updraftUp(24, "S")
		b:deco("StardustFall", foot, t.heading + 90)
		fallParticles(b, foot, 30)
		t:steps(2, { Rise = -2 })
		t:checkpoint("M")
	end)

	-- 2 ------------------------------------------------------------------------------
	build("B_Orbit", function(t)
		t:movers(3, { Span = 14, Period = 4.6 })
		t:ground("S")
		t:movers(1, { Mode = "Lift", Span = 14, Period = 5 })
		t:checkpoint("M")
	end)

	build("B_Flicker", function(t)
		t:blinkers(4)
		t:ground("S")
		t:fallers(4)
		t:checkpoint("M")
	end)

	build("B_Wisps", function(t, b, gate)
		local first = t:ground("L")
		Chunks.wisp(b, first + t:r() * 9 + V(0, 5, 0), t.heading + 180)
		t:steps(4, { Zig = 5 })
		local second = t:ground("M")
		gate.from(5, function()
			Chunks.wisp(b, second - t:r() * 7 + V(0, 5, 0), t.heading + 180)
		end)
		t:steps(3)
		t:checkpoint("M")
	end)

	-- 3 ------------------------------------------------------------------------------
	build("B_Ladder", function(t)
		t:ground("M")
		t:bounceUp(18, "S")
		t:bounceUp(18, "S")
		t:steps(3, { Rise = 2 })
		t:ground("M")
		t:bounceUp(20, "M")
		t:checkpoint("M")
	end)

	build("B_Tether", function(t)
		t:ground("M")
		t:rope(48, "M")
		t:steps(2)
		t:ground("M")
		t:rope(56, "M")
		t:checkpoint("M")
	end)

	build("B_Rings", function(t)
		t:rotors(3, { Speed = 36 })
		t:ground("S")
		t:movers(2, { Span = 16, Period = 3.8 })
		t:rotors(2, { Speed = 46 })
		t:checkpoint("M")
	end)

	-- 4 ------------------------------------------------------------------------------
	build("B_Eater", function(t, b)
		local first = t:ground("M")
		-- (seitlich hinten: am Rand stehen Laterne oder Kristall des Bodenstücks)
		Chunks.eater(b, first - t:r() * 5.5 - t:f() * 5.5, t.heading + 180)
		t:bridge(40, "M")
		t:steps(2)
		local second = t:ground("M")
		Chunks.eater(b, second + t:r() * 5.5 - t:f() * 5.5, t.heading + 180)
		t:bridge(46, "M", { Rise = 5 })
		t:checkpoint("M")
	end)

	build("B_Storm", function(t)
		t:ground("M")
		t:steps(6, { Zig = 5 })
		t:gusts(70, 11)
		t:ground("S")
		t:blinkers(3, { Period = 3 })
		t:gusts(40, 10, true)
		t:checkpoint("M")
	end)

	-- 5 ------------------------------------------------------------------------------
	build("B_Mirror", function(t)
		t:steps(2)
		t:crossfire()
		t:steps(3, { Zig = 4 })
		t:barrier()
		t:ground("L")
		t:guard(44)
		t:checkpoint("M")
	end)

	build("B_Fracture", function(t, b)
		t:fallers(5, { Delay = 0.45 })
		t:blinkers(3, { Period = 2.8 })
		local rest = t:ground("S")
		Chunks.wisp(b, rest + V(0, 9, 0), t.heading + 180)
		t:fallers(4, { Delay = 0.4, Rise = 1.5 })
		t:steps(3, { Names = { "ShardStep" }, Zig = 5 })
		t:checkpoint("M")
	end)

	-- Arenen der Riss-Wächter: kleines Vorfeld mit Checkpoint, dann die Arena ---------------
	Chunks:build("A_Warden", "Between", function(t, b)
		t:steps(2, { Zig = 0 })
		t:checkpoint("M")
		Chunks.arena(b, t, "WardenArena", "Warden")
	end)

	Chunks:build("A_Devourer", "Between", function(t, b)
		t:steps(2, { Zig = 0 })
		t:checkpoint("M")
		Chunks.arena(b, t, "DevourerArena", "Devourer")
	end)

	Kit.gantry = gantry
	return Chunks:summary()
end
