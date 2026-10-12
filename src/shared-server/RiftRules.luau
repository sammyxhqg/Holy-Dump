--!strict
-- Wer darf welchen Himmelsriss spielen? Lobby (vor dem Teleport) und Gameplay-Server (bei
-- der Ankunft) prüfen mit derselben Regel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RiftCore = require(Shared.Gameplay.RiftCore)
local Rifts = require(Shared.Config.Rifts)

local Schema = require(script.Parent.Data.Schema)

-- So lange nach Mitternacht (UTC) zählt der Tages-Riss von gestern noch: wer kurz vor dem
-- Wechsel startet, darf seinen Lauf beenden
local DAILY_GRACE = 30 * 60

local RiftRules = {}

-- Sind die Himmelsrisse für diesen Spielstand schon offen? (ein bestimmtes Story-Level geschafft)
function RiftRules.open(data: Schema.PlayerData): boolean
	local progress = data.Levels[Rifts.Requires]
	return progress ~= nil and progress.Completed == true
end

-- Darf dieser Spielstand diesen Riss starten? Liefert sonst den Grund (Locale-Schlüssel).
-- withParty: der Leiter der Party hat den Riss gewählt und frei – dann dürfen alle mit.
function RiftRules.canPlay(
	data: Schema.PlayerData,
	id: unknown,
	now: number,
	withParty: boolean?
): (boolean, string?)
	local parsed = RiftCore.parse(id)
	if not parsed or not RiftCore.plan(id) then
		return false, "rift.error.unknown"
	end
	if withParty then
		return true, nil
	end
	if not RiftRules.open(data) then
		return false, "rift.error.story"
	end
	if parsed.Daily then
		local today = RiftCore.day(now)
		local late = parsed.Day == today - 1 and now - today * 86400 <= DAILY_GRACE
		if parsed.Day ~= today and not late then
			return false, "rift.error.daily"
		end
		return true, nil
	end
	if parsed.Tier > math.max(1, data.Rifts.Unlocked) then
		return false, "rift.error.locked"
	end
	return true, nil
end

return RiftRules
