--!strict
-- Cutscenes des Laternentals (Welt 10, Kürbisnacht). Gleiche Form und Schritte wie
-- Config.Cutscenes (dort beschrieben) – Config.Cutscenes hängt diese Liste an seine an.
--   PumpkinNightRecap   Kurzfassung des Server-Moments "Die Kürbisnacht beginnt" (Lobby): für
--                       alle, die nicht dabei waren – spielt beim ersten Gang ans Kürbistor
--   HollowArrival       vor H-1: Pip und die Spielfigur purzeln ins Tal, die Lichter fliegen
--                       zum Schloss
--   GrusellaWarning     nach H-2: Grusella warnt die beiden – und wirkt dabei traurig
--   CastleInSight       nach H-4: am Schloss weckt Grusella Kürbert mit den Lichtern
--   KuerbertAwakens     vor H-5: Kürbert erwacht (Boss-Einstieg)
--   LanternForGrusella  nach H-5: die Laterne für Grusella, die Lichter kehren heim, Nox' Gruß
-- Figuren: Pip, Grusella, Kuerbert, Nox, StarKid (fehlt Grusella oder Kürbert, springt eine
-- Ersatzfigur ein: Shared.Client.StandIns). Requisiten: ReplicatedStorage.CutsceneProps
-- (tools/studio/07_build_cutscene_props.luau) – fehlt eine, bleibt die Stelle leer.
-- World = 10: im Erinnerungen-Menü erst sichtbar, wenn man die Szene gesehen hat.

local V = Vector3.new
local rgb = Color3.fromRGB

local ORANGE = rgb(255, 160, 60)
local VIOLET = rgb(176, 110, 255)
local WISP = rgb(255, 196, 110)
local SHADOW = rgb(150, 90, 230)

local KID_TINTS = { rgb(255, 190, 210), rgb(170, 225, 255), rgb(190, 255, 200), rgb(255, 235, 160) }

-- Irrlichter (leuchtende Kugeln einer Gruppe), anfangs unsichtbar
local function wisps(
	items: { { [string]: any } },
	group: string,
	center: Vector3,
	count: number,
	spread: Vector3,
	size: number?
)
	local random = Random.new(#group * 13 + count)
	for _ = 1, count do
		table.insert(items, {
			Kind = "Part",
			Group = group,
			At = center + V(
				random:NextNumber(-1, 1) * spread.X,
				random:NextNumber(-1, 1) * spread.Y,
				random:NextNumber(-1, 1) * spread.Z
			),
			Props = {
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * (size or 0.9) * random:NextNumber(0.7, 1.2),
				Material = Enum.Material.Neon,
				Color = WISP,
				Transparency = 1,
			},
		})
	end
end

-- Ein Tal voller Kürbisse unter dem Kürbismond, hinten das Schloss
local function valley(): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "PumpkinIsletL", At = V(0, 0, 0), Group = "Ground" },
		{ Kind = "Prop", Model = "PumpkinFence", At = V(-9, 0, -6), Yaw = 20 },
		{ Kind = "Prop", Model = "PumpkinFence", At = V(9, 0, -8), Yaw = -15 },
		{ Kind = "Prop", Model = "PumpkinLamp", At = V(-11, 0, 4), Yaw = 40 },
		{ Kind = "Prop", Model = "PumpkinLamp", At = V(11, 0, 2), Yaw = 200 },
		{ Kind = "Prop", Model = "PumpkinTree", At = V(-14, 0, -14), Yaw = 30, Scale = 1.2 },
		{ Kind = "Prop", Model = "PumpkinBouncer", At = V(6, 0, -3), Yaw = 160, Scale = 0.8 },
		{ Kind = "Prop", Model = "PumpkinIsletM", At = V(-30, -10, -40), Yaw = 60 },
		{ Kind = "Prop", Model = "PumpkinIsletM", At = V(34, -6, -52), Yaw = 120 },
		{ Kind = "Prop", Model = "PumpkinIsletS", At = V(12, -4, -74), Yaw = 200 },
		-- (weit hinten: eine ferne Silhouette mit Lichtern, keine Wand direkt hinter den Figuren)
		{ Kind = "Prop", Model = "HollowMapCastle", At = V(0, 10, -320), Scale = 2.2, Group = "Castle" },
		{ Kind = "Prop", Model = "PumpkinBackdrop", At = V(46, 70, -260), Scale = 2.2 },
		{ Kind = "Lantern", At = V(-11, 4.6, 4), Color = ORANGE },
		{ Kind = "Lantern", At = V(11, 4.6, 2), Color = ORANGE },
	}
	wisps(items, "Wisps", V(0, 5, -6), 12, V(10, 2, 6))
	return items
end

