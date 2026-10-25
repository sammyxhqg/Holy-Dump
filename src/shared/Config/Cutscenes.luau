--!strict
-- Cutscenes als Daten. Der CutscenePlayer (Shared.Client.Cutscene) spielt die
-- Schritte der Reihe nach ab; neue Cutscenes brauchen nur einen Eintrag hier
-- und ihre Texte in Shared.Locale.
--
-- Räume: Positionen sind relativ zu einem Anker ("Space"-Schritt bzw. Feld In).
--   "Stage"   feste Bühne weit weg von allem (für Kulissen aus Sets)
--   weitere   melden die Places an (z. B. "MapHub" = Tor der Weltkarte)
-- Blick der Kamera und Figuren: -Z ist "nach hinten in die Szene".
--
-- Schritte (Type):
--   Space      { In }                        Anker für alles Folgende
--   Set        { Name }                      Kulisse aus Sets[Name] aufbauen
--   Fade       { To, Time }                  0 = sichtbar, 1 = schwarz
--   Bars       { On }                        Kinobalken
--   Camera     { Pos, Look, ToPos, ToLook, Time, Fov, ToFov, Ease }
--                                            Look/ToLook: Vector3 oder Figur
--   Spawn      { Actor, Model, At, Face, Scale, Expression, Hidden }
--   Player     { At, Face, Radius }          hier steht die Spielfigur; ist sie
--                                            woanders, vertritt sie eine Kopie
--   Move       { Actor, To, Time, Arc, Ease, EaseDirection, Turn }
--   Look       { Actor, At }                 At: Vector3, Figur oder "Player"
--   Expression { Actor, Value }
--   Animate    { Actor, Name, Time }         Spin | Shake | Bounce | Nod
--   Pose       { Actor, Name }               Haltung aus Config.ActorRigs (ohne Name: Ruhe)
--   Scale      { Actor, To, Time }
--   Effect     { Actor, Name, On }           Burn | Sparkle | Shadow
--   Burst      { Actor, Count, Color }       Funkenstoß
--   Pop        { Actor, Size, Color }        Comic-Knall (Treffer, Aufprall)
--   Show/Hide  { Actor }
--   Say        { Actor, Key, Expression, Hold }
--   Sound      { Name, Pitch }               Config.Sounds (Dauer-Sounds enden mit der Szene)
--   StopSound  { Name, Fade }
--   Music      { Name, Fade }                Musik der Szene; Name "" = Stille,
--              { Release = true, Fade }      wieder die Musik des Ortes
--   Flash      { Time }      Shake { Time, Strength }
--   Banner     { Title, Subtitle, Time }     Namensbanner (Locale-Schlüssel)
--   Ghost      { Actor, Transparency, Color } durchscheinende Gestalt (Projektion)
--   PropTint   { Group, Color, Amount, Time, Lights }  Requisiten umfärben / Licht löschen
--   PropFade   { Group, To, Time }           Requisiten ein-/ausblenden
--   PropMove   { Group, By, Time, Ease }     Requisiten verschieben
--   Ambience   { Brightness, Saturation, Tint, Time }
--   Shatter    { Group, From, Crack, Time }  Kuppel reißt von From aus und zerspringt
--   Fall       { Group, Distance, Time }     Figuren einer Gruppe stürzen ab
--   Wait       { Time }
--   Group      { Steps }                     alles gleichzeitig, wartet auf alle
-- Wait = false an einem Schritt: nicht auf sein Ende warten.
--
-- Ende: Nach dem letzten Schritt fährt die Kamera weich zurück in die
-- Spielkamera, dann darf der Spieler weiter. Endet die Szene im Schwarz
-- (Fade To = 1), wird sie übersprungen oder spielt sie weit weg vom Spieler,
-- wird stattdessen über Schwarz geschnitten.
--
-- Kulissen (Sets[Name], Kind): Cloud { At, Size }, Lantern { At, Color },
--   Actor { Name, Model, At, LookAt, Scale, Tint, Group },
--   Dome { At, Radius, Group, Low, High, Stars } (Himmelszelt aus Glasscherben),
--   Prop { Model, At, Yaw, Scale, Group } (Vorlage aus ReplicatedStorage.CutsceneProps),
--   Part { At, Props }.

local V = Vector3.new

export type Step = { [string]: any }

export type CutsceneDef = {
	Id: string,
	TitleKey: string, -- Name im Erinnerungen-Menü
	Order: number,
	-- spielt ein eigener Regisseur statt der Schritte (CutscenePlayer.registerRunner)
	Custom: boolean?,
	-- ersetzt diese ältere Szene: wer sie gesehen hat, kennt die neue schon (Veteranen), und
	-- die alte steht nicht mehr in den Erinnerungen
	Replaces: string?,
	-- Szene einer Event-Welt (z. B. 10 = Laternental): steht erst nach dem Ansehen in den Erinnerungen
	World: number?,
	Sets: { [string]: { { [string]: any } } }?,
	Steps: { Step },
}

local KID_TINTS = {
	Color3.fromRGB(255, 190, 210),
	Color3.fromRGB(170, 225, 255),
	Color3.fromRGB(190, 255, 200),
	Color3.fromRGB(255, 235, 160),
	Color3.fromRGB(215, 190, 255),
	Color3.fromRGB(255, 205, 165),
}

local SHADOW = Color3.fromRGB(150, 90, 230)

