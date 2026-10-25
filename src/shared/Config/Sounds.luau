--!strict
-- Musik und Effekte. "Asset" verweist auf selbst erzeugte Sounds in AssetIds
-- (tools/upload_assets.py), "Id" auf lizenzierte Sounds aus dem Creator Store.

local AssetIds = require(script.Parent.AssetIds)

export type SoundDef = {
	Id: string,
	Group: "Music" | "Sfx",
	Volume: number,
	Looped: boolean?,
	PlaybackSpeed: number?,
}

local function rbx(id: number): string
	return "rbxassetid://" .. id
end

-- Selbst erzeugte Sounds: leere Id, solange sie noch nicht hochgeladen sind.
local function own(name: string): string
	return AssetIds.Audio[name] or ""
end

-- Eigener Sound mit Ersatz, solange er noch nicht hochgeladen ist
local function ownOr(name: string, fallback: string): string
	return AssetIds.Audio[name] or fallback
end

local Sounds: { [string]: SoundDef } = {
	-- Musik (Distrokid / Roblox-lizenziert)
	TitleTheme = { Id = rbx(138884762073511), Group = "Music", Volume = 0.5, Looped = true },
	-- Sternwarte: eigene Musik (tools/gen_music.py, nahtlose Schleifen, 150 s bzw. 120 s); bis zum
	-- Upload das bisherige Stück bzw. die Spieluhr der Halloween-Weltkarte. Das Halloween-Stück
	-- läuft, solange die Kürbisnacht die Sternwarte schmückt (SeasonLookController).
	LobbyTheme = {
		Id = ownOr("mu_lobby", rbx(102086390292070)),
		Group = "Music",
		Volume = 0.45,
		Looped = true,
	},
	LobbyThemeHalloween = {
		Id = ownOr("mu_lobby_hw", rbx(139190190976686)),
		Group = "Music",
		Volume = 0.45,
		Looped = true,
	},
	-- Level-Musik (Platzhalter bis ein eigener Level-Track gewählt ist)
	-- Fantasie-Stimmen: kurzer Laut pro paar Buchstaben, Tonhöhe je Figur
	VoicePip = { Id = own("ui_click"), Group = "Sfx", Volume = 0.22, PlaybackSpeed = 1.75 },
	VoiceLumi = { Id = own("ui_click"), Group = "Sfx", Volume = 0.2, PlaybackSpeed = 1.35 },
	VoiceUmbra = { Id = own("ui_click"), Group = "Sfx", Volume = 0.36, PlaybackSpeed = 0.38 },
	VoiceMemory = { Id = own("ui_click"), Group = "Sfx", Volume = 0.2, PlaybackSpeed = 1.1 },
	VoiceNox = { Id = own("ui_click"), Group = "Sfx", Volume = 0.34, PlaybackSpeed = 0.5 },
	-- Laternental: Grusella flink und etwas quietschig, Kürbert tief und gemächlich
	VoiceGrusella = { Id = own("ui_click"), Group = "Sfx", Volume = 0.22, PlaybackSpeed = 1.25 },
	VoiceKuerbert = { Id = own("ui_click"), Group = "Sfx", Volume = 0.34, PlaybackSpeed = 0.32 },
	-- Weltkarte und Boss (Platzhalter, bis eigene Stücke gewählt sind)
	MapTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.4, Looped = true },
	BossTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.45, Looped = true },
	-- Bosskampf: je Phase ein Stück (Config.Boss), von Phase zu Phase wuchtiger.
	-- Vorschläge aus der lizenzierten APM-Bibliothek – nach Gehör bestätigen oder tauschen:
	--   Phase 1  9045942872 "Secret Warrior - Alternative Mix" (entschlossen, wuchtige Bläser, treibende Streicher)
	--   Phase 2  1836104000 "Determined Epic Theme (Alt 1)" – Alternative: 1846428560 "Forces Of Nature B"
	--   Phase 3  1838626086 "Hell Ride (Light No Choir)" – Alternative: 1848159364 "Darkness On The Edge Of Time D"
	BossPhase1 = { Id = rbx(9045942872), Group = "Music", Volume = 0.5, Looped = true },
	BossPhase2 = { Id = rbx(1836104000), Group = "Music", Volume = 0.5, Looped = true },
	BossPhase3 = { Id = rbx(1838626086), Group = "Music", Volume = 0.55, Looped = true },
	LevelTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.4, Looped = true },
	-- Jedes Level hat sein eigenes Stück (Config.Levels, Music). Vorschläge aus der
	-- lizenzierten APM-Bibliothek, nach Katalogbeschreibung gewählt – nach Gehör prüfen:
	--   "Summer Dawn"            zart, hell, Streicher            -> 1-1 Erstes Licht
	--   "Night Search (b)"       dunkle Streicherwellen, Hoffnung -> 1-3 Glühwürmchenwald
	--   "Dancing for Joy 60 B"   verspielt, hüpfende Geigen       -> 1-4 Pustelblumen
	--   "Ghost Ship (a 60)"      Abenteuer, Fanfaren, Harfe       -> 1-5 Seilschwung
	--   "Back to the Shadows"    karg, unheimlich                 -> 1-6 Schattenfelder
	--   "Delicate Operation"     frech, Pizzicato                 -> 1-7 Windmühlenhügel
	--   "Circadian (b 60)"       Staunen, warme Streicher         -> 1-8 Die lange Nacht
	--   "Levitate (a 60)"        gefühlvolle Geige und Harfe      -> 1-S Geheimlevel
	--   "Stalking the Prey 60"   tiefe Trommeln, drohende Bläser  -> 1-B Aufstieg zum Turm
	--   "Into the Blue Sky (b 60)"  weit, aufsteigend             -> 1-D Drachenflug
	MusicDawn = { Id = rbx(9042589035), Group = "Music", Volume = 0.4, Looped = true },
	MusicForest = { Id = rbx(9043585893), Group = "Music", Volume = 0.45, Looped = true },
	MusicDandelion = { Id = rbx(9043170690), Group = "Music", Volume = 0.38, Looped = true },
	MusicCanyon = { Id = rbx(9043602056), Group = "Music", Volume = 0.4, Looped = true },
	MusicShadow = { Id = rbx(9044407196), Group = "Music", Volume = 0.5, Looped = true },
	MusicWindmill = { Id = rbx(9044408038), Group = "Music", Volume = 0.42, Looped = true },
	MusicNight = { Id = rbx(9043416517), Group = "Music", Volume = 0.45, Looped = true },
	MusicSecret = { Id = rbx(9043494906), Group = "Music", Volume = 0.45, Looped = true },
	MusicDragon = { Id = rbx(1842008726), Group = "Music", Volume = 0.45, Looped = true },
	MusicTower = { Id = rbx(1835248722), Group = "Music", Volume = 0.5, Looped = true },
	-- Cutscenes: Nox-Thema (APM Music) und Effekte (Pro Sound Effects).
	-- cs_* sind eigene Sounds (tools/gen_cutscene_sounds.py).
	-- Nox-Thema: "Evasion (60)" - laut Katalog tiefe Streicher und wuchtiger
	-- Klavierbass, bedrohlich, baut sich auf. Alternative zum Probehören:
	-- 9044407196 "Back to the Shadows 60A" (karg, unheimlich).
	NoxTheme = { Id = rbx(1840028287), Group = "Music", Volume = 0.6, Looped = true },
	NoxRoar = { Id = rbx(9126100301), Group = "Sfx", Volume = 0.9 },
	FallWhistle = { Id = rbx(9113041458), Group = "Sfx", Volume = 0.45 },
	FireBurst = { Id = rbx(9114446802), Group = "Sfx", Volume = 0.6 },
	FireLoop = { Id = rbx(9112780561), Group = "Sfx", Volume = 0.5, Looped = true },
	SkyCrack = { Id = rbx(9114858178), Group = "Sfx", Volume = 1, PlaybackSpeed = 1.25 },
	SkyShatter = { Id = ownOr("cs_shatter", rbx(9114858178)), Group = "Sfx", Volume = 0.9 },
	DarkZap = { Id = ownOr("cs_zap", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	Impact = { Id = ownOr("cs_impact", own("sf_bounce")), Group = "Sfx", Volume = 0.8 },
	-- Gegner, Hindernisse und Boss: eigene Klänge (tools/gen_game_sounds.py).
	-- Bis sie hochgeladen sind, springt jeweils ein vorhandener Klang ein.
	SwordWhoosh = { Id = ownOr("gs_sword_whoosh", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	Slam = { Id = ownOr("gs_slam", ownOr("cs_impact", own("sf_bounce"))), Group = "Sfx", Volume = 0.95 },
	Charge = {
		Id = ownOr("gs_charge", ownOr("cs_zap", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	OrbShot = { Id = ownOr("gs_orb_shot", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	Reflect = { Id = ownOr("gs_reflect", own("sf_snap")), Group = "Sfx", Volume = 0.8 },
	BossHurt = { Id = ownOr("gs_boss_hurt", rbx(9114858178)), Group = "Sfx", Volume = 0.9 },
	Roar = { Id = ownOr("gs_roar", rbx(9126100301)), Group = "Sfx", Volume = 0.9 },
	Rumble = { Id = ownOr("gs_rumble", rbx(9114858178)), Group = "Sfx", Volume = 0.8 },
	Wave = { Id = ownOr("gs_wave", own("transition_whoosh")), Group = "Sfx", Volume = 0.8 },
	Defeat = { Id = ownOr("gs_defeat", ownOr("cs_shatter", rbx(9114858178))), Group = "Sfx", Volume = 0.95 },
	ArcherCharge = { Id = ownOr("gs_archer_charge", ownOr("cs_zap", "")), Group = "Sfx", Volume = 0.55 },
	ArcherShot = { Id = ownOr("gs_archer_shot", own("sf_snap")), Group = "Sfx", Volume = 0.7 },
	Wind = { Id = ownOr("gs_wind", ""), Group = "Sfx", Volume = 0.5, Looped = true },
	Rope = { Id = ownOr("gs_rope", own("sf_snap")), Group = "Sfx", Volume = 0.6 },
	Puff = { Id = ownOr("gs_poof", own("sf_bounce")), Group = "Sfx", Volume = 0.6 },
	Crumble = { Id = ownOr("gs_crumble", own("sf_land")), Group = "Sfx", Volume = 0.6 },
	-- kurzes Motiv beim Scheitern (bis zum Upload: tiefer Hinweiston)
	Death = { Id = ownOr("gs_death", own("ui_notice")), Group = "Sfx", Volume = 0.7 },
	Blink = { Id = ownOr("gs_blink", own("sparkle")), Group = "Sfx", Volume = 0.35 },
	-- Sammlung (Phase 5): eigene Sounds (tools/gen_collection_sounds.py), bis zum Upload mit Ersatz
	CapsuleShake = { Id = ownOr("cl_capsule_shake", own("sf_snap")), Group = "Sfx", Volume = 0.55 },
	CapsuleOpen = { Id = ownOr("cl_capsule_open", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	Reveal = { Id = ownOr("cl_reveal", own("sparkle")), Group = "Sfx", Volume = 0.7 },
	RevealRare = { Id = ownOr("cl_reveal_rare", own("sf_fanfare")), Group = "Sfx", Volume = 0.75 },
	RevealNova = { Id = ownOr("cl_reveal_nova", own("sf_fanfare")), Group = "Sfx", Volume = 0.9 },
	ForgeHammer = { Id = ownOr("cl_forge_hammer", own("sf_land")), Group = "Sfx", Volume = 0.75 },
	ForgeDone = { Id = ownOr("cl_forge_done", own("sf_fanfare")), Group = "Sfx", Volume = 0.8 },
	CageBreak = {
		Id = ownOr("cl_cage_break", ownOr("cs_shatter", own("sf_snap"))),
		Group = "Sfx",
		Volume = 0.8,
	},
	-- Himmelsrisse und Himmelsinsel (tools/gen_rift_sounds.py)
	RiftTheme = {
		Id = ownOr("rf_theme", rbx(102086390292070)),
		Group = "Music",
		Volume = 0.42,
		Looped = true,
	},
	-- Arena (tools/gen_arena_sounds.py): Effekte der ersten Arena, die weiter genutzt werden (auch
	-- als Ersatz für die Klänge der Sternenarena 2.0); bis sie hochgeladen sind, vorhandene Effekte
	ArenaCount = { Id = ownOr("ar_count", own("ui_click")), Group = "Sfx", Volume = 0.7 },
	ArenaGo = { Id = ownOr("ar_go", own("sf_fanfare")), Group = "Sfx", Volume = 0.8 },
	ArenaStarPick = { Id = ownOr("ar_star_pick", own("sparkle")), Group = "Sfx", Volume = 0.7 },
	ArenaStarDeliver = { Id = ownOr("ar_star_deliver", own("sf_fanfare")), Group = "Sfx", Volume = 0.8 },
	ArenaOut = { Id = ownOr("ar_out", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	ArenaFound = { Id = ownOr("ar_found", own("sf_fanfare")), Group = "Sfx", Volume = 0.8 },
	ArenaPodium = { Id = ownOr("ar_podium", own("sf_fanfare")), Group = "Sfx", Volume = 0.85 },
	RankUp = { Id = ownOr("ar_rank_up", own("sf_fanfare")), Group = "Sfx", Volume = 0.85 },
	RankDown = { Id = ownOr("ar_rank_down", own("transition_whoosh")), Group = "Sfx", Volume = 0.6 },
	-- Sternenarena 2.0: Musik je Modus aus der lizenzierten APM-Bibliothek, nach Titel und
	-- Katalogbeschreibung gewählt (alle geladen und geprüft) – nach Gehör bestätigen oder tauschen:
	--   "Swashbuckler (b)"             wagemutig, heroische Bläser, treibende Streicher (151 s) -> Sternbild-Krieg
	--                                  Alternative: 9042564341 "Straight Outta Adventure" (164 BPM, dramatisch -> triumphal)
	--   "Pixel (b 60)"                 leuchtende Synth-Flächen, Puls, wuchtige Drums (62 s)    -> Kometenjagd
	--                                  Alternative: 9043993846 "Counter Attack D" (165 BPM, Hybrid mit Orchesterschlägen)
	--   "Tiptoe Glow (a)"              schelmisches Orchester, große Trommeln, Steigerungen (129 s) -> Himmelsbeben
	--   "Colossal"                     episch-heroische Bläser, Stakkato-Streicher, Sport (60 s) -> Mondball
	--                                  Alternative: 1844723471 "Glory" (euphorisch, starke Drums)
	--   "Fantastic Adventures (a 60)"  weites Abenteuer, triumphale Bläser (60 s)              -> Arena-Menü
	MusicArenaWar = { Id = rbx(9043542096), Group = "Music", Volume = 0.42, Looped = true },
	MusicArenaComet = { Id = rbx(9042096901), Group = "Music", Volume = 0.4, Looped = true },
	MusicArenaQuake = { Id = rbx(9043508943), Group = "Music", Volume = 0.42, Looped = true },
	MusicArenaMoon = { Id = rbx(9043738501), Group = "Music", Volume = 0.4, Looped = true },
	MusicArenaMenu = { Id = rbx(9043543505), Group = "Music", Volume = 0.4, Looped = true },
	-- Effekte der Sternenarena 2.0: eigene Klänge (tools/gen_arena2_sounds.py), bis zum Upload
	-- springt jeweils ein vorhandener Klang ein. Schleife: Kometenritt.
	Ar2Intro = { Id = ownOr("ar2_intro", own("cl_reveal_nova")), Group = "Sfx", Volume = 0.85 },
	Ar2Versus = { Id = ownOr("ar2_versus", own("gs_slam")), Group = "Sfx", Volume = 0.8 },
	Ar2Count = { Id = ownOr("ar2_count", ownOr("ar_count", own("ui_click"))), Group = "Sfx", Volume = 0.7 },
	Ar2Go = { Id = ownOr("ar2_go", ownOr("ar_go", own("sf_fanfare"))), Group = "Sfx", Volume = 0.85 },
	Ar2Banner = { Id = ownOr("ar2_banner", own("cl_reveal")), Group = "Sfx", Volume = 0.7 },
	Ar2Overtime = { Id = ownOr("ar2_overtime", own("gs_charge")), Group = "Sfx", Volume = 0.8 },
	Ar2Win = { Id = ownOr("ar2_win", ownOr("ar_podium", own("sf_fanfare"))), Group = "Sfx", Volume = 0.85 },
	Ar2Lose = { Id = ownOr("ar2_lose", ownOr("ar_out", own("ui_notice"))), Group = "Sfx", Volume = 0.6 },
	Ar2MVP = { Id = ownOr("ar2_mvp", own("cl_reveal_rare")), Group = "Sfx", Volume = 0.8 },
	Ar2RankUp = {
		Id = ownOr("ar2_rank_up", ownOr("ar_rank_up", own("sf_fanfare"))),
		Group = "Sfx",
		Volume = 0.85,
	},
	Ar2RankDown = {
		Id = ownOr("ar2_rank_down", ownOr("ar_rank_down", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	Ar2Tick = { Id = ownOr("ar2_tick", own("ui_click")), Group = "Sfx", Volume = 0.45 },
	-- Sternbild-Krieg
	Ar2WarGrab = { Id = ownOr("ar2_war_grab", own("gs_rope")), Group = "Sfx", Volume = 0.55 },
	Ar2WarLine = { Id = ownOr("ar2_war_line", own("sf_snap")), Group = "Sfx", Volume = 0.6 },
	Ar2WarCut = { Id = ownOr("ar2_war_cut", own("cs_shatter")), Group = "Sfx", Volume = 0.6 },
	Ar2WarClaim = { Id = ownOr("ar2_war_claim", own("hw_wisp_collect")), Group = "Sfx", Volume = 0.75 },
	Ar2WarBeast = { Id = ownOr("ar2_war_beast", own("gs_dragon_form")), Group = "Sfx", Volume = 0.9 },
	-- Kometenjagd
	Ar2CometLoop = {
		Id = ownOr("ar2_comet_loop", own("hw_broom_whoosh")),
		Group = "Sfx",
		Volume = 0.35,
		Looped = true,
	},
	Ar2CometBoost = { Id = ownOr("ar2_comet_boost", own("gs_orb_shot")), Group = "Sfx", Volume = 0.65 },
	Ar2Slingshot = { Id = ownOr("ar2_slingshot", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	Ar2DustPick = { Id = ownOr("ar2_dust_pick", own("sparkle")), Group = "Sfx", Volume = 0.35 },
	Ar2Bank = { Id = ownOr("ar2_bank", own("cl_forge_done")), Group = "Sfx", Volume = 0.8 },
	Ar2Steal = { Id = ownOr("ar2_steal", own("hw_ghost_flee")), Group = "Sfx", Volume = 0.65 },
	Ar2Bump = { Id = ownOr("ar2_bump", own("sf_bounce")), Group = "Sfx", Volume = 0.55 },
	-- Himmelsbeben
	Ar2QuakeWarn = { Id = ownOr("ar2_quake_warn", own("gs_charge")), Group = "Sfx", Volume = 0.6 },
	Ar2QuakeTurn = { Id = ownOr("ar2_quake_turn", own("gs_rumble")), Group = "Sfx", Volume = 0.85 },
	Ar2Meteor = { Id = ownOr("ar2_meteor", own("cs_impact")), Group = "Sfx", Volume = 0.65 },
	Ar2Fall = { Id = ownOr("ar2_fall", own("gs_poof")), Group = "Sfx", Volume = 0.6 },
	Ar2GhostShot = { Id = ownOr("ar2_ghost_shot", own("gs_blink")), Group = "Sfx", Volume = 0.55 },
	-- Mondball
	Ar2MoonHit = { Id = ownOr("ar2_moon_hit", own("cs_impact")), Group = "Sfx", Volume = 0.7 },
	Ar2MoonBounce = { Id = ownOr("ar2_moon_bounce", own("sf_bounce")), Group = "Sfx", Volume = 0.5 },
	Ar2Goal = { Id = ownOr("ar2_goal", own("cl_reveal_nova")), Group = "Sfx", Volume = 0.95 },
	Ar2Kickoff = { Id = ownOr("ar2_kickoff", own("ui_notice")), Group = "Sfx", Volume = 0.7 },
	Ar2PowerUp = { Id = ownOr("ar2_power_up", own("cl_reveal")), Group = "Sfx", Volume = 0.65 },
	RiftHum = { Id = ownOr("rf_portal_hum", ""), Group = "Sfx", Volume = 0.4, Looped = true },
	RiftEnter = { Id = ownOr("rf_enter", own("transition_whoosh")), Group = "Sfx", Volume = 0.7 },
	MeteorWarn = { Id = ownOr("rf_meteor_warn", own("transition_whoosh")), Group = "Sfx", Volume = 0.45 },
	MeteorHit = {
		Id = ownOr("rf_meteor_hit", ownOr("cs_impact", own("sf_bounce"))),
		Group = "Sfx",
		Volume = 0.7,
	},
	WispHowl = { Id = ownOr("rf_wisp", ownOr("cs_zap", "")), Group = "Sfx", Volume = 0.5 },
	EaterGulp = { Id = ownOr("rf_eater_gulp", own("sf_bounce")), Group = "Sfx", Volume = 0.75 },
	GuardianWarn = { Id = ownOr("rf_guardian_warn", own("ui_notice")), Group = "Sfx", Volume = 0.7 },
	GuardianSlam = {
		Id = ownOr("rf_guardian_slam", ownOr("gs_slam", own("sf_land"))),
		Group = "Sfx",
		Volume = 0.9,
	},
	GuardianOpen = { Id = ownOr("rf_guardian_open", own("sparkle")), Group = "Sfx", Volume = 0.7 },
	GuardianDown = { Id = ownOr("rf_guardian_down", own("sf_fanfare")), Group = "Sfx", Volume = 0.9 },
	RiftChest = { Id = ownOr("rf_chest", own("sf_fanfare")), Group = "Sfx", Volume = 0.8 },
	IsleCollect = { Id = ownOr("is_collect", own("sf_coin")), Group = "Sfx", Volume = 0.5 },
	IslePlace = { Id = ownOr("is_place", own("sf_land")), Group = "Sfx", Volume = 0.6 },
	IsleUpgrade = { Id = ownOr("is_upgrade", own("sf_fanfare")), Group = "Sfx", Volume = 0.8 },
	TradeRequest = { Id = ownOr("cl_trade_request", own("ui_notice")), Group = "Sfx", Volume = 0.6 },
	TradeDone = { Id = ownOr("cl_trade_done", own("sf_fanfare")), Group = "Sfx", Volume = 0.75 },
	CreatureChirp = {
		Id = ownOr("cl_chirp", own("sparkle")),
		Group = "Sfx",
		Volume = 0.3,
		PlaybackSpeed = 1.3,
	},
	-- Rufe der legendären Sternwesen (Config.Creatures, Voice)
	CreaturePhoenix = {
		Id = ownOr("cl_voice_phoenix", own("sparkle")),
		Group = "Sfx",
		Volume = 0.4,
		PlaybackSpeed = 0.8,
	},
	CreaturePolaris = {
		Id = ownOr("cl_voice_polaris", own("sparkle")),
		Group = "Sfx",
		Volume = 0.4,
		PlaybackSpeed = 1.5,
	},
	CreatureWhale = {
		Id = ownOr("cl_voice_whale", own("sparkle")),
		Group = "Sfx",
		Volume = 0.45,
		PlaybackSpeed = 0.55,
	},
	-- Koop (Phase 4): eigene Sounds, bis zum Upload mit Ersatzklängen
	DragonForm = {
		Id = ownOr("gs_dragon_form", ownOr("gs_roar", own("sf_fanfare"))),
		Group = "Sfx",
		Volume = 0.95,
	},
	DragonFire = {
		Id = ownOr("gs_dragon_fire", ownOr("gs_wave", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.85,
	},
	DragonShield = {
		Id = ownOr("gs_dragon_shield", ownOr("gs_reflect", own("sf_snap"))),
		Group = "Sfx",
		Volume = 0.7,
	},
	DragonEnd = { Id = ownOr("gs_dragon_end", ownOr("gs_poof", own("sparkle"))), Group = "Sfx", Volume = 0.8 },
	BubbleIn = { Id = ownOr("gs_bubble_in", ownOr("gs_blink", own("sparkle"))), Group = "Sfx", Volume = 0.6 },
	BubblePop = {
		Id = ownOr("gs_bubble_pop", ownOr("gs_poof", own("sf_bounce"))),
		Group = "Sfx",
		Volume = 0.7,
	},
	-- Laternental (Halloween-Welt): Musik aus der lizenzierten APM-Bibliothek, nach Titel und
	-- Katalogbeschreibung gewählt – nach Gehör prüfen:
	--   "Night of the Ghouls"       verspieltes Grusel-Orchester, Theremin -> Moment "Die Kürbisnacht beginnt"
	--   "Halloween Music Box"       Spieluhr, zart-gruselig              -> Weltkarte Laternental
	--   "Halloween Night"           heiter-gruseliger Auftakt            -> H-1 Kürbisfelder
	--   "Ghost Stalker"             schleichend, neblig                  -> H-2 Wisperwald
	--   "Halloween Horrors Waltz"   schaukelnder Gruselwalzer            -> H-3 Kerzensumpf
	--   "Fast Paced Halloween"      schnell, für den Besenflug           -> H-4 Hexenhimmel
	--   "Impending Doom"            drohend, wuchtig                     -> H-5 Kürbisschloss / Kürbert Phase 1
	--   "Rising Fear"               steigert sich                        -> Kürbert Phase 2
	MusicHwMoment = { Id = rbx(1837467198), Group = "Music", Volume = 0.5, Looped = true },
	MusicHwMap = { Id = rbx(139190190976686), Group = "Music", Volume = 0.4, Looped = true },
	MusicHw1 = { Id = rbx(1838592691), Group = "Music", Volume = 0.42, Looped = true },
	MusicHw2 = { Id = rbx(94597327890629), Group = "Music", Volume = 0.42, Looped = true },
	MusicHw3 = { Id = rbx(1836009626), Group = "Music", Volume = 0.42, Looped = true },
	MusicHw4 = { Id = rbx(1836009678), Group = "Music", Volume = 0.45, Looped = true },
	MusicHw5 = { Id = rbx(137155625155644), Group = "Music", Volume = 0.5, Looped = true },
	MusicHw5b = { Id = rbx(135888560895946), Group = "Music", Volume = 0.5, Looped = true },
	-- Effekte des Laternentals: eigene Klänge (tools/gen_halloween_sounds.py), bis zum Upload
	-- springt jeweils ein vorhandener Klang ein. Schleifen: Rollkürbis, Besen, Fledermäuse,
	-- Kessel, Wind, Frösche.
	HwLanternLit = { Id = ownOr("hw_lantern_lit", rbx(9114446802)), Group = "Sfx", Volume = 0.6 },
	HwLanternFade = {
		Id = ownOr("hw_lantern_fade", ownOr("gs_poof", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	HwGlassOn = { Id = ownOr("hw_glass_on", ownOr("gs_blink", own("sparkle"))), Group = "Sfx", Volume = 0.4 },
	HwGlassOff = {
		Id = ownOr("hw_glass_off", ownOr("ar_tile_gone", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.35,
	},
	HwBell = { Id = ownOr("hw_bell", own("ui_notice")), Group = "Sfx", Volume = 0.7 },
	HwBlockSwitch = {
		Id = ownOr("hw_block_switch", ownOr("gs_blink", own("sf_snap"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	HwCandleSink = {
		Id = ownOr("hw_candle_sink", ownOr("gs_crumble", own("sf_land"))),
		Group = "Sfx",
		Volume = 0.45,
	},
	HwCandlePuff = {
		Id = ownOr("hw_candle_puff", ownOr("gs_poof", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	HwPumpkinRoll = {
		Id = ownOr("hw_pumpkin_roll", ownOr("gs_rumble", "")),
		Group = "Sfx",
		Volume = 0.5,
		Looped = true,
	},
	HwPumpkinSmash = {
		Id = ownOr("hw_pumpkin_smash", ownOr("cs_impact", own("sf_bounce"))),
		Group = "Sfx",
		Volume = 0.7,
	},
	HwGhostGiggle = {
		Id = ownOr("hw_ghost_giggle", ownOr("cl_chirp", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.45,
	},
	HwGhostBoo = {
		Id = ownOr("hw_ghost_boo", ownOr("rf_wisp", ownOr("cs_zap", ""))),
		Group = "Sfx",
		Volume = 0.55,
	},
	HwGhostFlee = {
		Id = ownOr("hw_ghost_flee", ownOr("gs_dragon_end", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	HwBroomWhoosh = {
		Id = ownOr("hw_broom_whoosh", ownOr("gs_wind", "")),
		Group = "Sfx",
		Volume = 0.4,
		Looped = true,
	},
	HwBroomPickup = {
		Id = ownOr("hw_broom_pickup", ownOr("cl_capsule_open", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	HwBatFlutter = {
		Id = ownOr("hw_bat_flutter", ownOr("gs_wind", "")),
		Group = "Sfx",
		Volume = 0.4,
		Looped = true,
	},
	HwBatHit = { Id = ownOr("hw_bat_hit", ownOr("gs_poof", own("sf_bounce"))), Group = "Sfx", Volume = 0.6 },
	HwCauldron = { Id = ownOr("hw_cauldron", rbx(9112780561)), Group = "Sfx", Volume = 0.4, Looped = true },
	HwGateCreak = {
		Id = ownOr("hw_gate_creak", ownOr("gs_crumble", own("sf_land"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	HwGateRise = {
		Id = ownOr("hw_gate_rise", ownOr("gs_rumble", rbx(9114858178))),
		Group = "Sfx",
		Volume = 0.9,
	},
	HwThunder = { Id = ownOr("hw_thunder", rbx(9114858178)), Group = "Sfx", Volume = 0.8 },
	HwWitchMagic = {
		Id = ownOr("hw_witch_magic", ownOr("cl_reveal", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.55,
	},
	HwLightSuck = {
		Id = ownOr("hw_light_suck", ownOr("rf_enter", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.7,
	},
	HwOrganSting = { Id = ownOr("hw_organ_sting", own("ui_notice")), Group = "Sfx", Volume = 0.7 },
	HwWispCollect = { Id = ownOr("hw_wisp_collect", own("sparkle")), Group = "Sfx", Volume = 0.55 },
	HwPageFound = {
		Id = ownOr("hw_page_found", ownOr("cl_reveal", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	HwKuerbertStomp = {
		Id = ownOr("hw_kuerbert_stomp", ownOr("gs_slam", own("sf_land"))),
		Group = "Sfx",
		Volume = 0.9,
	},
	HwKuerbertGrowl = {
		Id = ownOr("hw_kuerbert_growl", ownOr("gs_roar", rbx(9126100301))),
		Group = "Sfx",
		Volume = 0.8,
	},
	HwKuerbertHurt = {
		Id = ownOr("hw_kuerbert_hurt", ownOr("gs_boss_hurt", rbx(9114858178))),
		Group = "Sfx",
		Volume = 0.85,
	},
	HwKuerbertDown = {
		Id = ownOr("hw_kuerbert_down", ownOr("gs_defeat", own("sf_fanfare"))),
		Group = "Sfx",
		Volume = 0.9,
	},
	HwHappyEnd = { Id = ownOr("hw_happy_end", own("sf_fanfare")), Group = "Sfx", Volume = 0.7 },
	HwOwl = { Id = ownOr("hw_owl", ownOr("cl_voice_whale", "")), Group = "Sfx", Volume = 0.4 },
	HwWindHowl = {
		Id = ownOr("hw_wind_howl", ownOr("gs_wind", "")),
		Group = "Sfx",
		Volume = 0.35,
		Looped = true,
	},
	-- Kürbisnacht in der Sternwarte (SeasonLookController): derselbe Wind, ganz leise und als
	-- eigener Klang (die Momente starten und stoppen HwWindHowl selbst)
	HwLobbyWind = {
		Id = ownOr("hw_wind_howl", ownOr("gs_wind", "")),
		Group = "Sfx",
		Volume = 0.12,
		Looped = true,
	},
	-- Sumpf-Ambiente (H-3); bis zum Upload das lizenzierte Nacht-Ambiente
	HwFrogs = { Id = ownOr("hw_frogs", rbx(9112764573)), Group = "Sfx", Volume = 0.22, Looped = true },

	-- Opening (Eröffnungsszene): eigene Musik und Effekte (tools/gen_opening_audio.py), bis zum
	-- Upload springt jeweils ein vorhandener Klang ein. Die Musik ist die Zeitreferenz der Szene
	-- (Sound.TimePosition), 124,0 s, Abschnitte A 0 · B 7 · C 24 · D 44 · E 52 · F 58 · G 68 ·
	-- H 104 · I 118. Schleife: Wind.
	MusicOpening = { Id = ownOr("op_music", rbx(9042589035)), Group = "Music", Volume = 0.5 },
	OpeningTwinkle = { Id = ownOr("op_twinkle", own("sparkle")), Group = "Sfx", Volume = 0.45 },
	OpeningWhooshSoft = {
		Id = ownOr("op_whoosh_soft", own("transition_whoosh")),
		Group = "Sfx",
		Volume = 0.5,
	},
	OpeningDescend = { Id = ownOr("op_descend", own("transition_whoosh")), Group = "Sfx", Volume = 0.55 },
	OpeningFestivalChime = {
		Id = ownOr("op_festival_chime", ownOr("cl_reveal", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	OpeningLumiRaise = {
		Id = ownOr("op_lumi_raise", ownOr("cl_reveal_rare", own("sf_fanfare"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	-- (eine durchgehende Spur ab t = 24 mit eigenem Verlauf, keine Schleife; ohne eigene Datei: still)
	OpeningWind = { Id = own("op_wind"), Group = "Sfx", Volume = 0.3 },
	OpeningRumble = {
		Id = ownOr("op_rumble", ownOr("gs_rumble", rbx(9114858178))),
		Group = "Sfx",
		Volume = 0.6,
	},
	OpeningNoxRise = {
		Id = ownOr("op_nox_rise", ownOr("gs_charge", own("cs_zap"))),
		Group = "Sfx",
		Volume = 0.7,
	},
	OpeningCrack = { Id = ownOr("op_crack", rbx(9114858178)), Group = "Sfx", Volume = 0.75 },
	OpeningShatter = {
		Id = ownOr("op_shatter", ownOr("cs_shatter", rbx(9114858178))),
		Group = "Sfx",
		Volume = 0.8,
	},
	OpeningStarfall = {
		Id = ownOr("op_starfall", ownOr("rf_meteor_warn", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.55,
	},
	OpeningCage = {
		Id = ownOr("op_cage", ownOr("cs_zap", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.65,
	},
	OpeningTitleHit = {
		Id = ownOr("op_title_hit", ownOr("ar2_intro", ownOr("cl_reveal_nova", own("sf_fanfare")))),
		Group = "Sfx",
		Volume = 0.8,
	},
	OpeningDustSwirl = { Id = ownOr("op_dust_swirl", own("sparkle")), Group = "Sfx", Volume = 0.45 },
	OpeningCardPop = { Id = ownOr("op_card_pop", own("ui_open")), Group = "Sfx", Volume = 0.5 },
	OpeningPortal = {
		Id = ownOr("op_portal", ownOr("rf_enter", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	OpeningSwooshCam = { Id = ownOr("op_swoosh_cam", own("transition_whoosh")), Group = "Sfx", Volume = 0.5 },

	-- Teaser "Das Sternenmeer" (NextWorld): eigene Musik und Effekte (tools/gen_music.py), bis zum
	-- Upload springt jeweils ein vorhandener Klang ein. Die Musik ist die Zeitreferenz der Szene
	-- (Sound.TimePosition), 88,0 s, Abschnitte A 0 · B 8 · C 22 · D 34 (Höhepunkt 46) · E 50 ·
	-- F 58 · G 70 · H 80. Keine Schleifen.
	MusicNextWorld = { Id = ownOr("mu_nextworld", rbx(9042589035)), Group = "Music", Volume = 0.5 },
	NextWorldWaves = { Id = ownOr("nw_waves", ownOr("gs_wind", "")), Group = "Sfx", Volume = 0.45 },
	NextWorldSplashStar = {
		Id = ownOr("nw_splash_star", ownOr("gs_bubble_pop", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	NextWorldDeepHum = {
		Id = ownOr("nw_deep_hum", ownOr("op_rumble", ownOr("gs_rumble", ""))),
		Group = "Sfx",
		Volume = 0.5,
	},
	NextWorldWhaleCall = { Id = ownOr("nw_whale_call", ownOr("op_portal", "")), Group = "Sfx", Volume = 0.6 },
	NextWorldBubble = {
		Id = ownOr("nw_bubble", ownOr("gs_bubble_in", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	NextWorldLighthouse = {
		Id = ownOr("nw_lighthouse", ownOr("hw_lantern_lit", rbx(9114446802))),
		Group = "Sfx",
		Volume = 0.6,
	},
	NextWorldShipCreak = {
		Id = ownOr("nw_ship_creak", ownOr("hw_gate_creak", "")),
		Group = "Sfx",
		Volume = 0.5,
	},
	NextWorldSailSnap = {
		Id = ownOr("nw_sail_snap", ownOr("hw_broom_whoosh", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.5,
	},
	NextWorldShadowWave = {
		Id = ownOr("nw_shadow_wave", ownOr("hw_light_suck", ownOr("op_nox_rise", own("transition_whoosh")))),
		Group = "Sfx",
		Volume = 0.6,
	},
	NextWorldRevealHit = {
		Id = ownOr("nw_reveal_hit", ownOr("op_title_hit", own("sf_fanfare"))),
		Group = "Sfx",
		Volume = 0.8,
	},
	NextWorldTitleWhoosh = {
		Id = ownOr("nw_title_whoosh", ownOr("op_swoosh_cam", own("transition_whoosh"))),
		Group = "Sfx",
		Volume = 0.6,
	},
	NextWorldSparkleSea = {
		Id = ownOr("nw_sparkle_sea", ownOr("op_twinkle", own("sparkle"))),
		Group = "Sfx",
		Volume = 0.45,
	},

	-- Ambiente (Pro Sound Effects)
	NightAmbience = { Id = rbx(9112764573), Group = "Sfx", Volume = 0.12, Looped = true },

	-- UI (eigene Sounds; Hover/Close sind tonhöhen-verschobene Varianten)
	Hover = { Id = own("ui_click"), Group = "Sfx", Volume = 0.2, PlaybackSpeed = 1.6 },
	Click = { Id = own("ui_click"), Group = "Sfx", Volume = 0.55 },
	Open = { Id = own("ui_open"), Group = "Sfx", Volume = 0.5 },
	Close = { Id = own("ui_open"), Group = "Sfx", Volume = 0.45, PlaybackSpeed = 0.8 },
	Sparkle = { Id = own("sparkle"), Group = "Sfx", Volume = 0.4 },
	Whoosh = { Id = own("transition_whoosh"), Group = "Sfx", Volume = 0.7 },
	Notice = { Id = own("ui_notice"), Group = "Sfx", Volume = 0.45 },

	-- Gameplay (eigene Sounds; Varianten über Tonhöhe)
	Jump = { Id = own("sf_jump"), Group = "Sfx", Volume = 0.35 },
	DoubleJump = { Id = own("sf_jump"), Group = "Sfx", Volume = 0.35, PlaybackSpeed = 1.35 },
	-- Landen ist bewusst stumm: beide eigenen Landegeräusche (sf_land, sf_land_soft)
	-- haben beim Spielen genervt. Staub und Einfedern reichen als Rückmeldung.
	-- Soll es wieder einen Ton geben: hier eine Id eintragen.
	Land = { Id = "", Group = "Sfx", Volume = 0.3 },
	-- Stampf-Aufprall: kurzes, helles Wusch statt des dumpfen Tons
	Pound = { Id = own("transition_whoosh"), Group = "Sfx", Volume = 0.45, PlaybackSpeed = 1.9 },
	Bounce = { Id = own("sf_bounce"), Group = "Sfx", Volume = 0.55 },
	Coin = { Id = own("sf_coin"), Group = "Sfx", Volume = 0.4 },
	Snap = { Id = own("sf_snap"), Group = "Sfx", Volume = 0.6 },
	Fanfare = { Id = own("sf_fanfare"), Group = "Sfx", Volume = 0.7 },
	Stomp = { Id = own("sf_bounce"), Group = "Sfx", Volume = 0.6, PlaybackSpeed = 0.75 },
	Poof = { Id = own("transition_whoosh"), Group = "Sfx", Volume = 0.4, PlaybackSpeed = 1.6 },
}

-- Schritte je Untergrund (eigene Sounds, tools/gen_footsteps.py; Familien in Config.Footsteps):
-- FsGrass1 … FsGrass4 = fs_grass_1 … fs_grass_4 usw. für grass, dirt, stone, wood, metal,
-- sand, snow, glass, cloud, water, carpet, star; dazu der dumpfe Landeschlag FsThud1/2
-- (fs_thud_1/2). Bis zum Upload stumm (der FootstepController lässt dann alles beim Alten).
do
	local Footsteps = require(script.Parent.Footsteps)
	for family in Footsteps.Families do
		local title = string.upper(string.sub(family, 1, 1)) .. string.sub(family, 2)
		for index = 1, Footsteps.Variants do
			Sounds[`Fs{title}{index}`] =
				{ Id = ownOr(`fs_{family}_{index}`, ""), Group = "Sfx", Volume = 0.3 }
		end
	end
	for index = 1, 2 do
		Sounds[`FsThud{index}`] = { Id = ownOr(`fs_thud_{index}`, ""), Group = "Sfx", Volume = 0.5 }
	end
end

return table.freeze(Sounds)
