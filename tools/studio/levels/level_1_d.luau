-- Speziallevel 1-D "Drachenflug" (Glühwiesen, ~4–5 Min.). Polarlicht-Nacht
-- hoch über dem Wolkenmeer: alte Drachenhorste auf Felsnadeln, dazwischen weiter Himmel.
-- Wer durch ein Drachentor geht, wird zum Sternbild-Drachen (Config.DragonFlight) und
-- fliegt die Strecke bis zum nächsten Horst. Allein spielbar; gemeinsam fliegt jeder
-- seinen eigenen Drachen.
--   Sternenringe (Sternenstaub), Felsnadeln zum Umfliegen, Schattenwände (Sternenfeuer),
--   schwebende Schattenwesen, Spucker im Kreuzfeuer und Schattenfronten (nur mit Schild).
--   Himmelstore sind Checkpoints im Flug.
-- Drei Strecken: 1 Wolkental (fliegen lernen, Feuer), 2 Schattenschwarm (Schild),
-- 3 Sternensturm (alles zusammen). Scherben: A hoch über der ersten Strecke, B hinter
-- einer Schattenwand abseits der zweiten, C im Tiefflug knapp über den Wolken der dritten.

return function(Kit, _Track)
	local V = Vector3.new
	local ROCK = Color3.fromRGB(96, 122, 168)
	local b = Kit.new("1-D", {
		VoidHeight = -86,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(206, 240, 240),
			SeaBase = Color3.fromRGB(40, 92, 120),
			Support = "SupportRock",
			SupportColor = ROCK,
		},
	})
	local LAMP = Color3.fromRGB(150, 240, 225)
	local ISLES = {
		"TwinBloomIsle",
		"MoonArchIsle",
		"KiteDeckIsle",
		"StarWellIsle",
		"LanternStumpIsle",
		"SeedBasketIsle",
		"DragonRoostIsle",
		"HangingNestIsle",
	}
	local order = 0 -- Checkpoints
	local scenery = 0

	local function dir(heading: number): (Vector3, Vector3)
		local a = math.rad(heading)
		return V(-math.sin(a), 0, -math.cos(a)), V(math.cos(a), 0, -math.sin(a))
	end

	-- Drachenhorst: große Insel mit Laternen und Kristallen
	local function roost(center: Vector3, heading: number, avoid: Vector3?)
		local f, r = dir(heading)
		b:platform("NightIsletL", center, { RotY = heading })
		b:scatter(
			center,
			11,
			17,
			{ "GlowGrass", "StarFlower", "StarShardPile", "GlowGrass" },
			12,
			center.Z + 3,
			avoid,
			12
		)
		for _, side in { -1, 1 } do
			b:lamp("CrookedLamp", center + r * (side * 14) - f * 4, heading + side * 70, LAMP, 22, 1)
			b:deco("StarCrystalTree", center + r * (side * 15.5) + f * 7, heading + side * 40, 0.75)
		end
	end

	-- Eine Flugstrecke: vom Tor (gate) in Richtung heading. P(d, x, y) = Punkt d Studs
	-- voraus, x nach rechts, y über dem Tor. Liefert die Bauhelfer der Strecke.
	local function leg(gateId: string, gate: Vector3, heading: number)
		local f, r = dir(heading)
		local self = {}
		local function P(d: number, x: number?, y: number?): Vector3
			return gate + f * d + r * (x or 0) + V(0, y or 0, 0)
		end
		self.P = P

		function self.ring(d: number, x: number?, y: number?, scale: number?, dust: number?)
			b:starRing(P(d, x, y), heading, scale, dust)
		end

		-- Kette aus Ringen: path(i) -> x, y für den i-ten Ring
		function self.rings(d: number, count: number, spacing: number, path: (number) -> (number, number))
			for index = 1, count do
				local x, y = path(index)
				b:starRing(P(d + (index - 1) * spacing, x, y), heading)
			end
		end

		-- Felsnadel (top = y über dem Tor), obenauf ein Kristall
		function self.spire(d: number, x: number, y: number, radius: number?)
			local top = P(d, x, y)
			b:spire(top, radius or 6, ROCK)
			b:deco("CrystalSpire", top, d * 7, 1.6)
		end

		-- Slalom: Nadeln abwechselnd links und rechts, dazwischen Ringe auf der Ideallinie
		function self.slalom(d: number, count: number, spacing: number, y: number, swing: number?)
			local s = swing or 26
			for index = 1, count do
				local side = if index % 2 == 0 then 1 else -1
				self.spire(d + (index - 1) * spacing, side * s, y + 46 + (index % 3) * 10, 6.5)
				self.ring(d + (index - 0.5) * spacing, side * s * 0.15, y + (index % 2) * 6)
			end
		end

		-- Schattenwand quer im Weg, dahinter ein Ring mit Sternenstaub als Lohn
		function self.wall(d: number, x: number?, y: number?, ringBehind: boolean?)
			local center = P(d, x, y)
			b:barrier(center - V(0, 13.5, 0), heading, 3)
			if ringBehind ~= false then
				b:starRing(P(d + 34, x, y), heading, 1, 5)
			end
		end

		-- Schwebende Schattenwesen, die quer pendeln (versetzt in Höhe und Takt)
		function self.swarm(d: number, y: number, count: number, patrol: number?)
			for index = 1, count do
				local side = if index % 2 == 0 then 1 else -1
				b:skyEnemy(
					P(d + (index - 1) * 26, side * 8, y + (index - (count + 1) / 2) * 16),
					heading + side * 90,
					patrol or 70,
					13 + index * 2,
					2.4
				)
			end
		end

		-- Kreuzfeuer: zwei Spucker auf Felsnadeln links und rechts schießen quer über den Weg
		function self.crossfire(d: number, y: number, gap: number?)
			local g = gap or 46
			for index, side in { -1, 1 } do
				local top = P(d + (index - 1) * 38, side * g, y - 5)
				b:spire(top, 5.5, ROCK)
				local spitter = b:spitter(top, heading + side * 90, 1.25, (index - 1) * 0.6)
				spitter:SetAttribute("Range", g * 2 + 30)
				spitter:SetAttribute("OrbSpeed", 40)
			end
		end

		-- Schattenfront: nur mit Schild zu durchfliegen. Ringe davor und dahinter zeigen den Weg.
		-- (die Wand reicht von unter den Wolken bis über die Flugdecke, breiter als die Strecke)
		function self.storm(d: number, y: number)
			b:stormFront(P(d, 0, 40), heading, 420, 280, 44)
			self.ring(d - 70, 0, y)
			self.ring(d + 62, 0, y)
		end

		-- Himmelstor: Checkpoint im Flug
		function self.checkpoint(d: number, y: number)
			order += 1
			b:skyGate(P(d, 0, y), heading, order, gateId)
			b:dustLine(P(d - 14, 0, y), P(d + 14, 0, y), 3)
		end

		-- Kulisse: alte Horste auf Felsnadeln links und rechts der Strecke
		function self.scenery(from: number, to: number, spacing: number)
			local d = from
			while d <= to do
				for _, side in { -1, 1 } do
					scenery += 1
					local name = ISLES[(scenery - 1) % #ISLES + 1]
					local scale = 1.5 + (scenery % 3) * 0.35
					local spot =
						P(d + (scenery % 4) * 30, side * (132 + (scenery % 3) * 22), -14 + (scenery % 5) * 13)
					b:deco(name, spot, scenery * 47, scale)
					b:spire(spot - V(0, 8.5 * scale, 0), 5 * scale, ROCK)
				end
				d += spacing
			end
		end

		return self
	end

	-- Insel zwischen zwei Strecken: Landeplatz, Checkpoint, nächstes Drachentor.
	-- Liefert die Position des Tors.
	local function waypoint(
		center: Vector3,
		arriveHeading: number,
		departHeading: number,
		fromGate: string
	): Vector3
		local fIn, rIn = dir(arriveHeading)
		local fOut = dir(departHeading)
		roost(center, departHeading)
		b:dragonLanding(center - fIn * 8, arriveHeading, fromGate)
		order += 1
		b:checkpoint(center + rIn * 11, arriveHeading - 90, order)
		b:dustLine(center - fIn * 2 + V(0, 2.5, 0), center + fOut * 8 + V(0, 2.5, 0), 4)
		return center + fOut * 11.5
	end

	---------------------------------------------------------------------------------------
	-- Start: der erste Horst
	---------------------------------------------------------------------------------------
	local H1 = 0
	local startCenter = V(0, 0, 0)
	roost(startCenter, H1, startCenter + V(0, 0, 16))
	b:start(startCenter + V(0, 0, 11), H1)
	b:dustLine(V(0, 2.5, 6), V(0, 2.5, -6), 4)
	b:deco("DragonRoostIsle", V(-42, -6, -8), 30, 1.8)
	b:spire(V(-42, -21, -8), 9, ROCK)
	local gate1 = startCenter + V(0, 0, -11.5)

	---------------------------------------------------------------------------------------
	-- Strecke 1: Wolkental – fliegen lernen, erstes Sternenfeuer
	---------------------------------------------------------------------------------------
	local L1 = 2500
	local f1 = dir(H1)
	local islandB = gate1 + f1 * L1 + V(0, 16, 0)
	b:dragonGate(gate1, H1, "G1", islandB)
	local a = leg("G1", gate1, H1)
	-- abheben und geradeaus: die ersten Ringe liegen auf der Steigbahn
	a.rings(70, 4, 80, function(i)
		return 0, 16 + i * 5
	end)
	-- sanfte Kurven
	a.rings(400, 5, 85, function(i)
		return math.sin(i * 1.3) * 34, 34 + math.cos(i * 1.1) * 8
	end)
	-- steigen und sinken
	a.rings(840, 4, 80, function(i)
		return 0, if i % 2 == 0 then 58 else 22
	end)
	a.slalom(1180, 5, 76, 26)
	a.checkpoint(1590, 30)
	-- erste Schattenwand: Felsnadeln links und rechts lassen nur den Weg hindurch
	a.spire(1700, -40, 84, 9)
	a.spire(1700, 40, 84, 9)
	a.ring(1650, 0, 30)
	a.wall(1700, 0, 30)
	-- Scherbe A: hoch oben, eine Ringleiter führt hinauf
	a.rings(1800, 3, 60, function(i)
		return -34, 40 + i * 20
	end)
	b:shard(a.P(1990, -34, 108), "A")
	b:dustLine(a.P(1970, -34, 104), a.P(2010, -34, 104), 3)
	-- unten geht die Strecke weiter
	a.rings(1830, 3, 80, function(i)
		return 22, 30 - i * 3
	end)
	a.swarm(2090, 30, 2, 60)
	a.wall(2200, 18, 34)
	a.rings(2290, 2, 80, function(i)
		return 8 - i * 4, 34 - i * 4
	end)
	a.scenery(160, 2300, 300)

	---------------------------------------------------------------------------------------
	-- Strecke 2: Schattenschwarm – der Schild
	---------------------------------------------------------------------------------------
	local H2 = 32
	local gate2 = waypoint(islandB, H1, H2, "G1")
	local L2 = 2800
	local f2 = dir(H2)
	local islandC = gate2 + f2 * L2 + V(0, 18, 0)
	b:dragonGate(gate2, H2, "G2", islandC)
	local c = leg("G2", gate2, H2)
	c.rings(70, 3, 85, function(i)
		return 0, 14 + i * 6
	end)
	-- Kreuzfeuer: mit Schild hindurch (oder zwischen den Kugeln)
	c.ring(330, 0, 34)
	c.crossfire(390, 34)
	c.ring(480, 0, 34)
	c.crossfire(560, 40, 40)
	c.rings(650, 3, 80, function(i)
		return math.sin(i * 1.6) * 28, 38 + i * 4
	end)
	-- die erste Schattenfront
	c.storm(980, 44)
	c.checkpoint(1100, 44)
	c.swarm(1200, 44, 3, 80)
	c.slalom(1330, 4, 80, 30, 30)
	-- Scherbe B: abseits links hinter einer Schattenwand
	b:dustLine(c.P(1650, -18, 36), c.P(1700, -52, 36), 4)
	c.wall(1740, -64, 36, false)
	b:shard(c.P(1772, -64, 36), "B")
	c.rings(1690, 3, 85, function(i)
		return 14 + i * 4, 36 + i * 3
	end)
	c.crossfire(1960, 44, 44)
	c.ring(2040, 0, 44)
	-- Schattenfront, direkt dahinter eine Wand: Schild, dann Feuer
	c.storm(2170, 46)
	c.wall(2330, 0, 46)
	c.swarm(2450, 40, 2, 70)
	c.rings(2520, 3, 75, function(i)
		return 0, 42 - i * 6
	end)
	c.scenery(200, 2600, 320)

	---------------------------------------------------------------------------------------
	-- Strecke 3: Sternensturm – alles zusammen, hinauf und im Tiefflug über die Wolken
	---------------------------------------------------------------------------------------
	local H3 = -20
	local gate3 = waypoint(islandC, H2, H3, "G2")
	local L3 = 3000
	local f3 = dir(H3)
	local islandD = gate3 + f3 * L3 + V(0, -10, 0)
	b:dragonGate(gate3, H3, "G3", islandD)
	local d = leg("G3", gate3, H3)
	-- Ringspirale hinauf
	d.rings(70, 6, 75, function(i)
		return math.sin(i * 1.05) * 30, 12 + i * 13
	end)
	d.storm(600, 86)
	d.wall(730, -30, 86, false)
	d.wall(730, 0, 86)
	d.wall(730, 30, 86, false)
	d.swarm(860, 80, 3, 90)
	d.checkpoint(1000, 70)
	-- hinunter in den Tiefflug
	d.rings(1090, 4, 80, function(i)
		return math.sin(i * 1.4) * 20, 62 - i * 22
	end)
	d.slalom(1430, 5, 78, -34, 28)
	-- Scherbe C: ganz unten, knapp über den Wolken
	b:dustLine(d.P(1790, 14, -34), d.P(1840, 40, -50), 4)
	d.ring(1870, 46, -56)
	b:shard(d.P(1870, 46, -56), "C")
	d.crossfire(1860, -28, 40)
	d.rings(1960, 3, 80, function(i)
		return 0, -30 + i * 14
	end)
	d.checkpoint(2230, 24)
	d.storm(2360, 26)
	d.swarm(2480, 24, 3, 80)
	d.wall(2600, 0, 22)
	-- große Ringe zum Ziel hinunter
	for index = 1, 3 do
		d.ring(2700 + (index - 1) * 85, 0, 18 - index * 7, 1.35, 5)
	end
	d.scenery(200, 2800, 320)

	---------------------------------------------------------------------------------------
	-- Ziel: der letzte Horst mit dem Sternentor
	---------------------------------------------------------------------------------------
	local fEnd, rEnd = dir(H3)
	roost(islandD, H3)
	b:dragonLanding(islandD - fEnd * 8, H3, "G3")
	b:goal(islandD + fEnd * 10, H3)
	b:dustRing(islandD + fEnd * 2 + V(0, 2.5, 0), 5, 8)
	b:deco("DragonRoostIsle", islandD + rEnd * 44 + V(0, -4, 0), H3 + 200, 1.8)
	b:spire(islandD + rEnd * 44 + V(0, -19, 0), 9, ROCK)
	b:fireflies(islandD + V(0, 12, 0), V(60, 26, 60), 8)
	b:fireflies(startCenter + V(0, 12, 0), V(60, 26, 60), 8)

	return b:finish()
		.. string.format(" | Flugstrecken %d + %d + %d Studs, %d Checkpoints", L1, L2, L3, order)
end
