--!strict
-- Gemeinsamer Client-Start für alle Places: Einstellungen, Grafik, Himmel,
-- Audio und Welt-Animationen starten, Bilder vorladen und die React-App mounten.
-- Jeder Place gibt nur seine eigenen Controller, Musik und App-Komponente mit.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React"))
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Controllers = Shared.Client.Controllers

export type Controller = { start: (...any) -> () }

export type Options = {
	Music: { [string]: string },
	Controllers: { Controller }, -- ortspezifisch, starten nach den gemeinsamen
	-- Pip als Begleiter: "Always" (Level) oder "AfterIntro" (Lobby: erst, wenn
	-- der Spieler ihn in der Intro-Cutscene getroffen hat)
	Companion: ("Always" | "AfterIntro")?,
	App: any, -- React-Komponente
}

local Bootstrap = {}

-- Im Hintergrund die übrigen UI-Bilder vorladen – erst wenn der Beitritts-Ladebildschirm weg
-- ist (sonst teilen sie sich die Leitung mit dem, was er wirklich braucht, und er steht
-- länger). Himmel- und Material-Texturen (sky_, Skybox, mat_) lädt Roblox selbst, sobald
-- sie gebraucht werden; alle vorzuladen hieße, die Himmel jedes Levels zu laden.
local function preloadImages()
	local ArrivalScreen = require(Shared.Client.ArrivalScreen)
	local deadline = os.clock() + 60
	while ArrivalScreen.isJoining() and os.clock() < deadline do
		task.wait(0.25)
	end
	local images = {}
	for name, id in AssetIds.Images do
		local prefix = string.match(name, "^(%a+)_")
		if prefix == "sky" or prefix == "mat" or string.sub(name, 1, 6) == "Skybox" then
			continue
		end
		local image = Instance.new("ImageLabel")
		image.Image = id
		table.insert(images, image)
	end
	ContentProvider:PreloadAsync(images)
end

-- Ein Controller starten. Scheitert einer, laufen die übrigen trotzdem an und die App wird
-- gemountet (sonst bliebe der Bildschirm ohne Oberfläche stehen).
local function safeStart(module: Instance, ...: any)
	local ok, err = xpcall(function(...)
		(require :: any)(module).start(...)
	end, debug.traceback, ...)
	if not ok then
		warn(`[Bootstrap] {module.Name} konnte nicht starten: {err}`)
	end
end

function Bootstrap.start(options: Options)
	-- als Allererstes: sammelt Fehler aller folgenden Controller fürs Fehler-Log
	require(Controllers.ErrorReportController).start()
	-- Einstellungen zuerst, damit alle anderen die aufgelösten Werte sehen
	-- gespeicherte Einstellungen aus dem Spielstand (vor Sprache und Kamera)
	safeStart(Shared.Client.SettingsSync)
	safeStart(Controllers.PreferencesController)
	safeStart(Controllers.GraphicsController)
	safeStart(Controllers.DepthOfFieldController)
	safeStart(Controllers.SkyController)
	safeStart(Controllers.AudioController, options.Music)
	safeStart(Controllers.WorldAnimationController)
	safeStart(Controllers.ShootingStarController)
	safeStart(Controllers.DevController)
	safeStart(Controllers.PartyController)
	safeStart(Controllers.TravelController)
	-- Live (Phase 8): Events, Admin-Werkzeug / Hinweise an alle, Tägliches und Aufgaben
	safeStart(Controllers.EventController)
	safeStart(Controllers.AdminController)
	safeStart(Controllers.LiveController)
	-- Kosmetik aller Spieler (Spuren, Pips Aufmachung, VIP), Shop und Sternenpass
	safeStart(Controllers.CosmeticController)
	-- Namensschilder über den Köpfen (Name in Namensfarbe, Titel, Abzeichen)
	safeStart(Controllers.NameplateController)
	safeStart(Controllers.ShopController)
	safeStart(Controllers.PassController)
	safeStart(Controllers.HalloweenController)
	-- Sternwesen: eigene Sammlung und die Begleiter aller Spieler
	safeStart(Controllers.CreatureController)
	safeStart(Controllers.FollowerController)
	-- Controller / Konsole: Menü-Auswahl und Vibration
	safeStart(Controllers.FocusController)
	safeStart(Controllers.HapticsController)
	-- Entwickler: freie Kamera (Umschalt + F)
	safeStart(Controllers.FreecamController)
	-- Admins: saubere Ansicht ohne UI für Aufnahmen (Umschalt + H, Admin-Panel)
	safeStart(Controllers.CleanViewController)

	for index, controller in options.Controllers do
		local ok, err = xpcall(controller.start, debug.traceback)
		if not ok then
			warn(`[Bootstrap] Controller {index} konnte nicht starten: {err}`)
		end
	end
	if options.Companion then
		safeStart(Controllers.CompanionController, options.Companion)
	end

	-- Studio-Werkzeug zum Bauen von Cutscenes: das Spieler-Attribut
	-- SF_PlayCutscene auf eine Cutscene-Id setzen spielt sie sofort ab
	-- (zählt nicht als gesehen).
	if RunService:IsStudio() then
		local player = Players.LocalPlayer
		player:GetAttributeChangedSignal("SF_PlayCutscene"):Connect(function()
			local id = player:GetAttribute("SF_PlayCutscene")
			if type(id) == "string" and id ~= "" then
				player:SetAttribute("SF_PlayCutscene", nil)
				task.spawn(require(Shared.Client.Cutscene.CutscenePlayer).play, id, true)
			end
		end)
	end

	task.spawn(preloadImages)

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local root = ReactRoblox.createRoot(Instance.new("Folder"))
	root:render(ReactRoblox.createPortal(React.createElement(options.App), playerGui))
end

return Bootstrap