-- Wisperwald: krumme Bäume, Laternen im Nebel
local function woods(): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "PumpkinIsletL", At = V(0, 0, 0), Group = "Ground" },
		{ Kind = "Prop", Model = "PumpkinTree", At = V(-12, 0, -8), Yaw = 30, Scale = 1.4 },
		{ Kind = "Prop", Model = "PumpkinTree", At = V(13, 0, -10), Yaw = 200, Scale = 1.3 },
		{ Kind = "Prop", Model = "PumpkinTree", At = V(-20, -2, -26), Yaw = 80, Scale = 1.7 },
		{ Kind = "Prop", Model = "PumpkinTree", At = V(22, -2, -30), Yaw = 260, Scale = 1.6 },
		{ Kind = "Prop", Model = "HollowLanternPost", At = V(-6, 0, -4), Yaw = 20 },
		{ Kind = "Prop", Model = "PumpkinLamp", At = V(7, 0, 3), Yaw = 200 },
		{ Kind = "Lantern", At = V(-12, 7, -8), Color = VIOLET },
		{ Kind = "Lantern", At = V(13, 7, -10), Color = ORANGE },
	}
	-- Fledermäuse, die Grusella schickt (dunkle Kugeln, erst unsichtbar)
	local random = Random.new(5)
	for _ = 1, 14 do
		table.insert(items, {
			Kind = "Part",
			Group = "Bats",
			At = V(random:NextNumber(-8, 8), random:NextNumber(8, 14), -18 + random:NextNumber(-3, 3)),
			Props = {
				Shape = Enum.PartType.Ball,
				Size = V(1.1, 0.7, 1.1),
				Color = rgb(40, 24, 60),
				Transparency = 1,
			},
		})
	end
	return items
end

-- Vor Grusellas Schloss: das Tor, der Kürbismond, ein Kürbisfeld
local function castleGate(): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "PumpkinIsletL", At = V(0, 0, 0), Group = "Ground", Scale = 1.3 },
		{ Kind = "Prop", Model = "HollowMapCastle", At = V(0, -4, -70), Scale = 1.8, Group = "Castle" },
		{ Kind = "Prop", Model = "PumpkinArch", At = V(0, 0, -22), Scale = 1.6 },
		{ Kind = "Prop", Model = "PumpkinLamp", At = V(-9, 0, -14), Yaw = 30 },
		{ Kind = "Prop", Model = "PumpkinLamp", At = V(9, 0, -14), Yaw = 210 },
		{ Kind = "Prop", Model = "PumpkinBackdrop", At = V(-40, 60, -220), Scale = 2.4 },
		{ Kind = "Lantern", At = V(-9, 4.6, -14), Color = ORANGE },
		{ Kind = "Lantern", At = V(9, 4.6, -14), Color = ORANGE },
	}
	-- Lichter im Beutel: fließen von Grusella hinunter zu Kürbert
	wisps(items, "Wisps", V(10, 24, -26), 12, V(1.2, 1.2, 1.2), 0.8)
	return items
end

-- Oben auf dem Schloss unter dem Kürbismond: die Arena
local function castleTop(withLights: boolean): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "PumpkinIsletL", At = V(0, 0, -10), Scale = 1.5, Group = "Ground" },
		{ Kind = "Prop", Model = "PumpkinBackdrop", At = V(0, 50, -170), Scale = 2.8 },
	}
	for index, at in { V(-22, 0, -24), V(22, 0, -24), V(-26, 0, 4), V(26, 0, 4), V(-12, 0, 18), V(12, 0, 18) } do
		table.insert(items, { Kind = "Prop", Model = "PumpkinLamp", At = at, Yaw = index * 60 })
		table.insert(
			items,
			{ Kind = "Lantern", At = at + V(0, 4.6, 0), Color = if index % 2 == 0 then ORANGE else VIOLET }
		)
	end
	if withLights then
		-- die gestohlenen Lichter in Kürberts Brust (fliegen am Ende heim)
		wisps(items, "Lights", V(0, 10.5, -26), 24, V(2.5, 2, 1.5), 0.9)
		-- die geschnitzte Laterne für Grusella (in Pips Händen, erst unsichtbar)
		table.insert(items, {
			Kind = "Part",
			Group = "Gift",
			At = V(1.6, 4.4, -3),
			Props = {
				Shape = Enum.PartType.Ball,
				Size = V(1.6, 1.4, 1.6),
				Material = Enum.Material.Neon,
				Color = ORANGE,
				Transparency = 1,
			},
		})
		table.insert(items, {
			Kind = "Part",
			Group = "Gift",
			At = V(1.6, 5.25, -3),
			Props = {
				Shape = Enum.PartType.Cylinder,
				Size = V(0.4, 0.3, 0.3),
				Color = rgb(70, 120, 50),
				Transparency = 1,
			},
		})
	end
	return items
end

