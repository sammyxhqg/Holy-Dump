--!strict
-- Werte der Mechaniken des Laternentals (Welt 10, Level H-1 … H-5). Die Logik steht im
-- Gameplay-Place: Client src/game/client/Hollow/* (über HollowController), Server
-- src/game/server/Services/HollowService.luau. Gebaut wird mit tools/studio/levels/kit.luau
-- (lanternPost, ghostGlass, spookBell, bellBlock, meltCandle, pumpkinRoller, shyGhost,
-- broomStart/broomRail, batSwarm, cauldron) – die Tags stehen in Config.LevelTags.
--
-- Was wem gehört:
--   * Laterne, Geisterglas, Schüchterlinge und Besenflug rechnet jeder Client für sich
--     (die Figur gehört ihm, "fest für mich" entscheidet er selbst)
--   * die Phase der Spukglocken ist gemeinsam: Attribute am Level-Model (Server)
--   * Rollkürbisse und Fledermäuse laufen über die Server-Zeit – im Koop sehen alle dasselbe
--   * Schmelzkerzen sinkt jeder Client für alle Figuren, die auf ihnen stehen
-- Zeiten in Sekunden, Strecken in Studs, Geschwindigkeiten in Studs/s.

local Hollow = {
	-- 1. Laternenlicht: an einem Laternenpfosten leuchtet die eigene Laterne (Pip trägt sie)
	Lantern = {
		Duration = 12, -- so lange leuchtet sie (Attribut Duration am Pfosten überschreibt)
		WarnTime = 3, -- letzte Sekunden: sie flackert
		LightRadius = 18, -- so weit macht ihr Licht Geisterglas fest
		TouchRadius = 4.5, -- so nah am Pfosten zündet man sie an
		Relight = 0.6, -- Pause, bevor derselbe Pfosten erneut nachfüllt
		Color = Color3.fromRGB(255, 160, 60),
		Range = 22, -- Reichweite des Lichts der getragenen Laterne
		Brightness = 1.7,
		-- Laterne der Mitspieler: der Server spiegelt die Leuchtdauer als Attribut
		Attribute = "SF_LanternUntil",
	},

	-- 1b. Geisterglas: fest und leuchtend nur im Licht der eigenen Laterne
	Glass = {
		FadeTime = 1.2, -- verlöscht das Licht, warnt es so lange (bleibt dabei fest)
		StandGrace = 2.0, -- wer darauf steht, hat noch so lange (endet früher, wenn er geht)
		OnTransparency = 0.12,
		OffTransparency = 0.86,
		OnColor = Color3.fromRGB(255, 214, 150),
		OffColor = Color3.fromRGB(196, 186, 255),
		Interval = 0.05, -- so oft wird das Licht neu gemessen
	},

	-- 2. Spukglocke und Glockenblöcke (gemeinsam über Level-Attribute)
	Bell = {
		Phases = { "Orange", "Violet" },
		Default = "Orange",
		Blink = 0.5, -- so lange blinken die Blöcke, bevor sie wechseln
		Cooldown = 1, -- frühestens dann läutet sie erneut
		TouchRadius = 1.4, -- Abstand zur Glocken-Kugel: hineinspringen oder direkt darunter stehen
		ServerTolerance = 16, -- der Server prüft die Entfernung großzügig (Netz-Verzug)
		OffTransparency = 0.8,
		Colors = {
			Orange = Color3.fromRGB(255, 150, 50),
			Violet = Color3.fromRGB(170, 110, 255),
		},
		-- Attribute am Level-Model: <Phase>_<Gruppe> und <At>_<Gruppe>
		PhaseAttribute = "SF_Bell_",
		AtAttribute = "SF_BellAt_",
		DefaultGroup = "Main",
	},

	-- 3. Schmelzkerze: sinkt, solange jemand darauf steht
	Candle = {
		SinkSpeed = 2, -- Studs/s
		MaxSink = 5, -- danach verlöscht sie und fällt
		RegrowSpeed = 2.5, -- wächst so schnell zurück, wenn niemand darauf steht
		DropTime = 0.9, -- Fallen nach dem Verlöschen
		Respawn = 3, -- danach wächst sie neu aus dem Wachs
	},

	-- 4. Rollkürbis: rollt im Takt eine Bahn hinab
	Roller = {
		Interval = 3.6,
		Speed = 13,
		Radius = 2.5, -- halber Durchmesser (HollowRollPumpkin d5)
		HitRadius = 1.4, -- zusätzlicher Abstand zur Figur, der noch trifft
		StompMargin = 1.0, -- Füße so weit über der Kürbismitte: von oben = zerschmettert
		StompBounce = 14,
		Stardust = 1, -- je zerschmettertem Kürbis
		EndFade = 0.6, -- am Ende der Bahn kullert er hinunter und verblasst
		AnimateRange = 260, -- weiter weg steht die Bahn still (nur Optik)
	},

	-- 5. Schüchterling: kommt näher, solange man wegschaut
	Shy = {
		Range = 42, -- so nah muss man sein, damit er sich rührt
		Speed = 6.5,
		LookAngle = 40, -- Grad: so genau muss die Kamera auf ihn zeigen ("angeschaut")
		HitRadius = 2.6,
		Hover = 3.2, -- schwebt so hoch über seinem Platz
		Leash = 48, -- weiter entfernt er sich nie von seinem Platz
		FleeTime = 4, -- im Licht der eigenen Laterne: flieht und verblasst so lange
		FleeSpeed = 13,
		ReturnSpeed = 7,
		GiggleGap = 4, -- Kichern höchstens so oft
	},

	-- 6. Besenflug: entlang einer Schiene, Lenken in einer Röhre um sie herum
	Broom = {
		Speed = 34, -- Standard (Attribut Speed an der Schiene überschreibt)
		Tube = 9, -- Radius der Röhre (Attribut Tube)
		Steer = 18, -- Studs/s quer
		SteerSharpness = 8,
		BumpBack = 14, -- ein Treffer wirft so weit zurück (sonst nichts)
		BumpTime = 0.7, -- so lange gleitet man zurück
		Invulnerable = 1.4, -- danach so lange unverwundbar (blinkt)
		PickupRadius = 6.5,
		Seat = Vector3.new(0, -1.2, 0), -- Besen unter der Figur (Griffmitte; Hüfte R15 ≈ 1 unter der Wurzel)
		TakeOff = 0.8, -- so lange gleitet man vom Startplatz auf die Schiene
		Landing = 1.0, -- so lange gleitet man am Ende auf den Landeplatz
		StartRadius = 4.2, -- so nah am Startplatz steigt man auf
		CameraPitch = 14, -- Grad Blick von oben
		CameraSharpness = 5,
		Attribute = "SF_Broom", -- an der Figur (vom Server): Id der Schiene, auf der sie fliegt
	},

	-- 7. Fledermausschwarm
	Bats = {
		Count = 7,
		Spread = 3.2, -- so weit streuen die Fledermäuse um die Mitte
		HitRadius = 3.4, -- Abstand zur Schwarm-Mitte, der trifft
		Speed = 11, -- auf einer Bahn (Studs/s)
		CircleSpeed = 40, -- im Kreis (Grad/s)
		FlapSpeed = 14,
		AnimateRange = 240,
	},

	-- 8. Hexenkessel: Aufwind wie der Pollenstrom (ObstacleController)
	Cauldron = {
		Speed = 30,
		Rim = 2.41, -- HollowCauldron: Rand (bis 4.82 hoch)
		Brew = 4.26, -- Höhe des Suds über dem Boden (HollowCauldron; HwCauldron/Platzhalter 3)
	},

	-- Allgemein
	HurtCooldown = 1.5, -- wie die Hindernisse (ObstacleController)
	-- Effekte des Clients liegen hier (nicht im Level: der zählt seine Teile)
	FolderName = "SF_Hollow",
}

return table.freeze(Hollow)
