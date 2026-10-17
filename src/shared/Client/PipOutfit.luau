--!strict
-- Pips Aufmachung (Kosmetik der Art "PipOutfit"): ein Schal, eine Krone, ein Umhang, eine
-- Schleife oder ein Heiligenschein – aus wenigen Teilen gebaut und an Pips Modell gehängt.
-- Dazu leuchtet Pip in der Farbe der Aufmachung.
--
-- Gebraucht an zwei Stellen: am Begleiter in der Welt (CosmeticController) und in der
-- Vorschau im Shop und Sternenpass (Components.RewardView) – darum steht der Bau hier.
--
-- Die Teile sind verankert und liegen im Modell: Actor bewegt Pip mit PivotTo, dabei wandern
-- sie mit; ScaleTo skaliert sie mit; Actor.setVisible blendet sie mit aus. Die Maße kommen
-- aus Pips eigenem Umriss (ohne die schwebenden Hände), nicht aus festen Zahlen – so passt
-- es auch, wenn das Modell einmal neu gebaut wird. Feinschliff: die Zahlen in STYLES.

local FOLDER = "SF_PipOutfit"
local BASE_GLOW = "SF_BaseGlow"

export type Look = {
	Style: string?,
	Color: Color3?,
	Color2: Color3?,
}

type Body = {
	pivot: CFrame,
	center: Vector3, -- Mitte des Körpers im Koordinatensystem des Modells
	half: Vector3, -- halbe Ausdehnung
	radius: number, -- halbe Breite (größere von X und Z)
	fade: number, -- LocalTransparencyModifier des Körpers (Pip kann gerade unsichtbar sein)
}

local PipOutfit = {}

-- Umriss des Körpers im Koordinatensystem des Modells (Hände und Unsichtbares zählen nicht)
local function measure(model: Model): Body
	local pivot = model:GetPivot()
	local low = Vector3.new(math.huge, math.huge, math.huge)
	local high = -low
	local fade = 0
	local found = false
	for _, item in model:GetDescendants() do
		if
			item:IsA("BasePart")
			and item.Transparency < 0.95
			and item:GetAttribute("RigPart") == nil
			and item:FindFirstAncestor(FOLDER) == nil
		then
			local frame = pivot:ToObjectSpace(item.CFrame)
			local size = item.Size * 0.5
			local right, up, look = frame.RightVector, frame.UpVector, frame.LookVector
			local extent = Vector3.new(
				math.abs(right.X) * size.X + math.abs(up.X) * size.Y + math.abs(look.X) * size.Z,
				math.abs(right.Y) * size.X + math.abs(up.Y) * size.Y + math.abs(look.Y) * size.Z,
				math.abs(right.Z) * size.X + math.abs(up.Z) * size.Y + math.abs(look.Z) * size.Z
			)
			low = low:Min(frame.Position - extent)
			high = high:Max(frame.Position + extent)
			fade = math.max(fade, item.LocalTransparencyModifier)
			found = true
		end
	end
	if not found then
		low, high = Vector3.new(-1, -1, -1), Vector3.new(1, 1, 1)
	end
	local half = (high - low) * 0.5
	return {
		pivot = pivot,
		center = (high + low) * 0.5,
		half = half,
		radius = math.max(half.X, half.Z),
		fade = fade,
	}
end

