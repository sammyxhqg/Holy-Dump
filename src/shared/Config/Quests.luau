--!strict
-- Aufgaben: ein Pool täglicher und ein Pool wöchentlicher Aufgaben. Jeder Spieler bekommt
-- daraus jeden Tag DailyCount und jede Woche WeeklyCount (Gameplay.QuestCore würfelt aus
-- UserId und Tag bzw. Woche – immer gleich, egal auf welchem Server). Gewechselt wird um
-- Mitternacht UTC bzw. montags.
--
-- Neue Aufgabe: ein Eintrag in Daily oder Weekly, mehr nicht.
--   Id       eindeutig über beide Pools (steht im Spielstand – nie umbenennen)
--   Stat     Meldung aus ServerScriptService.Shared.Progress (nur dort gelistete Namen)
--   Goal     so oft bzw. so viel
--   Detail   optional: zählt nur Meldungen mit genau diesem Detail (z. B. Modus "CometChase")
--   TextKey  Text der Aufgabe; ein %d darin wird durch Goal ersetzt
--   Rewards  Belohnungen (Gameplay.RewardCore); immer Sternenpass-Punkte, nie Sternwesen
--   Weight   wie oft die Aufgabe gewürfelt wird (im Verhältnis zu den anderen)
--   Needs    optional: nur für Spieler, bei denen dieser Schalter stimmt (was er bedeutet,
--            steht in ServerScriptService.Shared.Live.Quests, flags) – so bekommt niemand
--            eine Aufgabe, die er noch gar nicht lösen kann. "Halloween" / "HalloweenRift"
--            stimmen nur im Zeitraum der Kürbisnacht (Config.Halloween).
--
-- Balance: tägliche Aufgaben je 60 Sternenpass-Punkte und 60 bis 120 Sternenstaub (drei am
-- Tag: rund 270), wöchentliche je 250 Punkte und etwa 300 Sternenstaub (fünf pro Woche: rund
-- 1500) plus WeeklyBonus (eine Kapsel), wenn alle fünf geschafft sind.

local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)

export type QuestDef = {
	Id: string,
	Stat: string,
	Goal: number,
	Detail: string?,
	TextKey: string,
	Rewards: { RewardCore.Reward },
	Weight: number,
	Needs: string?,
}

local DAILY_POINTS = 60
local WEEKLY_POINTS = 250

-- Belohnung einer täglichen Aufgabe: Sternenstaub, Punkte, manchmal eine Kapsel
local function daily(stardust: number, capsule: string?): { RewardCore.Reward }
	local rewards: { RewardCore.Reward } = {
		{ Kind = "Stardust", Amount = stardust },
		{ Kind = "PassPoints", Amount = DAILY_POINTS },
	}
	if capsule then
		table.insert(rewards, { Kind = "Capsule", Id = capsule })
	end
	return rewards
end

local function weekly(stardust: number, capsule: string?): { RewardCore.Reward }
	local rewards: { RewardCore.Reward } = {
		{ Kind = "Stardust", Amount = stardust },
		{ Kind = "PassPoints", Amount = WEEKLY_POINTS },
	}
	if capsule then
		table.insert(rewards, { Kind = "Capsule", Id = capsule })
	end
	return rewards
end

-- Kürbislichter obendrauf (Aufgaben der Kürbisnacht; Währung aus Config.Events.Currencies)
local function pumpkin(rewards: { RewardCore.Reward }, amount: number): { RewardCore.Reward }
	table.insert(rewards, { Kind = "Currency", Id = "Pumpkin", Amount = amount })
	return rewards
end

