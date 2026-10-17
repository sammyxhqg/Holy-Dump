-- Starfall – Figuren zusammenbauen (Studio, Edit-Mode, beide Places).
-- Nimmt die importierten Meshes aus ServerStorage.StarfallAssets (Pip, Lumi,
-- StarKid, Nox, Umbra, Grusella, Kuerbert) und baut daraus fertige Figuren in
-- ReplicatedStorage.Characters:
--   Root   unsichtbarer Anker (PrimaryPart), alle Teile sind verankert –
--          bewegt wird die Figur per PivotTo (Client, siehe Shared.Client.Actor)
--   Face   unsichtbare Platte vor dem Körper mit SurfaceGui > ImageLabel "Image";
--          der Ausdruck wechselt über das Bild (AssetIds.Images[FaceSet .. ausdruck])
-- Attribute am Model: FaceSet (Bild-Präfix), Expression (Start-Ausdruck).
--
-- Nutzung:  return require(<dieses Modul>:Clone())()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

type Spec = {
	FaceSet: string,
	Expression: string,
	FaceSize: number,
	FaceOffset: Vector3, -- relativ zum Pivot, Blick -Z
	Light: Color3?,
	LightRange: number?,
	Glow: Color3?, -- weiches Leuchten hinter dem Körper
	GlowSize: number?,
	Tint: Color3?, -- nur für unbemalte Meshes (Sternenkind)
	-- Körper leuchtet: Neon mit neutralem Grau lässt den gemalten Verlauf durch
	Neon: Color3?,
	LightOffset: Vector3?, -- Licht sitzt nicht am Pivot (Nox: Pivot = Boden)
	LightBrightness: number?,
	-- zusätzliche Lichter an einzelnen Teilen: Teil-Name -> { Farbe, Reichweite, Helligkeit }
	PartLights: { [string]: { any } }?,
	-- Bewegliche Gruppen (Config.ActorRigs): Gruppe -> Teile-Namen. "Face" ist
	-- die Gesichtsplatte. Die Teile bekommen das Attribut "RigPart".
	Rig: { [string]: { string } }?,
	-- benannte Attachments: Name -> { Teil, Lage im Modell relativ zum Pivot }. Sie
	-- sitzen im Teil und bewegen sich mit seiner Gruppe (Grusellas Beutelöffnung).
	Attachments: { [string]: { any } }?,
	-- zusätzliche Attribute am Model (z. B. CoreOffset für den Boss)
	Attributes: { [string]: any }?,
}