local function part(
	folder: Instance,
	body: Body,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local piece = Instance.new("Part")
	piece.Name = name
	piece.Size = size
	piece.Color = color
	piece.Material = material
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.CastShadow = false
	piece.Massless = true
	piece.TopSurface = Enum.SurfaceType.Smooth
	piece.BottomSurface = Enum.SurfaceType.Smooth
	piece.LocalTransparencyModifier = body.fade
	piece.CFrame = body.pivot * offset
	piece.Parent = folder
	return piece
end

-- Ring aus kurzen Stücken um die Hochachse (Schal, Kronenreif, Heiligenschein)
local function ring(
	folder: Instance,
	body: Body,
	name: string,
	height: number, -- y im Modell
	radius: number,
	thickness: Vector3, -- (radial, hoch)
	segments: number,
	color: Color3,
	accent: Color3?,
	material: Enum.Material
)
	local length = 2 * radius * math.tan(math.pi / segments) * 1.08
	for index = 1, segments do
		local angle = (index - 1) / segments * math.pi * 2
		local offset = CFrame.new(body.center.X, height, body.center.Z)
			* CFrame.Angles(0, angle, 0)
			* CFrame.new(0, 0, -radius)
		part(
			folder,
			body,
			name,
			Vector3.new(length, thickness.Y, thickness.X),
			offset,
			-- jedes dritte Stück im Akzent: wirkt wie ein Muster im Stoff
			if accent and index % 3 == 0 then accent else color,
			material
		)
	end
end

local STYLES: { [string]: (folder: Instance, body: Body, color: Color3, accent: Color3) -> () } = {}

-- Schal: Ring um die Mitte, zwei Enden hängen vorn seitlich herunter
function STYLES.Scarf(folder, body, color, accent)
	local y = body.center.Y - body.half.Y * 0.28
	local radius = body.radius * 0.6
	local band = body.half.Y * 0.2
	ring(
		folder,
		body,
		"Scarf",
		y,
		radius,
		Vector3.new(band * 0.6, band),
		10,
		color,
		accent,
		Enum.Material.Fabric
	)
	for side = 1, 2 do
		local length = body.half.Y * (if side == 1 then 0.62 else 0.44)
		local tail = CFrame.new(
			body.center.X + radius * 0.55,
			y - length * 0.5,
			body.center.Z - radius * 0.86
		) * CFrame.Angles(math.rad(8), 0, math.rad(if side == 1 then 10 else -16))
		part(
			folder,
			body,
			"ScarfEnd",
			Vector3.new(band * 0.95, length, band * 0.45),
			tail,
			color,
			Enum.Material.Fabric
		)
		-- Fransen im Akzent
		part(
			folder,
			body,
			"ScarfFringe",
			Vector3.new(band * 0.95, band * 0.3, band * 0.5),
			tail * CFrame.new(0, -length * 0.5, 0),
			accent,
			Enum.Material.Fabric
		)
	end
end

-- Krone: Reif mit fünf Zacken, vorn ein Edelstein
function STYLES.Crown(folder, body, color, accent)
	local y = body.center.Y + body.half.Y * 0.92
	local radius = body.radius * 0.34
	local height = body.half.Y * 0.16
	ring(
		folder,
		body,
		"Crown",
		y,
		radius,
		Vector3.new(height * 0.45, height),
		10,
		color,
		nil,
		Enum.Material.Metal
	)
	for index = 1, 5 do
		local angle = (index - 1) / 5 * math.pi * 2
		local spike = CFrame.new(body.center.X, y + height * 0.95, body.center.Z)
			* CFrame.Angles(0, angle, 0)
			* CFrame.new(0, 0, -radius)
			* CFrame.Angles(0, 0, math.rad(45))
		part(
			folder,
			body,
			"CrownSpike",
			Vector3.new(height * 0.95, height * 0.95, height * 0.4),
			spike,
			color,
			Enum.Material.Metal
		)
	end
	part(
		folder,
		body,
		"CrownGem",
		Vector3.new(height * 0.6, height * 0.6, height * 0.5),
		CFrame.new(body.center.X, y, body.center.Z - radius - height * 0.2)
			* CFrame.Angles(0, 0, math.rad(45)),
		accent,
		Enum.Material.Neon
	)
end

-- Umhang: drei Bahnen, die hinten fächerförmig herabfallen, oben ein Kragen
function STYLES.Cape(folder, body, color, accent)
	local top = body.center.Y + body.half.Y * 0.3
	local length = body.half.Y * 1.25
	local width = body.radius * 0.52
	local back = body.center.Z + body.half.Z * 0.72
	for index = -1, 1 do
		local panel = CFrame.new(body.center.X + index * width * 0.85, top, back)
			* CFrame.Angles(math.rad(-16), 0, math.rad(index * 9))
			* CFrame.new(0, -length * 0.5, 0)
		part(
			folder,
			body,
			"Cape",
			Vector3.new(width, length, body.half.Y * 0.07),
			panel,
			if index == 0 then color else color:Lerp(Color3.new(0, 0, 0), 0.12),
			Enum.Material.Fabric
		)
		-- Saum im Akzent
		part(
			folder,
			body,
			"CapeHem",
			Vector3.new(width, body.half.Y * 0.1, body.half.Y * 0.09),
			panel * CFrame.new(0, -length * 0.5, 0),
			accent,
			Enum.Material.Fabric
		)
	end
	part(
		folder,
		body,
		"CapeCollar",
		Vector3.new(width * 2.4, body.half.Y * 0.16, body.half.Y * 0.14),
		CFrame.new(body.center.X, top, back - body.half.Y * 0.03),
		accent,
		Enum.Material.Fabric
	)
end

-- Schleife: zwei Flügel und ein Knoten, schräg oben
function STYLES.Bow(folder, body, color, accent)
	local size = body.half.Y * 0.36
	local base = CFrame.new(
		body.center.X + body.radius * 0.38,
		body.center.Y + body.half.Y * 0.86,
		body.center.Z - body.half.Z * 0.1
	) * CFrame.Angles(0, 0, math.rad(-18))
	for side = -1, 1, 2 do
		part(
			folder,
			body,
			"BowWing",
			Vector3.new(size, size * 0.72, size * 0.4),
			base * CFrame.new(side * size * 0.56, 0, 0) * CFrame.Angles(0, 0, math.rad(side * 14)),
			color,
			Enum.Material.Fabric
		)
		part(
			folder,
			body,
			"BowTip",
			Vector3.new(size * 0.22, size * 0.9, size * 0.42),
			base * CFrame.new(side * size * 1.02, 0, 0) * CFrame.Angles(0, 0, math.rad(side * 14)),
			accent,
			Enum.Material.Fabric
		)
	end
	part(
		folder,
		body,
		"BowKnot",
		Vector3.new(size * 0.36, size * 0.5, size * 0.5),
		base,
		accent,
		Enum.Material.Fabric
	)
end

-- Heiligenschein: leuchtender Ring über dem Kopf
function STYLES.Halo(folder, body, color, accent)
	local y = body.center.Y + body.half.Y * 1.28
	local thickness = body.half.Y * 0.07
	ring(
		folder,
		body,
		"Halo",
		y,
		body.radius * 0.5,
		Vector3.new(thickness, thickness),
		14,
		color,
		accent,
		Enum.Material.Neon
	)
end

-- Hexenhut (Kürbisnacht): breite Krempe, darauf ein krummer Kegel aus vier kleiner werdenden,
-- gegeneinander verdrehten Stufen; Band und Schnalle im Akzent
function STYLES.WitchHat(folder, body, color, accent)
	local y = body.center.Y + body.half.Y * 0.9
	local radius = body.radius * 0.36
	local unit = body.half.Y * 0.16
	ring(
		folder,
		body,
		"HatBrim",
		y,
		radius * 1.35,
		Vector3.new(radius * 0.9, unit * 0.28),
		12,
		color,
		nil,
		Enum.Material.Fabric
	)
	local shade = color:Lerp(Color3.new(0, 0, 0), 0.14)
	local height = y
	for step = 1, 4 do
		local width = radius * 2 * (1.08 - step * 0.22)
		local tall = unit * (if step == 4 then 1.35 else 1.05)
		-- jede Stufe lehnt sich etwas weiter zur Seite: die Spitze hängt schief
		local lean = (step - 1) * radius * 0.13
		part(
			folder,
			body,
			"HatCone",
			Vector3.new(width, tall, width),
			CFrame.new(body.center.X + lean, height + tall * 0.5, body.center.Z + lean * 0.4)
				* CFrame.Angles(0, math.rad(step * 45), math.rad(-(step - 1) * 8)),
			if step % 2 == 0 then shade else color,
			Enum.Material.Fabric
		)
		height += tall * 0.9
	end
	ring(
		folder,
		body,
		"HatBand",
		y + unit * 0.4,
		radius * 0.92,
		Vector3.new(unit * 0.22, unit * 0.5),
		10,
		accent,
		nil,
		Enum.Material.Fabric
	)
	part(
		folder,
		body,
		"HatBuckle",
		Vector3.new(unit * 0.75, unit * 0.65, unit * 0.3),
		CFrame.new(body.center.X, y + unit * 0.4, body.center.Z - radius * 0.92 - unit * 0.14),
		accent:Lerp(Color3.new(1, 1, 1), 0.35),
		Enum.Material.Metal
	)
end

-- Aufmachung ablegen (und Pips Leuchten zurücksetzen)
function PipOutfit.clear(model: Model)
	local old = model:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local root = model.PrimaryPart
	local light = root and root:FindFirstChildOfClass("PointLight")
	local base = light and light:GetAttribute(BASE_GLOW)
	if light and typeof(base) == "Color3" then
		light.Color = base
	end
end

-- Aufmachung anlegen (look = nil legt nur ab). Mehrfach aufrufbar.
function PipOutfit.dress(model: Model, look: Look?)
	PipOutfit.clear(model)
	local build = look and look.Style and STYLES[look.Style]
	if not look or not build then
		return
	end
	local color = look.Color or Color3.fromRGB(255, 214, 110)
	local accent = look.Color2 or color:Lerp(Color3.new(1, 1, 1), 0.5)
	local body = measure(model)
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	build(folder, body, color, accent)
	folder.Parent = model

	local root = model.PrimaryPart
	local light = root and root:FindFirstChildOfClass("PointLight")
	if light then
		if light:GetAttribute(BASE_GLOW) == nil then
			light:SetAttribute(BASE_GLOW, light.Color)
		end
		-- nur ein Hauch der Farbe: Pips Laterne soll in dunklen Leveln hell bleiben
		light.Color = color:Lerp(Color3.new(1, 1, 1), 0.45)
	end
end

return PipOutfit
