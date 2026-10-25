--!strict
-- Kleine, endlos laufende Vorschau-Bilder der vier Arena-Modi für die Menükarten – reine
-- Oberfläche (Frames und Bilder), angetrieben von einer Uhr-Bindung:
--   ConstellationWar  Sterne werden nacheinander verbunden, das geschlossene Sternbild
--                     leuchtet in Teamfarbe auf
--   CometChase        ein Komet kreist um die Sonne, sammelt Sternenstaub (der Schweif wird
--                     länger) und gibt ihn im Schwarzen Loch ab
--   Skyquake          die Sternenuhr kippt und dreht sich, Figuren rutschen, ein Meteor schlägt ein
--   MoonBall          der Mond hüpft über das Feld ins Tor, das Tor blitzt in Teamfarbe
-- Calm (Bewegung reduzieren): ein ruhiges Standbild.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local e = React.createElement

local CORAL, CYAN = Theme.Colors.Coral, Theme.Colors.Cyan
local GLOW = Icons.Glow and Icons.Glow.Image or nil
local STAR = (Icons.Shine and Icons.Shine.Image) or nil

export type Props = { Clock: any, Calm: boolean, Accent: Color3 }

local function frac(x: number): number
	return x - math.floor(x)
end

local function smooth(a: number): number
	local x = math.clamp(a, 0, 1)
	return x * x * (3 - 2 * x)
end

local function dot(props: {
	Color: Color3,
	Size: any,
	Position: any,
	Transparency: any?,
	ZIndex: number?,
	Rim: Color3?,
})
	return e("Frame", {
		BackgroundColor3 = props.Color,
		BackgroundTransparency = props.Transparency or 0,
		BorderSizePixel = 0,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex or 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Rim = props.Rim and e("UIStroke", { Color = props.Rim, Thickness = 1.5 }),
	})
end

local function glow(color: Color3, size: any, position: any, transparency: any?, z: number?)
	if not GLOW then
		return nil
	end
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = GLOW,
		ImageColor3 = color,
		ImageTransparency = transparency or 0.4,
		Size = size,
		Position = position,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = z or 1,
	})
end

-- Linie zwischen zwei Punkten (in Pixeln innerhalb der Vorschau), progress 0..1 zeichnet sie
local function line(a: Vector2, b: Vector2, color: Color3, progress: any, thickness: number, z: number?)
	local delta = b - a
	local length = delta.Magnitude
	local angle = math.deg(math.atan2(delta.Y, delta.X))
	return e("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Size = progress:map(function(value: number)
			return UDim2.fromOffset(length * math.clamp(value, 0, 1), thickness)
		end),
		Position = UDim2.fromOffset(a.X, a.Y),
		AnchorPoint = Vector2.new(0, 0.5),
		Rotation = angle,
		ZIndex = z or 2,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
end

-- Vorschau-Fläche: feste Größe in Pixeln, abgerundet, dunkler Nachthimmel
local SIZE = Vector2.new(200, 128)

local function Stage(props: { Accent: Color3, children: any })
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		Size = UDim2.fromOffset(SIZE.X, SIZE.Y),
		Position = UDim2.fromScale(0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0),
		ClipsDescendants = true,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Fill = e("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(
				props.Accent:Lerp(Theme.Colors.NightDeep, 0.72),
				Theme.Colors.NightDeep
			),
		}),
		Content = e(React.Fragment, nil, props.children),
	})
end

---------------------------------------------------------------------------

local WAR_STARS = {
	Vector2.new(48, 38),
	Vector2.new(96, 22),
	Vector2.new(150, 40),
	Vector2.new(138, 96),
	Vector2.new(62, 98),
}

