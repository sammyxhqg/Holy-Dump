--!strict
-- Aussehen eines Sternwesens in der Welt aus Stufe und Variante: höhere Stufen leuchten,
-- Legendäre haben ihre eigene Aura, eine Supernova glüht und funkelt. Für alles, was ein
-- Sternwesen-Modell in die Welt stellt (Begleiter: FollowerController, Himmelsinsel:
-- IslandController). Die Augen ("CrEye") bleiben, wie sie sind.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Config = require(Shared.Config.Creatures)

local NOVA_TINT = Color3.fromRGB(255, 240, 190)

local CreatureLook = {}

function CreatureLook.sparkle(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_sparkle or AssetIds.Images.fx_star or ""
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(0.5, 2)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = rate
	emitter.Parent = parent
	-- (GraphicsController passt die Rate an die Grafikstufe an)
	CollectionService:AddTag(emitter, "SF_Particle")
	return emitter
end

-- Licht, Funkeln und Supernova-Glühen auf ein Sternwesen-Modell legen
function CreatureLook.dress(model: Model, kind: string, level: number, nova: boolean)
	local def = Config.ById[kind]
	if not def then
		return
	end
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if root then
		if level > 1 or nova or def.Aura then
			local light = Instance.new("PointLight")
			light.Color = def.Aura or Config.Rarities[def.Rarity].Color
			light.Brightness = 0.25 + (level - 1) * 0.18 + (if nova then 0.6 else 0)
			light.Range = 7 + level
			light.Parent = root
			-- rein dekorativ: auf "Niedrig" aus (in der Lobby trägt jeder Spieler bis zu vier)
			CollectionService:AddTag(light, "SF_DecorLight")
		end
		if def.Aura then
			CreatureLook.sparkle(root, def.Aura, 7)
		end
		if nova then
			CreatureLook.sparkle(root, Color3.fromRGB(255, 244, 200), 16)
		end
	end
	if nova then
		for _, part in model:GetDescendants() do
			if
				part:IsA("BasePart")
				and part.Transparency < 0.5
				and part.Name ~= "CrEye"
				and part.Name ~= "Root"
			then
				part.Material = Enum.Material.Neon
				part.Color = part.Color:Lerp(NOVA_TINT, 0.45)
			end
		end
	end
end

return CreatureLook