-- Das Kürbisfest der Sternwarte (für die Kurzfassung): Kürbisse, Sternenkinder, Lichter
local function festival(): { { [string]: any } }
	local items: { { [string]: any } } = {
		{ Kind = "Prop", Model = "MeadowIsletL", At = V(0, 0, 0), Group = "Ground" },
		{ Kind = "Prop", Model = "HwPumpkinL", At = V(-9, 0, -8), Yaw = 20 },
		{ Kind = "Prop", Model = "HwPumpkinStack", At = V(9, 0, -9), Yaw = 200 },
		{ Kind = "Prop", Model = "HwPumpkinM", At = V(-12, 0, 2), Yaw = 70 },
		{ Kind = "Prop", Model = "HwPumpkinM", At = V(12, 0, 1), Yaw = 250 },
		{ Kind = "Prop", Model = "HwLanternPost", At = V(-5, 0, -12), Yaw = 10 },
		{ Kind = "Prop", Model = "HwBanner", At = V(5, 0, -13), Yaw = 190 },
		{ Kind = "Prop", Model = "HollowGate", At = V(0, -16, -28), Group = "Gate" },
	}
	for index = 1, 4 do
		local angle = (index - 2.5) * 0.5
		table.insert(items, {
			Kind = "Actor",
			Name = "Kid" .. index,
			Model = "StarKid",
			At = V(math.sin(angle) * 6, 1.8, math.cos(angle) * 3 - 2),
			LookAt = V(0, 2, -8),
			Scale = 0.85,
			Tint = KID_TINTS[index],
			Group = "Kids",
		})
	end
	-- die Lichter in den Kürbissen
	for _, at in { V(-9, 3, -6), V(9, 5.5, -7), V(-12, 1.6, 3.6), V(12, 1.6, 2.6), V(-5, 6, -12) } do
		table.insert(items, {
			Kind = "Part",
			Group = "Lights",
			At = at,
			Props = {
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 1.2,
				Material = Enum.Material.Neon,
				Color = ORANGE,
				Transparency = 0.05,
			},
		})
	end
	return items
end