local function ConstellationWar(props: Props)
	local clock = props.Clock
	local period = 4.2
	local children: { [string]: any } = {}
	-- Linien: nacheinander, die fünfte schließt das Sternbild
	for index = 1, #WAR_STARS do
		local a = WAR_STARS[index]
		local b = WAR_STARS[index % #WAR_STARS + 1]
		local progress = clock:map(function(t: number)
			if props.Calm then
				return 1
			end
			local phase = frac(t / period) * period
			return smooth((phase - (index - 1) * 0.42) / 0.38)
		end)
		children["L" .. index] = line(a, b, CYAN, progress, 3, 3)
	end
	-- geschlossen: Fläche leuchtet auf, Welle läuft hinaus
	local closed = clock:map(function(t: number)
		if props.Calm then
			return 1
		end
		local phase = frac(t / period) * period
		return math.clamp((phase - 2.1) / 0.3, 0, 1) * (1 - math.clamp((phase - 3.7) / 0.4, 0, 1))
	end)
	children.Area = glow(
		CYAN,
		closed:map(function(value: number)
			return UDim2.fromOffset(60 + 70 * value, 50 + 55 * value)
		end),
		UDim2.fromOffset(100, 62),
		closed:map(function(value: number)
			return 1 - 0.7 * value
		end),
		1
	)
	for index, position in WAR_STARS do
		children["S" .. index] = dot({
			Color = Theme.Colors.StarWhite,
			Size = clock:map(function(t: number)
				local pulse = if props.Calm then 0 else math.max(0, math.sin(t * 5 + index)) * 2
				return UDim2.fromOffset(8 + pulse, 8 + pulse)
			end),
			Position = UDim2.fromOffset(position.X, position.Y),
			ZIndex = 5,
			Rim = CYAN,
		})
	end
	-- ein Gegner-Sternbild in Koralle, schon fertig, unten rechts
	local enemy = { Vector2.new(168, 78), Vector2.new(188, 104), Vector2.new(160, 118) }
	for index = 1, 3 do
		children["E" .. index] = line(
			enemy[index],
			enemy[index % 3 + 1],
			CORAL,
			clock:map(function()
				return 1
			end),
			2,
			2
		)
		children["ES" .. index] = dot({
			Color = CORAL,
			Size = UDim2.fromOffset(6, 6),
			Position = UDim2.fromOffset(enemy[index].X, enemy[index].Y),
			ZIndex = 4,
		})
	end
	return e(Stage, { Accent = props.Accent }, children)
end

local function CometChase(props: Props)
	local clock = props.Clock
	local center = Vector2.new(84, 66)
	local hole = Vector2.new(170, 30)
	local period = 5
	local children: { [string]: any } = {}
	children.SunGlow =
		glow(Theme.Colors.StarWarm, UDim2.fromOffset(70, 70), UDim2.fromOffset(center.X, center.Y), 0.25)
	children.Sun = dot({
		Color = Theme.Colors.Star,
		Size = UDim2.fromOffset(24, 24),
		Position = UDim2.fromOffset(center.X, center.Y),
		ZIndex = 3,
	})
	-- Schwarzes Loch mit drehendem Ring
	children.Hole = dot({
		Color = Color3.fromRGB(10, 6, 24),
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.fromOffset(hole.X, hole.Y),
		ZIndex = 4,
		Rim = Theme.Colors.Violet,
	})
	children.HoleRing = e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(34, 14),
		Position = UDim2.fromOffset(hole.X, hole.Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = clock:map(function(t: number)
			return if props.Calm then 20 else t * 90
		end),
		ZIndex = 3,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Line = e("UIStroke", { Color = Theme.Colors.Violet, Thickness = 2 }),
	})
	-- Komet: Ellipse um die Sonne; der Schweif wächst über die Runde und verschwindet am Loch
	local function cometAt(t: number): Vector2
		local angle = t * 1.6
		return center + Vector2.new(math.cos(angle) * 62, math.sin(angle) * 34)
	end
	local tail = 7
	for index = tail, 0, -1 do
		local position = clock:map(function(t: number)
			local time = if props.Calm then 1.2 else t
			local p = cometAt(time - index * 0.09)
			return UDim2.fromOffset(p.X, p.Y)
		end)
		local length = clock:map(function(t: number)
			if props.Calm then
				return 0.6
			end
			return frac(t / period)
		end)
		children["T" .. index] = dot({
			Color = if index == 0 then Theme.Colors.StarWhite else Theme.Colors.Star,
			Size = length:map(function(value: number)
				local visible = index == 0 or index <= math.floor(value * tail + 1)
				local s = if index == 0 then 10 elseif visible then 8 - index * 0.8 else 0
				return UDim2.fromOffset(s, s)
			end),
			Position = position,
			Transparency = if index == 0 then 0 else 0.15 + index * 0.09,
			ZIndex = 6,
		})
	end
	-- Sternenstaub-Funken, die auf der Bahn liegen
	for index = 1, 4 do
		local angle = index * 1.57 + 0.4
		local p = center + Vector2.new(math.cos(angle) * 62, math.sin(angle) * 34)
		children["D" .. index] = STAR
			and e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = STAR,
				ImageColor3 = Theme.Colors.StarPale,
				Size = UDim2.fromOffset(10, 10),
				Position = UDim2.fromOffset(p.X, p.Y),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ImageTransparency = clock:map(function(t: number)
					return if props.Calm then 0.2 else 0.2 + 0.5 * math.abs(math.sin(t * 3 + index))
				end),
				ZIndex = 4,
			})
	end
	return e(Stage, { Accent = props.Accent }, children)
