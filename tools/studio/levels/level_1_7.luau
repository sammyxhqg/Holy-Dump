-- Level 1-7 "Windmühlenhügel" (Glühwiesen, ~4 Min.). Goldener Nachmittag, Holzstege,
-- Zahnräder und Wind: Rückenwind trägt über weite Lücken, Böen von der Seite schieben
-- von den Plattformen. Windfahnen und Lichtstreifen zeigen, wohin es bläst.
--   A  Stege und drehende Zahnräder                                    -> Checkpoint 1
--   B  Rückenwind: drei weite Sprünge, Scherbe A über den Heuballen
--   C  Flügelkreuze im Seitenwind (Böen), Scherbe B darunter           -> Checkpoint 2
--   D  Mühlenhügel: Aufzug, Steg und Zahnräder im Seitenwind (Scherbe C über dem
--      großen Zahnrad), Sternentor                                     -> Checkpoint 3
-- Geheimer Ausgang: hinter der Mühle trägt ein Pollenstrom nach oben, von dort mit
-- starkem Rückenwind weit hinüber zum violetten Tor (schaltet 1-S frei).
-- Lumis Lichtspur an Checkpoint 1. Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-7", { VoidHeight = -55 })
	local FIELD = { "WheatPatch", "WheatPatch", "GlowGrass", "StarFlower" }
	local function hill(size: string, position: Vector3, rotY: number?)
		b:platform("HillIslet" .. size, position, { RotY = rotY })
	end

	-- A: Stege und Zahnräder ------------------------------------------------------
	hill("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	b:dustLine(V(0, 2.5, 4), V(0, 2.5, -12), 5)
	b:deco("HayBale", V(-11, 3.2, 4), 20)
	b:deco("BarrelStack", V(12, 0, 2), 200)
	b:deco("WindFlag", V(8, 0, -13), 0)
	b:scatter(V(0, 0, 0), 9, 17, FIELD, 16, 701)
	b:platform("WoodWalkway", V(0, 0, -29))
	b:platform("WoodDeck", V(0, 0, -48))
	b:dustLine(V(0, 2.5, -24), V(0, 2.5, -34), 3)
	b:rotor("GearPlatformL", V(0, 0, -66), 25)
	b:rotor("GearPlatformS", V(8, 2, -84), -40)
	b:stardust(V(0, 2.5, -66))
	b:stardust(V(8, 4.5, -84))
	hill("M", V(0, 3, -108), 60)
	b:checkpoint(V(7, 3, -106), -90, 1)
	b:deco("WeatherVane", V(-7, 3, -112), 0)
	b:scatter(V(0, 3, -108), 7, 11, FIELD, 8, 702)
	-- Geheimnis: Lichtspur hinunter zu Lumis Licht, Heuballen federt zurück
	b:messageTrail({
		V(-9, 4.5, -110),
		V(-13, 3, -111),
		V(-16, 0, -112),
		V(-19, -3, -113),
		V(-21, -5, -114),
	}, V(-26, -5, -117))
	b:platform("WoodDeck", V(-24, -8, -115))
	b:bouncer("HayBale", V(-21, -4.8, -113), 22)

	-- B: Rückenwind ------------------------------------------------------------------
	b:deco("WindFlag", V(5, 3, -118), 0)
	b:wind(V(0, 12, -155), V(16, 26, 74), 0, 9)
	b:platform("WoodDeck", V(0, 3, -144))
	b:platform("WoodDeck", V(0, 5, -172))
	b:dustArc(V(0, 6, -124), V(0, 6, -138), 5, 4)
	b:dustArc(V(0, 8, -151), V(0, 8, -166), 5, 4)
	hill("M", V(0, 6, -200), 10)
	b:scatter(V(0, 6, -200), 7, 11, FIELD, 8, 703)
	-- Scherbe A: Heuballen federt hinauf
	b:bouncer("HayBale", V(10, 9.2, -204), 22)
	b:platform("WoodDeck", V(22, 24, -210), { RotY = 90 })
	b:shard(V(23, 26.5, -210), "A")

	-- C: Flügelkreuze in den Böen ------------------------------------------------------
	b:deco("WindFlag", V(-6, 6, -209), -90)
	b:wind(V(0, 14, -238), V(44, 24, 50), -90, 10, 5, 0.4, 0)
	b:sailRotor(V(0, 6, -226), 30)
	b:sailRotor(V(0, 8, -250), -30)
	b:stardust(V(0, 8.5, -226))
	b:stardust(V(0, 10.5, -250))
	hill("M", V(0, 9, -276), 130)
	b:checkpoint(V(-7, 9, -274), 90, 2)
	b:scatter(V(0, 9, -276), 7, 11, FIELD, 8, 704)
	-- Scherbe B unter dem zweiten Flügelkreuz
	b:platform("WoodDeck", V(14, -2, -250))
	b:shard(V(14, 0.5, -247), "B")
	b:bouncer("HayBale", V(14, 1.2, -253), 26)

	-- D: der Mühlenhügel ------------------------------------------------------------------
	hill("L", V(0, 9, -312), 40)
	b:windmill(V(0, 9, -312), 180, 36)
	b:enemy(V(0, 9, -298), 90, 14, 7)
	b:scatter(V(0, 9, -312), 12, 18, FIELD, 12, 705)
	b:mover("WoodDeck", V(12, 9.6, -320), V(0, 21, 0), 7, 0)
	b:platform("WoodWalkway", V(12, 30, -340))
	b:dustLine(V(12, 32.5, -334), V(12, 32.5, -346), 3)
	b:deco("WindFlag", V(14, 30, -347), 90)
	b:wind(V(8, 40, -374), V(46, 22, 52), 90, 9, 4.5, 0.45, 0)
	b:rotor("GearPlatformS", V(12, 30, -358), 40)
	b:rotor("GearPlatformS", V(4, 32, -372), -40)
	b:rotor("GearPlatformL", V(10, 34, -390), 25)
	b:shard(V(10, 45.5, -390), "C")
	hill("L", V(0, 34, -420), 80)
	b:checkpoint(V(-10, 34, -410), 90, 3)
	b:goal(V(0, 34, -430), 0)
	b:deco("HayBale", V(11, 37.2, -416), 60)
	b:deco("WeatherVane", V(-12, 34, -424), 0)
	b:scatter(V(0, 34, -420), 13, 18, FIELD, 12, 706)

	-- Geheimer Ausgang: Pollenstrom hinter der Mühle, dann mit dem Wind weit hinüber --------------
	-- (Sternenstaub führt über die linke Hügelkante hinunter zum versteckten Steg)
	b:stardust(V(-17, 10.5, -312))
	b:stardust(V(-21, 7, -312))
	b:stardust(V(-24, 3.5, -312))
	b:platform("WoodDeck", V(-26, -1, -312))
	b:updraft(V(-26, -1, -312), 44, 30)
	b:platform("WoodDeck", V(-36, 40, -308), { RotY = 90 })
	b:deco("WindFlag", V(-34, 40, -304), 90)
	b:wind(V(-66, 48, -308), V(14, 24, 52), 90, 16)
	b:dustArc(V(-44, 44, -308), V(-68, 44, -308), 6, 6)
	hill("M", V(-83, 36, -308), 0)
	b:secretGoal(V(-89, 36, -308), 90)
	b:deco("StarFlower", V(-80, 36, -314), 0, 1.4)

	-- Kulisse: Mühlen und Hügel in der Ferne --------------------------------------------------
	for i = 0, 8 do
		local z = 10 - i * 56
		local side = if i % 2 == 0 then -1 else 1
		local h = math.min(34, i * 5) - 22
		b:deco("HillIsletL", V(side * (112 + (i % 3) * 14), h, z), i * 55, 1.7)
		if i % 2 == 1 then
			b:windmill(V(side * (112 + (i % 3) * 14), h, z), -side * 70, 24 + i * 3, 1.5)
		else
			b:deco("WheatPatch", V(side * (108 + (i % 3) * 14), h, z + 6), i * 30, 3)
		end
	end

	return b:finish()
end
