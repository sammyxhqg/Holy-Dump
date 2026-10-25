--!strict
-- Live-Events: der Kalender für alle Places. Hier steht, WELCHE Events es gibt (Types) und
-- WANN sie laufen (Schedule). Gerechnet wird in Gameplay.EventCore, ausgeführt im EventService
-- (ServerScriptService.Shared); was ein Event in einem Place tut, meldet der Place dort an
-- (EventService.register, z. B. die Sternschnuppe in der Lobby). Alle Zeiten sind UTC –
-- Deutschland liegt im Sommer zwei, im Winter eine Stunde davor.
--
-- Neues Event:
--   1. Eintrag in Types: Id, Texte ("event.<Id>.name" / ".hint" in einem Locale-Teil), Icon
--      (Config.Icons), Accent (Theme.Colors), Dauer in Sekunden, Places (wo es läuft) und
--      Params. Params.Modifiers = { Name = Faktor } wirkt von selbst, solange das Event läuft
--      (EventService.modifier(Name)); Namen stehen unten in Modifiers.
--   2. Braucht es eigenes Verhalten (Dinge in der Welt, Belohnungen)? Dann im Place einen
--      Service schreiben und mit EventService.register("<Id>", { start = ..., stop = ... })
--      anmelden. Reine Bonus-Events (wie der Meteorschauer) brauchen das nicht.
--   3. Eintrag in Schedule – oder keiner: dann startet es nur ein Admin von Hand.
--
-- Neuer Termin (Eintrag in Schedule, genau eine der vier Arten):
--   { Type = "ShootingStar", Every = 20 * MINUTE, Offset = 5 * MINUTE }   alle 20 Minuten, ab
--                                                       Mitternacht gezählt (00:05, 00:25 ...)
--   { Type = "MeteorShower", Daily = { "15:30", "19:00" } }               jeden Tag zu diesen Zeiten
--   { Type = "NoxRaid", Weekly = { { Day = "Sat", At = "18:15" } } }      Wochentag (Mon..Sun) + Zeit
--   { Type = "Moment", Once = utc(2026, 12, 31, 23, 0), Params = { Moment = "NewYear" } }
--                                                       einmalig; Params überschreibt Werte des Typs
-- Dazu wahlweise Duration (andere Dauer als der Typ) und Window: begrenzt den Termin auf einen
-- Zeitraum, z. B. nur in den Halloween-Wochen:
--   { Type = "MeteorShower", Daily = { "18:00" }, Window = { From = utc(2026, 10, 24), To = utc(2026, 11, 2) } }
-- Fehler im Kalender fallen sofort beim Start auf (EventCore.validate, unten).

local EventCore = require(script.Parent.Parent.Gameplay.EventCore)
local Colors = require(script.Parent.Parent.Theme.Colors)
local Halloween = require(script.Parent.Halloween)
local Icons = require(script.Parent.Icons)

local MINUTE = 60

-- UTC-Zeitpunkt als Unix-Sekunden (für Once und Window)
local function utc(year: number, month: number, day: number, hour: number?, minute: number?): number
	return os.time({ year = year, month = month, day = day, hour = hour or 0, min = minute or 0, sec = 0 })
end

local Types: { [string]: EventCore.TypeDef } = {
	-- Sternschnuppe: fällt irgendwo auf die Insel der Sternwarte; wer zuerst dort ist, bekommt
	-- die Belohnung (lobby ShootingStarService)
	ShootingStar = {
		Id = "ShootingStar",
		NameKey = "event.ShootingStar.name",
		HintKey = "event.ShootingStar.hint",
		Icon = "Star",
		Accent = "Star",
		Duration = 4 * MINUTE, -- so lange bleibt sie liegen, wenn niemand kommt
		Places = { "Lobby" },
		Params = {
			FlightTime = 12, -- Sekunden vom Erscheinen am Himmel bis zum Einschlag
			ClaimRadius = 8, -- Studs: so nah muss eine Spielfigur herankommen
			-- Landeplatz: Ring auf der Wiese um die Inselmitte (Maße wie tools/studio/01_build_base:
			-- Ringweg bei 47, Inselrand bei 118). Nur ebener Boden auf Höhe GroundY +- Tolerance,
			-- über dem nichts aufragt; um die Bereiche (Tag SF_Area) und den Ankunftsplatz
			-- (Tag SF_Spawn) bleibt so viel Abstand in Studs.
			Area = {
				MinRadius = 54,
				MaxRadius = 104,
				GroundY = 0,
				Tolerance = 1.5,
				AvoidAreas = 26,
				AvoidSpawns = 18,
			},
			-- Belohnung nach Gewicht: eine feste Belohnung (Reward) oder ein zufälliges
			-- Sternwesen dieser Seltenheit aus dem Pool der Kapsel "Pool"
			Pool = "Normal",
			Rewards = {
				{ Weight = 70, Reward = { Kind = "Capsule", Id = "Normal" } },
				{ Weight = 25, Rarity = "Common" },
				{ Weight = 5, Rarity = "Rare" },
			},
			-- Inventar voll: dann gibt es das hier
			Fallback = { Kind = "Capsule", Id = "Normal" },
		},
	},

	-- Meteorschauer: mehr Glück bei Kapseln, mehr Sternenstaub in Himmelsrissen
	MeteorShower = {
		Id = "MeteorShower",
		NameKey = "event.MeteorShower.name",
		HintKey = "event.MeteorShower.hint",
		Icon = "Shine",
		Accent = "Cyan",
		Duration = 10 * MINUTE,
		Places = { "Lobby", "Game" },
		Params = {
			Modifiers = { CapsuleLuck = 2, RiftStardust = 1.5 },
		},
	},

	-- Supernova-Regen: nur von Hand (Admin-Panel), kein Termin
	NovaRain = {
		Id = "NovaRain",
		NameKey = "event.NovaRain.name",
		HintKey = "event.NovaRain.hint",
		Icon = "Sparkle",
		Accent = "Pink",
		Duration = 5 * MINUTE,
		Places = { "Lobby", "Game" },
		Params = {
			Modifiers = { NovaChance = 3 },
		},
	},

	-- Nox-Raid: alle in der Lobby gemeinsam gegen Nox (lobby RaidService)
	NoxRaid = {
		Id = "NoxRaid",
		NameKey = "event.NoxRaid.name",
		HintKey = "event.NoxRaid.hint",
		Icon = "Moon",
		Accent = "Violet",
		Duration = 12 * MINUTE,
		Places = { "Lobby" },
		Params = {},
	},

	-- Server-Moment: eine geplante Szene für alle in der Lobby. Welche, sagt der Termin
	-- (Params = { Moment = "<Id>" }).
	Moment = {
		Id = "Moment",
		NameKey = "event.Moment.name",
		HintKey = "event.Moment.hint",
		Icon = "Constellation",
		Accent = "Brass",
		Duration = 5 * MINUTE,
		Places = { "Lobby" },
		Params = {},
	},
}

