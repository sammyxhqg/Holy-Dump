-- Starfall – Himmelsriss-Stücke "Kürbisnacht" (Halloween; Studio, Edit-Mode).
-- Kürbisfeld-Inseln bei Nacht: dunkle Erde und Stroh, orange leuchtende Kürbisse, krumme
-- Zäune, kahle Bäume mit Laternen, in der Ferne der grinsende Kürbismond. Assets:
-- assets/blender/build_halloween_rift.py (Präfix "Pumpkin", Maße wie die Arena-Rennsets –
-- die Kollisionsformen stehen in levels/kit.luau, PLATFORMS). Als Gegner spuken die
-- Rissgeister des Zwischenhimmels; Schattenwesen, Schützen und Barrieren sind die bekannten.
--
-- Das Thema kommt nur während der Kürbisnacht vor (Config.Halloween, Config.Rifts "Pumpkin").
-- Gleicher Umfang wie der Zwischenhimmel: Start, Ende und 13 Mittelstücke.
--
-- Nutzung: require(<dieses Modul>)(Chunks)   -- Chunks = rifts/chunks.luau .new(Kit, Track)
-- Die Auswahl-Daten (Schwierigkeit, Tags) stehen in Config.RiftChunks.
-- Fehlt ein Plattform-Asset, bricht der Bau mit dessen Namen ab; fehlende Deko (Laterne,
-- Baum, Zaun, Bogen, Kulisse) wird ausgelassen und am Ende genannt.

local V = Vector3.new
local HALF = { S = 7.6, M = 12.3, L = 18.9 }
local GLOW = Color3.fromRGB(255, 160, 70)

local skipped: { [string]: boolean } = {}

-- Deko nur setzen, wenn es das Asset gibt
local function has(kit, name: string): boolean
	if kit.templates[name] then
		return true
	end
	skipped[name] = true
	return false
end

local function deco(kit, name: string, position: Vector3, rotY: number?, scale: number?)
	if has(kit, name) then
		return kit:deco(name, position, rotY, scale)
	end
	return nil
end

local function lamp(kit, position: Vector3, rotY: number?)
	if has(kit, "PumpkinLamp") then
		kit:lamp("PumpkinLamp", position, rotY, GLOW, 20, 1.0)
	end
end

local THEME = {
	Ground = function(kit, size, center, rotY)
		kit:platform("PumpkinIslet" .. size, center, { RotY = rotY, Float = true })
		kit:count("Islet")
	end,
	Half = HALF,
	Steps = { "PumpkinStepDisc", "PumpkinStepStump", "PumpkinStepBlock" },
	StepOptions = { Float = true },
	Mover = "PumpkinMover",
	Faller = "PumpkinFaller",
	Blinker = "PumpkinBlinker",
	Rotor = "PumpkinRotor",
	Patrol = 14,
	-- Sprunghilfe: dicker Kürbis (Ursprung = Oberkante des Polsters, er ragt 3.2 darunter)
	Bouncer = function(kit, spot, height)
		kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height, { Float = true })
	end,
	-- Ausstattung der Inseln: alles am linken Rand bzw. hinten rechts – rechts vorn steht
	-- die Checkpoint-Laterne, die Mitte bleibt zum Laufen frei
	Dress = function(kit, center, half, size, track)
		local index = #track.grounds
		local f, r = track:f(), track:r()
		if size == "L" then
			deco(kit, "PumpkinTree", center + r * (half * 0.7) - f * (half * 0.3), index * 50)
			deco(kit, "PumpkinFence", center - r * (half - 1.4) + f * (half * 0.1), track.heading + 90)
			lamp(kit, center - r * (half * 0.6) - f * (half * 0.55), index * 60)
		elseif size == "M" then
			if index % 2 == 0 then
				lamp(kit, center - r * (half * 0.74), index * 60)
			else
				deco(kit, "PumpkinFence", center - r * (half - 1.4), track.heading + 90)
			end
		end
	end,
}

-- Kulisse in der Ferne: einmal je Stück der Kürbismond, sonst kleine Inseln mit kahlem Baum
local function scenery(t, b)
	local moon = false
	t:backdrop(120, 78, function(position, index, side)
		if index % 3 == 1 and not moon and has(b, "PumpkinBackdrop") then
			moon = true
			-- (Vorderseite +Z: zur Strecke gedreht)
			b:deco("PumpkinBackdrop", position + V(0, 30, 0) + t:r() * side * 46, t.heading - 90 * side, 1.2)
		else
			local far = position + V(0, -10 + (index % 3) * 7, 0)
			b:deco("PumpkinIsletS", far, index * 70, 1.3)
			deco(b, "PumpkinTree", far + t:r() * 2, index * 40, 1.2)
		end
	end)
end

