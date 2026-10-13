--!strict
-- Kleine Formatierungs-Helfer für Anzeigen.

local Format = {}

-- 83.456 -> "1:23.45"
function Format.time(seconds: number): string
	seconds = math.max(0, seconds)
	local minutes = math.floor(seconds / 60)
	local rest = seconds - minutes * 60
	return string.format("%d:%05.2f", minutes, rest)
end

-- 83 -> "1:23" (Wartezeiten, Countdowns)
function Format.clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

return table.freeze(Format)
