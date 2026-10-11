--!strict
-- Gefangene Sterne: in jedem Level steht ein Schattenkäfig (Tag SF_StarCage, Attribut
-- Creature = Sternwesen-Id), flankiert von zwei Käfigsternen. Wer die beiden verbindet,
-- sprengt den Käfig (der ConstellationService meldet das hier) – und jeder Spieler des
-- Laufs, der diesen Stern noch nicht befreit hat, bekommt sein Sternwesen. Das gibt es
-- pro Spielstand genau einmal (CreatureService.freeCage); wer es schon hat, bekommt
-- etwas Sternenstaub.
-- Haben alle Anwesenden den Stern schon befreit, steht der Käfig von Anfang an offen.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LevelTags = require(Shared.Config.LevelTags)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)

local ConstellationService = require(script.Parent.ConstellationService)
local LevelService = require(script.Parent.LevelService)

local CONSOLATION = 15 -- Sternenstaub für alle, die den Stern schon haben

local CageService = {}

local cage: Model? = nil
local opened = false

local function levelId(): string?
	return LevelService.getLevelId()
end

-- Käfig verschwinden lassen (instant = ohne Auflösen, z. B. wenn er schon offen ist)
local function dissolve(model: Model, instant: boolean)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = false
			if instant then
				descendant.Transparency = 1
			else
				TweenService:Create(descendant, TweenInfo.new(0.5), { Transparency = 1 }):Play()
			end
		elseif descendant:IsA("Light") or descendant:IsA("ParticleEmitter") then
			descendant.Enabled = false
		end
	end
	model:SetAttribute("Opened", true)
end

local function onLevelLoaded(level: Model)
	cage = nil
	opened = false
	for _, instance in CollectionService:GetTagged(LevelTags.StarCage) do
		if instance:IsA("Model") and instance:IsDescendantOf(level) then
			cage = instance
			break
		end
	end
end

-- Zum Start eines Laufs: kennen alle den Stern schon, ist der Käfig leer
local function onRunStarted()
	local model = cage
	local id = levelId()
	if not model or not id or opened then
		return
	end
	local players = LevelService.players()
	if #players == 0 then
		return
	end
	for _, player in players do
		local data = DataService.get(player)
		if not data or not data.Cages[id] then
			return
		end
	end
	opened = true
	dissolve(model, true)
end

-- Die beiden Käfigsterne wurden verbunden
local function open(player: Player): boolean
	local model = cage
	local id = levelId()
	if not model or not id or opened then
		return false
	end
	local kind = model:GetAttribute("Creature")
	if type(kind) ~= "string" then
		return false
	end
	opened = true
	dissolve(model, false)
	for _, member in LevelService.players() do
		local result = CreatureService.freeCage(member, id, kind)
		if result == "Already" then
			LevelService.award(member, CONSOLATION)
		elseif result == "Full" then
			CreatureService.notify(member, "cage.full")
		end
	end
	print(`[Cage] {player.Name} hat den Stern in {id} befreit ({kind})`)
	return true
end

function CageService.start()
	ConstellationService.setCageHandler(open)
	LevelService.LevelLoaded:Connect(onLevelLoaded)
	LevelService.RunStarted:Connect(function()
		-- kurz warten: die Spielstände der Gruppe müssen da sein
		task.delay(1, onRunStarted)
	end)
end

return CageService
