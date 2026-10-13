--!strict
-- Geister der Zeitjagd: die aufgezeichnete Bewegung eines Laufs, klein genug zum Speichern.
--
-- Aufgezeichnet wird in festem Takt (Config.Arena.Trial.GhostRate pro Sekunde): Position,
-- Blickrichtung und Bewegungszustand. Gespeichert wird nur der Unterschied zum vorigen Punkt,
-- gerundet auf 0.05 Studs – 8 Byte pro Punkt, ein Lauf von drei Minuten rund 14 KB
-- (DataStores komprimieren den Puffer zusätzlich).
--
-- Aufbau des Puffers:
--   Kopf   u8 Version, u8 Takt, u32 Anzahl, 3 x f32 Startposition
--   Punkt  3 x i16 Unterschied (x 20), u8 Blickrichtung (0..255 = 0..360°), u8 Zustand

export type Frame = { Position: Vector3, Yaw: number, State: number }
export type Ghost = { Rate: number, Frames: { Frame } }

local VERSION = 1
local HEADER = 18
local FRAME = 8
local SCALE = 20
local LIMIT = 32767

local GhostCodec = {}

-- Bewegungszustände (für die Haltung des Geists)
GhostCodec.States = table.freeze({ Idle = 0, Run = 1, Air = 2, Pound = 3 })

function GhostCodec.encode(ghost: Ghost): buffer
	local frames = ghost.Frames
	local data = buffer.create(HEADER + #frames * FRAME)
	local origin = if frames[1] then frames[1].Position else Vector3.zero
	buffer.writeu8(data, 0, VERSION)
	buffer.writeu8(data, 1, math.clamp(math.floor(ghost.Rate), 1, 60))
	buffer.writeu32(data, 2, #frames)
	buffer.writef32(data, 6, origin.X)
	buffer.writef32(data, 10, origin.Y)
	buffer.writef32(data, 14, origin.Z)
	-- (die gerundete Lage mitführen, damit sich Rundungsfehler nicht aufsummieren)
	local x, y, z = origin.X, origin.Y, origin.Z
	for index, frame in frames do
		local offset = HEADER + (index - 1) * FRAME
		local dx = math.clamp(math.round((frame.Position.X - x) * SCALE), -LIMIT, LIMIT)
		local dy = math.clamp(math.round((frame.Position.Y - y) * SCALE), -LIMIT, LIMIT)
		local dz = math.clamp(math.round((frame.Position.Z - z) * SCALE), -LIMIT, LIMIT)
		x += dx / SCALE
		y += dy / SCALE
		z += dz / SCALE
		buffer.writei16(data, offset, dx)
		buffer.writei16(data, offset + 2, dy)
		buffer.writei16(data, offset + 4, dz)
		buffer.writeu8(
			data,
			offset + 6,
			math.floor((frame.Yaw % (2 * math.pi)) / (2 * math.pi) * 255 + 0.5) % 256
		)
		buffer.writeu8(data, offset + 7, math.clamp(frame.State, 0, 255))
	end
	return data
end

-- Liefert nil, wenn der Puffer nicht passt (falsche Version, abgeschnitten, zu groß)
function GhostCodec.decode(data: buffer, maxFrames: number?): Ghost?
	local size = buffer.len(data)
	if size < HEADER or buffer.readu8(data, 0) ~= VERSION then
		return nil
	end
	local rate = buffer.readu8(data, 1)
	local count = buffer.readu32(data, 2)
	if rate < 1 or count > (maxFrames or 100000) or size ~= HEADER + count * FRAME then
		return nil
	end
	local x, y, z = buffer.readf32(data, 6), buffer.readf32(data, 10), buffer.readf32(data, 14)
	if x ~= x or y ~= y or z ~= z then
		return nil
	end
	local frames: { Frame } = table.create(count)
	for index = 1, count do
		local offset = HEADER + (index - 1) * FRAME
		x += buffer.readi16(data, offset) / SCALE
		y += buffer.readi16(data, offset + 2) / SCALE
		z += buffer.readi16(data, offset + 4) / SCALE
		frames[index] = {
			Position = Vector3.new(x, y, z),
			Yaw = buffer.readu8(data, offset + 6) / 255 * 2 * math.pi,
			State = buffer.readu8(data, offset + 7),
		}
	end
	return { Rate = rate, Frames = frames }
end

-- Dauer der Aufzeichnung in Sekunden
function GhostCodec.duration(ghost: Ghost): number
	return math.max(0, #ghost.Frames - 1) / ghost.Rate
end

-- Lage des Geists zur Zeit t (zwischen zwei Punkten gemittelt); nil nach dem Ende
function GhostCodec.sample(ghost: Ghost, t: number): Frame?
	local frames = ghost.Frames
	local exact = t * ghost.Rate + 1
	local index = math.floor(exact)
	if index < 1 or #frames == 0 then
		return frames[1]
	end
	if index >= #frames then
		return nil
	end
	local a, b = frames[index], frames[index + 1]
	local alpha = exact - index
	local turn = (b.Yaw - a.Yaw + math.pi) % (2 * math.pi) - math.pi
	return {
		Position = a.Position:Lerp(b.Position, alpha),
		Yaw = a.Yaw + turn * alpha,
		State = if alpha < 0.5 then a.State else b.State,
	}
end

return table.freeze(GhostCodec)
