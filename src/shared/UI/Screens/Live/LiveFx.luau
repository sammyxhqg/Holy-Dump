--!strict
-- Effekte des Logbuchs: Glanz, der über eine Fläche streicht, weicher Schein, Funken und Ring
-- beim Abholen, Belohnungen, die aus einer Kachel aufsteigen, Pulsieren für Abholbares.
-- Alles hängt an EINER Uhr (LiveFx.Clock, im LiveMenu bereitgestellt) – kein Tween und kein
-- Frame-Takt pro Teil. Bei "Bewegung reduzieren" (useCalm) bleibt alles ruhig: keine Funken,
-- kein Pulsieren, nur der Endzustand. Vorbild: die Arena-Bausteine (arena/client/UI/Fx).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Icons = require(Shared.Config.Icons)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local RewardView = require(Shared.UI.Components.RewardView)
local useApp = require(Shared.UI.Hooks.useApp)

local e = React.createElement

local LiveFx = {}

local GLOW = Icons.Glow and Icons.Glow.Image or nil
local SPARK = (Icons.Sparkle and Icons.Sparkle.Image) or (Icons.Shine and Icons.Shine.Image) or nil

-- Uhr des Logbuchs (Binding mit Sekunden); ohne Anbieter steht sie still
local still = React.createBinding(0)
LiveFx.Clock = React.createContext(still)

function LiveFx.useClock(): any
	return React.useContext(LiveFx.Clock)
end

function LiveFx.useCalm(): boolean
	return useApp.useSetting("ReduceMotion") == true
end

function LiveFx.ease(alpha: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(
		math.clamp(alpha, 0, 1),
		style or Enum.EasingStyle.Quint,
		direction or Enum.EasingDirection.Out
	)
end

-- 0..1 eines Abschnitts: ab start, Länge length
function LiveFx.span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 0.001), 0, 1)
end

-- Hüpfer 0 -> 1 -> 0 (für "kurz größer werden")
function LiveFx.bump(alpha: number): number
	if alpha <= 0 or alpha >= 1 then
		return 0
	end
	return math.sin(alpha * math.pi) * (1 - alpha * 0.35)
end

-- Weiche Welle zwischen low und high (Atmen, Pulsieren); calm: fester Mittelwert
function LiveFx.wave(clock: any, calm: boolean, speed: number, low: number, high: number, phase: number?): any
	if calm then
		return (low + high) / 2
	end
	local offset = phase or 0
	return clock:map(function(t: number)
		return low + (high - low) * (0.5 + 0.5 * math.sin(t * speed + offset))
	end)
end

-- Goldverlauf wie das Logo (hell oben, warm unten)
function LiveFx.gold(rotation: number?): any
	return e("UIGradient", {
		Rotation = rotation or 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
			ColorSequenceKeypoint.new(0.35, Theme.Colors.StarPale),
			ColorSequenceKeypoint.new(0.65, Theme.Colors.Star),
			ColorSequenceKeypoint.new(1, Theme.Colors.StarWarm),
		}),
	})
end

-- Verlauf aus einer Farbliste (Namen nach Seltenheit: eine Farbe = einfarbig)
function LiveFx.sequence(colors: { Color3 }): ColorSequence
	if #colors <= 1 then
		return ColorSequence.new(colors[1] or Theme.Colors.Cream)
	end
	local points = {}
	for index, color in colors do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(points)
end

