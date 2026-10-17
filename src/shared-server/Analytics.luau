--!strict
-- Analytics über den AnalyticsService von Roblox (Creator Hub > Analytics). Eine dünne Hülle:
-- feste Namen, nichts wirft Fehler ins Spiel, im Studio wird nur mitgeschrieben, wenn
-- DEBUG an ist.
--
--   Analytics.funnel(player, step)                    Einstieg eines neuen Spielers (einmal je Schritt)
--   Analytics.economy(player, flow, currency, amount, balance, source, sku?)
--   Analytics.level(player, status, levelId, path?)   "Start" | "Complete" | "Fail" je Level / Riss / Modus
--   Analytics.custom(player, name, value?, fields?)   alles andere (Modus gewählt, Event-Teilnahme ...)
--
-- Was man damit sieht: wo neue Spieler aufhören (Funnel "Onboarding"), welche Level oft
-- abgebrochen werden (Progression je Pfad), ob Sternenstaub und Kürbislichter im
-- Gleichgewicht sind (Economy: Quellen gegen Senken), welche Modi gespielt werden (Custom).

local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local DataService = require(script.Parent.Data.DataService)

local DEBUG = false

local Analytics = {}

-- Einstiegs-Funnel: Reihenfolge = Nummer des Schritts. Nur hinten anfügen, nie umsortieren
-- (sonst passen alte und neue Daten nicht mehr zusammen).
local FUNNEL = {
	"TitleScreen", -- Title Screen gesehen
	"PlayPressed", -- "Spielen" gedrückt
	"IntroSeen", -- Intro-Cutscene gesehen oder übersprungen
	"Level11Started",
	"Level11Checkpoint",
	"Level11Done",
	"LobbyReached",
	"TourStarted",
	"FirstCapsule", -- erste Kapsel geöffnet (das Geschenk nach 1-1)
	"TourDone", -- Lobby-Tour beendet oder übersprungen
	"Level12Done",
	"FirstRift",
	"FirstArena",
}
local funnelStep: { [string]: number } = {}
for index, name in FUNNEL do
	funnelStep[name] = index
end

local function log(run: () -> ())
	if RunService:IsStudio() then
		return
	end
	local ok, err = pcall(run)
	if not ok then
		warn("[Analytics] " .. tostring(err))
	end
end

local function fields(values: { string }?): { [string]: string }?
	if not values or #values == 0 then
		return nil
	end
	local keys = Enum.AnalyticsCustomFieldKeys
	local result: { [string]: string } = {}
	local names = { keys.CustomField01.Name, keys.CustomField02.Name, keys.CustomField03.Name }
	for index, value in values do
		if names[index] then
			result[names[index]] = value
		end
	end
	return result
end

-- Schritt des Einstiegs (einmal pro Spieler: gemerkt im Spielstand)
function Analytics.funnel(player: Player, step: string)
	local index = funnelStep[step]
	if not index then
		warn("[Analytics] unbekannter Funnel-Schritt: " .. step)
		return
	end
	local data = DataService.get(player)
	-- (wer schon vor Phase 8 gespielt hat, ist kein neuer Spieler: er zählt im Funnel nicht mit)
	if not data or data.Live.Onboarding.Funnel.Veteran or data.Live.Onboarding.Funnel[step] then
		return
	end
	DataService.update(player, function(current)
		current.Live.Onboarding.Funnel[step] = true
	end)
	if DEBUG then
		print(`[Analytics] Funnel {index} {step} ({player.Name})`)
	end
	log(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, index, step)
	end)
end

-- Währung rein ("Source") oder raus ("Sink"). source = Herkunft bzw. Zweck, sku = Gegenstand.
function Analytics.economy(
	player: Player,
	flow: "Source" | "Sink",
	currency: string,
	amount: number,
	balance: number,
	source: string,
	sku: string?
)
	if amount <= 0 then
		return
	end
	if DEBUG then
		print(`[Analytics] {flow} {amount} {currency} ({source}) -> {balance}`)
	end
	log(function()
		AnalyticsService:LogEconomyEvent(
			player,
			if flow == "Source"
				then Enum.AnalyticsEconomyFlowType.Source
				else Enum.AnalyticsEconomyFlowType.Sink,
			currency,
			amount,
			balance,
			-- (frei benannte Herkunft; Roblox gruppiert danach)
			string.sub(source, 1, 48),
			sku
		)
	end)
end

-- Level, Riss oder Arena-Modus: Start, geschafft, abgebrochen. path = "Story" | "Rift" | "Arena" | "Trial"
function Analytics.level(
	player: Player,
	status: "Start" | "Complete" | "Fail",
	levelId: string,
	path: string?
)
	if DEBUG then
		print(`[Analytics] {path or "Story"} {status} {levelId}`)
	end
	log(function()
		local kind = Enum.AnalyticsProgressionType
		AnalyticsService:LogProgressionEvent(
			player,
			path or "Story",
			if status == "Start" then kind.Start elseif status == "Complete" then kind.Complete else kind.Fail,
			1,
			levelId
		)
	end)
end

-- Freies Ereignis: name fest und kurz ("ModeChosen", "EventJoined", "ShopOpened"),
-- details = bis zu drei Texte zum Aufschlüsseln (z. B. Modus, Map)
function Analytics.custom(player: Player, name: string, value: number?, details: { string }?)
	if DEBUG then
		print(`[Analytics] {name} {value or 1} {table.concat(details or {}, ",")}`)
	end
	log(function()
		AnalyticsService:LogCustomEvent(player, name, value or 1, fields(details))
	end)
end

return Analytics