local Daily: { QuestDef } = {
	-- Story
	{
		Id = "D_Levels2",
		Stat = "LevelDone",
		Goal = 2,
		TextKey = "quest.LevelDone",
		Rewards = daily(90),
		Weight = 10,
	},
	{
		Id = "D_Shards2",
		Stat = "ShardFound",
		Goal = 2,
		TextKey = "quest.Shards",
		Rewards = daily(100),
		Weight = 6,
		Needs = "Shards",
	},
	{
		Id = "D_Stardust300",
		Stat = "StardustEarned",
		Goal = 300,
		TextKey = "quest.Stardust",
		Rewards = daily(80),
		Weight = 10,
	},
	{
		Id = "D_Stardust600",
		Stat = "StardustEarned",
		Goal = 600,
		TextKey = "quest.Stardust",
		Rewards = daily(110),
		Weight = 5,
	},
	{
		Id = "D_Play15",
		Stat = "PlayMinutes",
		Goal = 15,
		TextKey = "quest.Play",
		Rewards = daily(60),
		Weight = 6,
	},
	-- Himmelsrisse
	{
		Id = "D_Rift1",
		Stat = "RiftDone",
		Goal = 1,
		TextKey = "quest.RiftDone.one",
		Rewards = daily(90),
		Weight = 9,
		Needs = "Rift",
	},
	{
		Id = "D_Rift2",
		Stat = "RiftDone",
		Goal = 2,
		TextKey = "quest.RiftDone",
		Rewards = daily(120),
		Weight = 5,
		Needs = "Rift",
	},
	{
		Id = "D_RiftDaily",
		Stat = "RiftDaily",
		Goal = 1,
		TextKey = "quest.RiftDaily.one",
		Rewards = daily(90),
		Weight = 7,
		Needs = "Rift",
	},
	{
		Id = "D_RiftFlawless",
		Stat = "RiftFlawless",
		Goal = 1,
		TextKey = "quest.RiftFlawless.one",
		Rewards = daily(110, "Normal"),
		Weight = 3,
		Needs = "Rift",
	},
	-- Sammlung
	{
		Id = "D_Capsule1",
		Stat = "CapsuleOpened",
		Goal = 1,
		TextKey = "quest.Capsule.one",
		Rewards = daily(70),
		Weight = 8,
	},
	{
		Id = "D_Forge1",
		Stat = "Forged",
		Goal = 1,
		TextKey = "quest.Forge.one",
		Rewards = daily(80),
		Weight = 4,
		Needs = "Forge",
	},
	-- Himmelsinsel
	{
		Id = "D_IslandVisit",
		Stat = "IslandVisit",
		Goal = 1,
		TextKey = "quest.IslandVisit.one",
		Rewards = daily(70),
		Weight = 6,
		Needs = "Island",
	},
	{
		Id = "D_IslandCollect",
		Stat = "IslandCollect",
		Goal = 100,
		TextKey = "quest.IslandCollect",
		Rewards = daily(60),
		Weight = 6,
		Needs = "IslandYield",
	},
	{
		Id = "D_IslandLike",
		Stat = "IslandLike",
		Goal = 1,
		TextKey = "quest.IslandLike.one",
		Rewards = daily(60),
		Weight = 4,
		Needs = "Island",
	},
	-- Arena
	{
		Id = "D_Arena2",
		Stat = "ArenaMatch",
		Goal = 2,
		TextKey = "quest.ArenaMatch",
		Rewards = daily(100),
		Weight = 7,
		Needs = "Arena",
	},
	{
		-- (Id aus der ersten Arena behalten: laufende Aufgaben in Spielständen bleiben gültig)
		Id = "D_ArenaRace",
		Stat = "ArenaMatch",
		Detail = "CometChase",
		Goal = 1,
		TextKey = "quest.ArenaComet.one",
		Rewards = daily(80),
		Weight = 5,
		Needs = "Arena",
	},
	{
		Id = "D_ArenaHit5",
		Stat = "ArenaHit",
		Goal = 5,
		TextKey = "quest.ArenaHit",
		Rewards = daily(90),
		Weight = 4,
		Needs = "Arena",
	},
	{
		Id = "D_Trial1",
		Stat = "TrialDone",
		Goal = 1,
		TextKey = "quest.Trial.one",
		Rewards = daily(80),
		Weight = 5,
		Needs = "Trial",
	},
	-- Freunde (nur für Spieler, die schon einmal mit einem Freund gespielt haben)
	{
		Id = "D_Coop1",
		Stat = "CoopLevel",
		Goal = 1,
		TextKey = "quest.Coop.one",
		Rewards = daily(100),
		Weight = 4,
		Needs = "Friend",
	},
	-- Kürbisnacht (Halloween): nur im Zeitraum des Events gewürfelt, geben Kürbislichter dazu.
	-- Hohe Gewichte: an den meisten Tagen ist eine dabei.
	{
		Id = "D_HwLights",
		Stat = "PumpkinLight",
		Goal = 15,
		TextKey = "quest.HwLights",
		Rewards = pumpkin(daily(70), 15),
		Weight = 20,
		Needs = "Halloween",
	},
	{
		Id = "D_HwLevels2",
		Stat = "LevelDone",
		Goal = 2,
		TextKey = "quest.LevelDone",
		Rewards = pumpkin(daily(90), 15),
		Weight = 20,
		Needs = "Halloween",
	},
	{
		Id = "D_HwRift1",
		Stat = "RiftDone",
		Goal = 1,
		TextKey = "quest.RiftDone.one",
		Rewards = pumpkin(daily(90), 20),
		Weight = 20,
		Needs = "HalloweenRift",
	},
}