-- Glanz, der schräg über die Fläche des Elternteils streicht (alle Period Sekunden)
function LiveFx.Shine(
	props: {
		Delay: number?,
		Period: number?,
		Duration: number?,
		Strength: number?,
		Radius: number?, -- Ecken wie das Elternteil
		Size: UDim2?,
		ZIndex: number?,
	}
)
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	if calm then
		return nil
	end
	local delay = props.Delay or 0.4
	local duration = props.Duration or 0.8
	local period = props.Period or 3.6
	local strength = props.Strength or 0.45
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = props.Size or UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 3,
	}, {
		Round = props.Radius and e("UICorner", { CornerRadius = UDim.new(0, props.Radius) }),
		Band = e("UIGradient", {
			Rotation = 20,
			Offset = clock:map(function(t: number)
				local since = (t - delay) % period
				local a = LiveFx.span(since, 0, duration)
				return Vector2.new(
					-1.2 + 2.4 * LiveFx.ease(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
					0
				)
			end),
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
function LiveFx.Glow(props: {
	Color: Color3,
	Size: UDim2,
	Position: any?,
	Transparency: any?,
	ZIndex: number?,
})
	if not GLOW then
		return nil
	end
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = GLOW,
		ImageColor3 = props.Color,
		ImageTransparency = props.Transparency or 0.4,
		Size = props.Size,
		Position = props.Position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex or 0,
	})
end

-- Strahlenkranz: langsam drehende Lichtstrahlen hinter etwas Besonderem (legendäre Medaille)
function LiveFx.Rays(props: {
	Color: Color3,
	Size: number,
	Count: number?,
	Transparency: number?,
	Position: UDim2?,
	ZIndex: number?,
})
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	-- (je Balken zwei gegenüberliegende Strahlen: er dreht sich um seine Mitte = die Mitte
	-- des Kranzes)
	local count = math.max(1, math.floor((props.Count or 10) / 2))
	local children: { [string]: any } = {}
	for index = 1, count do
		local base = index / count * 180
		children["R" .. index] = e("Frame", {
			BackgroundColor3 = props.Color,
			BackgroundTransparency = props.Transparency or 0.45,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(math.max(3, props.Size * 0.05), props.Size),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = if calm
				then base
				else clock:map(function(t: number)
					return base + t * 12
				end),
			ZIndex = props.ZIndex or 0,
		}, {
			Fade = e("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.22, 0.5),
					NumberSequenceKeypoint.new(0.42, 1),
					NumberSequenceKeypoint.new(0.58, 1),
					NumberSequenceKeypoint.new(0.78, 0.5),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Size, props.Size),
		Position = props.Position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = props.ZIndex or 0,
	}, children)
end

-- Hält etwas nur life Sekunden gerendert (Feiern, die sich selbst wegräumen)
local function useAlive(life: number): boolean
	local alive, setAlive = React.useState(true)
	React.useEffect(function()
		local thread = task.delay(life, setAlive, false)
		return function()
			task.cancel(thread)
		end
	end, {})
	return alive
end

-- Startzeit (Uhr) beim Mount: für Feiern, die einmal ablaufen
local function useStart(): number
	local clock = LiveFx.useClock()
	local start = React.useState(function()
		return clock:getValue()
	end)
	return start
end
LiveFx.useStart = useStart

-- Feier beim Abholen: ein Ring breitet sich aus, Funken springen nach außen und verglimmen.
-- Mit eigenem Schlüssel je Feier mounten – sie spielt einmal und räumt sich dann weg.
function LiveFx.Burst(
	props: {
		Count: number?,
		Distance: number?,
		Size: number?,
		Ring: number?, -- Enddurchmesser des Rings (nil: kein Ring)
		Colors: { Color3 }?,
		Seed: number?,
		Position: UDim2?,
		ZIndex: number?,
	}
)
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local start = useStart()
	local alive = useAlive(1.4)
	if calm or not alive then
		return nil
	end
	local count = props.Count or 14
	local distance = props.Distance or 110
	local size = props.Size or 24
	local zIndex = props.ZIndex or 20
	local colors = props.Colors or { Theme.Colors.StarPale, Theme.Colors.Star, Theme.Colors.StarWhite }
	local random = Random.new(props.Seed or 11)
	local children: { [string]: any } = {}
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + random:NextNumber(-0.3, 0.3)
		local reach = distance * random:NextNumber(0.55, 1.1)
		local life = random:NextNumber(0.7, 1.15)
		local scale = random:NextNumber(0.6, 1.3)
		local spin = random:NextNumber(-240, 240)
		local dx, dy = math.cos(angle) * reach, math.sin(angle) * reach
		local a = clock:map(function(t: number)
			return LiveFx.span(t, start, life)
		end)
		children["S" .. index] = e(if SPARK then "ImageLabel" else "Frame", {
			BackgroundTransparency = 1,
			Image = SPARK,
			ImageColor3 = if SPARK then colors[(index - 1) % #colors + 1] else nil,
			ImageTransparency = if SPARK
				then a:map(function(value: number)
					return if value <= 0 or value >= 1 then 1 else value ^ 2
				end)
				else nil,
			Size = a:map(function(value: number)
				local s = size * scale * (1 - value * 0.55)
				return UDim2.fromOffset(s, s)
			end),
			Position = a:map(function(value: number)
				local eased = LiveFx.ease(value, Enum.EasingStyle.Quart)
				-- leicht nach oben gezogen, dann sinken die Funken ein wenig
				return UDim2.new(0.5, dx * eased, 0.5, dy * eased - 18 * eased + value * value * 26)
			end),
			Rotation = a:map(function(value: number)
				return spin * value
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = zIndex,
		})
	end
	local ring = props.Ring
	if ring then
		local a = clock:map(function(t: number)
			return LiveFx.span(t, start, 0.6)
		end)
		children.Ring = e("Frame", {
			BackgroundTransparency = 1,
			Size = a:map(function(value: number)
				local s = 24 + (ring - 24) * LiveFx.ease(value)
				return UDim2.fromOffset(s, s)
			end),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = zIndex,
		}, {
			Round = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Line = e("UIStroke", {
				Color = colors[2] or colors[1],
				Thickness = a:map(function(value: number)
					return 6 * (1 - value) + 1
				end),
				Transparency = a:map(function(value: number)
					return if value <= 0 or value >= 1 then 1 else 0.1 + value * 0.9
				end),
			}),
		})
		-- heller Blitz in der Mitte
		children.Flash = GLOW
			and e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = GLOW,
				ImageColor3 = Theme.Colors.StarPale,
				ImageTransparency = a:map(function(value: number)
					return if value >= 1 then 1 else 0.05 + value * 0.95
				end),
				Size = a:map(function(value: number)
					local s = ring * (0.4 + 0.5 * LiveFx.ease(value))
					return UDim2.fromOffset(s, s)
				end),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = zIndex,
			})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = props.Position,
		ZIndex = zIndex,
	}, children)