-- Kulisse des Sternenfests: Wolkenboden, Kreis aus Sternenkindern, Lichter,
-- darüber das gläserne Himmelszelt, das Nox zerschmettert.
local function skyFestival(): { { [string]: any } }
	local items: { { [string]: any } } = {}
	for gx = -2, 2 do
		for gz = -2, 2 do
			table.insert(items, {
				Kind = "Cloud",
				At = V(gx * 30 + (gz % 2) * 9, -13 + ((gx + gz) % 3) * 1.5, gz * 26),
				Size = V(44, 12, 36),
			})
		end
	end
	for i = 1, 12 do
		local angle = i / 12 * math.pi * 2
		table.insert(items, {
			Kind = "Actor",
			Name = "Kid" .. i,
			Model = "StarKid",
			At = V(math.cos(angle) * 15, 1.8 + (i % 3) * 0.6, math.sin(angle) * 15),
			LookAt = V(0, 2, 0),
			Scale = 0.8 + (i % 3) * 0.15,
			Tint = KID_TINTS[(i % #KID_TINTS) + 1],
			Group = "Kids",
		})
	end
	-- Lichter links und rechts der Feier (nie zwischen Kamera und Figuren)
	for i = 1, 10 do
		local side = if i % 2 == 0 then 0 else math.pi
		local angle = side + (math.ceil(i / 2) - 3) * 0.24
		table.insert(items, {
			Kind = "Lantern",
			At = V(math.cos(angle) * 31, 6 + (i % 4) * 1.8, math.sin(angle) * 31 - 4),
			Color = KID_TINTS[(i % #KID_TINTS) + 1],
		})
	end
	table.insert(items, { Kind = "Dome", At = V(0, -14, -4), Radius = 112, Group = "Sky" })
	return items
end

local LUMI_PINK = Color3.fromRGB(255, 150, 205)

-- Kleine Lichtung in den Glühwiesen: eine Insel mit Blumen, darüber Lumis
-- Lichtspur (leuchtende Perlen, die erst unsichtbar sind)
local function glade(): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "MeadowIsletL", At = V(0, 0, 0) },
		{ Kind = "Prop", Model = "GiantBloom", At = V(-9, 0, -8), Yaw = 30 },
		{ Kind = "Prop", Model = "GlowFlowerA", At = V(12, 0, -2), Yaw = 80, Scale = 0.75 },
		{ Kind = "Prop", Model = "GlowFlowerB", At = V(-5, 0, 6), Yaw = 200 },
		{ Kind = "Prop", Model = "GlowFlowerA", At = V(9, 0, 3), Yaw = 140, Scale = 0.8 },
		{ Kind = "Prop", Model = "GlowGrass", At = V(3, 0, 5) },
		{ Kind = "Prop", Model = "GlowGrass", At = V(-8, 0, 1), Yaw = 90 },
		{ Kind = "Prop", Model = "GlowGrass", At = V(1, 0, -9), Yaw = 40 },
	}
	-- Lichtspur: steigt von der Wiese in den Himmel
	for i = 1, 9 do
		local t = (i - 1) / 8
		table.insert(items, {
			Kind = "Part",
			Group = "Trail",
			At = V(3 + t * 9 + math.sin(t * 5) * 1.5, 2.2 + t * t * 15, -5 - t * 26),
			Props = {
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * (1.3 - t * 0.5),
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(170, 96, 138),
				Transparency = 1,
			},
		})
	end
	return items
end

local STAR_GOLD = Color3.fromRGB(255, 214, 120)

-- Waldrand bei Nacht (nach dem Glühwürmchenwald): darüber der Sternenhimmel
local function forestEdge(): { { [string]: any } }
	return {
		{ Kind = "Prop", Model = "MeadowIsletL", At = V(0, 0, 0), Group = "Ground" },
		{ Kind = "Prop", Model = "GiantTrunk", At = V(-20, -22, -8), Yaw = 20, Scale = 1.3 },
		{ Kind = "Prop", Model = "GiantTrunk", At = V(22, -24, -4), Yaw = 140, Scale = 1.2 },
		{ Kind = "Prop", Model = "GiantTrunk", At = V(-34, -26, 18), Yaw = 80, Scale = 1.4 },
		{ Kind = "Prop", Model = "GlowShroomL", At = V(11, 2.4, -6), Yaw = 40 },
		{ Kind = "Prop", Model = "LanternFlower", At = V(-12, 0, -7), Yaw = 30 },
		{ Kind = "Prop", Model = "LanternFlower", At = V(11, 0, -10), Yaw = 200 },
		{ Kind = "Prop", Model = "GlowGrass", At = V(3, 0, 5) },
		{ Kind = "Prop", Model = "GlowGrass", At = V(-5, 0, -4), Yaw = 90 },
		{ Kind = "Lantern", At = V(-13, 6, -12), Color = Color3.fromRGB(255, 196, 120) },
		{ Kind = "Lantern", At = V(13, 6, -14), Color = Color3.fromRGB(255, 196, 120) },
		{ Kind = "Dome", At = V(0, -14, -4), Radius = 112, Group = "Sky" },
	}
end

-- Schlucht im Abendrot: zwei Felssäulen, auf der hinteren landet Umbra
local function canyon(): { { [string]: any } }
	return {
		{ Kind = "Prop", Model = "CanyonPillarL", At = V(0, 0, 0) },
		{ Kind = "Prop", Model = "CanyonPillarL", At = V(0, 2, -34), Yaw = 80 },
		{ Kind = "Prop", Model = "CanyonPillarL", At = V(-34, -14, -24), Yaw = 30, Scale = 1.3 },
		{ Kind = "Prop", Model = "CanyonPillarL", At = V(32, -10, -40), Yaw = 200, Scale = 1.2 },
		{ Kind = "Prop", Model = "CanyonPillarL", At = V(-18, -24, -70), Yaw = 120, Scale = 1.6 },
		{ Kind = "Prop", Model = "CanyonPillarL", At = V(24, -20, -84), Yaw = 260, Scale = 1.7 },
		{ Kind = "Prop", Model = "CrystalSpire", At = V(7, 0, 4), Yaw = 30 },
		{ Kind = "Prop", Model = "CrystalSpire", At = V(-8, 2, -38), Yaw = 200 },
		{ Kind = "Prop", Model = "DryBush", At = V(-6, 0, 2) },
		{ Kind = "Prop", Model = "DryBush", At = V(5, 0, -5), Yaw = 80 },
		{ Kind = "Lantern", At = V(-12, 6, 6), Color = Color3.fromRGB(255, 170, 110) },
		{ Kind = "Lantern", At = V(12, 6, 6), Color = Color3.fromRGB(255, 170, 110) },
	}
end

-- Blühende Wiese, die vor den Augen der beiden ergraut
local function fadingMeadow(): { { [string]: any } }
	return {
		{ Kind = "Prop", Model = "MeadowIsletL", At = V(0, 0, 0), Group = "Meadow" },
		{ Kind = "Prop", Model = "GiantBloom", At = V(-9, 0, -9), Yaw = 30, Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowFlowerA", At = V(11, 0, -3), Yaw = 80, Scale = 0.8, Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowFlowerB", At = V(-6, 0, 5), Yaw = 200, Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowFlowerA", At = V(8, 0, 4), Yaw = 140, Scale = 0.8, Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowFlowerB", At = V(2, 0, -11), Yaw = 20, Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowGrass", At = V(3, 0, 5), Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowGrass", At = V(-9, 0, 0), Yaw = 90, Group = "Flowers" },
		{ Kind = "Prop", Model = "GlowGrass", At = V(6, 0, -8), Yaw = 40, Group = "Flowers" },
		-- Nox' Banner bricht aus dem Boden
		{ Kind = "Prop", Model = "NoxBanner", At = V(7, -16, -12), Yaw = 200, Scale = 1.3, Group = "Banner" },
		{
			Kind = "Prop",
			Model = "NoxBanner",
			At = V(-12, -16, -4),
			Yaw = 150,
			Scale = 1.1,
			Group = "Banner",
		},
	}
end

-- Fuß des Schattenturms: oben hängt der Käfig mit Lumis Licht
local function towerFoot(): { { [string]: any } }
	return {
		{ Kind = "Prop", Model = "TowerBlockL", At = V(0, 0, 0) },
		{ Kind = "Prop", Model = "VioletTorch", At = V(-7, 0, -3), Yaw = 20 },
		{ Kind = "Prop", Model = "VioletTorch", At = V(7, 0, -3), Yaw = 200 },
		{ Kind = "Lantern", At = V(-7, 6, -3), Color = Color3.fromRGB(190, 120, 255) },
		{ Kind = "Lantern", At = V(7, 6, -3), Color = Color3.fromRGB(190, 120, 255) },
		{ Kind = "Prop", Model = "TowerWall", At = V(-20, -12, -30), Yaw = 90, Scale = 2 },
		{ Kind = "Prop", Model = "TowerWall", At = V(20, -12, -30), Yaw = -90, Scale = 2 },
		{ Kind = "Prop", Model = "TowerWall", At = V(-16, 18, -52), Yaw = 70, Scale = 2 },
		{ Kind = "Prop", Model = "TowerWall", At = V(16, 18, -52), Yaw = -70, Scale = 2 },
		{ Kind = "Prop", Model = "TowerBlockL", At = V(0, 22, -44), Scale = 1.4 },
		{ Kind = "Prop", Model = "TowerBlockL", At = V(0, 46, -62), Scale = 1.6 },
		{ Kind = "Prop", Model = "HangingCage", At = V(0, 62, -50), Scale = 1.6 },
		{ Kind = "Lantern", At = V(0, 56.5, -50), Color = LUMI_PINK },
	}
end

-- Die Arena auf der Turmspitze. caged = Lumis Licht leuchtet im Käfig.
local function arena(caged: boolean, sky: boolean): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "ArenaFloor", At = V(0, 0, 0) },
		{ Kind = "Prop", Model = "HangingCage", At = V(0, 22, -44), Scale = 1.6 },
	}
	for index, at in { V(-27, 0, -22), V(27, 0, -22), V(-33, 0, 8), V(33, 0, 8), V(-18, 0, 30), V(18, 0, 30) } do
		table.insert(items, { Kind = "Prop", Model = "VioletTorch", At = at, Yaw = index * 60 })
		table.insert(items, { Kind = "Lantern", At = at + V(0, 6, 0), Color = Color3.fromRGB(190, 120, 255) })
	end
	if caged then
		table.insert(items, { Kind = "Lantern", At = V(0, 16.5, -44), Color = LUMI_PINK })
	end
	if sky then
		table.insert(items, { Kind = "Dome", At = V(0, -20, -10), Radius = 150, Group = "Sky" })
	end
	return items