-- Zeiten in UTC. Abends in Deutschland ist 16:30 bis 19:00 UTC (Sommer 18:30 bis 21:00,
-- Winter 17:30 bis 20:00); dazu ein Termin am Nachmittag. Die Termine überschneiden sich nicht.
local Schedule: { EventCore.Schedule } = {
	{ Type = "ShootingStar", Every = 20 * MINUTE, Offset = 5 * MINUTE },
	{ Type = "MeteorShower", Daily = { "13:30", "15:30", "17:30", "19:00" } },
	{
		Type = "NoxRaid",
		Weekly = {
			{ Day = "Sat", At = "16:30" },
			{ Day = "Sat", At = "18:15" },
			{ Day = "Sun", At = "14:30" },
			{ Day = "Sun", At = "18:15" },
		},
	},
}

-- Kürbisnacht (Halloween): Saison-Event über den ganzen Zeitraum aus Config.Halloween – ein
-- einziger Termin, der so lange dauert wie der Zeitraum. Was es bringt (Kürbislichter,
-- Event-Shop, geschmückte Sternwarte), regeln HalloweenService und die Lobby. Mit
-- Config.Halloween.Enabled = false gibt es den Typ gar nicht: auch kein Admin kann ihn starten.
-- Duration des Typs gilt nur, wenn ein Admin das Event zum Testen von Hand startet.
if Halloween.Enabled then
	Types[Halloween.EventType] = {
		Id = Halloween.EventType,
		NameKey = "event.Halloween.name",
		HintKey = "event.Halloween.hint",
		Icon = "Moon",
		Accent = "Coral",
		Duration = 30 * MINUTE,
		Places = { "Lobby", "Game", "Arena" },
		Ambient = true,
		Params = {},
	}
	table.insert(Schedule, {
		Type = Halloween.EventType,
		Once = Halloween.From,
		Duration = Halloween.To - Halloween.From,
		Window = { From = Halloween.From, To = Halloween.To },
	})
	-- zum Start spielt in allen Sternwarten der Moment "Die Kürbisnacht beginnt": er setzt die
	-- Welt-Flagge, danach öffnet das Kürbistor ins Laternental (sonst bliebe es zu, bis ein Admin
	-- den Moment von Hand startet)
	table.insert(Schedule, {
		Type = "Moment",
		Once = Halloween.From,
		Params = { Moment = Halloween.World.Moment },
	})
end

-- Event-Währungen (Spielstand: Live.Events.Currency). Texte: "currency.<Id>".
local Currencies: { [string]: EventCore.CurrencyDef } = {
	Pumpkin = { NameKey = "currency.Pumpkin", Icon = "Pumpkin", Color = "Coral" },
}

local function deepFreeze(value: any): any
	if type(value) == "table" and not table.isfrozen(value) then
		for _, child in value do
			deepFreeze(child)
		end
		table.freeze(value)
	end
	return value
end

local Events = {
	Types = Types,
	Schedule = Schedule,
	Currencies = Currencies,

	-- Modifikatoren, die Events (Params.Modifiers) und Admins setzen dürfen
	Modifiers = { "CapsuleLuck", "NovaChance", "RiftStardust", "LevelStardust", "PassPoints" },

	-- Verbindung zwischen den Servern (Admin-Befehle "für alle")
	Topic = "SF_Events", -- MessagingService
	Store = "SF_EventState", -- MemoryStore-HashMap: von Admins gestartete Events und Modifikatoren

	-- Grenzen für Admin-Befehle
	Admin = {
		MinDuration = 10,
		MaxDuration = 4 * 60 * MINUTE,
		ModifierDuration = 30 * MINUTE, -- wenn keine Dauer genannt ist
		MaxModifier = 20,
	},

	-- So viele kommende Events bekommt der Client mit
	UpcomingCount = 4,

	utc = utc,
}

EventCore.validate(Events :: any, { Icons = Icons, Colors = Colors })

return deepFreeze(Events) :: typeof(Events)