end

-- Kurze Menge über einer aufsteigenden Belohnung: "+60" (Währungen) oder "+1"
local function plus(reward: RewardCore.Reward): string
	return "+" .. tostring(RewardCore.amount(reward))
end

-- Belohnungen steigen aus der Mitte des Elternteils auf und verblassen ("+60 Sternenstaub")
function LiveFx.Float(props: { Rewards: { RewardCore.Reward }, Rise: number?, ZIndex: number? })
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local start = useStart()
	local alive = useAlive(1.9)
	if calm or not alive then
		return nil
	end
	local rise = props.Rise or 90
	local zIndex = props.ZIndex or 22
	local count = #props.Rewards
	local children: { [string]: any } = {}
	for index, reward in props.Rewards do
		local spread = (index - (count + 1) / 2) * 62
		local a = clock:map(function(t: number)
			return LiveFx.span(t, start + 0.12 + (index - 1) * 0.12, 1.2)
		end)
		local fade = a:map(function(value: number)
			if value <= 0 or value >= 1 then
				return 1
			end
			return math.clamp((value - 0.6) / 0.4, 0, 1)
		end)
		children["R" .. index] = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(60, 70),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = a:map(function(value: number)
				local up = LiveFx.ease(value, Enum.EasingStyle.Cubic)
				return UDim2.new(0.5, spread * LiveFx.ease(math.min(value * 2, 1)), 0.5, -rise * up)
			end),
			ZIndex = zIndex,
		}, {
			Scale = e("UIScale", {
				Scale = a:map(function(value: number)
					return 0.4 + 0.6 * LiveFx.ease(math.min(value * 3, 1), Enum.EasingStyle.Back)
				end),
			}),
			Symbol = e(Icon, {
				Name = RewardView.icon(reward),
				Size = UDim2.fromOffset(46, 46),
				Position = UDim2.fromScale(0.5, 0),
				AnchorPoint = Vector2.new(0.5, 0),
				Transparency = fade,
				ZIndex = zIndex,
			}),
			Amount = e(Label, {
				Text = plus(reward),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.StarPale,
				TextTransparency = fade,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 2,
				Size = UDim2.new(1, 0, 0, 22),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
				ZIndex = zIndex,
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex,
	}, children)
end

-- Skalierung beim Abholen: kurz größer, dann zurück (für UIScale); ohne Feier 1.
-- key: Nummer der Feier (jede neue spielt von vorn), nil = keine
function LiveFx.usePop(key: any?, amount: number?): any
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local memo = React.useRef({ Key = nil :: any, Start = nil :: number? })
	local current = memo.current :: { Key: any, Start: number? }
	if key ~= current.Key then
		current.Key = key
		current.Start = if key ~= nil then clock:getValue() else nil
	end
	local from = current.Start
	if calm or from == nil then
		return 1
	end
	local size = amount or 0.16
	return clock:map(function(t: number)
		return 1 + size * LiveFx.bump(LiveFx.span(t, from, 0.5))
	end)
end

return LiveFx