return function(Chunks): string
	local Kit = Chunks.Kit
	table.clear(skipped)
	-- kein Grund für Gerüste: Pendel und obere Seilsterne hängen an einem treibenden Felsen
	local gantry = Kit.gantry
	Kit.gantry = function(self, pivot: Vector3, _halfWidth, _postRadius, rotY: number?)
		self:deco("FloatRock", pivot + V(0, 5.4, 0), rotY, 0.7)
	end

	Chunks:theme("Pumpkin", THEME, {})

	local function build(id: string, define)
		Chunks:build(id, "Pumpkin", function(t, b, gate)
			define(t, b, gate)
			scenery(t, b)
		end)
	end

	build("P_Start", function(t, b)
		t:start("L")
		-- Bogen mit Wimpelkette neben dem Weg, zur Strecke gedreht
		deco(b, "PumpkinArch", V(-14, 0, -6), 90)
		t:steps(2, { Zig = 0 })
		t:checkpoint("M")
	end)

	build("P_End", function(t, b)
		t:steps(3, { Rise = 1 })
		local center = Chunks.chest(b, t)
		deco(b, "PumpkinTree", center + t:r() * 13 - t:f() * 4, 60)
	end)

	-- 1 ------------------------------------------------------------------------------
	build("P_Stumps", function(t)
		t:steps(5, { Names = { "PumpkinStepStump", "PumpkinStepDisc" }, Zig = 3.5, Rise = 0.8 })
		t:ground("S")
		t:steps(3)
		t:checkpoint("M")
	end)

	build("P_Carts", function(t)
		t:movers(2, { Span = 12, Period = 5 })
		t:ground("S")
		t:movers(1, { Mode = "Along", Span = 18, Period = 5 })
		t:checkpoint("M")
	end)

	build("P_Hayride", function(t)
		t:ground("M")
		t:bounceUp(16, "M")
		t:steps(2)
		t:ground("M")
		t:bounceUp(20, "S")
		t:steps(2, { Rise = -2 })
		t:checkpoint("M")
	end)

	-- 2 ------------------------------------------------------------------------------
	build("P_Planks", function(t)
		t:fallers(4)
		t:ground("S")
		t:fallers(4, { Rise = 1.2, Delay = 0.55 })
		t:checkpoint("M")
	end)

	build("P_Lanterns", function(t)
		t:ground("M")
		t:bridge(34, "M")
		-- zwei Tritte im Laternenschein
		t:steps(2, { Light = GLOW })
		t:ground("M")
		t:bridge(40, "M", { Rise = 5 })
		t:checkpoint("M")
	end)

	build("P_Ghosts", function(t, b, gate)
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
	build("P_Wheels", function(t)
		t:rotors(3, { Speed = 34 })
		t:ground("S")
		t:movers(2, { Span = 15, Period = 4 })
		t:rotors(2, { Speed = 44 })
		t:checkpoint("M")
	end)

	build("P_Vines", function(t)
		t:ground("M")
		t:rope(46, "M")
		t:steps(2)
		t:ground("M")
		t:rope(54, "M")
		t:checkpoint("M")
	end)

	build("P_GhostGlass", function(t)
		t:blinkers(4)
		t:ground("S")
		t:steps(3, { Zig = 4.5, Rise = 1 })
		t:blinkers(3, { Period = 3.2 })
		t:checkpoint("M")
	end)

	-- 4 ------------------------------------------------------------------------------
	build("P_Scarecrows", function(t)
		t:steps(2)
		t:crossfire()
		t:steps(3, { Zig = 4 })
		t:enemies(2, "L")
		t:steps(2)
		t:checkpoint("M")
	end)

	build("P_Gale", function(t)
		t:ground("M")
		t:steps(6, { Zig = 5 })
		t:gusts(70, 11)
		t:ground("S")
		t:fallers(3)
		t:gusts(34, 10, true)
		t:checkpoint("M")
	end)

	-- 5 ------------------------------------------------------------------------------
	build("P_Harvest", function(t)
		t:barrier()
		t:enemies(3, "L")
		t:steps(2)
		t:ground("L")
		t:guard(44)
		t:checkpoint("M")
	end)

	build("P_Midnight", function(t, b)
		t:fallers(4, { Delay = 0.45 })
		local rest = t:ground("S")
		Chunks.wisp(b, rest + V(0, 9, 0), t.heading + 180)
		t:blinkers(3, { Period = 2.9 })
		t:movers(3, { Span = 16, Period = 3.6 })
		t:rotors(2, { Speed = 50 })
		t:checkpoint("M")
	end)

	Kit.gantry = gantry
	local summary = Chunks:summary()
	local names = {}
	for name in skipped do
		table.insert(names, name)
	end
	if #names > 0 then
		table.sort(names)
		summary ..= "\nDeko fehlt (ausgelassen): " .. table.concat(names, ", ")
	end
	return summary
end
