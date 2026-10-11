-- Starfall – Sammlung in der Sternwarte aufbauen (Studio, Edit-Mode, Lobby-Place).
-- Stellt Kapsel-Maschine und Sternschmiede an die Marktgasse und richtet den Trading-Platz
-- ein (Tauschtisch, Bude, Schild). Vorlagen: ServerStorage.StarfallAssets, Ordner
-- "Collection" (assets/blender/build_collection.py). Idempotent: ersetzt
-- workspace.Lobby.Collection.
--
-- Kapsel-Maschine und Sternschmiede sind Bereiche (Tag SF_Area, Config.LobbyAreas):
-- wer davor steht, öffnet mit der Aktions-Taste ihr Menü. Der Trading-Platz hat seinen
-- Bereich schon (01_build_base.luau).
--
-- Nutzung:  return require(<dieses Modul>:Clone())()

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local TEX_SPARKLE = "rbxassetid://99641343140020"

local function polar(angleDeg: number, distance: number): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * distance, 0, math.cos(a) * distance)
end

-- Trading-Platz (Maße wie in 01_build_base.luau): Mitte des Platzes, Blick zur Inselmitte
local TRADE = CFrame.lookAt(polar(140, 84), Vector3.zero)
local function onPlaza(x: number, z: number): Vector3
	return (TRADE * CFrame.new(x, 0, z)).Position
end

-- Standorte (Boden = Y 0). Face = wohin die Vorderseite zeigt.
local PLACES = {
	-- Marktgasse zwischen Ankunftsplatz und Ringweg: links die Kapsel-Maschine, rechts die Schmiede
	{
		Asset = "CapsuleMachine",
		Position = Vector3.new(-26, 0, 69.5),
		Face = Vector3.new(0, 0, 76),
		Scale = 1.15,
		Area = "Capsules",
		Light = { Part = "CoGlow", Color = Color3.fromRGB(120, 220, 255), Range = 16, Brightness = 0.9 },
		Sparkle = Color3.fromRGB(190, 240, 255),
	},
	{
		Asset = "StarForge",
		Position = Vector3.new(26, 0, 69.5),
		Face = Vector3.new(0, 0, 76),
		Scale = 1.15,
		Area = "Forge",
		Light = { Part = "CoEmber", Color = Color3.fromRGB(255, 150, 70), Range = 16, Brightness = 1.0 },
		Sparkle = Color3.fromRGB(255, 190, 110),
	},
	-- Trading-Platz: Tauschtisch in der Mitte, Bude hinten, Schild am Eingang
	{
		Asset = "TradeTable",
		Position = onPlaza(0, 2),
		Face = Vector3.zero,
		Light = { Part = "CoGlow", Color = Color3.fromRGB(120, 255, 200), Range = 12, Brightness = 0.7 },
	},
	{
		Asset = "TradeStall",
		Position = onPlaza(8.5, 13.5),
		Face = onPlaza(0, 0),
		Scale = 1.2,
		Light = { Part = "CoGlow", Color = Color3.fromRGB(255, 220, 150), Range = 10, Brightness = 0.6 },
	},
	{
		Asset = "TradeSign",
		Position = onPlaza(-10.5, -17),
		Face = Vector3.zero,
		Scale = 1.2,
		Light = { Part = "CoGlow", Color = Color3.fromRGB(120, 255, 200), Range = 8, Brightness = 0.5 },
	},
}

local function invisible(
	name: string,
	size: Vector3,
	cframe: CFrame,
	parent: Instance,
	collide: boolean
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = collide
	part.CanQuery = collide
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- Vorlage (Model) mit diesem Namen suchen. Mesh-Teile heißen wie ihr Token und damit manchmal
-- genauso wie ein Asset (z. B. "Pebble", "Crystal") – darum zählen hier nur Modelle.
local function findModel(root: Instance, name: string): Model?
	for _, item in root:GetDescendants() do
		if item.Name == name and item:IsA("Model") then
			return item
		end
	end
	return nil
end

return function(): string
	local library = ServerStorage:WaitForChild("StarfallAssets")
	local lobby = workspace:WaitForChild("Lobby")
	local old = lobby:FindFirstChild("Collection")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Collection"

	local report = {}
	for _, place in PLACES do
		local template = findModel(library, place.Asset)
		if not template then
			table.insert(report, place.Asset .. " FEHLT")
			continue
		end
		local model = template:Clone()
		if place.Scale then
			model:ScaleTo(place.Scale)
		end
		local facing =
			CFrame.lookAt(place.Position, Vector3.new(place.Face.X, place.Position.Y, place.Face.Z))
		model:PivotTo(facing)
		-- die Meshes selbst kollidieren nicht: ein einfacher Kasten hält den Spieler ab
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				-- Glaskugel der Kapsel-Maschine: echtes Glas statt Leuchten, sonst überstrahlt
				-- sie die Kapseln darin
				if part.Name == "CoGlass" then
					part.Material = Enum.Material.Glass
					part.Transparency = 0.62
					part.CastShadow = false
				end
			end
		end
		local box, size = model:GetBoundingBox()
		invisible("Collider", Vector3.new(size.X * 0.82, size.Y, size.Z * 0.82), box, model, true)

		local light = place.Light
		local glow = light and model:FindFirstChild(light.Part, true)
		if light and glow and glow:IsA("BasePart") then
			local point = Instance.new("PointLight")
			point.Color = light.Color
			point.Range = light.Range
			point.Brightness = light.Brightness
			point.Shadows = false
			point.Parent = glow
			CollectionService:AddTag(point, "SF_DecorLight")
			if place.Sparkle then
				local emitter = Instance.new("ParticleEmitter")
				emitter.Texture = TEX_SPARKLE
				emitter.Color = ColorSequence.new(place.Sparkle)
				emitter.LightEmission = 1
				emitter.LightInfluence = 0
				emitter.Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.3, 0.7),
					NumberSequenceKeypoint.new(1, 0),
				})
				emitter.Transparency = NumberSequence.new(0.1, 1)
				emitter.Lifetime = NumberRange.new(1.2, 2.2)
				emitter.Speed = NumberRange.new(1, 2.5)
				emitter.Acceleration = Vector3.new(0, 1.5, 0)
				emitter.SpreadAngle = Vector2.new(50, 50)
				emitter.Rate = 5
				emitter.Parent = glow
				CollectionService:AddTag(emitter, "SF_Particle")
			end
		end

		if place.Area then
			-- Bereich: Hinweis vor der Vorderseite, Schild über dem Gerät
			model:SetAttribute("AreaId", place.Area)
			invisible(
				"PromptAnchor",
				Vector3.new(2, 2, 2),
				facing * CFrame.new(0, 3, -(size.Z / 2 + 3)),
				model,
				false
			)
			invisible("LabelAnchor", Vector3.one, facing * CFrame.new(0, size.Y + 4, 0), model, false)
			CollectionService:AddTag(model, "SF_Area")
		end
		model.Parent = root
		table.insert(report, place.Asset)
	end

	root.Parent = lobby
	return "Sammlung aufgebaut: " .. table.concat(report, ", ")
end
