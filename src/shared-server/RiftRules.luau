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

-- Hat der Server diesen Stufen-Riss dem Spielstand angeboten? Den Seed würfelt nur der
-- Server: entweder steht er gerade im Angebot (offers, nur in der Lobby bekannt) oder er
-- ist das zuletzt gestartete Angebot (Rifts.Ticket, reist im Spielstand mit). Wer sich eine
-- Kennung mit einem leichten Seed selbst zusammensetzt, kommt so nicht hinein.
function RiftRules.offered(data: Schema.PlayerData, id: string, offers: { [number]: string }?): boolean
	if data.Rifts.Ticket == id then
		return true
	end
	local parsed = RiftCore.parse(id)
	return parsed ~= nil and offers ~= nil and offers[parsed.Tier] == id
end

-- Darf dieser Spielstand diesen Riss starten? Liefert sonst den Grund (Locale-Schlüssel).
-- withParty: der Leiter der Party hat den Riss gewählt und frei – dann dürfen alle mit.
-- offers: die Angebote der Lobby (RiftPortalService) – sonst zählt nur Rifts.Ticket.
function RiftRules.canPlay(
	data: Schema.PlayerData,
	id: unknown,
	now: number,
	withParty: boolean?,
	offers: { [number]: string }?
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
	-- (Tages-Riss oben: sein Seed folgt ohnehin aus dem Datum)
	if not RiftRules.offered(data, id :: string, offers) then
		return false, "rift.error.unknown"
	end
	return true, nil
end

return RiftRules
