--!strict
-- Funkelnde Sterne als UI-Schicht (z. B. über dem Title-Hintergrund).
-- Positionen sind per Seed stabil, Anzahl kommt aus dem Grafik-Preset.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Icon = require(script.Parent.Icon)
local useMotion = require(script.Parent.Parent.Hooks.useMotion)

local e = React.createElement

export type Props = {
	Count: number,
	Area: UDim2?, -- Bereich, in dem Sterne erscheinen (Standard: oberes Drittel)
	Seed: number?,
}

local function TwinkleStars(props: Props)
	local clock = useMotion.useClock()

	local specs = React.useMemo(function()
		local rng = Random.new(props.Seed or 7)
		local list = {}
		for index = 1, props.Count do
			list[index] = {
				x = rng:NextNumber(),
				y = rng:NextNumber() ^ 1.4,
				size = rng:NextInteger(8, 22),
				speed = rng:NextNumber(0.4, 1.4),
				phase = rng:NextNumber(0, math.pi * 2),
				warm = rng:NextNumber() < 0.35,
			}
		end
		return list
	end, { props.Count, props.Seed } :: { any })

	local stars = {}
	for index, spec in specs do
		stars["Star" .. index] = e(Icon, {
			Name = "Sparkle",
			Color = if spec.warm then Theme.Colors.Star else Theme.Colors.StarWhite,
			Tint = true,
			Size = UDim2.fromOffset(spec.size, spec.size),
			Position = UDim2.fromScale(spec.x, spec.y),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Transparency = clock:map(function(t: number)
				local wave = (math.sin(t * spec.speed * math.pi + spec.phase) + 1) / 2
				return 0.15 + (1 - wave) * 0.8
			end),
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Area or UDim2.fromScale(1, 0.45),
	}, stars)
end

return TwinkleStars