local Weekly: { QuestDef } = {
	-- Story
	{
		Id = "W_Levels8",
		Stat = "LevelDone",
		Goal = 8,
		TextKey = "quest.LevelDone",
		Rewards = weekly(300),
		Weight = 10,
	},
	{
		Id = "W_Stardust3000",
		Stat = "StardustEarned",
		Goal = 3000,
		TextKey = "quest.Stardust",
		Rewards = weekly(300),
		Weight = 10,
	},
	{
		Id = "W_Boss",
		Stat = "BossDown",
		Goal = 1,
		TextKey = "quest.Boss.one",
		Rewards = weekly(350),
		Weight = 4,
		Needs = "Boss",
	},
	-- Himmelsrisse
	{
		Id = "W_Rift6",
		Stat = "RiftDone",
		Goal = 6,
		TextKey = "quest.RiftDone",
		Rewards = weekly(320),
		Weight = 9,
		Needs = "Rift",
	},
	{
		Id = "W_RiftFlawless2",
		Stat = "RiftFlawless",
		Goal = 2,
		TextKey = "quest.RiftFlawless",
		Rewards = weekly(320),
		Weight = 5,
		Needs = "Rift",
	},
	{
		Id = "W_RiftDaily3",
		Stat = "RiftDaily",
		Goal = 3,
		TextKey = "quest.RiftDaily",
		Rewards = weekly(300),
		Weight = 6,
		Needs = "Rift",
	},
	{
		Id = "W_Guardian",
		Stat = "GuardianDown",
		Goal = 1,
		TextKey = "quest.Guardian.one",
		Rewards = weekly(350),
		Weight = 4,
		Needs = "Guardian",
	},
	-- Sammlung
	{
		Id = "W_Capsules5",
		Stat = "CapsuleOpened",
		Goal = 5,
		TextKey = "quest.Capsule",
		Rewards = weekly(280),
		Weight = 8,
	},
	{
		Id = "W_Forge2",
		Stat = "Forged",
		Goal = 2,
		TextKey = "quest.Forge",
		Rewards = weekly(280),
		Weight = 5,
		Needs = "Forge",
	},
	{
		Id = "W_Trade",
		Stat = "TradeDone",
		Goal = 1,
		TextKey = "quest.Trade.one",
		Rewards = weekly(250),
		Weight = 4,
		Needs = "Trade",
	},
	-- Himmelsinsel
	{
		Id = "W_Islands3",
		Stat = "IslandVisit",
		Goal = 3,
		TextKey = "quest.IslandVisit",
		Rewards = weekly(260),
		Weight = 6,
		Needs = "Island",
	},
	{
		Id = "W_IslandCollect",
		Stat = "IslandCollect",
		Goal = 800,
		TextKey = "quest.IslandCollect",
		Rewards = weekly(260),
		Weight = 6,
		Needs = "IslandYield",
	},
	-- Arena
	{
		Id = "W_Arena6",
		Stat = "ArenaMatch",
		Goal = 6,
		TextKey = "quest.ArenaMatch",
		Rewards = weekly(320),
		Weight = 7,
		Needs = "Arena",
	},
	{
		Id = "W_ArenaWinRace",
		Stat = "ArenaWin",
		Detail = "MoonBall",
		Goal = 1,
		TextKey = "quest.ArenaWinMoon.one",
		Rewards = weekly(330),
		Weight = 4,
		Needs = "Arena",
	},
	{
		Id = "W_ArenaWin2",
		Stat = "ArenaWin",
		Goal = 2,
		TextKey = "quest.ArenaWin",
		Rewards = weekly(350),
		Weight = 4,
		Needs = "Arena",
	},
	{
		Id = "W_Trials3",
		Stat = "TrialDone",
		Goal = 3,
		TextKey = "quest.Trial",
		Rewards = weekly(300),
		Weight = 5,
		Needs = "Trial",
	},
	{
		Id = "W_TrialBest",
		Stat = "TrialBest",
		Goal = 1,
		TextKey = "quest.TrialBest.one",
		Rewards = weekly(300),
		Weight = 4,
		Needs = "Trial",
	},
	-- Dranbleiben
	{
		Id = "W_Daily5",
		Stat = "DailyClaimed",
		Goal = 5,
		TextKey = "quest.DailyClaim",
		Rewards = weekly(280),
		Weight = 7,
	},
	{
		Id = "W_Quests10",
		Stat = "QuestDone",
		Goal = 10,
		TextKey = "quest.QuestDone",
		Rewards = weekly(300),
		Weight = 7,
	},
	-- Freunde
	{
		Id = "W_Coop3",
		Stat = "CoopLevel",
		Goal = 3,
		TextKey = "quest.Coop",
		Rewards = weekly(320),
		Weight = 4,
		Needs = "Friend",
	},
	-- Kürbisnacht (Halloween)
	{
		Id = "W_HwLights",
		Stat = "PumpkinLight",
		Goal = 90,
		TextKey = "quest.HwLights",
		Rewards = pumpkin(weekly(280), 50),
		Weight = 22,
		Needs = "Halloween",
	},
	{
		Id = "W_HwCapsules3",
		Stat = "CapsuleOpened",
		Detail = "Halloween",
		Goal = 3,
		TextKey = "quest.HwCapsules",
		Rewards = pumpkin(weekly(280), 40),
		Weight = 16,
		Needs = "Halloween",
	},
	{
		Id = "W_HwRifts5",
		Stat = "RiftDone",
		Goal = 5,
		TextKey = "quest.RiftDone",
		Rewards = pumpkin(weekly(320), 60),
		Weight = 20,
		Needs = "HalloweenRift",
	},
}

