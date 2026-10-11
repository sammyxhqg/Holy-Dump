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

local function preloadImages()
	local images = {}
	for _, id in AssetIds.Images do
		local image = Instance.new("ImageLabel")
		image.Image = id
		table.insert(images, image)
	end
	ContentProvider:PreloadAsync(images)
end

function Bootstrap.start(options: Options)
	-- Einstellungen zuerst, damit alle anderen die aufgelösten Werte sehen
	require(Controllers.PreferencesController).start()
	require(Controllers.GraphicsController).start()
	require(Controllers.DepthOfFieldController).start()
	require(Controllers.SkyController).start()
	require(Controllers.AudioController).start(options.Music)
	require(Controllers.WorldAnimationController).start()
	require(Controllers.ShootingStarController).start()
	require(Controllers.DevController).start()
	require(Controllers.PartyController).start()
	-- Sternwesen: eigene Sammlung und die Begleiter aller Spieler
	require(Controllers.CreatureController).start()
	require(Controllers.FollowerController).start()
	-- Controller / Konsole: Menü-Auswahl und Vibration
	require(Controllers.FocusController).start()
	require(Controllers.HapticsController).start()
	-- Entwickler: freie Kamera (Umschalt + F)
	require(Controllers.FreecamController).start()

	for _, controller in options.Controllers do
		controller.start()
	end
	if options.Companion then
		require(Controllers.CompanionController).start(options.Companion)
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
