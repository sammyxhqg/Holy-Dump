--!strict
-- Erkennt, ob der Spieler einem Lobby-Bereich nahe ist (Tag "SF_Area",
-- Attribut AreaId) und schreibt ihn als nearbyArea in den AppStore.
-- Optional markiert ein Kind-Part "PromptAnchor" den genauen Mittelpunkt.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LobbyAreas = require(Shared.Config.LobbyAreas)
local Store = require(Shared.Util.Store)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local CutsceneStore = require(ReplicatedStorage.Shared.Client.Stores.CutsceneStore)
local HollowGateController = require(script.Parent.HollowGateController)
local MapController = require(script.Parent.MapController)

local CHECK_INTERVAL = 0.2
-- Etwas Spielraum beim Verlassen, damit der Hinweis an der Grenze nicht flackert
local EXIT_MARGIN = 3

local ENTER_ACTION = "SF_EnterArea"

local AreaController = {}

-- Offenen Bereich in der Nähe betreten (Taste, Controller oder Karten-Button)
function AreaController.enter()
	local state = AppStore:get()
	local def = state.nearbyArea and LobbyAreas.ById[state.nearbyArea]
	if def and def.Status == "Open" and def.Opens and state.phase == "Lobby" and not state.travel then
		if def.Opens == "WorldMap" then
			-- kein Menü: Übergang auf die begehbare Weltkarte
			MapController.enter()
		elseif def.Opens == "HollowMap" then
			-- Kürbistor: durch das Tor auf die Karte des Laternentals
			HollowGateController.enter()
		else
			AppStore:set({ modal = def.Opens })
		end
	end
end

local function updateBinding(state: AppStore.AppState)
	local def = state.nearbyArea and LobbyAreas.ById[state.nearbyArea]
	local active = def ~= nil and def.Status == "Open" and state.modal == nil and state.phase == "Lobby"
	if active then
		ContextActionService:BindAction(ENTER_ACTION, function(_, inputState)
			-- während einer Cutscene blättert dieselbe Taste nur im Dialog weiter
			if CutsceneStore:get().active then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				AreaController.enter()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
	else
		ContextActionService:UnbindAction(ENTER_ACTION)
	end
end

-- gefundene PromptAnchor je Bereich (sonst fünfmal pro Sekunde eine Tiefensuche durch jedes
-- Bereichsmodell); fehlt er noch (Streaming), wird weiter gesucht
local anchors: { [Instance]: BasePart } = {}

local function anchorPosition(area: Instance): Vector3?
	local anchor: Instance? = anchors[area]
	if not anchor or not anchor:IsDescendantOf(area) then
		anchors[area] = nil
		anchor = area:FindFirstChild("PromptAnchor", true)
		if anchor and anchor:IsA("BasePart") then
			anchors[area] = anchor
		end
	end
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
	AppStore.Changed:Connect(updateBinding)
	CollectionService:GetInstanceRemovedSignal("SF_Area"):Connect(function(area)
		anchors[area] = nil
	end)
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
