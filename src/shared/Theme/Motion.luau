--!strict
-- Einheitliche Animationszeiten und Easing-Kurven für UI und Welt.

export type MotionToken = {
	Time: number,
	Style: Enum.EasingStyle,
	Direction: Enum.EasingDirection,
}

local function token(time: number, style: Enum.EasingStyle, direction: Enum.EasingDirection?): MotionToken
	return table.freeze({
		Time = time,
		Style = style,
		Direction = direction or Enum.EasingDirection.Out,
	})
end

local Motion = {
	-- Hover / Press-Feedback
	Snappy = token(0.12, Enum.EasingStyle.Quad),
	-- Standard für Ein-/Ausblenden
	Smooth = token(0.28, Enum.EasingStyle.Quint),
	-- Menüs, die hereingleiten
	Slide = token(0.42, Enum.EasingStyle.Quint),
	-- Verspieltes Überschwingen (Popups, Badges)
	Pop = token(0.38, Enum.EasingStyle.Back),
	-- Lange, weiche Übergänge (Szenenwechsel)
	Gentle = token(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
	-- Bildschirm-Übergang beim Play
	Sweep = token(0.75, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut),

	-- Skalierungen für Buttons
	Scale = table.freeze({
		Hover = 1.06,
		Press = 0.93,
	}),
}

return table.freeze(Motion)
