--!strict
-- Kleine Feier nach einem gelungenen Kauf, solange der Shop offen ist: das Gekaufte springt
-- auf seiner Bühne hervor, Strahlen drehen sich, Funken stieben, darüber "Gekauft!". Nach gut
-- zwei Sekunden blendet alles aus (ein Tipp beendet es früher). Rein fürs Auge – der Server
-- hat längst gutgeschrieben. Bei "Bewegung reduzieren" nur ein ruhiges Ein- und Ausblenden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Shop)
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local RewardView = require(Shared.UI.Components.RewardView)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local ShopController = require(Shared.Client.Controllers.ShopController)
local Parts = require(script.Parent.ShopParts)

local e = React.createElement

local HOLD = 2.4 -- so lange steht die Feier, bevor sie ausblendet
local FADE = 0.35
local SPARK = Icons.Sparkle and Icons.Sparkle.Image or nil

export type Props = {
	Celebration: ShopController.Celebration,
	Height: number, -- Höhe der Fläche (Handy: alles etwas kleiner)
	OnDone: () -> (),
}

local function ease(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction or Enum.EasingDirection.Out)
end

local function span(time: number, start: number, length: number): number
	return math.clamp((time - start) / length, 0, 1)
end

-- Funken springen aus der Mitte nach außen und verglimmen
local function Sparks(props: { Clock: any, Colors: { Color3 } })
	if not SPARK then
		return nil
	end
	local random = Random.new(11)
	local children: { [string]: any } = {}
	local count = 16
	for index = 1, count do
		local angle = (index / count) * math.pi * 2 + random:NextNumber(-0.25, 0.25)
		local reach = 190 * random:NextNumber(0.55, 1.1)
		local life = 0.95 * random:NextNumber(0.75, 1.2)
		local size = 30 * random:NextNumber(0.6, 1.2)
		local spin = random:NextNumber(-220, 220)
		local dx, dy = math.cos(angle) * reach, math.sin(angle) * reach
		local a = props.Clock:map(function(time: number)
			return span(time, 0.18, life)
		end)
		children["S" .. index] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = SPARK,
			ImageColor3 = props.Colors[(index - 1) % #props.Colors + 1],
			ImageTransparency = a:map(function(value: number)
				return if value <= 0 or value >= 1 then 1 else value ^ 2
			end),
			Size = a:map(function(value: number)
				local s = size * (1 - value * 0.6)
				return UDim2.fromOffset(s, s)
			end),
			Position = a:map(function(value: number)
				local eased = ease(value, Enum.EasingStyle.Quart)
				return UDim2.new(0.5, dx * eased, 0.5, dy * eased + value * value * 30)
			end),
			Rotation = a:map(function(value: number)
				return spin * value
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 6,
		})
	end
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6 }, children)
end

-- Was gekauft wurde: Name, Leitfarbe und die Vorschau
local function subject(
	celebration: ShopController.Celebration,
	t: (key: string) -> string
): (string, Color3, any)
	local reward = celebration.Reward
	if reward then
		return RewardView.name(reward :: any, t),
			RewardView.color(reward :: any),
			e(RewardView.View, { Reward = reward :: any, Spin = false })
	end
	local product = Config.Products[celebration.Key]
	if celebration.Kind == "Product" and product then
		local accent = Parts.accent(product.Accent)
		return t("shop.product." .. celebration.Key),
			accent,
			e(IconStage, { Name = product.Icon, Accent = accent, Shape = "Bare", IconScale = 0.8 })
	end
	local pass = Config.Passes[celebration.Key]
	if celebration.Kind == "Pass" and pass then
		local accent = Parts.accent(pass.Accent)
		return t("shop.pass." .. celebration.Key .. ".name"),
			accent,
			e(IconStage, { Name = pass.Icon, Accent = accent, Shape = "Round", Lit = true })
	end
	return "", Theme.Colors.Star, e(IconStage, { Name = "Gift", Accent = Theme.Colors.Star, Shape = "Bare" })
end

local function ShopCelebration(props: Props)
	local t = useApp.useLocale()
	local calm = Parts.useCalm()
	local clock = useMotion.useClock(true)
	local onDone = props.OnDone

	React.useEffect(function()
		local thread = task.delay(HOLD + FADE, onDone)
		return function()
			task.cancel(thread)
		end
	end, {})

	local name, accent, view = subject(props.Celebration, t)
	local burst = math.floor(math.clamp(props.Height * 0.52, 130, 260))
	local center = -math.floor(burst * 0.22)
	local title = t("shop.ui.yay." .. props.Celebration.Kind)

	-- 0..1: Einblenden, 1..0: Ausblenden
	local shown = clock:map(function(time: number)
		return span(time, 0, 0.25) * (1 - span(time, HOLD, FADE))
	end)
	local pop = clock:map(function(time: number)
		if calm then
			return 1
		end
		local a = span(time, 0.05, 0.5)
		return 0.35 + 0.65 * ease(a, Enum.EasingStyle.Back) + span(time, HOLD, FADE) * 0.15
	end)

	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = shown:map(function(value: number)
			return 1 - value * 0.78
		end),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		[React.Event.Activated] = onDone,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
		Group = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = shown:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 41,
		}, {
			Burst = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(burst, burst),
				Position = UDim2.new(0.5, 0, 0.5, center),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Scale = e("UIScale", { Scale = pop }),
				Rays = Parts.Rays({
					Clock = clock:map(function(time: number)
						return time * 3
					end),
					Color = accent:Lerp(Theme.Colors.StarPale, 0.4),
					Scale = 1.7,
					Count = 16,
					Calm = calm,
					Transparency = 0.45,
				}),
				Glow = Parts.Glow({ Color = accent, Size = UDim2.fromScale(1.5, 1.5), Transparency = 0.05 }),
				Halo = Parts.Glow({
					Color = Theme.Colors.StarWhite,
					Size = UDim2.fromScale(0.9, 0.9),
					Transparency = 0.55,
				}),
				View = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(0.82, 0.82),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
					ZIndex = 3,
				}, { Content = view }),
			}),
			Sparks = not calm and e(Sparks, {
				Clock = clock,
				Colors = { Theme.Colors.StarPale, Theme.Colors.Star, accent, Theme.Colors.StarWhite },
			}),
			Title = e(Label, {
				Text = title,
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H1,
				TextColor3 = Color3.new(1, 1, 1),
				Size = UDim2.new(1, -40, 0, 54),
				Position = clock:map(function(time: number)
					local a = if calm then 1 else ease(span(time, 0.2, 0.45), Enum.EasingStyle.Back)
					return UDim2.new(0.5, 0, 0.5, center + burst / 2 + 28 + (1 - a) * 30)
				end),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 8,
			}, {
				Gold = e("UIGradient", {
					Rotation = 90,
					Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
						ColorSequenceKeypoint.new(0.45, Theme.Colors.StarPale),
						ColorSequenceKeypoint.new(0.7, Theme.Colors.Star),
						ColorSequenceKeypoint.new(1, Theme.Colors.StarWarm),
					}),
				}),
				Depth = e("UIStroke", { Color = Theme.Colors.BrassDark, Thickness = 3 }),
			}),
			Name = name ~= "" and e(Parts.Chip, {
				Text = name,
				Color = Theme.Colors.Cream,
				TextSize = Theme.TextSize.Small,
				Position = UDim2.new(0.5, 0, 0.5, center + burst / 2 + 72),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 8,
			}),
		}),
	})
end

return ShopCelebration
