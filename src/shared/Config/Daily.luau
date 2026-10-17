--!strict
-- Tägliche Belohnung: ein Kalender mit sieben Tagen, die Belohnungen steigen von Tag zu Tag,
-- Tag 7 ist der besondere. Nach Tag 7 beginnt eine neue Runde. Die Regeln (wann man abholen
-- darf, welcher Tag dran ist) stehen in Gameplay.DailyCore; vergeben wird auf dem Server
-- (ServerScriptService.Shared.Live.Daily).
--
-- Balance: zusammen mit den drei täglichen Aufgaben (Config.Quests) soll ein normaler Spieltag
-- etwa 300 bis 500 Sternenstaub bringen. Der Kalender allein liegt im Schnitt bei rund 125.
-- Keine Sternwesen als Belohnung: so scheitert das Abholen nie am vollen Inventar.

local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)

export type DayDef = {
	Rewards: { RewardCore.Reward },
	Special: boolean?, -- hervorgehoben im Kalender (größere Kachel)
}

local Days: { DayDef } = {
	{ Rewards = { { Kind = "Stardust", Amount = 60 } } },
	{ Rewards = { { Kind = "Stardust", Amount = 80 }, { Kind = "PassPoints", Amount = 20 } } },
	{ Rewards = { { Kind = "Stardust", Amount = 40 }, { Kind = "Capsule", Id = "Normal" } } },
	{ Rewards = { { Kind = "Stardust", Amount = 120 }, { Kind = "PassPoints", Amount = 30 } } },
	{ Rewards = { { Kind = "Stardust", Amount = 150 }, { Kind = "Splinters", Amount = 1 } } },
	{ Rewards = { { Kind = "Stardust", Amount = 180 }, { Kind = "PassPoints", Amount = 40 } } },
	{
		Special = true,
		Rewards = {
			{ Kind = "Capsule", Id = "Meadow" },
			{ Kind = "Stardust", Amount = 250 },
			{ Kind = "PassPoints", Amount = 100 },
		},
	},
}

for index, day in Days do
	for _, reward in day.Rewards do
		assert(RewardCore.valid(reward), `Config.Daily: Belohnung von Tag {index} hat die falsche Form`)
		assert(reward.Kind ~= "Creature", `Config.Daily: Tag {index} darf kein Sternwesen vergeben`)
	end
	table.freeze(day.Rewards)
	table.freeze(day)
end

return table.freeze({
	Days = table.freeze(Days),
	Length = #Days,
})
