--!strict
-- Kleine Rechenhilfen für die Bewegungen des Dialogs (alles läuft über eine Uhr-Bindung).

local TweenService = game:GetService("TweenService")

local Anim = {}

-- 0..1 eines Abschnitts: ab start, Länge length
function Anim.span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 0.001), 0, 1)
end

function Anim.ease(alpha: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(
		math.clamp(alpha, 0, 1),
		style or Enum.EasingStyle.Quint,
		direction or Enum.EasingDirection.Out
	)
end

-- Weiches Hereinfedern mit Überschwingen (0 -> 1)
function Anim.back(alpha: number): number
	return Anim.ease(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Feder: 0 -> 1 mit gedämpftem Nachschwingen (schwingt einmal deutlich über 1, ruht nach ~0,7 s)
function Anim.spring(seconds: number): number
	if seconds <= 0 then
		return 0
	end
	return 1 - math.exp(-7 * seconds) * math.cos(11 * seconds)
end

-- Hüpfer 0 -> 1 -> 0 (Sinusbogen)
function Anim.hop(alpha: number): number
	if alpha <= 0 or alpha >= 1 then
		return 0
	end
	return math.sin(alpha * math.pi)
end

return Anim
