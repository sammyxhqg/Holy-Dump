--!strict
-- Aura in der Lobby: eine angelegte Aura (Spieler-Attribut, Shared.Cosmetics) glitzert um die
-- Figur. (Das Schild über dem Kopf – Name, Titel, Abzeichen – baut in allen Places der
-- NameplateController.)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local BadgeController = {}

local TEX_SPARKLE = "rbxassetid://99641343140020"

local auras: { [Player]: ParticleEmitter } = {}

local function clear(player: Player)
	local aura = auras[player]
	if aura then
		aura:Destroy()
		auras[player] = nil
	end
end

local function build(player: Player)
	clear(player)
	local character = player.Character
	if not character then
		return
	end
	local aura = Seasons.CosmeticById[tostring(player:GetAttribute(Config.Attributes.Aura) or "")]
	local root = character:FindFirstChild("HumanoidRootPart")
	if aura and aura.Kind == "Aura" and root and root:IsA("BasePart") then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "SF_Aura"
		emitter.Texture = TEX_SPARKLE
		emitter.Color =
			ColorSequence.new(aura.Color or Theme.Colors.Star, aura.Color2 or aura.Color or Theme.Colors.Star)
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new(0.1, 1)
		emitter.Lifetime = NumberRange.new(0.9, 1.6)
		emitter.Rate = 9
		emitter.Speed = NumberRange.new(0.6, 1.8)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.RotSpeed = NumberRange.new(-90, 90)
		emitter.Shape = Enum.ParticleEmitterShape.Sphere
		emitter.Parent = root
		-- (GraphicsController passt die Rate an die Grafikstufe an)
		CollectionService:AddTag(emitter, "SF_Particle")
		auras[player] = emitter
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal(Config.Attributes.Aura):Connect(function()
		build(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		build(player)
	end)
	build(player)
end

-- Fehlt eine Aura, die da sein müsste? (Streaming: eine weit entfernte Figur – Weltkarte,
-- Himmelsinsel – verschwindet samt Aura und kommt später ohne sie wieder.)
local function missing(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end
	local auraDef = Seasons.CosmeticById[tostring(player:GetAttribute(Config.Attributes.Aura) or "")]
	local wantsAura = auraDef ~= nil
		and auraDef.Kind == "Aura"
		and character:FindFirstChild("HumanoidRootPart") ~= nil
	local aura = auras[player]
	return wantsAura and not (aura and aura:IsDescendantOf(character))
end

function BadgeController.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(clear)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in Players:GetPlayers() do
				if missing(player) then
					build(player)
				end
			end
		end
	end)
end

return BadgeController
