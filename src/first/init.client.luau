--!strict
-- Beitritt in jeden Place (Lobby, Gameplay, Arena): eigener Ladebildschirm statt des
-- Roblox-Standards, echte Ladearbeit dahinter und für die ganze Sitzung die eigene
-- "Welt lädt"-Anzeige statt der Roblox-Meldung "Gameplay paused".
--
-- Ablauf:
--   1. sofort: Roblox-Bildschirm weg, eigener Bildschirm (JoinScreen). Kommt der Spieler
--      per Teleport, bleibt der mitgebrachte Reise-Bildschirm stehen und bekommt nur die
--      Fortschrittsleiste – ein durchgehender Bildschirm, kein zweiter.
--   2. warten, bis das Spiel geladen ist (game:IsLoaded) und ReplicatedStorage.Shared da ist
--   3. Vorladen (Shared.Client.JoinPreload, höchstens PRELOAD_TIME Sekunden)
--   4. warten, bis der Spielablauf bereit ist (ArrivalScreen.markReady: Title Screen in der
--      Lobby, Levelstart im Gameplay-Place) – dann ausblenden. Der Title Screen startet
--      erst mit dem Ausblenden (Attribut SF_Joining, UI/Hooks/useJoinDone); das Level
--      startet seine Zeit erst nach dem Vorladen (ArrivalScreen.awaitPreload).
--
-- Studio-Tests (nur im Studio wirksam, damit nichts davon live hängen bleibt) – Attribute
-- im Bearbeiten-Modus an Workspace (oder an diesem Skript) setzen, dann Play:
--   SF_LoadingHold = 8       Bildschirm steht mindestens 8 Sekunden
--   SF_LoadingHold = true    Bildschirm bleibt, bis das Attribut weg ist (im Client-Befehls-
--                            fenster: workspace:SetAttribute("SF_LoadingHold", nil))
--   SF_LoadingSlow = 0.5     jedes Vorlade-Paket dauert 0,5 s länger (Balken beobachten)
--   SF_LoadingHalloween = true   Kürbisnacht-Variante erzwingen
-- "Welt lädt"-Anzeige: siehe PausedOverlay (SF_PausedPreview am LocalPlayer).

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local JoinScreen = require(script.JoinScreen)
local PausedOverlay = require(script.PausedOverlay)
local Strings = require(script.Strings)

local STUDIO = RunService:IsStudio()
local LOADED_TIMEOUT = 30 -- höchstens so lange auf game:IsLoaded warten
-- Frist fürs Vorladen (früher 20 s; alle Pakete laden jetzt gleichzeitig, was bis dahin
-- fehlt, lädt nach dem Ausblenden weiter)
local PRELOAD_TIME = if STUDIO then 10 else 12
local READY_TIMEOUT = 45 -- höchstens so lange auf den Spielablauf warten
local MIN_SHOW = if STUDIO then 0.4 else 1.2 -- kein kurzes Aufblitzen beim schnellen Laden

-- Balken: bis hier für "Spiel geladen", dann das Vorladen bis PRELOAD_END
local LOADED_END = 0.12
local PRELOAD_END = 0.95

-- wie Shared.Client.ArrivalScreen (das Modul ist hier noch nicht ladbar)
local JOINING = "SF_Joining"
local PRELOADED = "SF_Preloaded"
local READY = "SF_Ready"
local SEASON_LOOK = "SF_SeasonLook" -- workspace, vom SeasonLookService der Lobby

local player = Players.LocalPlayer
player:SetAttribute(JOINING, true)
local started = os.clock()

local strings = Strings.get()
local playerGui = player:WaitForChild("PlayerGui")
local screen = JoinScreen.new(playerGui, TeleportService:GetArrivingTeleportGui())
-- (erst jetzt, da der eigene bzw. mitgebrachte Bildschirm steht: kein Aufblitzen dazwischen)
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)
local paused = PausedOverlay.start(playerGui, strings.WorldLoading)
paused.setSuppressed(true)

local function debugValue(name: string): any
	if not STUDIO then
		return nil
	end
	local value = script:GetAttribute(name)
	if value == nil then
		value = workspace:GetAttribute(name)
	end
	return value
end

-- Kürbisnacht: in der Lobby sagt es der Server (SF_SeasonLook), sonst das Datum
local halloweenCore: any = nil
local function checkSeason()
	local byServer = workspace:GetAttribute(SEASON_LOOK) == "Halloween"
	-- Gameplay- und Arena-Place kennen kein Saison-Aussehen: dort zählt der Zeitraum
	local byDate = halloweenCore ~= nil
		and not workspace.StreamingEnabled
		and halloweenCore.inWindow(os.time())
	if byServer or byDate or debugValue("SF_LoadingHalloween") == true then
		screen:setHalloween()
	end
