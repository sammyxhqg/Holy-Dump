--!strict
-- Kleiner hüpfender Stern mit Augen (wie Pip) als Ladeanzeige. Alles läuft über
-- endlos wiederholte Tweens – kein Code pro Frame. play() startet, stop() hält an
-- (die Tweens bleiben erhalten und werden beim nächsten play() weiterverwendet).

local TweenService = game:GetService("TweenService")

local Style = require(script.Parent.Style)

local Colors = Style.Colors

export type Spinner = {
	Frame: Frame,
	play: (self: Spinner) -> (),
	stop: (self: Spinner) -> (),
}

local HOP_TIME = 0.34 -- hoch und wieder runter = 2 × HOP_TIME
local WOBBLE_TIME = 0.68

local Spinner = {}
Spinner.__index = Spinner

-- size = Breite des Sterns in Pixeln; der Rahmen ist etwas höher (Platz zum Hüpfen)
function Spinner.new(size: number, props: { [string]: any }, parent: Instance): Spinner
	props.Size = UDim2.fromOffset(size, size * 1.45)
	local frame = Style.holder(props, parent)

	local shadow = Style.blob({
		Name = "Shadow",
		BackgroundColor3 = Colors.NightDeep,
		BackgroundTransparency = 0.45,
		Size = UDim2.fromOffset(size * 0.62, size * 0.14),
		Position = UDim2.fromScale(0.5, 1),
		AnchorPoint = Vector2.new(0.5, 1),
	}, 0.5, frame)
	local squash = Style.make("UIScale", { Scale = 1 }, shadow)

	local rest = UDim2.new(0.5, 0, 1, -size * 0.06)
	local hop = Style.holder({
		Name = "Hop",
		Size = UDim2.fromOffset(size, size),
		Position = rest,
		AnchorPoint = Vector2.new(0.5, 1),
	}, frame)

	local star = Style.make("TextLabel", {
		Name = "Star",
		BackgroundTransparency = 1,
		Text = "★",
		TextScaled = true,
		FontFace = Style.Fonts.Display,
		TextColor3 = Colors.Star,
		Size = UDim2.fromScale(1, 1),
		Rotation = -10,
	}, hop)
	Style.make("UIStroke", {
		Color = Colors.StarShadow,
		Thickness = math.max(1.5, size * 0.05),
		LineJoinMode = Enum.LineJoinMode.Round,
	}, star)
	-- Augen: zwei dunkle Ovale, drehen mit dem Stern mit
	for _, x in { 0.41, 0.59 } do
		Style.blob({
			BackgroundColor3 = Colors.Outline,
			Size = UDim2.fromScale(0.085, 0.13),
			Position = UDim2.fromScale(x, 0.55),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, 0.5, star)
	end

	local hopInfo = TweenInfo.new(HOP_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1, true)
	local self = setmetatable({
		Frame = frame,
		_tweens = {
			TweenService:Create(hop, hopInfo, { Position = UDim2.new(0.5, 0, 1, -size * 0.5) }),
			TweenService:Create(squash, hopInfo, { Scale = 0.55 }),
			TweenService:Create(
				star,
				TweenInfo.new(WOBBLE_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Rotation = 10 }
			),
		},
		_playing = false,
	}, Spinner)
	return (self :: any) :: Spinner
end

function Spinner.play(self: any)
	if self._playing then
		return
	end
	self._playing = true
	for _, tween in self._tweens do
		tween:Play()
	end
end

function Spinner.stop(self: any)
	if not self._playing then
		return
	end
	self._playing = false
	for _, tween in self._tweens do
		tween:Pause()
	end
end

return Spinner
