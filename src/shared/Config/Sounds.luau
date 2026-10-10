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
	LobbyTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.45, Looped = true },
	-- Level-Musik (Platzhalter bis ein eigener Level-Track gewählt ist)
	-- Fantasie-Stimmen: kurzer Laut pro paar Buchstaben, Tonhöhe je Figur
	VoicePip = { Id = own("ui_click"), Group = "Sfx", Volume = 0.22, PlaybackSpeed = 1.75 },
	VoiceLumi = { Id = own("ui_click"), Group = "Sfx", Volume = 0.2, PlaybackSpeed = 1.35 },
	VoiceUmbra = { Id = own("ui_click"), Group = "Sfx", Volume = 0.36, PlaybackSpeed = 0.38 },
	VoiceMemory = { Id = own("ui_click"), Group = "Sfx", Volume = 0.2, PlaybackSpeed = 1.1 },
	VoiceNox = { Id = own("ui_click"), Group = "Sfx", Volume = 0.34, PlaybackSpeed = 0.5 },
	-- Weltkarte und Boss (Platzhalter, bis eigene Stücke gewählt sind)
	MapTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.4, Looped = true },
	BossTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.45, Looped = true },
	-- Bosskampf: je Phase ein Stück (Config.Boss), von Phase zu Phase wuchtiger.
	-- Vorschläge aus der lizenzierten APM-Bibliothek – nach Gehör bestätigen oder tauschen:
	--   Phase 1  1835248722 "Stalking the Prey 60" (tiefe Trommeln, drohende Bläser)
	--   Phase 2  1836104000 "Determined Epic Theme (Alt 1)" – Alternative: 1846428560 "Forces Of Nature B"
	--   Phase 3  1838626086 "Hell Ride (Light No Choir)" – Alternative: 1848159364 "Darkness On The Edge Of Time D"
	BossPhase1 = { Id = rbx(1835248722), Group = "Music", Volume = 0.5, Looped = true },
	BossPhase2 = { Id = rbx(1836104000), Group = "Music", Volume = 0.5, Looped = true },
	BossPhase3 = { Id = rbx(1838626086), Group = "Music", Volume = 0.55, Looped = true },
	LevelTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.4, Looped = true },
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

return table.freeze(Sounds)