end
checkSeason()
local seasonConnection = workspace:GetAttributeChangedSignal(SEASON_LOOK):Connect(checkSeason)

-- Warten mit kriechendem Balken (für Schritte ohne messbaren Fortschritt)
local function waitFor(check: () -> boolean, seconds: number, target: number)
	local deadline = os.clock() + seconds
	while not check() and os.clock() < deadline do
		screen:nudge(target)
		task.wait(0.1)
	end
end

local function run()
	-- 1. Spiel geladen, Shared da
	waitFor(function()
		return game:IsLoaded()
	end, LOADED_TIMEOUT, LOADED_END)
	screen:setProgress(LOADED_END)
	local loadedAt = os.clock()
	local Shared = ReplicatedStorage:WaitForChild("Shared", 10)

	local AppStore: any = nil
	if Shared then
		-- Bilder zuerst (die Key Art lädt als Allererstes, ein winziger Auftrag), dann die Saison
		local okIds, AssetIds = pcall(function()
			return require((Shared :: any).Config.AssetIds) :: any
		end)
		if okIds then
			screen:setImages(AssetIds.Images)
		end
		local okCore, core = pcall(function()
			return require((Shared :: any).Gameplay.HalloweenCore) :: any
		end)
		if okCore then
			halloweenCore = core
			checkSeason()
		end

		-- 2. Vorladen
		local okModule, JoinPreload = pcall(function()
			return require((Shared :: any).Client.JoinPreload) :: any
		end)
		if okModule then
			local slow = debugValue("SF_LoadingSlow")
			local ok, err = pcall(JoinPreload.run, {
				Deadline = os.clock() + PRELOAD_TIME,
				Slow = if type(slow) == "number" then slow else nil,
				OnProgress = function(fraction: number)
					screen:setProgress(LOADED_END + (PRELOAD_END - LOADED_END) * fraction)
				end,
			})
			if not ok then
				warn("[Loading] Vorladen fehlgeschlagen:", err)
			end
		else
			warn("[Loading] JoinPreload nicht ladbar:", JoinPreload)
		end
		local okStore, store = pcall(function()
			return require((Shared :: any).Client.Stores.AppStore) :: any
		end)
		if okStore then
			AppStore = store
			-- "Welt lädt"-Anzeige folgt ab jetzt der Spracheinstellung im Spiel
			local language = store:get().language
			paused.setText(Strings.forLanguage(language).WorldLoading)
			store.Changed:Connect(function(state)
				if state.language ~= language then
					language = state.language
					paused.setText(Strings.forLanguage(language).WorldLoading)
				end
			end)
		end
	end
	screen:setProgress(PRELOAD_END)
	player:SetAttribute(PRELOADED, true)
	local preloadedAt = os.clock()

	-- 3. auf den Spielablauf warten (beginnt schon eine Reise, übernimmt deren Bildschirm)
	waitFor(function()
		return player:GetAttribute(READY) == true or (AppStore ~= nil and AppStore:get().travel ~= nil)
	end, READY_TIMEOUT, 0.99)
	if STUDIO then
		-- Messung (nur Studio): wo die Zeit hinter dem Ladebildschirm bleibt
		print(
			string.format(
				"[Loading] Spiel geladen %.2f s, Vorladen %.2f s, Spielablauf %.2f s",
				loadedAt - started,
				preloadedAt - loadedAt,
				os.clock() - preloadedAt
			)
		)
	end

	local hold = debugValue("SF_LoadingHold")
	if hold == true then
		waitFor(function()
			return debugValue("SF_LoadingHold") ~= true
		end, math.huge, 0.99)
	elseif type(hold) == "number" then
		waitFor(function()
			return os.clock() - started >= hold
		end, hold, 0.99)
	end

	if not screen.Arrival then
		local rest = MIN_SHOW - (os.clock() - started)
		if rest > 0 then
			task.wait(rest)
		end
	end
end

local ok, err = pcall(run)
if not ok then
	warn("[Loading] Ladebildschirm-Fehler:", err)
end
-- in jedem Fall freigeben: das Level darf starten, der Title Screen, sobald unser Logo weg ist
player:SetAttribute(PRELOADED, true)
seasonConnection:Disconnect()
if ok then
	screen:finish(strings.Done, function()
		player:SetAttribute(JOINING, nil)
	end)
else
	player:SetAttribute(JOINING, nil)
	screen:destroy()
end
player:SetAttribute(JOINING, nil) -- (falls finish früher endete)
paused.setSuppressed(false)