local List: { { [string]: any } } = {
	-- Kurzfassung des Moments am Kürbistor (Lobby) -------------------------------------------
	{
		Id = "PumpkinNightRecap",
		TitleKey = "cutscene.hwrecap.title",
		Order = 100,
		World = 10,
		Sets = { Festival = festival() },
		Steps = {
			{ Type = "Space", In = "LobbyGate" },
			{ Type = "Player", At = V(0, 3.2, -14), Radius = 40 },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(2.4, 4.6, -10),
				Face = 180,
				Scale = 0.7,
				Expression = "happy",
			},
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(7, 5.5, -22), Look = V(1, 4, -10), Fov = 52 },
			{ Type = "Fade", To = 0, Time = 0.6, Wait = false },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Animate", Actor = "Pip", Name = "Bounce", Time = 0.6 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwrecap.pip1", Expression = "scared" },
			{ Type = "Fade", To = 1, Time = 0.5 },

			-- Rückblick: das Fest
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Festival" },
			{ Type = "Ambience", Brightness = -0.04, Saturation = -0.1, Tint = rgb(236, 220, 255), Time = 0 },
			{
				Type = "Spawn",
				Actor = "Grusella",
				Model = "Grusella",
				At = V(-60, 40, -60),
				Face = 120,
				Hidden = true,
				Expression = "smug",
			},
			{ Type = "Camera", Pos = V(0, 7, 20), Look = V(0, 4, -6), Fov = 55 },
			{ Type = "Fade", To = 0, Time = 0.6, Wait = false },
			{ Type = "Camera", ToPos = V(0, 6, 15), Time = 3, Ease = "Sine", Wait = false },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwrecap.pip2", Expression = "happy" },

			{ Type = "Sound", Name = "HwThunder" },
			{ Type = "Flash", Time = 0.4 },
			{ Type = "Shake", Time = 0.8, Strength = 0.4, Wait = false },
			{ Type = "Show", Actor = "Grusella" },
			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{ Type = "Sound", Name = "HwWitchMagic" },
			{ Type = "Camera", Pos = V(4, 4, 16), Look = "Grusella", Fov = 58, Wait = false },
			{ Type = "Move", Actor = "Grusella", To = V(0, 12, -10), Time = 2.2, Ease = "Sine", Arc = 6 },
			{ Type = "Look", Actor = "Grusella", At = V(0, 3, 4) },
			{ Type = "Pose", Actor = "Grusella", Name = "Cackle" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwrecap.grusella1", Expression = "happy" },

			{ Type = "Pose", Actor = "Grusella", Name = "Grab" },
			{ Type = "Sound", Name = "HwLightSuck" },
			{
				Type = "PropMove",
				Group = "Lights",
				By = V(0, 9, -6),
				Time = 1.6,
				Ease = "Quad",
				Wait = false,
			},
			{ Type = "PropFade", Group = "Lights", To = 1, Time = 1.6, Wait = false },
			{ Type = "Animate", Actor = "Kid1", Name = "Shake", Time = 1 },
			{ Type = "Animate", Actor = "Kid3", Name = "Shake", Time = 1 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwrecap.pip3", Expression = "scared" },

			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{
				Type = "Move",
				Actor = "Grusella",
				To = V(30, 40, -90),
				Time = 1.6,
				Ease = "Quad",
				Wait = false,
			},
			{ Type = "Camera", Pos = V(0, 5, 12), Look = V(0, 6, -28), Fov = 60 },
			{ Type = "Sound", Name = "HwGateRise" },
			{ Type = "Shake", Time = 2.2, Strength = 0.7, Wait = false },
			{ Type = "PropMove", Group = "Gate", By = V(0, 16, 0), Time = 2, Ease = "Back", Wait = false },
			{ Type = "Wait", Time = 1.2 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwrecap.pip4", Expression = "scared" },
			{ Type = "Fade", To = 1, Time = 0.5 },

			-- zurück am echten Tor
			{ Type = "Space", In = "LobbyGate" },
			{ Type = "Ambience", Brightness = 0, Saturation = 0, Tint = Color3.new(1, 1, 1), Time = 0 },
			{ Type = "Hide", Actor = "Grusella" },
			{ Type = "Move", Actor = "Pip", To = V(2.4, 4.6, -10), Time = 0 },
			{ Type = "Camera", Pos = V(-6, 5, -24), Look = V(0, 6, 0), Fov = 55 },
			{ Type = "Fade", To = 0, Time = 0.5, Wait = false },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwrecap.pip5", Expression = "angry" },
			{ Type = "Pose", Actor = "Pip" },
		},
	},

	-- vor H-1: Ankunft im Laternental --------------------------------------------------------
	{
		Id = "HollowArrival",
		TitleKey = "cutscene.hwarrival.title",
		Order = 101,
		World = 10,
		Sets = { Valley = valley() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Valley" },
			{ Type = "Ambience", Brightness = -0.03, Saturation = 0.08, Tint = rgb(236, 222, 255), Time = 0 },
			{ Type = "Player", At = V(-1.5, 3.2, 3) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(6, 40, 6),
				Face = 160,
				Scale = 0.7,
				Expression = "scared",
				Hidden = true,
			},
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(3, 4.6, 13), Look = V(0, 3, 0), Fov = 52 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Sound", Name = "HwWindHowl" },
			{ Type = "Wait", Time = 0.6 },
			-- Pip purzelt aus dem Tor-Wirbel
			{ Type = "Show", Actor = "Pip" },
			{ Type = "Sound", Name = "FallWhistle", Pitch = 1.2 },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 1 },
			{
				Type = "Move",
				Actor = "Pip",
				To = V(2, 3.6, 0.5),
				Time = 1,
				Ease = "Quad",
				EaseDirection = "In",
			},
			{ Type = "Pop", Actor = "Pip", Size = 8 },
			{ Type = "Sound", Name = "Impact" },
			{ Type = "Shake", Time = 0.4, Strength = 0.5, Wait = false },
			{ Type = "Burst", Actor = "Pip", Count = 20, Color = ORANGE },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 0.8 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwarrival.pip1", Expression = "scared" },

			-- die Lichter ziehen zum Schloss
			{ Type = "Music", Name = "MusicHwMap", Fade = 1 },
			{ Type = "Sound", Name = "HwWispCollect" },
			{ Type = "PropFade", Group = "Wisps", To = 0.05, Time = 0.8, Wait = false },
			{
				Type = "Camera",
				Pos = V(-5, 5.2, 12),
				Look = V(0, 8, -40),
				ToPos = V(-4.5, 6.4, 8.5),
				ToLook = V(0, 24, -320),
				Time = 5,
				Ease = "Sine",
				Fov = 56,
				Wait = false,
			},
			{
				Type = "PropMove",
				Group = "Wisps",
				By = V(0, 40, -310),
				Time = 6,
				Ease = "Sine",
				Wait = false,
			},
			{ Type = "Look", Actor = "Pip", At = V(0, 20, -320) },
			{ Type = "Expression", Actor = "Pip", Value = "happy" },
			{ Type = "Wait", Time = 1 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwarrival.pip2", Expression = "happy" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwarrival.pip3", Expression = "angry" },

			-- der Plan: schräg von vorn auf Pip (er schaut zur Spielfigur, die links aus dem Bild steht)
			{ Type = "Camera", Pos = V(0.9, 4.6, 4.9), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Pose", Actor = "Pip", Name = "Point" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwarrival.pip4", Expression = "happy" },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Animate", Actor = "Pip", Name = "Bounce", Time = 0.6 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwarrival.pip5", Expression = "happy" },
			-- aus der Sicht des Kürbisses: Pip schaut ihn an, also direkt in die Kamera
			{ Type = "Camera", Pos = V(7.5, 4.5, -4.5), Look = "Pip", Fov = 48 },
			{ Type = "Look", Actor = "Pip", At = V(6, 1.5, -3) },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwarrival.pip6", Expression = "scared" },
			{ Type = "Music", Release = true, Fade = 1 },
			{ Type = "Fade", To = 1, Time = 0.7 },
		},
	},

	-- nach H-2: Grusellas Warnung ------------------------------------------------------------
	{
		Id = "GrusellaWarning",
		TitleKey = "cutscene.hwwarning.title",
		Order = 102,
		World = 10,
		Sets = { Woods = woods() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Woods" },
			{
				Type = "Ambience",
				Brightness = -0.08,
				Saturation = -0.05,
				Tint = rgb(214, 210, 255),
				Time = 0,
			},
			{ Type = "Player", At = V(-1.5, 3.2, 2) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.4, 3.6, -1.5),
				Face = 170,
				Scale = 0.7,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Grusella",
				Model = "Grusella",
				At = V(30, 20, -40),
				Face = 200,
				Hidden = true,
				Expression = "smug",
			},
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(4, 4.6, 8), Look = V(0.5, 3.6, -2), Fov = 50 },
			{ Type = "Fade", To = 0, Time = 0.8, Wait = false },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwwarning.pip1", Expression = "happy" },

			-- Grusella fegt heran
			{ Type = "Music", Name = "", Fade = 0.4 },
			{ Type = "Sound", Name = "HwWitchMagic" },
			{ Type = "Show", Actor = "Grusella" },
			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Look", Actor = "Pip", At = "Grusella" },
			{ Type = "Camera", Pos = V(-3, 3, 9), Look = "Grusella", Fov = 58, Wait = false },
			{ Type = "Move", Actor = "Grusella", To = V(0, 7, -12), Time = 2, Ease = "Sine", Arc = 5 },
			{ Type = "Music", Name = "MusicHwMoment", Fade = 0.4 },
			{ Type = "Look", Actor = "Grusella", At = "Player" },
			{ Type = "Pose", Actor = "Grusella", Name = "Point" },
			{ Type = "Camera", Pos = V(2, 5.5, -2), Look = "Grusella", Fov = 44 },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwwarning.grusella1", Expression = "angry" },
			{ Type = "Pose", Actor = "Grusella", Name = "Grab" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwwarning.grusella2", Expression = "smug" },

			{ Type = "Camera", Pos = V(4, 4.4, 5), Look = "Pip", Fov = 46 },
			{ Type = "Pose", Actor = "Pip", Name = "Angry" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwwarning.pip2", Expression = "angry" },

			-- Fledermäuse!
			{ Type = "Camera", Pos = V(1, 5, -1), Look = "Grusella", Fov = 50 },
			{ Type = "Pose", Actor = "Grusella", Name = "Cackle" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwwarning.grusella3", Expression = "happy" },
			{ Type = "Sound", Name = "HwBatFlutter" },
			{ Type = "PropFade", Group = "Bats", To = 0, Time = 0.3, Wait = false },
			{ Type = "Camera", Pos = V(-2, 3.4, 8), Look = V(0, 7, -14), Fov = 62, Wait = false },
			{ Type = "PropMove", Group = "Bats", By = V(0, -5, 26), Time = 1.6, Ease = "Quad", Wait = false },
			{ Type = "Shake", Time = 1.2, Strength = 0.4, Wait = false },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 1 },
			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{
				Type = "Move",
				Actor = "Grusella",
				To = V(-40, 34, -90),
				Time = 1.6,
				Ease = "Quad",
				Wait = false,
			},
			{ Type = "Wait", Time = 1.4 },
			-- (HwBatFlutter läuft in Schleife: mit den Fledermäusen verstummen)
			{ Type = "StopSound", Name = "HwBatFlutter", Fade = 0.5 },
			{ Type = "PropFade", Group = "Bats", To = 1, Time = 0.4 },
			{ Type = "Hide", Actor = "Grusella" },
			{ Type = "Music", Release = true, Fade = 1.2 },

			-- Pip hat etwas bemerkt
			{ Type = "Camera", Pos = V(3.6, 4.4, 4.8), Look = "Pip", Fov = 44 },
			{ Type = "Pose", Actor = "Pip", Name = "Sad" },
			{ Type = "Look", Actor = "Pip", At = V(-40, 30, -90) },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwwarning.pip3", Expression = "sad" },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Pose", Actor = "Pip" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwwarning.pip4", Expression = "happy" },
			{ Type = "Fade", To = 1, Time = 0.7 },
		},
	},

	-- nach H-4: das Schloss in Sicht, Kürbert erwacht ---------------------------------------
	{
		Id = "CastleInSight",
		TitleKey = "cutscene.hwcastle.title",
		Order = 103,
		World = 10,
		Sets = { Castle = castleGate() },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Castle" },
			{ Type = "Ambience", Brightness = -0.05, Saturation = 0.1, Tint = rgb(255, 226, 236), Time = 0 },
			{ Type = "Player", At = V(-1.5, 3.2, 6) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.4, 3.6, 3.5),
				Face = 180,
				Scale = 0.7,
				Expression = "happy",
			},
			{
				Type = "Spawn",
				Actor = "Grusella",
				Model = "Grusella",
				At = V(10, 22, -28),
				Face = 200,
				Expression = "smug",
			},
			{
				Type = "Spawn",
				Actor = "Kuerbert",
				Model = "Kuerbert",
				At = V(0, -26, -30),
				Face = 180,
				Hidden = true,
			},
			{ Type = "Bars", On = true },
			{ Type = "Camera", Pos = V(0, 6, 24), Look = V(0, 12, -40), Fov = 58 },
			{ Type = "Fade", To = 0, Time = 1, Wait = false },
			{ Type = "Camera", ToPos = V(0, 5, 14), Time = 3, Ease = "Sine", Wait = false },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwcastle.pip1", Expression = "happy" },

			{ Type = "Camera", Pos = V(2, 10, -6), Look = "Grusella", Fov = 46 },
			{ Type = "Pose", Actor = "Grusella", Name = "Point" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwcastle.grusella1", Expression = "angry" },
			{ Type = "Pose", Actor = "Grusella", Name = "Grab" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwcastle.grusella2", Expression = "smug" },

			-- die Lichter wecken Kürbert
			{ Type = "Music", Name = "", Fade = 0.3 },
			{ Type = "Sound", Name = "HwLightSuck", Pitch = 0.7 },
			{ Type = "PropFade", Group = "Wisps", To = 0.05, Time = 0.4 },
			{ Type = "Camera", Pos = V(-8, 6, 10), Look = V(0, 8, -30), Fov = 60, Wait = false },
			{ Type = "PropMove", Group = "Wisps", By = V(-10, -14, -4), Time = 1.8, Ease = "Quad" },
			{ Type = "PropFade", Group = "Wisps", To = 1, Time = 0.3, Wait = false },
			{ Type = "Flash", Time = 0.5, Wait = false },
			{ Type = "Sound", Name = "HwKuerbertGrowl" },
			{ Type = "Shake", Time = 2.4, Strength = 0.8, Wait = false },
			{ Type = "Show", Actor = "Kuerbert" },
			{
				Type = "Move",
				Actor = "Kuerbert",
				To = V(0, 0, -30),
				Time = 2.2,
				Ease = "Back",
				EaseDirection = "Out",
				Turn = false,
			},
			{ Type = "Music", Name = "MusicHw5", Fade = 0.4 },
			{ Type = "Pose", Actor = "Kuerbert", Name = "Roar" },
			{ Type = "Sound", Name = "HwKuerbertStomp" },
			{ Type = "Camera", Pos = V(0, 3, 4), Look = V(0, 16, -30), Fov = 64 },
			{ Type = "Expression", Actor = "Pip", Value = "scared" },
			{ Type = "Animate", Actor = "Pip", Name = "Shake", Time = 0.8 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwcastle.pip2", Expression = "scared" },

			-- und doch: Grusella ist einsam
			{ Type = "Camera", Pos = V(6, 21, -14), Look = "Grusella", Fov = 44 },
			{ Type = "Pose", Actor = "Grusella", Name = "Sad" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwcastle.grusella3", Expression = "sad" },
			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{
				Type = "Move",
				Actor = "Grusella",
				To = V(0, 40, -80),
				Time = 1.5,
				Ease = "Quad",
				Wait = false,
			},
			{ Type = "Pose", Actor = "Kuerbert", Name = "Idle" },
			{ Type = "Camera", Pos = V(3.6, 4.4, 8.6), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Pose", Actor = "Pip", Name = "Sad" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwcastle.pip3", Expression = "sad" },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwcastle.pip4", Expression = "angry" },
			{ Type = "Music", Release = true, Fade = 1.2 },
			{ Type = "Fade", To = 1, Time = 0.8 },
		},
	},

	-- vor H-5: Kürbert erwacht (Boss) --------------------------------------------------------
	{
		Id = "KuerbertAwakens",
		TitleKey = "cutscene.hwboss.title",
		Order = 104,
		World = 10,
		Sets = { Top = castleTop(false) },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Top" },
			{ Type = "Ambience", Brightness = -0.04, Saturation = 0.12, Tint = rgb(255, 228, 220), Time = 0 },
			{ Type = "Player", At = V(-1.5, 3.2, 8) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.4, 3.6, 5.5),
				Face = 180,
				Scale = 0.7,
				Expression = "scared",
			},
			{ Type = "Spawn", Actor = "Kuerbert", Model = "Kuerbert", At = V(0, 0, -22), Face = 180 },
			{
				Type = "Spawn",
				Actor = "Grusella",
				Model = "Grusella",
				At = V(-40, 30, -50),
				Face = 120,
				Hidden = true,
				Expression = "smug",
			},
			{ Type = "Pose", Actor = "Kuerbert", Name = "Sleep" },
			{ Type = "Bars", On = true },
			{ Type = "Music", Name = "", Fade = 0.6 },
			{ Type = "Camera", Pos = V(0, 9, 30), Look = V(0, 10, -22), Fov = 56 },
			{ Type = "Fade", To = 0, Time = 1, Wait = false },
			{ Type = "Camera", ToPos = V(0, 6, 18), Time = 3, Ease = "Sine", Wait = false },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwboss.pip1", Expression = "scared" },

			-- er wacht auf
			{ Type = "Sound", Name = "HwKuerbertGrowl" },
			{ Type = "Shake", Time = 1.6, Strength = 0.6, Wait = false },
			{ Type = "Pose", Actor = "Kuerbert", Name = "Roar" },
			{ Type = "Camera", Pos = V(0, 3, -4), Look = V(0, 17, -22), Fov = 64 },
			{ Type = "Flash", Time = 0.4 },
			{ Type = "Wait", Time = 1.2 },

			-- Grusella feuert ihn an (aber bitte vorsichtig)
			{ Type = "Show", Actor = "Grusella" },
			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{ Type = "Sound", Name = "HwBroomWhoosh" },
			{ Type = "Camera", Pos = V(10, 8, 4), Look = "Grusella", Fov = 52, Wait = false },
			{ Type = "Move", Actor = "Grusella", To = V(12, 16, -12), Time = 2, Ease = "Sine", Arc = 4 },
			-- (HwBroomWhoosh läuft in Schleife: nach dem Flug beenden)
			{ Type = "StopSound", Name = "HwBroomWhoosh", Fade = 0.5 },
			{ Type = "Look", Actor = "Grusella", At = "Player" },
			{ Type = "Pose", Actor = "Grusella", Name = "Point" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwboss.grusella1", Expression = "smug" },
			{ Type = "Pose", Actor = "Grusella", Name = "Happy" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwboss.grusella2", Expression = "surprised" },

			{ Type = "Music", Name = "MusicHw5", Fade = 0.3 },
			{ Type = "Pose", Actor = "Kuerbert", Name = "Stomp" },
			{ Type = "Sound", Name = "HwKuerbertStomp" },
			{ Type = "Shake", Time = 0.8, Strength = 1, Wait = false },
			{ Type = "Camera", Pos = V(3.6, 4.4, 10.5), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = V(0, 10, -22) },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwboss.pip2", Expression = "scared" },
			{ Type = "Look", Actor = "Pip", At = "Player" },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwboss.pip3", Expression = "angry" },
			{
				Type = "Banner",
				Title = "cutscene.hwboss.banner",
				Subtitle = "cutscene.hwboss.bannerSub",
				Time = 2.4,
			},
			{ Type = "Fade", To = 1, Time = 0.6 },
		},
	},

	-- nach H-5: eine Laterne für Grusella -----------------------------------------------------
	{
		Id = "LanternForGrusella",
		TitleKey = "cutscene.hwend.title",
		Order = 105,
		World = 10,
		Sets = { Top = castleTop(true) },
		Steps = {
			{ Type = "Space", In = "Stage" },
			{ Type = "Set", Name = "Top" },
			{ Type = "Ambience", Brightness = -0.02, Saturation = 0.1, Tint = rgb(255, 236, 226), Time = 0 },
			{ Type = "Player", At = V(-1.5, 3.2, 3) },
			{
				Type = "Spawn",
				Actor = "Pip",
				Model = "Pip",
				At = V(1.4, 3.6, 0.5),
				Face = 180,
				Scale = 0.7,
				Expression = "happy",
			},
			{ Type = "Spawn", Actor = "Kuerbert", Model = "Kuerbert", At = V(0, 0, -26), Face = 180 },
			{
				Type = "Spawn",
				Actor = "Grusella",
				Model = "Grusella",
				At = V(24, 20, -34),
				Face = 200,
				Hidden = true,
				Expression = "sad",
			},
			{ Type = "Pose", Actor = "Kuerbert", Name = "Calm" },
			{ Type = "PropFade", Group = "Lights", To = 0.1, Time = 0 },
			{ Type = "Bars", On = true },
			{ Type = "Music", Name = "", Fade = 0.6 },
			{ Type = "Camera", Pos = V(6, 6, 6), Look = V(0, 9, -26), Fov = 54 },
			{ Type = "Fade", To = 0, Time = 1, Wait = false },
			{ Type = "Sound", Name = "HwKuerbertDown" },
			{ Type = "Pose", Actor = "Kuerbert", Name = "Sleep" },
			{ Type = "Wait", Time = 1 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwend.pip1", Expression = "happy" },

			-- Grusella landet, ganz klein und leise
			{ Type = "Show", Actor = "Grusella" },
			{ Type = "Pose", Actor = "Grusella", Name = "Fly" },
			{ Type = "Camera", Pos = V(-5, 4.6, 6), Look = "Grusella", Fov = 50, Wait = false },
			{ Type = "Move", Actor = "Grusella", To = V(0, 0, -8), Time = 2.2, Ease = "Sine", Arc = 3 },
			{ Type = "Look", Actor = "Grusella", At = "Player" },
			{ Type = "Pose", Actor = "Grusella", Name = "Sad" },
			{ Type = "Camera", Pos = V(1.5, 4.4, -1.5), Look = V(0, 3.4, -8), Fov = 44 },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella1", Expression = "sad" },
			{ Type = "Camera", Pos = V(3.6, 4.2, 4.5), Look = "Pip", Fov = 46 },
			{ Type = "Look", Actor = "Pip", At = "Grusella" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwend.pip2", Expression = "sad" },
			{ Type = "Camera", Pos = V(1.5, 4.4, -1.5), Look = V(0, 3.4, -8), Fov = 44 },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella2", Expression = "sad" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella3", Expression = "sad" },
			{ Type = "Camera", Pos = V(3.6, 4.2, 4.5), Look = "Pip", Fov = 46 },
			{ Type = "Pose", Actor = "Pip", Name = "Angry" },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwend.pip3", Expression = "angry" },

			-- das Geschenk der Sternenkinder
			{ Type = "Pose", Actor = "Pip", Name = "Reach" },
			{ Type = "Expression", Actor = "Pip", Value = "happy" },
			{ Type = "Sound", Name = "Sparkle" },
			{ Type = "PropFade", Group = "Gift", To = 0, Time = 0.6 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwend.pip4", Expression = "happy" },
			{ Type = "Camera", Pos = V(-3, 4.2, -1), Look = V(0.6, 3.8, -6), Fov = 46, Wait = false },
			{ Type = "PropMove", Group = "Gift", By = V(-1.4, -0.2, -4), Time = 1.4, Ease = "Sine" },
			{ Type = "Pose", Actor = "Grusella", Name = "Happy" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella4", Expression = "surprised" },
			{ Type = "Burst", Actor = "Grusella", Count = 30, Color = ORANGE },
			{ Type = "Sound", Name = "HwLanternLit" },
			{ Type = "Music", Name = "MusicHwMap", Fade = 1 },
			{ Type = "Animate", Actor = "Grusella", Name = "Bounce", Time = 0.7 },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella5", Expression = "happy" },

			-- die Lichter kehren heim
			{ Type = "Camera", Pos = V(0, 4, 12), Look = V(0, 22, -26), Fov = 60 },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella6", Expression = "happy" },
			{ Type = "Sound", Name = "HwHappyEnd" },
			{ Type = "PropFade", Group = "Lights", To = 0, Time = 0.5, Wait = false },
			{
				Type = "PropMove",
				Group = "Lights",
				By = V(0, 70, -30),
				Time = 3.4,
				Ease = "Sine",
				Wait = false,
			},
			{
				Type = "Ambience",
				Brightness = 0.06,
				Saturation = 0.15,
				Tint = rgb(255, 240, 220),
				Time = 2.5,
				Wait = false,
			},
			{ Type = "Wait", Time = 1.8 },
			{ Type = "Camera", Pos = V(2.5, 4.4, 4), Look = V(0, 3.6, -6), Fov = 48 },
			{ Type = "Pose", Actor = "Grusella", Name = "Cackle" },
			{ Type = "Say", Actor = "Grusella", Key = "cutscene.hwend.grusella7", Expression = "happy" },
			{ Type = "Pose", Actor = "Pip", Name = "Cheer" },
			{ Type = "Animate", Actor = "Pip", Name = "Spin", Time = 0.7 },
			{ Type = "Burst", Actor = "Pip", Count = 18 },
			{ Type = "Say", Actor = "Pip", Key = "cutscene.hwend.pip5", Expression = "happy" },

			-- ein Flüstern aus dem Schattensiegel
			{ Type = "Music", Name = "", Fade = 1.2 },
			{
				Type = "Spawn",
				Actor = "Nox",
				Model = "Nox",
				At = V(0, 34, -150),
				Face = 180,
				Scale = 5,
				Hidden = true,
			},
			{ Type = "Ghost", Actor = "Nox", Transparency = 0.5, Color = SHADOW },
			{
				Type = "Ambience",
				Brightness = -0.06,
				Saturation = -0.1,
				Tint = rgb(214, 200, 255),
				Time = 1.5,
				Wait = false,
			},
			{ Type = "Camera", Pos = V(0, 6, 20), Look = V(0, 44, -150), Fov = 52 },
			{ Type = "Show", Actor = "Nox" },
			{ Type = "Sound", Name = "NoxRoar", Pitch = 0.6 },
			{ Type = "Pose", Actor = "Nox", Name = "Menace" },
			{ Type = "Say", Actor = "Nox", Key = "cutscene.hwend.nox1", Expression = "smug" },
			{ Type = "Flash", Time = 0.4 },
			{ Type = "Hide", Actor = "Nox" },
			{ Type = "Ambience", Brightness = 0.04, Saturation = 0.1, Tint = rgb(255, 240, 226), Time = 1 },
			{ Type = "Music", Name = "MusicHwMap", Fade = 1 },
			{
				Type = "Banner",
				Title = "cutscene.hwend.thanks",
				Subtitle = "cutscene.hwend.thanksSub",
				Time = 4,
			},
			{ Type = "Fade", To = 1, Time = 1 },
		},
	},
}

return List
