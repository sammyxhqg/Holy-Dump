--!strict
-- Tägliche Belohnung auf dem Server: prüft, ob heute (UTC) schon abgeholt wurde, hakt den
-- Kalendertag ab und vergibt seine Belohnungen. Regeln: Shared.Gameplay.DailyCore,
-- Belohnungen: Shared.Config.Daily.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Daily)
local DailyCore = require(Shared.Gameplay.DailyCore)
local LiveCore = require(Shared.Gameplay.LiveCore)

local SharedServer = script.Parent.Parent
local Analytics = require(SharedServer.Analytics)
local DataService = require(SharedServer.Data.DataService)
local Progress = require(SharedServer.Progress)
local Rewards = require(SharedServer.Rewards)
local Schema = require(SharedServer.Data.Schema)

local Outbox = require(script.Parent.Outbox)

local Daily = {}

function Daily.claim(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local today = LiveCore.dayKey(os.time())
	if not DailyCore.canClaim(data.Live.Daily, today) then
		-- (der Client zeigt den Knopf dann gar nicht; hier landet nur ein veralteter Klick)
		Outbox.changed(player)
		return
	end
	local def = Config.Days[DailyCore.nextDay(data.Live.Daily)]
	if not Rewards.canTake(player, def.Rewards) then
		return Outbox.fail(player, "reward.full")
	end

	-- erst abhaken, dann vergeben: zwei Klicks kurz nacheinander bringen nichts doppelt
	local day: number? = nil
	DataService.update(player, function(current)
		day = DailyCore.claim(current.Live.Daily, today)
	end)
	if not day then
		return
	end
	local granted = Rewards.grantAll(player, Config.Days[day].Rewards, "Daily")
	Progress.report(player, "DailyClaimed")
	Analytics.custom(player, "DailyClaimed", day, { "Day" .. day })
	Outbox.send(player, { Type = "Claimed", What = "Daily", Day = day, Rewards = granted })
	Outbox.changed(player)
end

-- Stand fürs Menü
function Daily.view(data: Schema.PlayerData, now: number): { [string]: any }
	local view = DailyCore.view(data.Live.Daily, LiveCore.dayKey(now))
	return {
		CanClaim = view.CanClaim,
		Next = view.Next,
		Claimed = view.Claimed,
		Streak = view.Streak,
		Total = data.Live.Daily.Total,
	}
end

return Daily
