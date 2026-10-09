--!strict
-- Setzt den eigenen Starfall-Nachthimmel aus den hochgeladenen Texturen.
-- Der Mond ist direkt in die Skybox gemalt (tools/gen_sky.py), genau in der
-- Lichtrichtung von Lighting – die Roblox-Sonne/-Mond-Scheiben sind aus
-- (CelestialBodiesShown = false), das Licht bleibt. Ohne Upload: Standard-Himmel.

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
end

return SkyController
