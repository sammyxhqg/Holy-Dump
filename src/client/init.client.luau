--!strict
-- Client-Einstieg: Controller in fester Reihenfolge starten, dann die UI mounten.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React"))
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local Controllers = script.Controllers
local order = {
	-- Einstellungen zuerst, damit alle anderen die aufgelösten Werte sehen
	require(Controllers.PreferencesController),
	require(Controllers.GraphicsController),
	require(Controllers.SkyController),
	require(Controllers.AudioController),
	require(Controllers.GameFlowController),
	require(Controllers.TitleCameraController),
	require(Controllers.WorldAnimationController),
	require(Controllers.ShootingStarController),
	require(Controllers.AreaController),
}

for _, controller in order do
	controller.start()
end

-- Alle Bilder im Hintergrund vorladen, damit Icons beim ersten Anzeigen sofort da sind
task.spawn(function()
	local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds)
	local preload = {}
	for _, id in AssetIds.Images do
		local image = Instance.new("ImageLabel")
		image.Image = id
		table.insert(preload, image)
	end
	game:GetService("ContentProvider"):PreloadAsync(preload)
end)

local App = require(script.UI.App)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local root = ReactRoblox.createRoot(Instance.new("Folder"))
root:render(ReactRoblox.createPortal(React.createElement(App), playerGui))