end

-- Garten der Schwarzen Sterne: mittendrin ein erloschener Stern und eine Erinnerung
local function blackGarden(): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "CloudPlatformL", At = V(0, 0, 0), Scale = 1.8 },
		{ Kind = "Prop", Model = "CloudPlatformL", At = V(-30, -8, -20), Yaw = 60, Scale = 2.6 },
		{ Kind = "Prop", Model = "CloudPlatformL", At = V(32, -10, -26), Yaw = 200, Scale = 2.8 },
		{ Kind = "Prop", Model = "StarCrystalTree", At = V(-9, 0, -4), Yaw = 30 },
		{ Kind = "Prop", Model = "StarCrystalTree", At = V(10, 0, -6), Yaw = 220, Scale = 0.9 },
		{ Kind = "Prop", Model = "FallenStar", At = V(0, 0.4, -10), Yaw = 20, Scale = 1.3, Group = "Star" },
		{
			Kind = "Actor",
			Name = "Memory",
			Model = "StarKid",
			At = V(0, 2.6, -5),
			LookAt = V(0, 2.6, 6),
			Scale = 0.8,
			Tint = Color3.fromRGB(150, 120, 215),
			Group = "Memory",
		},
		{ Kind = "Lantern", At = V(-10, 8, 4), Color = Color3.fromRGB(200, 190, 255) },
		{ Kind = "Lantern", At = V(10, 8, 4), Color = Color3.fromRGB(200, 190, 255) },
	}
	for i = 0, 5 do
		local side = if i % 2 == 0 then 1 else -1
		table.insert(items, {
			Kind = "Prop",
			Model = "FallenStar",
			At = V(side * (16 + i * 5), 14 + i * 6, -30 - i * 9),
			Yaw = i * 60,
			Scale = 1.6 + (i % 3) * 0.5,
			Group = "BlackStars",
		})
	end
	return items
end

