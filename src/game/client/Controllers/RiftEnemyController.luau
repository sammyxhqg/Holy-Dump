--!strict
-- Riss-Gegner auf dem Client (der Server bewegt und entscheidet, RiftEnemyService):
--   Rissgeist       Berührung = gescheitert, außer im Sternbild-Schild. Geprüft wird lokal
--                   jeden Frame (zuverlässiger als Touched bei bewegten, verankerten Teilen).
--   Sternenfresser  schwillt an, je näher er dem Verschlingen der Sternpunkte ist
--                   (Attribut Hunger 0..1) – das Anschwellen ist die Vorwarnung.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Enemies = require(Shared.Config.Enemies)
local Net = require(Shared.Net)

local AudioController = require(Shared.Client.Controllers.AudioController)
local LevelController = require(script.Parent.LevelController)

local WISP_TAG = "SF_RiftWisp"
local EATER_TAG = "SF_StarEater"

local RiftEnemyController = {}

local player = Players.LocalPlayer
local lastHurt = 0
-- Größe der Sternenfresser, wie sie gebaut wurden
local baseScale: { [Model]: number } = {}
-- Rissgeister, die den Spieler schon bemerkt haben, und Sternenfresser, die gerade satt sind
local aware: { [Model]: boolean } = {}
local full: { [Model]: boolean } = {}
-- Gegner mit dem Tag: nur neu einsammeln, wenn sich daran etwas geändert hat (GetTagged legt
-- jedes Mal eine neue Liste an – nicht jeden Frame)
local wisps: { Instance } = {}
local eaters: { Instance } = {}
local tagsDirty = true

local function shielded(position: Vector3): boolean
	local folder = workspace:FindFirstChild("Constellations")
	if not folder then
		return false
	end
	for _, child in folder:GetChildren() do
		if child.Name == "StarShield" and child:IsA("BasePart") then
			if (position - child.Position).Magnitude <= child.Size.X / 2 then
				return true
			end
		end
	end
	return false
end

local function update()
	local state = LevelController.Store:get()
	local level = workspace:FindFirstChild("Level")
	if not level or state.result or state.fading or state.bubble then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if tagsDirty then
		tagsDirty = false
		wisps = CollectionService:GetTagged(WISP_TAG)
		eaters = CollectionService:GetTagged(EATER_TAG)
	end

	if root then
		for _, wisp in wisps do
			if wisp:IsA("Model") and wisp:IsDescendantOf(level) and wisp:GetAttribute("Gone") ~= true then
				local distance = (wisp:GetPivot().Position - root.Position).Magnitude
				-- er hat einen bemerkt: einmal heulen, bis man wieder weit weg ist
				if distance < Enemies.RiftWisp.Range * 0.8 and not aware[wisp] then
					aware[wisp] = true
					AudioController.playAt("WispHowl", wisp:GetPivot().Position, 1, 110)
				elseif distance > Enemies.RiftWisp.Range * 1.3 then
					aware[wisp] = nil
				end
				if
					distance <= Enemies.RiftWisp.HitRadius
					and os.clock() - lastHurt > 1
					and not shielded(root.Position)
				then
					lastHurt = os.clock()
					Net.event(Net.Events.Died):FireServer("Enemy")
				end
			end
		end
	end

	for _, eater in eaters do
		if eater:IsA("Model") and eater:IsDescendantOf(level) then
			local base = baseScale[eater]
			if not base then
				base = eater:GetScale()
				baseScale[eater] = base
			end
			local hunger = eater:GetAttribute("Hunger")
			local isFull = type(hunger) == "number" and hunger >= 1
			if isFull and not full[eater] then
				AudioController.playAt("EaterGulp", eater:GetPivot().Position, 1, 130)
			end
			full[eater] = if isFull then true else nil
			local wanted = base * (1 + 0.45 * (if type(hunger) == "number" then hunger else 0))
			local current = eater:GetScale()
			if math.abs(current - wanted) > 0.01 then
				eater:ScaleTo(current + (wanted - current) * 0.2)
			end
		end
	end
end

function RiftEnemyController.start()
	RunService.Heartbeat:Connect(update)
	local function markTags()
		tagsDirty = true
	end
	CollectionService:GetInstanceAddedSignal(WISP_TAG):Connect(markTags)
	CollectionService:GetInstanceAddedSignal(EATER_TAG):Connect(markTags)
	CollectionService:GetInstanceRemovedSignal(WISP_TAG):Connect(function(instance)
		tagsDirty = true
		aware[instance :: any] = nil
	end)
	CollectionService:GetInstanceRemovedSignal(EATER_TAG):Connect(function(instance)
		tagsDirty = true
		baseScale[instance :: any] = nil
		full[instance :: any] = nil
	end)
end

return RiftEnemyController
