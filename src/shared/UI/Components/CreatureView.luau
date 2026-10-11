--!strict
-- 3D-Vorschau eines Sternwesens in einem ViewportFrame. Das Modell kommt aus
-- ReplicatedStorage.Creatures (wie die Begleiter in der Welt).
--   Spin       – dreht sich langsam (nur für die große Vorschau gedacht)
--   Silhouette – nur der Umriss (noch nicht entdeckt, Sternenkatalog)
--   Nova       – Supernova-Färbung wie beim Begleiter

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)

local e = React.createElement

local FOV = 28
local NOVA_TINT = Color3.fromRGB(255, 240, 190)
local SHADE = Color3.fromRGB(58, 52, 128) -- Farbe eines Umrisses

export type Props = {
	Kind: string,
	Nova: boolean?,
	Spin: boolean?,
	Silhouette: boolean?,
	Model: string?, -- anderes Modell aus ReplicatedStorage.Creatures (z. B. "StarCapsule")
	Recolor: { [string]: Color3 }?, -- Teilname -> Farbe (z. B. die Kappe einer Kapsel)
	Size: UDim2?,
	Position: any?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
	Transparency: any?,
}

local function CreatureView(props: Props)
	local ref = React.useRef(nil :: ViewportFrame?)

	React.useEffect(
		function()
			local frame = ref.current
			local library = ReplicatedStorage:FindFirstChild("Creatures")
			local template = library and library:FindFirstChild(props.Model or props.Kind)
			if not frame or not template or not template:IsA("Model") then
				return
			end
			local model = template:Clone()
			for _, item in model:GetDescendants() do
				if item:IsA("Light") or item:IsA("ParticleEmitter") then
					item:Destroy()
				elseif item:IsA("SurfaceAppearance") or item:IsA("Decal") then
					if props.Silhouette then
						item:Destroy()
					end
				elseif item:IsA("BasePart") and props.Silhouette then
					-- Umriss: alles in einer Farbe, ohne Textur (das Licht ist dann rein flächig)
					item.Color = SHADE
					item.Material = Enum.Material.SmoothPlastic
					if item:IsA("MeshPart") then
						item.TextureID = ""
					end
				elseif item:IsA("BasePart") and props.Recolor and props.Recolor[item.Name] then
					item.Color = props.Recolor[item.Name]
				elseif
					props.Nova
					and item:IsA("BasePart")
					and item.Transparency < 0.5
					and item.Name ~= "CrEye"
					and item.Name ~= "Root"
				then
					item.Color = item.Color:Lerp(NOVA_TINT, 0.45)
				end
			end
			model:PivotTo(CFrame.new())
			model.Parent = frame

			local box, size = model:GetBoundingBox()
			local radius = math.max(size.X, size.Y, size.Z) * 0.62
			local distance = radius / math.tan(math.rad(FOV / 2))
			local camera = Instance.new("Camera")
			camera.FieldOfView = FOV
			-- leicht von schräg oben auf die Vorderseite (die Modelle schauen nach -Z)
			local eye = box.Position + Vector3.new(0.38, 0.22, -1).Unit * distance
			camera.CFrame = CFrame.lookAt(eye, box.Position)
			camera.Parent = frame
			frame.CurrentCamera = camera

			local connection: RBXScriptConnection? = nil
			if props.Spin then
				local center = box.Position
				connection = RunService.RenderStepped:Connect(function(dt)
					local pivot = model:GetPivot()
					model:PivotTo(
						CFrame.new(center) * CFrame.Angles(0, dt * 0.8, 0) * CFrame.new(-center) * pivot
					)
				end)
			end
			return function()
				if connection then
					connection:Disconnect()
				end
				model:Destroy()
				camera:Destroy()
			end
		end,
		{
			props.Kind,
			props.Model,
			props.Nova == true,
			props.Spin == true,
			props.Recolor,
			props.Silhouette == true,
		} :: { any }
	)

	return e("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
		Ambient = if props.Silhouette then Color3.new(1, 1, 1) else Color3.fromRGB(190, 186, 214),
		LightColor = if props.Silhouette then Color3.new(0, 0, 0) else Color3.fromRGB(255, 250, 236),
		LightDirection = Vector3.new(-0.6, -1, 0.9),
		ImageTransparency = props.Transparency,
		ref = ref,
	})
end

return CreatureView