local Cutscenes: { CutsceneDef } = {
	-- Die Eröffnung des Spiels (≈ 2 Minuten, zur eigenen Musik): Sternenfest über der Sternwarte,
	-- Nox zerschmettert den Himmel, Titel, Pip bittet um Hilfe, Rundflug durch die Sternwarte.
	-- Regie, Kamera und Effekte im Lobby-Place (Client.Opening); ersetzt das alte Intro.
	{
		Id = "Opening",
		TitleKey = "cutscene.opening.title",
		Order = 0,
		Custom = true,
		Replaces = "Intro",
		Steps = {},
	},
	{
		Id = "FirstMessage",
		TitleKey = "cutscene.firstmessage.title",
		Order = 2,
		Sets = { Glade = glade() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Glade" },
			{ Type = "Player", At = V(-1.5, 3.2, 1.5) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.0, 3.5, -3.5),
				Face = 170,
				Scale = 0.7,
				Expression = "sad",
			},
			{
				Type = "Spawn",
				Actor = "Lumi",
				Model = "Lumi",
				At = V(11, 14.5, -27),
				Face = 160,
				Scale = 1.5,
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Lumi", Transparency = 0.45, Color = LUMI_PINK },
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(3.4, 5.0, 7), Look = V(0.6, 3.4, -2.5), Fov = 50 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Camera", ToPos = V(2.4, 4.6, 5.2), Time = 2.2, Ease = "Sine" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.firstmessage.pip1", Expression = "sad" },

			-- Lumis Lichtspur erscheint
			{ Type = "Sound", Name = "Sparkle" },
			{ Type = "PropFade", Group = "Trail", To = 0.05, Time = 1.4, Wait = false },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Look", Actor = "Pip", At = V(6, 6, -12) },
			{ Type = "Animate", Actor = "Pip", Name = "Bounce", Time = 0.6 },
			{ Type = "Camera", Pos = V(8, 3.4, 9), Look = V(6, 8, -16), Fov = 60 },
			{ Type = "Wait", Time = 1.3 },
			{ Type = "Show", Actor = "Lumi" },
			{ Type = "Burst", Actor = "Lumi", Count = 30, Color = LUMI_PINK },
			{ Type = "Sound", Name = "Sparkle", Pitch = 1.3 },
			{
				Type = "Camera",
				ToPos = V(6.5, 3.8, 5),
				ToLook = V(9.5, 12.5, -24),
				Time = 1.6,
				Ease = "Sine",
			},
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.firstmessage.lumi1", Expression = "happy" },
			{ Type = "Camera", Pos = V(4.0, 4.6, -9), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Lumi" },
			{ Type = "Pose", Actor = "Pip", Name = "Reach" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.firstmessage.pip2", Expression = "happy" },
			{ Type = "Burst", Actor = "Lumi", Count = 24, Color = LUMI_PINK },
			{ Type = "Hide", Actor = "Lumi" },
			{ Type = "Wait", Time = 0.5 },

			-- Pip fasst Mut
			{ Type = "Camera", Pos = V(2.2, 4.4, 5.5), Look = V(0.6, 3.5, -2.5), Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Burst", Actor = "Pip", Count = 16 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.firstmessage.pip3", Expression = "happy" },
			{ Type = "Fade", To = 1, Time = 0.6 },
		},
	},
	{
		Id = "Intro",
		TitleKey = "cutscene.intro.title",
		Order = 1,
		Sets = { Festival = skyFestival() },
		Steps = {
			-- Das Sternenfest (die fröhliche Musik des Ortes läuft weiter) ---------
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Festival" },
			{
				Type = "Ambience",
				Brightness = 0.1,
				Saturation = 0.15,
				Tint = Color3.fromRGB(255, 240, 250),
				Time = 0,
			},
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(-3, 2.4, 0),
				Face = 205,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Lumi",
				Model = "Lumi",
				At = V(3, 2.6, 0),
				Face = 155,
				Expression = "happy",
			},
			-- Nox wartet unsichtbar tief im Wolkenmeer
			{
				Type = "Spawn",
				Actor = "Nox",
				Model = "Nox",
				At = V(0, -42, -34),
				Face = 180,
				Scale = 1.7,
				Hidden = true,
			},
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(0, 30, 78), Look = V(0, 6, 0) },
			{ Type = "Fade", To = 0, Time = 1.2, Wait = false },
			{ Type = "Sound", Name = "Sparkle" },
			{ Type = "Camera", ToPos = V(0, 8, 28), ToLook = V(0, 3, 0), Time = 5.5, Ease = "Sine" },
			{ Type = "Camera", ToPos = V(0, 3.6, 12), ToLook = V(0, 2.6, 0), Time = 1.4, Ease = "Sine" },
			{ Type = "Animate", Actor = "Lumi", Name = "Bounce", Time = 0.7 },
			{ Type = "Sound", Name = "Sparkle", Pitch = 1.2 },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.intro.lumi1", Expression = "happy" },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Burst", Actor = "Pip", Count = 18 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.intro.pip1", Expression = "happy" },

			-- Die Musik reißt ab: etwas kommt ----------------------------------------
			{ Type = "Music", Name = "", Fade = 0.25 },
			{ Type = "Sound", Name = "NoxRoar" },
			{
				Type = "Ambience",
				Brightness = -0.07,
				Saturation = -0.18,
				Tint = Color3.fromRGB(206, 190, 255),
				Time = 1.6,
				Wait = false,
			},
			{ Type = "Shake", Time = 1.8, Strength = 0.4, Wait = false },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Expression", Actor = "Lumi", Value = "scared" },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 0.8 },
			{ Type = "Look", Actor = "Lumi", At = V(0, 14, -34) },
			{ Type = "Look", Actor = "Pip", At = V(0, 14, -34) },
			{ Type = "Wait", Time = 1.4 },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.intro.lumi2", Expression = "scared" },

			-- Nox steigt aus dem Wolkenmeer -----------------------------------------
			{ Type = "Music", Name = "NoxTheme", Fade = 0.5 },
			{ Type = "Camera", Pos = V(0, 5, 26), Look = V(0, 8, -34) },
			{ Type = "Effect", Actor = "Nox", Name = "Shadow", On = true },
			{ Type = "Show", Actor = "Nox" },
			{ Type = "Sound", Name = "Whoosh", Pitch = 0.55 },
			{
				Type = "Move",
				Actor = "Nox",
				To = V(0, 4, -34),
				Time = 1.9,
				Ease = "Back",
				EaseDirection = "Out",
				Turn = false,
				Wait = false,
			},
			{ Type = "Camera", ToPos = V(0, 6, 20), ToLook = V(0, 19, -34), Time = 2.1, Ease = "Sine" },
			{ Type = "Pose", Actor = "Nox", Name = "Menace" },
			{ Type = "Burst", Actor = "Nox", Count = 40, Color = SHADOW },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.intro.nox1", Expression = "angry" },
			{ Type = "Pose", Actor = "Nox", Name = "Laugh" },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.intro.nox2", Expression = "smug" },

			-- Der Himmel zerbricht ---------------------------------------------------
			{ Type = "Camera", Pos = V(-22, 5, 36), Look = V(0, 34, -44), Fov = 62 },
			{ Type = "Expression", Actor = "Nox", Value = "angry" },
			{ Type = "Pose", Actor = "Nox", Name = "Raise" },
			{ Type = "Sound", Name = "DarkZap", Pitch = 0.7 },
			{ Type = "Burst", Actor = "Nox", Count = 30, Color = SHADOW },
			{ Type = "Wait", Time = 1.2 },
			{ Type = "Pose", Actor = "Nox", Name = "Slam" },
			{ Type = "Wait", Time = 0.16 },
			{ Type = "Flash", Time = 0.6, Wait = false },
			{ Type = "Sound", Name = "Impact", Pitch = 0.7 },
			{ Type = "Shake", Time = 3.2, Strength = 0.9, Wait = false },
			{ Type = "Shatter", Group = "Sky", From = V(0, 62, -78), Crack = 0.9, Time = 3.6, Wait = false },
			{ Type = "Wait", Time = 2.1 },
			{ Type = "Pose", Actor = "Nox", Name = "Laugh" },
			{ Type = "Expression", Actor = "Nox", Value = "smug" },
			{ Type = "Camera", Pos = V(24, 10, 30), Look = V(0, 2, 0), Fov = 55 },
			{ Type = "Fall", Group = "Kids", Distance = 90, Time = 2.6, Wait = false },
			{ Type = "Sound", Name = "FallWhistle" },
			{ Type = "Wait", Time = 1.7 },

			-- Nox greift sich Lumi ------------------------------------------------------
			{ Type = "Camera", Pos = V(-8, 4, 6), Look = "Lumi" },
			{ Type = "Pose", Actor = "Nox", Name = "Grab" },
			{ Type = "Sound", Name = "DarkZap" },
			{ Type = "Look", Actor = "Lumi", At = "Pip" },
			{ Type = "Animate", Actor = "Lumi", Name = "Shake", Time = 1.6 },
			{ Type = "Wait", Time = 0.3 },
			-- in die Krallenhand gezogen, dann hält Nox sie hoch
			{
				Type = "Move",
				Actor = "Lumi",
				To = V(2.5, 15.5, -17.5),
				Time = 0.8,
				Ease = "Quad",
				Turn = false,
			},
			{ Type = "Pose", Actor = "Nox", Name = "Hold" },
			{
				Type = "Move",
				Actor = "Lumi",
				To = V(7.5, 17, -23.5),
				Time = 0.55,
				Ease = "Sine",
				Turn = false,
			},
			{ Type = "Look", Actor = "Lumi", At = "Pip" },
			{ Type = "Camera", ToPos = V(-5, 7, 0), Time = 1.1, Ease = "Sine", Wait = false },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.intro.lumi3", Expression = "scared", Hold = 0.9 },
			{ Type = "Expression", Actor = "Pip", Value = "angry" },
			{ Type = "Camera", Pos = V(-5.5, 3.2, -7), Look = "Pip" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.intro.pip2", Expression = "angry", Hold = 0.7 },
			-- Pip stürmt los – und wird weggefegt
			{ Type = "Camera", Pos = V(-14, 8, 10), Look = V(-1, 15, -22), Fov = 60 },
			{
				Type = "Move",
				Actor = "Pip",
				To = V(-1.5, 17, -19.5),
				Time = 0.7,
				Ease = "Quad",
				Wait = false,
			},
			{ Type = "Wait", Time = 0.45 },
			{ Type = "Pose", Actor = "Nox", Name = "Swat" },
			{ Type = "Wait", Time = 0.25 },
			{ Type = "Pop", Actor = "Pip", Size = 11 },
			{ Type = "Sound", Name = "Impact" },
			{ Type = "Flash", Time = 0.4, Wait = false },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Effect", Actor = "Pip", Name = "Burn", On = true },
			{ Type = "Sound", Name = "FireBurst" },
			{ Type = "Sound", Name = "FireLoop" },
			{ Type = "Camera", Pos = V(0, 8, 34), Look = "Pip", Fov = 55 },
			{
				Type = "Move",
				Actor = "Pip",
				To = V(6, -70, 40),
				Time = 2.4,
				Ease = "Quad",
				EaseDirection = "In",
				Wait = false,
			},
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 2.4 },
			{ Type = "Sound", Name = "FallWhistle", Pitch = 0.8 },
			{ Type = "Wait", Time = 1.7 },
			{ Type = "Music", Name = "", Fade = 0.8 },
			{ Type = "Fade", To = 1, Time = 0.6 },

			-- Landung in den Glühwiesen ---------------------------------------------------
			{ Type = "Space", In = "MapHub" },
			{ Type = "Player", At = V(0, 3.2, -5) },
			{ Type = "Ambience", Brightness = 0, Saturation = 0, Tint = Color3.new(1, 1, 1), Time = 0 },
			{ Type = "Hide", Actor = "Nox" },
			{ Type = "Hide", Actor = "Lumi" },
			-- ausgebrannt: Pip ist ab jetzt so klein wie als Begleiter
			{ Type = "Scale", Actor = "Pip", To = 0.7, Time = 0 },
			{ Type = "Move", Actor = "Pip", To = V(40, 110, -70), Time = 0 },
			{ Type = "Camera", Pos = V(-8.5, 5, -2.5), Look = "Pip", Fov = 60 },
			{ Type = "Fade", To = 0, Time = 0.5, Wait = false },
			{ Type = "Sound", Name = "FallWhistle", Pitch = 1.1 },
			{
				Type = "Move",
				Actor = "Pip",
				To = V(2.2, 1.7, -9.5),
				Time = 1.7,
				Ease = "Quad",
				EaseDirection = "In",
			},
			{ Type = "StopSound", Name = "FireLoop", Fade = 0.25 },
			{ Type = "Effect", Actor = "Pip", Name = "Burn", On = false },
			{ Type = "Pop", Actor = "Pip", Size = 9 },
			{ Type = "Sound", Name = "Impact" },
			{ Type = "Flash", Time = 0.35, Wait = false },
			{ Type = "Shake", Time = 0.6, Strength = 0.7, Wait = false },
			{ Type = "Burst", Actor = "Pip", Count = 36 },
			{ Type = "Expression", Actor = "Pip", Value = "sad" },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 1.0 },
			{
				Type = "Camera",
				ToPos = V(-6, 4.6, -3.5),
				ToLook = V(1.5, 2.3, -9),
				Time = 1.6,
				Ease = "Sine",
				ToFov = 50,
			},
			{ Type = "Say", Actor = "Pip", Key = "cutscene.intro.pip3", Expression = "sad" },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Animate", Actor = "Pip", Name = "Bounce", Time = 0.6 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.intro.pip4", Expression = "scared" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.intro.pip5", Expression = "sad" },
			-- Hoffnung: die Musik der Glühwiesen setzt wieder ein
			{ Type = "Music", Release = true, Fade = 1.5 },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Burst", Actor = "Pip", Count = 16 },
			{ Type = "Sound", Name = "Sparkle" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.intro.pip6", Expression = "happy" },
			-- Pip nimmt seinen Platz an der Seite der Spielfigur ein (dort schwebt
			-- gleich der Begleiter). Ohne Abblende: die Kamera fährt danach von
			-- selbst zurück ins Spiel.
			{ Type = "Move", Actor = "Pip", To = V(2.6, 5.6, -3.8), Time = 0.9, Ease = "Sine", Arc = 1.2 },
			{ Type = "Look", Actor = "Pip", At = V(2.6, 5.6, -30) },
			{ Type = "Wait", Time = 0.15 },
		},
	},
	-- 3: nach dem Glühwürmchenwald ------------------------------------------------
	{
		Id = "ShadowInTheSky",
		TitleKey = "cutscene.shadow.title",
		Order = 3,
		Sets = { Forest = forestEdge() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Forest" },
			{
				Type = "Ambience",
				Brightness = -0.1,
				Saturation = -0.1,
				Tint = Color3.fromRGB(196, 208, 255),
				Time = 0,
			},
			{
				Type = "PropTint",
				Group = "Ground",
				Color = Color3.fromRGB(40, 70, 80),
				Amount = 0.55,
				Time = 0,
			},
			{ Type = "Player", At = V(-1.5, 3.2, 2) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.2, 3.6, -2.5),
				Face = 170,
				Scale = 0.7,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Nox",
				Model = "Nox",
				At = V(0, 32, -96),
				Face = 180,
				Scale = 5,
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Nox", Transparency = 0.35, Color = SHADOW },
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(4, 4.8, 8.5), Look = V(0.5, 3.8, -2), Fov = 50 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.shadow.pip1", Expression = "happy" },

			-- der Himmel verdunkelt sich, Nox' Schatten erscheint
			{ Type = "Music", Name = "", Fade = 0.3 },
			{ Type = "Sound", Name = "DarkZap" },
			{ Type = "Shake", Time = 1.4, Strength = 0.3, Wait = false },
			{
				Type = "PropTint",
				Group = "Sky",
				Color = Color3.fromRGB(10, 6, 30),
				Amount = 0.85,
				Time = 2.2,
				Lights = false,
				Wait = false,
			},
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Look", Actor = "Pip", At = V(0, 40, -80) },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 0.8 },
			{
				Type = "Camera",
				ToPos = V(3, 3.0, 10),
				ToLook = V(0, 36, -70),
				Time = 1.8,
				Ease = "Sine",
				ToFov = 62,
			},
			{ Type = "Music", Name = "NoxTheme", Fade = 0.5 },
			{ Type = "Show", Actor = "Nox" },
			{ Type = "Sound", Name = "NoxRoar" },
			{ Type = "Pose", Actor = "Nox", Name = "Menace" },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.shadow.nox1", Expression = "smug" },
			{ Type = "Pose", Actor = "Nox", Name = "Laugh" },
			{ Type = "Animate", Actor = "Nox", Name = "Shake", Time = 1.0 },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.shadow.nox2", Expression = "angry" },
			{ Type = "Flash", Time = 0.4 },
			{ Type = "Hide", Actor = "Nox" },
			{ Type = "Sound", Name = "DarkZap", Pitch = 0.8 },
			{ Type = "Wait", Time = 0.6 },

			{ Type = "Camera", Pos = V(2.6, 4.4, 5.2), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.shadow.pip2", Expression = "scared" },
			{ Type = "Music", Release = true, Fade = 1.2 },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.shadow.pip3", Expression = "angry" },
			{ Type = "Fade", To = 1, Time = 0.6 },
		},
	},

	-- 4: nach dem Seilschwung ---------------------------------------------------------
	{
		Id = "UmbraAppears",
		TitleKey = "cutscene.umbra.title",
		Order = 4,
		Sets = { Canyon = canyon() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Canyon" },
			{
				Type = "Ambience",
				Brightness = 0,
				Saturation = 0.05,
				Tint = Color3.fromRGB(255, 222, 192),
				Time = 0,
			},
			{ Type = "Player", At = V(-2, 3.2, 3) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.5, 3.6, 0),
				Face = 170,
				Scale = 0.7,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Umbra",
				Model = "Umbra",
				At = V(0, 70, -34),
				Face = 180,
				Expression = "idle",
			},
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(5, 5, 10), Look = V(0, 4, -6), Fov = 52 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.umbra.pip1", Expression = "happy" },

			-- Umbra kracht auf die Säule gegenüber
			{ Type = "Music", Name = "", Fade = 0.2 },
			{ Type = "Sound", Name = "FallWhistle" },
			{ Type = "Camera", Pos = V(6, 4, 9), Look = V(0, 8, -34), Fov = 58 },
			{
				Type = "Move",
				Actor = "Umbra",
				To = V(0, 2, -34),
				Time = 0.7,
				Ease = "Quad",
				EaseDirection = "In",
			},
			{ Type = "Sound", Name = "Impact" },
			{ Type = "Shake", Time = 0.9, Strength = 0.6, Wait = false },
			{ Type = "Pop", Actor = "Umbra", Size = 12, Color = SHADOW },
			{ Type = "Pose", Actor = "Umbra", Name = "Slam" },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 0.8 },
			{ Type = "Wait", Time = 0.7 },
			{ Type = "Music", Name = "NoxTheme", Fade = 0.4 },
			{ Type = "Pose", Actor = "Umbra", Name = "Guard" },
			{ Type = "Camera", Pos = V(-8, 7, -12), Look = V(0, 10, -34), Fov = 52 },
			{ Type = "Sound", Name = "NoxRoar", Pitch = 0.8 },
			{
				Type = "Banner",
				Title = "boss.umbra.name",
				Subtitle = "boss.umbra.title",
				Time = 2.6,
				Wait = false,
			},
			{ Type = "Camera", ToPos = V(-7, 8, -13), ToLook = V(0, 9, -34), Time = 2.4, Ease = "Sine" },
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.umbra.umbra1", Expression = "angry" },
			{ Type = "Pose", Actor = "Umbra", Name = "Point" },
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.umbra.umbra2", Expression = "idle" },

			{ Type = "Camera", Pos = V(3.5, 4.6, 5), Look = "Pip", Fov = 46 },
			{ Type = "Expression", Actor = "Pip", Value = "angry" },
			{ Type = "Animate", Actor = "Pip", Name = "Bounce", Time = 0.6 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.umbra.pip2", Expression = "angry" },

			-- seine Laterne: darin flackert gefangenes Sternenlicht
			{ Type = "Camera", Pos = V(-3, 9, -20), Look = V(0, 10, -36), Fov = 36 },
			{ Type = "Pose", Actor = "Umbra", Name = "Guard" },
			{ Type = "Effect", Actor = "Umbra", Name = "Sparkle", On = true },
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.umbra.umbra3", Expression = "idle" },
			{ Type = "Effect", Actor = "Umbra", Name = "Sparkle", On = false },
			{ Type = "Camera", Pos = V(6, 4, 9), Look = V(0, 10, -34), Fov = 58 },
			{ Type = "Pose", Actor = "Umbra", Name = "Windup" },
			{ Type = "Sound", Name = "Whoosh" },
			{
				Type = "Move",
				Actor = "Umbra",
				To = V(0, 80, -70),
				Time = 0.9,
				Ease = "Quad",
				EaseDirection = "In",
			},
			{ Type = "Hide", Actor = "Umbra" },
			{ Type = "Music", Release = true, Fade = 1.2 },
			{ Type = "Wait", Time = 0.4 },

			{ Type = "Camera", Pos = V(2.6, 4.4, 5.2), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.umbra.pip3", Expression = "scared" },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.umbra.pip4", Expression = "happy" },
			{ Type = "Fade", To = 1, Time = 0.6 },
		},
	},

	-- 5: nach den Schattenfeldern --------------------------------------------------------
	{
		Id = "MeadowsDarken",
		TitleKey = "cutscene.darken.title",
		Order = 5,
		Sets = { Meadow = fadingMeadow() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Meadow" },
			{
				Type = "Ambience",
				Brightness = 0.04,
				Saturation = 0.1,
				Tint = Color3.fromRGB(255, 244, 232),
				Time = 0,
			},
			{ Type = "Player", At = V(-1.5, 3.2, 2) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.2, 3.6, -2.5),
				Face = 170,
				Scale = 0.7,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Lumi",
				Model = "Lumi",
				At = V(5, 7, -12),
				Face = 165,
				Scale = 1.3,
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Lumi", Transparency = 0.7, Color = LUMI_PINK },
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(4, 4.8, 9), Look = V(0, 3.6, -4), Fov = 52 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Animate", Actor = "Pip", Name = "Bounce", Time = 0.6 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.darken.pip1", Expression = "happy" },

			-- der Schatten erreicht die Wiese
			{ Type = "Music", Name = "", Fade = 0.4 },
			{ Type = "Sound", Name = "DarkZap" },
			{ Type = "Shake", Time = 1.2, Strength = 0.25, Wait = false },
			{
				Type = "PropTint",
				Group = "Flowers",
				Color = Color3.fromRGB(70, 66, 84),
				Amount = 0.92,
				Time = 2.6,
				Lights = false,
				Wait = false,
			},
			{
				Type = "PropTint",
				Group = "Meadow",
				Color = Color3.fromRGB(96, 92, 120),
				Amount = 0.75,
				Time = 2.6,
				Wait = false,
			},
			{
				Type = "Ambience",
				Brightness = -0.06,
				Saturation = -0.55,
				Tint = Color3.fromRGB(214, 202, 236),
				Time = 2.6,
			},
			{ Type = "Sound", Name = "Impact" },
			{ Type = "PropMove", Group = "Banner", By = V(0, 16, 0), Time = 0.8, Ease = "Back" },
			{ Type = "Expression", Actor = "Pip", Value = "sad" },
			{ Type = "Camera", Pos = V(2.6, 4.4, 5.2), Look = "Pip", Fov = 46 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.darken.pip2", Expression = "sad" },

			-- Lumi, kaum noch zu sehen
			{ Type = "Show", Actor = "Lumi" },
			{ Type = "Sound", Name = "Sparkle", Pitch = 0.7 },
			{ Type = "Look", Actor = "Pip", At = "Lumi" },
			{ Type = "Camera", Pos = V(-3, 4.4, 4), Look = V(4, 6.6, -11), Fov = 50 },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.darken.lumi1", Expression = "sad" },
			{ Type = "Ghost", Actor = "Lumi", Transparency = 0.88, Color = LUMI_PINK },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.darken.lumi2", Expression = "scared" },
			{ Type = "Hide", Actor = "Lumi" },
			{ Type = "Wait", Time = 0.5 },

			{ Type = "Camera", Pos = V(2.4, 4.4, 5), Look = "Pip", Fov = 44 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Music", Release = true, Fade = 1.2 },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.darken.pip3", Expression = "angry" },
			{ Type = "Fade", To = 1, Time = 0.6 },
		},
	},

	-- 6: vor dem Schattenturm ------------------------------------------------------------
	{
		Id = "BeforeTheTower",
		TitleKey = "cutscene.tower.title",
		Order = 6,
		Sets = { Tower = towerFoot() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Tower" },
			{
				Type = "Ambience",
				Brightness = -0.08,
				Saturation = -0.1,
				Tint = Color3.fromRGB(224, 204, 255),
				Time = 0,
			},
			{ Type = "Player", At = V(-1.5, 3.2, 2.5) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.2, 3.6, -1.5),
				Face = 170,
				Scale = 0.7,
				Expression = "scared",
			},
			{
				Type = "Spawn",
				Actor = "Lumi",
				Model = "Lumi",
				At = V(0, 57, -50),
				Face = 180,
				Scale = 0.9,
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Lumi", Transparency = 0.3, Color = LUMI_PINK },
			{
				Type = "Spawn",
				Actor = "Umbra",
				Model = "Umbra",
				At = V(0, 54, -66),
				Face = 180,
				Scale = 2.2,
				Expression = "angry",
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Umbra", Transparency = 0.45, Color = SHADOW },
			{ Type = "Bars", On = true },
			{ Type = "Music", Name = "", Fade = 0.6 },
			{ Type = "Camera", Pos = V(3, 3, 9), Look = V(0, 8, -8), Fov = 55 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Camera", ToPos = V(2, 2.6, 11), ToLook = V(0, 50, -50), Time = 3.2, Ease = "Sine" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.tower.pip1", Expression = "scared" },

			{ Type = "Show", Actor = "Lumi" },
			{ Type = "Burst", Actor = "Lumi", Count = 24, Color = LUMI_PINK },
			{ Type = "Sound", Name = "Sparkle" },
			{ Type = "Camera", Pos = V(8, 50, -28), Look = V(0, 57, -50), Fov = 40 },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.tower.lumi1", Expression = "happy" },
			{ Type = "Music", Name = "NoxTheme", Fade = 0.5 },
			{ Type = "Show", Actor = "Umbra" },
			{ Type = "Sound", Name = "NoxRoar", Pitch = 0.8 },
			{ Type = "Shake", Time = 1.0, Strength = 0.35, Wait = false },
			{ Type = "Pose", Actor = "Umbra", Name = "Guard" },
			{ Type = "Expression", Actor = "Lumi", Value = "scared" },
			{
				Type = "Camera",
				ToPos = V(10, 52, -20),
				ToLook = V(0, 66, -60),
				Time = 1.2,
				Ease = "Sine",
				ToFov = 55,
			},
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.tower.umbra1", Expression = "angry" },
			{ Type = "Flash", Time = 0.3 },
			{ Type = "Hide", Actor = "Umbra" },
			{ Type = "Hide", Actor = "Lumi" },

			{ Type = "Camera", Pos = V(2.6, 4.4, 5.2), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Expression", Actor = "Pip", Value = "angry" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.tower.pip2", Expression = "angry" },
			{ Type = "Music", Release = true, Fade = 1.0 },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.tower.pip3", Expression = "happy" },
			{ Type = "Fade", To = 1, Time = 0.6 },
		},
	},

	-- 7: Boss-Intro in der Arena (spielt, sobald man die Turmspitze betritt) -------------------
	{
		Id = "BossIntro",
		TitleKey = "cutscene.bossintro.title",
		Order = 7,
		Sets = { Arena = arena(true, false) },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Arena" },
			{
				Type = "Ambience",
				Brightness = -0.08,
				Saturation = -0.05,
				Tint = Color3.fromRGB(224, 204, 255),
				Time = 0,
			},
			{ Type = "Player", At = V(-2, 3.2, 26) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1, 3.6, 22.5),
				Face = 0,
				Scale = 0.7,
				Expression = "scared",
			},
			{
				Type = "Spawn",
				Actor = "Umbra",
				Model = "Umbra",
				At = V(0, 0, -31),
				Face = 180,
				Expression = "idle",
			},
			{ Type = "Bars", On = true },
			{ Type = "Music", Name = "", Fade = 0.4 },
			{ Type = "Camera", Pos = V(0, 9, 44), Look = V(0, 6, -20), Fov = 55 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Camera", ToPos = V(0, 6, 6), ToLook = V(0, 9, -31), Time = 3.0, Ease = "Sine" },
			{ Type = "Pose", Actor = "Umbra", Name = "Guard" },
			{ Type = "Sound", Name = "Impact" },
			{ Type = "Shake", Time = 0.5, Strength = 0.4 },
			{ Type = "Music", Name = "BossPhase1", Fade = 0.3 },
			{ Type = "Pose", Actor = "Umbra", Name = "Roar" },
			{ Type = "Expression", Actor = "Umbra", Value = "angry" },
			{ Type = "Sound", Name = "NoxRoar" },
			{ Type = "Shake", Time = 1.2, Strength = 0.5, Wait = false },
			{ Type = "Camera", Pos = V(-9, 6, -10), Look = V(0, 10, -31), Fov = 50 },
			{ Type = "Banner", Title = "boss.umbra.name", Subtitle = "boss.umbra.title", Time = 3 },
			{ Type = "Pose", Actor = "Umbra", Name = "Point" },
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.bossintro.umbra1", Expression = "angry" },
			{ Type = "Pose", Actor = "Umbra", Name = "Windup" },
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.bossintro.umbra2", Expression = "angry" },
			{ Type = "Camera", Pos = V(3.5, 5, 28), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Expression", Actor = "Pip", Value = "angry" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.bossintro.pip1", Expression = "angry" },
			{ Type = "Camera", Pos = V(0, 6, 4), Look = V(0, 9, -31), Fov = 50 },
			{ Type = "Pose", Actor = "Umbra", Name = "Slam" },
			{ Type = "Sound", Name = "Impact" },
			{ Type = "Flash", Time = 0.3 },
			{ Type = "Fade", To = 1, Time = 0.3 },
		},
	},

	-- 8: nach dem Sieg über Umbra --------------------------------------------------------------
	{
		Id = "AfterVictory",
		TitleKey = "cutscene.victory.title",
		Order = 8,
		Sets = { Arena = arena(false, true) },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Arena" },
			{
				Type = "Ambience",
				Brightness = -0.04,
				Saturation = 0,
				Tint = Color3.fromRGB(232, 220, 255),
				Time = 0,
			},
			{ Type = "Player", At = V(-2, 3.2, 10) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1, 3.6, 6.5),
				Face = 0,
				Scale = 0.7,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Umbra",
				Model = "Umbra",
				At = V(0, 0, -20),
				Face = 180,
				Expression = "hurt",
			},
			{
				Type = "Spawn",
				Actor = "Nox",
				Model = "Nox",
				At = V(0, 52, -130),
				Face = 180,
				Scale = 6,
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Nox", Transparency = 0.4, Color = SHADOW },
			{
				Type = "Spawn",
				Actor = "Lumi",
				Model = "Lumi",
				At = V(26, 62, -104),
				Face = 200,
				Scale = 2.2,
				Expression = "scared",
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Lumi", Transparency = 0.35, Color = LUMI_PINK },
			{ Type = "Bars", On = true },
			{ Type = "Music", Name = "", Fade = 0.3 },
			{ Type = "Camera", Pos = V(7, 7, 14), Look = V(0, 8, -20), Fov = 52 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },

			-- Umbra zerfällt, das gefangene Licht ist frei
			{ Type = "Pose", Actor = "Umbra", Name = "Stagger" },
			{ Type = "Effect", Actor = "Umbra", Name = "Shadow", On = true },
			{ Type = "Animate", Actor = "Umbra", Name = "Shake", Time = 1.4 },
			{ Type = "Say", Actor = "Umbra", Key = "cutscene.victory.umbra1", Expression = "hurt" },
			{ Type = "Sound", Name = "SkyCrack" },
			{ Type = "Shake", Time = 1.4, Strength = 0.5, Wait = false },
			{ Type = "Burst", Actor = "Umbra", Count = 60, Color = STAR_GOLD },
			{ Type = "Scale", Actor = "Umbra", To = 0.08, Time = 1.3 },
			{ Type = "Pop", Actor = "Umbra", Size = 18, Color = STAR_GOLD },
			{ Type = "Hide", Actor = "Umbra" },
			{ Type = "Sound", Name = "SkyShatter" },
			{ Type = "Flash", Time = 0.5 },
			{ Type = "Sound", Name = "Fanfare" },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.8 },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Camera", Pos = V(3.4, 4.8, 11), Look = "Pip", Fov = 46 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.victory.pip1", Expression = "happy" },

			-- der Käfig ist leer
			{ Type = "Pose", Actor = "Pip" },
			{ Type = "Move", Actor = "Pip", To = V(2, 15, -36), Time = 1.3, Ease = "Sine", Arc = 3 },
			{ Type = "Camera", Pos = V(8, 15, -28), Look = V(0, 17, -44), Fov = 44 },
			{ Type = "Look", Actor = "Pip", At = V(0, 17, -44) },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 0.7 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.victory.pip2", Expression = "scared" },

			-- Nox' Projektion am Himmel: Lumi ist längst woanders
			{ Type = "Music", Name = "NoxTheme", Fade = 0.4 },
			{ Type = "Sound", Name = "NoxRoar" },
			{
				Type = "PropTint",
				Group = "Sky",
				Color = Color3.fromRGB(10, 6, 30),
				Amount = 0.7,
				Time = 1.5,
				Wait = false,
			},
			{ Type = "Show", Actor = "Nox" },
			{ Type = "Pose", Actor = "Nox", Name = "Menace" },
			{ Type = "Camera", Pos = V(4, 12, -4), Look = V(4, 56, -110), Fov = 64 },
			{ Type = "Look", Actor = "Pip", At = V(0, 60, -120) },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.victory.nox1", Expression = "smug" },
			{ Type = "Show", Actor = "Lumi" },
			{ Type = "Burst", Actor = "Lumi", Count = 30, Color = LUMI_PINK },
			{ Type = "Pose", Actor = "Nox", Name = "Hold" },
			{ Type = "Say", Actor = "Lumi", Key = "cutscene.victory.lumi1", Expression = "scared" },
			{ Type = "Pose", Actor = "Nox", Name = "Laugh" },
			{ Type = "Animate", Actor = "Nox", Name = "Shake", Time = 1.0 },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.victory.nox2", Expression = "angry" },
			{ Type = "Flash", Time = 0.4 },
			{ Type = "Hide", Actor = "Nox" },
			{ Type = "Hide", Actor = "Lumi" },
			{ Type = "Sound", Name = "DarkZap", Pitch = 0.8 },
			{ Type = "Music", Name = "", Fade = 0.8 },
			{ Type = "Wait", Time = 0.6 },

			-- weiter geht es in Welt 2
			{ Type = "Camera", Pos = V(5, 16, -30), Look = "Pip", Fov = 44 },
			{ Type = "Expression", Actor = "Pip", Value = "angry" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.victory.pip3", Expression = "angry" },
			{
				Type = "Camera",
				ToPos = V(8, 18, -22),
				ToLook = V(0, 40, -120),
				Time = 3.4,
				Ease = "Sine",
				Wait = false,
			},
			{
				Type = "Banner",
				Title = "cutscene.victory.next",
				Subtitle = "cutscene.victory.world2",
				Time = 3.4,
			},
			{ Type = "Music", Release = true, Fade = 1.0 },
			{ Type = "Fade", To = 1, Time = 1.0 },
		},
	},

	-- Teaser auf Welt 2 "Das Sternenmeer" (88 s, zur eigenen Musik): nach dem Sieg über Umbra
	-- einmal in der Lobby. Regie, Kamera und Effekte im Lobby-Place (Client.NextWorld).
	{
		Id = "NextWorld",
		TitleKey = "cutscene.nextworld.title",
		Order = 8.5,
		Custom = true,
		Steps = {},
	},

	-- 9: Geheim-Szene bei 100 % (Weltkarte) -------------------------------------------------------
	{
		Id = "BlackStars",
		TitleKey = "cutscene.blackstars.title",
		Order = 9,
		Sets = { Garden = blackGarden() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Garden" },
			{
				Type = "Ambience",
				Brightness = 0,
				Saturation = -0.1,
				Tint = Color3.fromRGB(236, 230, 255),
				Time = 0,
			},
			{ Type = "PropTint", Group = "Star", Color = Color3.fromRGB(20, 14, 40), Amount = 1, Time = 0 },
			{
				Type = "PropTint",
				Group = "BlackStars",
				Color = Color3.fromRGB(20, 14, 40),
				Amount = 1,
				Time = 0,
			},
			{ Type = "Hide", Actor = "Memory" },
			{ Type = "Ghost", Actor = "Memory", Transparency = 0.45, Color = Color3.fromRGB(170, 140, 255) },
			{ Type = "Player", At = V(-1.6, 3.2, 4) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(3.2, 3.6, 0),
				Face = 150,
				Scale = 0.7,
				Expression = "scared",
			},
			{ Type = "Bars", On = true },
			{ Type = "Music", Name = "", Fade = 1.0 },
			{ Type = "Camera", Pos = V(5, 5.5, 12), Look = V(0, 3, -8), Fov = 52 },
			{ Type = "Fade", To = 0, Time = 1.0, Wait = false },
			{ Type = "Camera", ToPos = V(3.5, 4.6, 8), ToLook = V(0, 2.4, -10), Time = 2.6, Ease = "Sine" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.blackstars.pip1", Expression = "scared" },

			-- eine Erinnerung: ein Sternenkind, das nicht mehr leuchtet
			{ Type = "Sound", Name = "Sparkle", Pitch = 0.7 },
			{ Type = "Show", Actor = "Memory" },
			{ Type = "Expression", Actor = "Memory", Value = "sad" },
			{
				Type = "Camera",
				ToPos = V(-3.5, 4.2, 3.5),
				ToLook = V(0.8, 2.8, -4),
				Time = 2.0,
				Ease = "Sine",
			},
			{ Type = "Say", Actor = "Pip", Key = "cutscene.blackstars.pip2", Expression = "sad" },
			{ Type = "Say", Actor = "Memory", Key = "cutscene.blackstars.memory1", Expression = "sad" },
			{ Type = "Animate", Actor = "Memory", Name = "Shake", Time = 0.9 },
			{ Type = "Effect", Actor = "Memory", Name = "Shadow", On = true },
			{ Type = "Say", Actor = "Memory", Key = "cutscene.blackstars.memory2", Expression = "angry" },
			{ Type = "Scale", Actor = "Memory", To = 1.3, Time = 1.0 },
			{ Type = "Sound", Name = "NoxRoar", Pitch = 1.3 },
			{ Type = "Flash", Time = 0.3 },
			{ Type = "Hide", Actor = "Memory" },
			{ Type = "Wait", Time = 0.6 },

			{ Type = "Camera", Pos = V(4.6, 4.4, 5.8), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.blackstars.pip3", Expression = "sad" },
			-- im schwarzen Stern glimmt noch etwas
			{ Type = "Sound", Name = "Sparkle" },
			{ Type = "PropTint", Group = "Star", Color = STAR_GOLD, Amount = 0.45, Time = 1.6, Wait = false },
			{ Type = "Camera", Pos = V(-3.5, 4.2, 1), Look = V(0, 2.4, -10), Fov = 44 },
			{ Type = "Look", Actor = "Pip", At = V(0, 2.4, -10) },
			{ Type = "Wait", Time = 1.4 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.blackstars.pip4", Expression = "happy" },
			{ Type = "Music", Release = true, Fade = 1.2 },
			{ Type = "Fade", To = 1, Time = 1.0 },
		},
	},
}

-- Szenen des Laternentals (Kürbisnacht) stehen in einem eigenen Modul
for _, def in require(script.Parent.CutscenesHollow) :: { any } do
	table.insert(Cutscenes, def :: CutsceneDef)
end

local byId: { [string]: CutsceneDef } = {}
-- ältere Szene -> die neue, die sie ersetzt
local replacedBy: { [string]: string } = {}
for _, def in Cutscenes do
	assert(not byId[def.Id], `Config.Cutscenes: Id doppelt: {def.Id}`)
	byId[def.Id] = def
	if def.Replaces then
		replacedBy[def.Replaces] = def.Id
	end
end

-- Gilt diese Szene als gesehen? (auch, wenn man die ältere gesehen hat, die sie ersetzt)
local function isSeen(seen: { [string]: boolean }, id: string): boolean
	if seen[id] then
		return true
	end
	local def = byId[id]
	return def ~= nil and def.Replaces ~= nil and seen[def.Replaces] == true
end

return table.freeze({
	List = Cutscenes,
	ById = byId,
	ReplacedBy = table.freeze(replacedBy),
	isSeen = isSeen,
})
