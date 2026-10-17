--!strict
-- Was die ausgerüsteten Sternwesen im Level auf dem Client bewirken. Die Boni selbst
-- rechnet der Server (CreatureService.bonuses) – hier steht nur, was man sieht und spürt:
--   Magnet   Sternenstaub in Reichweite wird eingesammelt (der Server prüft die Entfernung
--            mit demselben Bonus)
--   Lantern  Pips Licht reicht in dunklen Leveln weiter
--   Laune    die Begleiter freuen sich über Funde und erschrecken vor Schattenwesen

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local CreatureController = require(Shared.Client.Controllers.CreatureController)
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local FollowerController = require(Shared.Client.Controllers.FollowerController)
local LevelTags = require(Shared.Config.LevelTags)

local LevelController = require(script.Parent.LevelController)

local SCAN_INTERVAL = 0.12
local SCARE_RANGE = 16 -- Studs: so nah an einem Schattenwesen ducken sich die Begleiter
local JOY_PAUSE = 2.5 -- Sekunden zwischen zwei Freudensprüngen über Sternenstaub

local CreatureAbilityController = {}

local player = Players.LocalPlayer
local bonuses: { [string]: number } = {}
local lastJoy = 0

local lastState: CreatureController.CreatureState? = nil

local function refresh(state: CreatureController.CreatureState)
	lastState = state
	-- Arena: alle haben dieselben Fähigkeiten, Sternwesen sind dort nur Begleiter
	bonuses = if workspace:GetAttribute("SF_NoBonuses") == true
		then {}
		else CreatureCore.bonuses({
			Creatures = state.creatures,
			Equipped = state.equipped,
			InventorySlots = state.slots,
			MaxEquipped = state.maxEquipped,
			Catalog = state.catalog,
		} :: any)
	CompanionController.setLanternBoost(bonuses.Lantern or 0)
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function scan()
	if AppStore:get().phase ~= "Playing" then
		return
	end
	local position = rootPosition()
	local level = workspace:FindFirstChild("Level")
	if not position or not level then
		return
	end

	local magnet = bonuses.Magnet or 0
	if magnet > 0 then
		for _, part in CollectionService:GetTagged(LevelTags.Stardust) do
			-- (erst die billige Entfernung: die meisten Teile scheiden dort schon aus)
			if
				part:IsA("BasePart")
				and (part.Position - position).Magnitude <= magnet
				and not part:GetAttribute("Collected")
				and part:IsDescendantOf(level)
			then
				LevelController.touch(part)
			end
		end
	end

	-- Schattenwesen in der Nähe: die Begleiter verstecken sich hinter der Figur
	for _, tag in { LevelTags.Enemy, LevelTags.ShadowSpitter } do
		for _, enemy in CollectionService:GetTagged(tag) do
			if enemy:IsA("PVInstance") and enemy:IsDescendantOf(level) then
				if (enemy:GetPivot().Position - position).Magnitude <= SCARE_RANGE then
					FollowerController.react("Scared", 0.5)
					return
				end
			end
		end
	end
end

function CreatureAbilityController.start()
	refresh(CreatureController.Store:get())
	CreatureController.Store.Changed:Connect(refresh)
	-- Arena und Zeitjagd schalten die Boni erst mit dem Level ab
	workspace:GetAttributeChangedSignal("SF_NoBonuses"):Connect(function()
		if lastState then
			refresh(lastState)
		end
	end)

	LevelController.Collected:Connect(function(kind: string, by: number?)
		if by ~= nil and by ~= player.UserId then
			return
		end
		local now = os.clock()
		if kind ~= "Stardust" then
			FollowerController.react("Happy", 1.2)
			lastJoy = now
		elseif now - lastJoy > JOY_PAUSE then
			FollowerController.react("Happy", 0.7)
			lastJoy = now
		end
	end)
	CreatureController.Gained:Connect(function()
		FollowerController.react("Happy", 2)
	end)

	task.spawn(function()
		while true do
			task.wait(SCAN_INTERVAL)
			scan()
		end
	end)
end

return CreatureAbilityController
