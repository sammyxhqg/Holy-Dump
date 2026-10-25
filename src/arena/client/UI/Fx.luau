--!strict
-- Bausteine für die großen Momente der Arena-Oberfläche: Gold wie das Logo, Glanz, der
-- über eine Fläche streicht, Funken, die aus einem Punkt springen, Strahlenkranz, Einschlag
-- mit Überschwingen. Alles läuft über eine Uhr-Bindung (useMotion.useClock) – keine Tweens
-- pro Teil – und ruht bei "Bewegung reduzieren" (Calm).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local e = React.createElement

local Fx = {}

Fx.GlowImage = Icons.Glow and Icons.Glow.Image or nil
Fx.SparkImage = (Icons.Sparkle and Icons.Sparkle.Image) or (Icons.Shine and Icons.Shine.Image) or nil
Fx.StarImage = Icons.Shine and Icons.Shine.Image or nil

function Fx.ease(alpha: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(
		math.clamp(alpha, 0, 1),
		style or Enum.EasingStyle.Quint,
		direction or Enum.EasingDirection.Out
	)
end

-- 0..1 eines Abschnitts der Uhr: ab start, Länge length
function Fx.span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 0.001), 0, 1)
end

-- Einschlag: groß und durchsichtig -> mit Überschwingen auf 1 (für UIScale)
function Fx.slam(a: number, from: number?): number
	local big = from or 2.6
	if a <= 0 then
		return big
	end
	return big + (1 - big) * Fx.ease(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Weiches Hereinfedern (für UIScale, Positionen): 0 -> 1 mit leichtem Überschwingen
function Fx.pop(a: number): number
	return Fx.ease(a, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Goldverlauf des Logos (hell oben, warm unten)
function Fx.gold(rotation: number?): any
	return e("UIGradient", {
		Rotation = rotation or 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
			ColorSequenceKeypoint.new(0.35, Theme.Colors.StarPale),
			ColorSequenceKeypoint.new(0.6, Theme.Colors.Star),
			ColorSequenceKeypoint.new(1, Theme.Colors.StarWarm),
		}),
	})
end

-- Verlauf zweier Farben (Teams, Akzente)
function Fx.blend(a: Color3, b: Color3, rotation: number?): any
	return e("UIGradient", {
		Rotation = rotation or 90,
		Color = ColorSequence.new(a, b),
	})
end