end

local function Skyquake(props: Props)
	local clock = props.Clock
	local period = 3
	local tilt = clock:map(function(t: number)
		if props.Calm then
			return 0
		end
		-- jede Himmelsdrehung: kurzer Ruck, dann neue Lage
		local turn = math.floor(t / period)
		local phase = frac(t / period)
		local from = math.sin(turn * 2.1) * 14
		local to = math.sin((turn + 1) * 2.1) * 14
		return from + (to - from) * smooth((phase - 0.7) / 0.3)
	end)
	local children: { [string]: any } = {}
	children.Island = e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(150, 150),
		Position = UDim2.fromOffset(100, 78),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = tilt,
		ZIndex = 2,
	}, {
		Squash = e("UIScale", { Scale = 0.62 }),
		Outer = e("Frame", {
			BackgroundColor3 = Theme.Colors.Violet,
			BackgroundTransparency = 0.35,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Pink, Thickness = 3 }),
		}),
		Inner = e("Frame", {
			BackgroundColor3 = Theme.Colors.Pink,
			BackgroundTransparency = 0.25,
			Size = UDim2.fromScale(0.55, 0.55),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.StarPale, Thickness = 2 }),
		}),
		Hand = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarWhite,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(4, 70),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 1),
			Rotation = clock:map(function(t: number)
				return if props.Calm then 30 else frac(t / period) * 360
			end),
			ZIndex = 3,
		}),
		-- Figuren auf der Uhr: rutschen mit der Neigung
		P1 = dot({
			Color = Theme.Colors.Star,
			Size = UDim2.fromOffset(16, 16),
			Position = tilt:map(function(value: number)
				return UDim2.new(0.3, value * 1.6, 0.4, 0)
			end),
			ZIndex = 4,
			Rim = Theme.Colors.Outline,
		}),
		P2 = dot({
			Color = Theme.Colors.Mint,
			Size = UDim2.fromOffset(16, 16),
			Position = tilt:map(function(value: number)
				return UDim2.new(0.7, value * 1.2, 0.55, 0)
			end),
			ZIndex = 4,
			Rim = Theme.Colors.Outline,
		}),
	})
	-- Meteor: fällt schräg, Einschlagring
	local fall = clock:map(function(t: number)
		return if props.Calm then 1 else frac((t + 1.2) / period)
	end)
	children.Meteor = dot({
		Color = Theme.Colors.StarWarm,
		Size = UDim2.fromOffset(9, 9),
		Position = fall:map(function(value: number)
			local a = math.clamp(value / 0.5, 0, 1)
			return UDim2.fromOffset(160 - 40 * a, -10 + 90 * a)
		end),
		Transparency = fall:map(function(value: number)
			return if value > 0.5 then 1 else 0
		end),
		ZIndex = 6,
	})
	children.Impact = e("Frame", {
		BackgroundTransparency = 1,
		Size = fall:map(function(value: number)
			local a = math.clamp((value - 0.5) / 0.35, 0, 1)
			return UDim2.fromOffset(10 + 40 * a, 6 + 18 * a)
		end),
		Position = UDim2.fromOffset(120, 80),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 5,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Line = e("UIStroke", {
			Color = Theme.Colors.StarWarm,
			Thickness = 2,
			Transparency = fall:map(function(value: number)
				return if value < 0.5 then 1 else math.clamp((value - 0.5) / 0.35, 0, 1)
			end),
		}),
	})
	return e(Stage, { Accent = props.Accent }, children)