local SPECS: { [string]: Spec } = {
	-- Umbra: kein Gesicht, nur zwei Augen im Visier; die Laterne leuchtet selbst
	Umbra = {
		FaceSet = "face_umbra_",
		Expression = "idle",
		FaceSize = 2.7,
		FaceOffset = Vector3.new(0, 13.65, -2.2),
		Light = Color3.fromRGB(190, 160, 255),
		LightRange = 38,
		LightBrightness = 2.6,
		LightOffset = Vector3.new(0, 10, -6),
		PartLights = { UmbraLanternLight = { Color3.fromRGB(255, 214, 120), 22, 2.2 } },
		Rig = {
			Head = { "UmbraHelm", "UmbraVoid", "UmbraCrest", "UmbraPlume", "Face" },
			HandL = { "UmbraHandL" },
			HandR = { "UmbraHandR", "UmbraSword" },
			Lantern = { "UmbraLanternFrame", "UmbraLanternLight" },
		},
	},
	Pip = {
		FaceSet = "face_",
		Expression = "happy",
		FaceSize = 2.3,
		FaceOffset = Vector3.new(0, -0.1, -0.98),
		Rig = { HandL = { "PipHandL" }, HandR = { "PipHandR" } },
		Light = Color3.fromRGB(255, 214, 120),
		LightRange = 16,
		Glow = Color3.fromRGB(255, 205, 90),
		GlowSize = 7,
		Neon = Color3.fromRGB(150, 150, 140),
	},
	Lumi = {
		FaceSet = "face_lumi_",
		Expression = "happy",
		FaceSize = 2.6,
		FaceOffset = Vector3.new(0, -0.1, -1.08),
		Rig = { HandL = { "LumiHandL" }, HandR = { "LumiHandR" } },
		Light = Color3.fromRGB(255, 220, 240),
		LightRange = 18,
		Glow = Color3.fromRGB(255, 190, 225),
		GlowSize = 8,
	},
	StarKid = {
		FaceSet = "face_",
		Expression = "happy",
		FaceSize = 1.9,
		FaceOffset = Vector3.new(0, -0.1, -0.84),
		Tint = Color3.fromRGB(255, 255, 255),
	},
	Nox = {
		FaceSet = "face_nox_",
		Expression = "angry",
		-- das Gesicht leuchtet im dunklen Feld der Kapuze
		FaceSize = 2.75,
		FaceOffset = Vector3.new(0, 11.35, -2.6),
		Light = Color3.fromRGB(214, 150, 255),
		LightRange = 34,
		LightBrightness = 3,
		LightOffset = Vector3.new(0, 9.5, -5),
		Rig = {
			Head = { "NoxHood", "NoxVoid", "NoxRim", "NoxHorn", "Face" },
			HandL = { "NoxHandL" },
			HandR = { "NoxHandR" },
		},
	},
	-- Grusella (Laternental): kleine Hexe, Pivot = Boden, ca. 6,4 hoch bis zur Hutspitze.
	-- Ihr Besen gehört zur Figur (Gruppe Broom); das Attachment "Bag" sitzt in der
	-- Öffnung des Laternenbeutels – dorthin fliegen im Live-Moment die Lichter.
	Grusella = {
		FaceSet = "face_grusella_",
		Expression = "smug",
		FaceSize = 1.55,
		FaceOffset = Vector3.new(0, 3.9, -0.85),
		Light = Color3.fromRGB(255, 220, 190),
		LightRange = 12,
		LightBrightness = 1.2,
		LightOffset = Vector3.new(0, 4.2, -4),
		PartLights = {
			GrusellaBagGlow = { Color3.fromRGB(255, 196, 90), 10, 1.4 },
			GbLight = { Color3.fromRGB(255, 204, 110), 8, 1.1 },
		},
		Rig = {
			Head = { "GrusellaHead", "GrusellaHair", "GrusellaHat", "Face" },
			HandL = { "GrusellaHandL" },
			HandR = { "GrusellaHandR" },
			Bag = { "GrusellaBag", "GrusellaBagGlow" },
			Broom = { "GbWood", "GbStraw", "GbTrim", "GbBrass", "GbLight" },
		},
		Attachments = { Bag = { "GrusellaBag", Vector3.new(-0.97, 2.3, 0.06) } },
	},
	-- Kürbert (Boss H-5): Pivot = Boden Mitte, ca. 23 hoch. Das geschnitzte Gesicht ist
	-- Geometrie (KuerbertFace leuchtet), die Gesichtsplatte bleibt leer. CoreOffset = Mitte
	-- des leuchtenden Kerns (Schwachpunkt) relativ zum Pivot, Maßstab 1.
	Kuerbert = {
		FaceSet = "face_kuerbert_",
		Expression = "idle",
		FaceSize = 4,
		FaceOffset = Vector3.new(0, 17.4, -4.6),
		Light = Color3.fromRGB(255, 190, 100),
		-- (zurückhaltend: die Figur ist groß und orange – starkes Eigenlicht brennt sie aus)
		LightRange = 18,
		LightBrightness = 0.7,
		LightOffset = Vector3.new(0, 11, -7),
		PartLights = {
			KuerbertCore = { Color3.fromRGB(255, 210, 120), 12, 1.4 },
			KuerbertFace = { Color3.fromRGB(255, 170, 70), 10, 1.0 },
		},
		Rig = {
			Head = { "KuerbertHead", "KuerbertFace", "Face" },
			Lid = { "KuerbertLid" },
			Core = { "KuerbertCore" },
			ArmL = { "KuerbertArmL" },
			ArmR = { "KuerbertArmR" },
			LegL = { "KuerbertLegL" },
			LegR = { "KuerbertLegR" },
			-- Ranken um den Leib: eigene Gruppe, damit sie träge nachschwingen (Config.ActorRigs)
			Vines = { "KuerbertVines" },
		},
		Attributes = { CoreOffset = Vector3.new(0, 10.4, -3.55) },
	},
}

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
	local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds:Clone())
	local library = ServerStorage:WaitForChild("StarfallAssets")

	local folder = ReplicatedStorage:FindFirstChild("Characters")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Characters"
		folder.Parent = ReplicatedStorage
	end

	local built = {}
	for name, spec in SPECS do
		local template = findModel(library, name)
		if not template then
			warn("[Characters] Mesh fehlt in StarfallAssets:", name)
			continue
		end
		local old = folder:FindFirstChild(name)
		if old then
			old:Destroy()
		end

		local model = template:Clone()
		model.Name = name
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
				if spec.Tint and part:IsA("MeshPart") then
					part.Color = spec.Tint
				end
				if spec.Neon and part:IsA("MeshPart") then
					part.Material = Enum.Material.Neon
					part.Color = spec.Neon
				end
			end
		end

		local pivot = model:GetPivot()
		local root = Instance.new("Part")
		root.Name = "Root"
		root.Size = Vector3.one * 0.4
		root.CFrame = pivot
		root.Anchored = true
		root.CanCollide = false
		root.CanQuery = false
		root.CanTouch = false
		root.Transparency = 1
		root.Parent = model
		model.PrimaryPart = root

		local face = Instance.new("Part")
		face.Name = "Face"
		face.Size = Vector3.new(spec.FaceSize, spec.FaceSize, 0.05)
		face.CFrame = pivot * CFrame.new(spec.FaceOffset)
		face.Anchored = true
		face.CanCollide = false
		face.CanQuery = false
		face.CanTouch = false
		face.Transparency = 1
		face.CastShadow = false
		face.Parent = model
		local gui = Instance.new("SurfaceGui")
		gui.Name = "FaceGui"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(256, 256)
		gui.LightInfluence = 0
		gui.ResetOnSpawn = false
		gui.Parent = face
		local image = Instance.new("ImageLabel")
		image.Name = "Image"
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = AssetIds.Images[spec.FaceSet .. spec.Expression] or ""
		image.Parent = gui

		if spec.Light then
			local light = Instance.new("PointLight")
			light.Color = spec.Light
			light.Brightness = spec.LightBrightness or 1.6
			light.Range = spec.LightRange or 14
			if spec.LightOffset then
				-- eigener unsichtbarer Träger, damit das Licht die Figur von vorn trifft
				local holder = Instance.new("Part")
				holder.Name = "LightHolder"
				holder.Size = Vector3.one * 0.2
				holder.CFrame = pivot * CFrame.new(spec.LightOffset)
				holder.Anchored = true
				holder.CanCollide = false
				holder.CanQuery = false
				holder.CanTouch = false
				holder.Transparency = 1
				holder.Parent = model
				light.Parent = holder
			else
				light.Parent = root
			end
		end
		for partName, look in spec.PartLights or {} do
			local part = model:FindFirstChild(partName)
			if part then
				local glow = Instance.new("PointLight")
				glow.Color = look[1]
				glow.Range = look[2]
				glow.Brightness = look[3]
				glow.Parent = part
			end
		end
		for group, names in spec.Rig or {} do
			for _, partName in names do
				for _, child in model:GetChildren() do
					if child.Name == partName and child:IsA("BasePart") then
						child:SetAttribute("RigPart", group)
					end
				end
			end
		end
		if spec.Glow then
			local halo = Instance.new("BillboardGui")
			halo.Name = "Halo"
			halo.Size = UDim2.fromScale(spec.GlowSize or 6, spec.GlowSize or 6)
			halo.LightInfluence = 0
			halo.ResetOnSpawn = false
			halo.Adornee = root
			halo.Parent = root
			local glow = Instance.new("ImageLabel")
			glow.BackgroundTransparency = 1
			glow.Size = UDim2.fromScale(1, 1)
			glow.Image = AssetIds.Images.fx_glow or ""
			glow.ImageColor3 = spec.Glow
			glow.ImageTransparency = 0.45
			glow.Parent = halo
		end

		for attachmentName, where in spec.Attachments or {} do
			local part = model:FindFirstChild(where[1])
			if part and part:IsA("BasePart") then
				local attachment = Instance.new("Attachment")
				attachment.Name = attachmentName
				attachment.Parent = part
				attachment.WorldCFrame = pivot * CFrame.new(where[2])
			else
				warn("[Characters] Teil für Attachment fehlt:", name, where[1])
			end
		end
		for key, value in spec.Attributes or {} do
			model:SetAttribute(key, value)
		end

		model:SetAttribute("FaceSet", spec.FaceSet)
		model:SetAttribute("Expression", spec.Expression)
		model.Parent = folder
		table.insert(built, name)
	end
	table.sort(built)
	return "Figuren gebaut: " .. table.concat(built, ", ")
end
