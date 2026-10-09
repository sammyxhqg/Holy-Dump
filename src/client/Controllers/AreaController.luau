--!strict
-- Erkennt, ob der Spieler einem Lobby-Bereich nahe ist (Tag "SF_Area",
-- Attribut AreaId) und schreibt ihn als nearbyArea in den AppStore.
-- Optional markiert ein Kind-Part "PromptAnchor" den genauen Mittelpunkt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyAreas = require(Shared.Config.LobbyAreas)
local Store = require(Shared.Util.Store)

local AppStore = require(script.Parent.Parent.Stores.AppStore)

local CHECK_INTERVAL = 0.2
-- Etwas Spielraum beim Verlassen, damit der Hinweis an der Grenze nicht flackert
local EXIT_MARGIN = 3

local AreaController = {}

local function anchorPosition(area: Instance): Vector3?
	local anchor = area:FindFirstChild("PromptAnchor", true)
	if anchor and anchor:IsA("BasePart") then
		return anchor.Position
	end
	if area:IsA("PVInstance") then
		return area:GetPivot().Position
	end
	return nil
end

local function findNearest(position: Vector3, current: string?): string?
	local bestId, bestDistance = nil, math.huge
	for _, area in CollectionService:GetTagged("SF_Area") do
		local id = area:GetAttribute("AreaId")
		local def = type(id) == "string" and LobbyAreas.ById[id]
		local anchor = def and anchorPosition(area)
		if def and anchor then
			local radius = def.PromptRadius + (if id == current then EXIT_MARGIN else 0)
			local distance = (anchor - position).Magnitude
			if distance <= radius and distance < bestDistance then
				bestId, bestDistance = def.Id, distance
			end
		end
	end
	return bestId
end

function AreaController.start()
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			local state = AppStore:get()
			local character = Players.LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local nearest = if state.phase == "Lobby" and root
				then findNearest(root.Position, state.nearbyArea)
				else nil
			if nearest ~= state.nearbyArea then
				AppStore:set({ nearbyArea = if nearest then nearest else Store.None })
			end
		end
	end)
end

return AreaController
