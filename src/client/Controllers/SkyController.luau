--!strict
-- Setzt den eigenen Starfall-Nachthimmel aus den hochgeladenen Texturen.
-- Der Mond wird als "Sonne" gerendert: so wirft er Mondlicht-Schatten und
-- SunRays strahlen vom Mond aus. Ohne Upload bleibt der Standard-Himmel.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AssetIds = require(ReplicatedStorage:WaitForChild("Shared").Config.AssetIds)

local FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }

local SkyController = {}

function SkyController.start()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		return
	end
	for _, face in FACES do
		local image = AssetIds.Images[face]
		if image then
			(sky :: any)[face] = image
		end
	end
	local moon = AssetIds.Images.moon
	if moon then
		sky.SunTextureId = moon
	end
end

return SkyController