-- Glanz, der schräg über die Fläche des Elternteils streicht. Clock = Uhr-Bindung,
-- Delay = erster Durchgang, Period = Wiederholung (nil = nur einmal).
function Fx.Shine(
	props: {
		Clock: any,
		Delay: number?,
		Period: number?,
		Duration: number?,
		Calm: boolean?,
		Transparency: number?,
		ZIndex: number?,
		Radius: number?, -- Ecken wie das Elternteil (sonst stünde der Glanz über die Rundung hinaus)
	}
)
	local delay = props.Delay or 0.2
	local duration = props.Duration or 0.7
	local strength = props.Transparency or 0.35
	if props.Calm then
		return nil
	end
	local offset = props.Clock:map(function(t: number)
		local since = t - delay
		if props.Period and since > 0 then
			since = since % props.Period
		end
		local a = Fx.span(since, 0, duration)
		return Vector2.new(-1.2 + 2.4 * Fx.ease(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), 0)
	end)
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 20,
	}, {
		Round = props.Radius and e("UICorner", { CornerRadius = UDim.new(0, props.Radius) }),
		Band = e("UIGradient", {
			Rotation = 20,
			Offset = offset,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.4, 1),
				NumberSequenceKeypoint.new(0.5, strength),
				NumberSequenceKeypoint.new(0.6, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
end

-- Weicher Schein hinter etwas (Glow-Textur)
function Fx.Glow(props: {
	Color: Color3,
	Size: UDim2,
	Position: any?,
	Transparency: any?,
	ZIndex: number?,
	Rotation: any?,
})
	local image = Fx.GlowImage
	if not image then
		return nil
	end
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = image,
		ImageColor3 = props.Color,
		ImageTransparency = props.Transparency or 0.35,
		Size = props.Size,
		Position = props.Position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = props.Rotation,
		ZIndex = props.ZIndex or 0,
	})
end

-- Funken springen aus der Mitte nach außen und verglimmen (einmal ab Start Sekunden)
function Fx.Sparks(props: {
	Clock: any,
	Start: number?,
	Count: number?,
	Distance: number?,
	Size: number?,
	Colors: { Color3 }?,
	Life: number?,
	Seed: number?,
	Calm: boolean?,
	ZIndex: number?,
})
	local image = Fx.SparkImage
	if not image or props.Calm then
		return nil
	end
	local count = props.Count or 14
	local start = props.Start or 0
	local life = props.Life or 0.9
	local distance = props.Distance or 160
	local size = props.Size or 26
	local colors = props.Colors or { Theme.Colors.StarPale, Theme.Colors.Star, Theme.Colors.StarWhite }
	local random = Random.new(props.Seed or 7)
	local children: { [string]: any } = {}
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + random:NextNumber(-0.25, 0.25)
		local reach = distance * random:NextNumber(0.55, 1.1)
		local own = life * random:NextNumber(0.75, 1.2)
		local scale = random:NextNumber(0.6, 1.25)
		local spin = random:NextNumber(-220, 220)
		local dx, dy = math.cos(angle) * reach, math.sin(angle) * reach
		local a = props.Clock:map(function(t: number)
			return Fx.span(t, start, own)
		end)
		children["S" .. index] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image,
			ImageColor3 = colors[(index - 1) % #colors + 1],
			ImageTransparency = a:map(function(value: number)
				return if value <= 0 or value >= 1 then 1 else value ^ 2
			end),
			Size = a:map(function(value: number)
				local s = size * scale * (1 - value * 0.6)
				return UDim2.fromOffset(s, s)
			end),
			Position = a:map(function(value: number)
				local eased = Fx.ease(value, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
				return UDim2.new(0.5, dx * eased, 0.5, dy * eased + value * value * 30)
			end),
			Rotation = a:map(function(value: number)
				return spin * value
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = props.ZIndex or 30,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 30,
	}, children)
end

-- Strahlenkranz: langsam drehende Lichtstrahlen hinter einem Titel
function Fx.Rays(props: {
	Clock: any,
	Color: Color3,
	Size: number,
	Count: number?,
	Transparency: any?,
	Calm: boolean?,
	ZIndex: number?,
})
	local count = props.Count or 10
	local children: { [string]: any } = {}
	for index = 1, count do
		local base = index / count * 360
		children["R" .. index] = e("Frame", {
			BackgroundColor3 = props.Color,
			BorderSizePixel = 0,
			BackgroundTransparency = 0,
			Size = UDim2.fromOffset(props.Size * 0.035, props.Size * 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 1),
			Rotation = props.Clock:map(function(t: number)
				return base + (if props.Calm then 0 else t * 9)
			end),
			ZIndex = props.ZIndex or 0,
		}, {
			Fade = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.6, 0.7),
					NumberSequenceKeypoint.new(1, 0.35),
				}),
			}),
			Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
	end
	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = props.Transparency or 0.5,
		Size = UDim2.fromOffset(props.Size, props.Size),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex or 0,
	}, children)
end

-- Ring, der sich ausdehnt und verblasst (Countdown, Treffer)
function Fx.Ring(props: {
	Clock: any,
	Start: number?,
	Life: number?,
	Color: Color3,
	From: number,
	To: number,
	Thickness: number?,
	ZIndex: number?,
})
	local a = props.Clock:map(function(t: number)
		return Fx.span(t, props.Start or 0, props.Life or 0.6)
	end)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = a:map(function(value: number)
			local s = props.From + (props.To - props.From) * Fx.ease(value)
			return UDim2.fromOffset(s, s)
		end),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex or 5,
	}, {
		Round = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Line = e("UIStroke", {
			Color = props.Color,
			Thickness = props.Thickness or 6,
			Transparency = a:map(function(value: number)
				return if value <= 0 or value >= 1 then 1 else value
			end),
		}),
	})
end

return Fx
