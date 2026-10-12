--!strict
-- 3D-Vorschau eines beliebigen Modells in einem ViewportFrame (z. B. Insel-Deko aus
-- ReplicatedStorage.IslandDeco). Für Sternwesen gibt es CreatureView (mit Supernova und
-- Umriss); das hier ist die schlichte Fassung für Gegenstände.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local e = React.createElement

local FOV = 30

export type Props = {
	Folder: string, -- Ordner in ReplicatedStorage
	Name: string, -- Modell darin
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
}

local function ModelView(props: Props)
	local ref = React.useRef(nil :: ViewportFrame?)

	React.useEffect(function()
		local frame = ref.current
		local folder = ReplicatedStorage:FindFirstChild(props.Folder)
		local template = folder and folder:FindFirstChild(props.Name)
		if not frame or not template or not template:IsA("Model") then
			return
		end
		local model = template:Clone()
		for _, item in model:GetDescendants() do
			if item:IsA("Light") or item:IsA("ParticleEmitter") then
				item:Destroy()
			end
		end
		model:PivotTo(CFrame.new())
		model.Parent = frame

		local box, size = model:GetBoundingBox()
		local radius = math.max(size.X, size.Y, size.Z) * 0.62
		local distance = radius / math.tan(math.rad(FOV / 2))
		local camera = Instance.new("Camera")
		camera.FieldOfView = FOV
		local eye = box.Position + Vector3.new(0.55, 0.45, 1).Unit * distance
		camera.CFrame = CFrame.lookAt(eye, box.Position)
		camera.Parent = frame
		frame.CurrentCamera = camera
		return function()
			model:Destroy()
			camera:Destroy()
		end
	end, { props.Folder, props.Name })

	return e("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
		Ambient = Color3.fromRGB(200, 196, 224),
		LightColor = Color3.fromRGB(255, 250, 236),
		LightDirection = Vector3.new(-0.6, -1, -0.9),
		ref = ref,
	})
end

return ModelView