-- Wochenbonus: alle Wochenaufgaben geschafft
local WeeklyBonus: { RewardCore.Reward } = {
	{ Kind = "Capsule", Id = "Meadow" },
}

local byId: { [string]: QuestDef } = {}
local kindOf: { [string]: string } = {}
for kind, pool in { Daily = Daily, Weekly = Weekly } do
	for _, def in pool do
		assert(not byId[def.Id], `Config.Quests: Aufgabe doppelt: {def.Id}`)
		assert(
			def.Goal >= 1 and def.Weight >= 0,
			`Config.Quests: {def.Id} hat ein ungültiges Ziel oder Gewicht`
		)
		for _, reward in def.Rewards do
			assert(RewardCore.valid(reward), `Config.Quests: Belohnung von {def.Id} hat die falsche Form`)
			assert(reward.Kind ~= "Creature", `Config.Quests: {def.Id} darf kein Sternwesen vergeben`)
		end
		byId[def.Id] = table.freeze(def)
		kindOf[def.Id] = kind
	end
end

return table.freeze({
	Daily = table.freeze(Daily),
	Weekly = table.freeze(Weekly),
	ById = table.freeze(byId),
	KindOf = table.freeze(kindOf), -- Aufgabe -> "Daily" | "Weekly"
	-- So viele Aufgaben bekommt jeder Spieler pro Tag bzw. Woche
	DailyCount = 3,
	WeeklyCount = 5,
	WeeklyBonus = table.freeze(WeeklyBonus),
})
