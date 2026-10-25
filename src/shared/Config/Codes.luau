--!strict
-- Codes zum Einlösen (Logbuch, Reiter "Codes"). Geprüft und vergeben wird
-- auf dem Server (ServerScriptService.Shared.Live.Codes); jeder Spieler kann jeden Code nur
-- einmal einlösen.
--
-- So kommt ein neuer Code dazu:
--   1. Eintrag in List anlegen:
--        Code     GROSS geschrieben, nur A-Z und 0-9, 3 bis 20 Zeichen (Groß-/Kleinschreibung
--                 und Leerzeichen sind beim Eintippen egal)
--        Rewards  Belohnungen (Gameplay.RewardCore)
--        From     optional: gilt erst ab diesem Zeitpunkt (UTC); vorher wirkt er wie unbekannt
--        Expires  optional: gilt bis zu diesem Zeitpunkt (UTC)
--        Limit    optional: so oft kann der Code insgesamt eingelöst werden (alle Spieler
--                 zusammen; gezählt wird im DataStore "SF_Codes_v1")
--   2. Spiel veröffentlichen. Laufende Server kennen den Code erst nach ihrem Neustart.
-- Einen Code beenden: Expires setzen (oder den Eintrag löschen). Einen veröffentlichten Code
-- nicht umbenennen und später nicht noch einmal vergeben: der Spielstand merkt sich unter
-- diesem Namen, wer ihn schon eingelöst hat.

local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)

export type CodeDef = {
	Code: string,
	Rewards: { RewardCore.Reward },
	From: number?,
	Expires: number?,
	Limit: number?,
}

local function utc(year: number, month: number, day: number, hour: number?): number
	return os.time({ year = year, month = month, day = day, hour = hour or 0, min = 0, sec = 0 })
end

local List: { CodeDef } = {
	-- Start des Spiels: für alle, bis zum Ende der ersten Saison
	{
		Code = "STARFALL",
		Rewards = {
			{ Kind = "Stardust", Amount = 300 },
			{ Kind = "Capsule", Id = "Normal" },
		},
		Expires = utc(2027, 1, 11),
	},
	-- Zum Release (24.10.2026): kleines Dankeschön für alle, die von Anfang an dabei sind
	{
		Code = "RELEASE",
		Rewards = {
			{ Kind = "Stardust", Amount = 250 },
			{ Kind = "Capsule", Id = "Normal" },
		},
		Expires = utc(2026, 11, 24),
	},
	-- Für die Ersten: nur 5000 Mal einlösbar
	{
		Code = "ERSTERSTERN",
		Rewards = {
			{ Kind = "Capsule", Id = "Meadow" },
			{ Kind = "PassPoints", Amount = 200 },
		},
		Limit = 5000,
	},
	-- Halloween: nur rund um das Fest
	{
		Code = "KUERBISLICHT",
		Rewards = {
			{ Kind = "Capsule", Id = "Halloween" },
			{ Kind = "Stardust", Amount = 200 },
		},
		From = utc(2026, 10, 27, 16), -- mit der Kürbisnacht (Config.Halloween)
		Expires = utc(2026, 11, 12),
	},
}

local MAX_LENGTH = 20

local byCode: { [string]: CodeDef } = {}
for _, def in List do
	assert(
		string.match(def.Code, "^[A-Z0-9]+$") ~= nil and #def.Code >= 3 and #def.Code <= MAX_LENGTH,
		`Config.Codes: "{def.Code}" – nur A-Z und 0-9, 3 bis {MAX_LENGTH} Zeichen`
	)
	assert(not byCode[def.Code], `Config.Codes: Code doppelt: {def.Code}`)
	assert(def.Limit == nil or def.Limit >= 1, `Config.Codes: {def.Code} hat ein ungültiges Limit`)
	for _, reward in def.Rewards do
		assert(RewardCore.valid(reward), `Config.Codes: Belohnung von {def.Code} hat die falsche Form`)
	end
	byCode[def.Code] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(List),
	ByCode = table.freeze(byCode),
	MaxLength = MAX_LENGTH,

	-- Schutz gegen Durchprobieren: so viele Versuche pro Fenster, danach eine kurze Pause
	Tries = 5,
	Window = 60, -- Sekunden
	Cooldown = 60, -- Sekunden Pause nach zu vielen Versuchen
})