end

local function MoonBall(props: Props)
	local clock = props.Clock
	local period = 3.6
	local children: { [string]: any } = {}
	children.Pitch = e("Frame", {
		BackgroundColor3 = Color3.fromRGB(46, 70, 120),
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(176, 86),
		Position = UDim2.fromOffset(100, 74),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 1,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 20) }),
		Rim = e("UIStroke", { Color = Theme.Colors.StarPale, Thickness = 1.5, Transparency = 0.4 }),
		Mid = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarPale,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 2, 1, -10),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
	})
	-- Tore links (Koralle) und rechts (Cyan)
	for side, color in { CORAL, CYAN } do
		local x = if side == 1 then 14 else 186
		local flash = clock:map(function(t: number)
			if props.Calm then
				return 0
			end
			local phase = frac(t / period)
			-- der Mond fliegt abwechselnd ins rechte und linke Tor
			local turn = math.floor(t / period) % 2
			local target = if turn == 0 then 2 else 1
			return if target == side and phase > 0.72 then 1 - (phase - 0.72) / 0.28 else 0
		end)
		children["Goal" .. side] = e("Frame", {
			BackgroundColor3 = color,
			BackgroundTransparency = flash:map(function(value: number)
				return 0.5 - value * 0.5
			end),
			Size = UDim2.fromOffset(10, 40),
			Position = UDim2.fromOffset(x, 74),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 4) }),
		})
		children["GoalGlow" .. side] = glow(
			color,
			flash:map(function(value: number)
				return UDim2.fromOffset(30 + 50 * value, 50 + 50 * value)
			end),
			UDim2.fromOffset(x, 74),
			flash:map(function(value: number)
				return 1 - 0.8 * value
			end),
			1
		)
	end
	-- Mond: hüpft in Bögen zum Tor
	local moon = clock:map(function(t: number)
		if props.Calm then
			return Vector2.new(100, 60)
		end
		local phase = frac(t / period)
		local turn = math.floor(t / period) % 2
		local from, to = 100, if turn == 0 then 180 else 20
		local a = smooth(phase / 0.75)
		local x = from + (to - from) * a
		local bounce = math.abs(math.sin(a * math.pi * 3)) * 26 * (1 - a * 0.5)
		return Vector2.new(x, 86 - bounce)
	end)
	children.Shadow = dot({
		Color = Color3.new(0, 0, 0),
		Transparency = 0.6,
		Size = UDim2.fromOffset(18, 6),
		Position = moon:map(function(p: Vector2)
			return UDim2.fromOffset(p.X, 92)
		end),
		ZIndex = 3,
	})
	children.Moon = e("Frame", {
		BackgroundColor3 = Color3.fromRGB(232, 236, 255),
		Size = UDim2.fromOffset(22, 22),
		Position = moon:map(function(p: Vector2)
			return UDim2.fromOffset(p.X, p.Y)
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = clock:map(function(t: number)
			return if props.Calm then 0 else t * 240
		end),
		ZIndex = 5,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 1.5 }),
		Crater1 = dot({
			Color = Color3.fromRGB(170, 176, 214),
			Size = UDim2.fromOffset(7, 7),
			Position = UDim2.fromScale(0.35, 0.35),
			ZIndex = 6,
		}),
		Crater2 = dot({
			Color = Color3.fromRGB(170, 176, 214),
			Size = UDim2.fromOffset(5, 5),
			Position = UDim2.fromScale(0.68, 0.62),
			ZIndex = 6,
		}),
	})
	children.MoonGlow = glow(
		Color3.fromRGB(200, 220, 255),
		UDim2.fromOffset(44, 44),
		moon:map(function(p: Vector2)
			return UDim2.fromOffset(p.X, p.Y)
		end),
		0.55,
		4
	)
	return e(Stage, { Accent = props.Accent }, children)
end

return {
	ConstellationWar = ConstellationWar,
	CometChase = CometChase,
	Skyquake = Skyquake,
	MoonBall = MoonBall,
	Size = SIZE,
}
