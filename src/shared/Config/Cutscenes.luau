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
--   Part { At, Props }.

local V = Vector3.new

export type Step = { [string]: any }

export type CutsceneDef = {
	Id: string,
	TitleKey: string, -- Name im Erinnerungen-Menü
	Order: number,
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

local Cutscenes: { CutsceneDef } = {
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
}

local byId: { [string]: CutsceneDef } = {}
for _, def in Cutscenes do
	byId[def.Id] = def
end

return table.freeze({
	List = Cutscenes,
	ById = byId,
})
