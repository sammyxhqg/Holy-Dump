--!strict
-- Erfolge: langfristige Ziele in Gruppen, teils in Stufen (I, II, III als eigene Einträge).
-- Wer einen Erfolg erreicht, holt sich im Menü seine Belohnung ab: Sternenstaub, eine Kapsel
-- oder einen Titel (tragbar wie die Titel aus dem Sternenkatalog).
--
-- Woran ein Erfolg gemessen wird – genau eines von beiden:
--   Stat   Zähler aus den Fortschritts-Meldungen (ServerScriptService.Shared.Progress); er
--          läuft erst ab Phase 8 mit (Spielstand Live.Achievements.Stats)
--   Check  Wert, der direkt aus dem Spielstand gelesen wird (Gameplay.AchievementCore, Checks) –
--          so bekommen auch Spieler, die schon lange dabei sind, was sie längst geschafft haben
--
-- Neuer Erfolg: Eintrag in List, Name in Locale.Parts.Daily ("achievement.<Id>"), bei einem
-- Titel zusätzlich "title.<Id>" und "title.name.<Id>".
--   Goal     ab diesem Wert ist der Erfolg erreicht
--   DescKey  Beschreibung; ein %d darin wird durch Goal ersetzt
--   TitleId  Titel als Belohnung ({ Kind = "Title" })
--   Reward   weitere Belohnung (Gameplay.RewardCore), kein Sternwesen
--   BadgeId  Roblox-Badge zum Erfolg. 0 = noch keins: die Badges legt der Besitzer im Creator
--            Hub an (Monetarisierung > Badges) und trägt hier die Id ein. Wer den Erfolg
--            schon hat, bekommt das Badge beim nächsten Besuch nachgereicht.
--
-- Nicht doppelt: "so viele verschiedene Sternwesen entdeckt" belohnt schon der Sternenkatalog
-- (Config.Trading, Milestones).

local RankCore = require(script.Parent.Parent.Gameplay.RankCore)
local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)
local Rifts = require(script.Parent.Rifts)

export type AchievementDef = {
	Id: string,
	Group: string,
	Stat: string?,
	Check: string?,
	Goal: number,
	DescKey: string,
	TitleId: string?,
	Reward: RewardCore.Reward?,
	BadgeId: number,
}

local function dust(amount: number): RewardCore.Reward
	return { Kind = "Stardust", Amount = amount }
end

local function capsule(id: string, amount: number?): RewardCore.Reward
	return { Kind = "Capsule", Id = id, Amount = amount }
end

-- Gruppen in der Reihenfolge des Menüs (Icon: Schlüssel in Config.Icons, Accent: Theme.Colors)
local Groups: { { Id: string, Icon: string, Accent: string } } = {
	{ Id = "Story", Icon = "Map", Accent = "Star" },
	{ Id = "Collection", Icon = "Creature", Accent = "Pink" },
	{ Id = "Rifts", Icon = "Rift", Accent = "Violet" },
	{ Id = "Arena", Icon = "Arena", Accent = "Coral" },
	{ Id = "Island", Icon = "Island", Accent = "Mint" },
	{ Id = "Friends", Icon = "Friends", Accent = "Pink" },
	{ Id = "Events", Icon = "Gift", Accent = "Cyan" },
	{ Id = "Habit", Icon = "Calendar", Accent = "Brass" },
}

local List: { AchievementDef } = {
	-- Story ---------------------------------------------------------------------------
	{
		Id = "FirstSteps",
		Group = "Story",
		Check = "LevelsDone",
		Goal = 1,
		DescKey = "achievement.desc.Level.one",
		Reward = dust(100),
		BadgeId = 0,
	},
	{
		Id = "Wanderer",
		Group = "Story",
		Check = "LevelsDone",
		Goal = 5,
		DescKey = "achievement.desc.Levels",
		Reward = dust(250),
		BadgeId = 0,
	},
	{
		Id = "ShardHunter",
		Group = "Story",
		Check = "Shards",
		Goal = 12,
		DescKey = "achievement.desc.Shards",
		Reward = capsule("Normal"),
		BadgeId = 0,
	},
	{
		Id = "SecretSeeker",
		Group = "Story",
		Check = "Secrets",
		Goal = 1,
		DescKey = "achievement.desc.Secret",
		TitleId = "SecretSeeker",
		BadgeId = 0,
	},
	{
		Id = "Shadowbreaker",
		Group = "Story",
		Check = "BossDone",
		Goal = 1,
		DescKey = "achievement.desc.Boss",
		TitleId = "Shadowbreaker",
		Reward = dust(300),
		BadgeId = 0,
	},
	{
		Id = "MeadowHero",
		Group = "Story",
		Check = "World1",
		Goal = 100,
		DescKey = "achievement.desc.World1",
		TitleId = "MeadowHero",
		Reward = capsule("Meadow", 2),
		BadgeId = 0,
	},
	{
		Id = "Dust1",
		Group = "Story",
		Stat = "StardustEarned",
		Goal = 5000,
		DescKey = "achievement.desc.Stardust",
		Reward = dust(300),
		BadgeId = 0,
	},
	{
		Id = "Dust2",
		Group = "Story",
		Stat = "StardustEarned",
		Goal = 50000,
		DescKey = "achievement.desc.Stardust",
		TitleId = "Dustcatcher",
		BadgeId = 0,
	},

	-- Sammlung ------------------------------------------------------------------------
	{
		Id = "Capsules1",
		Group = "Collection",
		Check = "CapsulesOpened",
		Goal = 10,
		DescKey = "achievement.desc.Capsules",
		Reward = capsule("Normal"),
		BadgeId = 0,
	},
	{
		Id = "Capsules2",
		Group = "Collection",
		Check = "CapsulesOpened",
		Goal = 100,
		DescKey = "achievement.desc.Capsules",
		TitleId = "CapsuleFan",
		Reward = capsule("Meadow"),
		BadgeId = 0,
	},
	{
		Id = "Capsules3",
		Group = "Collection",
		Check = "CapsulesOpened",
		Goal = 500,
		DescKey = "achievement.desc.Capsules",
		TitleId = "CapsuleMaster",
		Reward = dust(1000),
		BadgeId = 0,
	},
	{
		Id = "Forge1",
		Group = "Collection",
		Check = "Forges",
		Goal = 5,
		DescKey = "achievement.desc.Forges",
		Reward = dust(250),
		BadgeId = 0,
	},
	{
		Id = "Forge2",
		Group = "Collection",
		Check = "Forges",
		Goal = 30,
		DescKey = "achievement.desc.Forges",
		TitleId = "Starsmith",
		BadgeId = 0,
	},
	{
		Id = "Trade1",
		Group = "Collection",
		Check = "Trades",
		Goal = 1,
		DescKey = "achievement.desc.Trade.one",
		Reward = dust(150),
		BadgeId = 0,
	},
	{
		Id = "Trade2",
		Group = "Collection",
		Check = "Trades",
		Goal = 20,
		DescKey = "achievement.desc.Trades",
		TitleId = "Trader",
		BadgeId = 0,
	},

	-- Himmelsrisse --------------------------------------------------------------------
	{
		Id = "Rift1",
		Group = "Rifts",
		Check = "RiftRuns",
		Goal = 1,
		DescKey = "achievement.desc.Rift.one",
		Reward = dust(150),
		BadgeId = 0,
	},
	{
		Id = "Rift2",
		Group = "Rifts",
		Check = "RiftRuns",
		Goal = 25,
		DescKey = "achievement.desc.Rifts",
		Reward = capsule("Between"),
		BadgeId = 0,
	},
	{
		Id = "Rift3",
		Group = "Rifts",
		Check = "RiftRuns",
		Goal = 100,
		DescKey = "achievement.desc.Rifts",
		TitleId = "Riftwalker",
		BadgeId = 0,
	},
	{
		Id = "RiftFlawless",
		Group = "Rifts",
		Check = "RiftFlawless",
		Goal = 10,
		DescKey = "achievement.desc.RiftFlawless",
		Reward = { Kind = "Splinters", Amount = 2 },
		BadgeId = 0,
	},
	{
		Id = "Guardian",
		Group = "Rifts",
		Check = "Guardians",
		Goal = 1,
		DescKey = "achievement.desc.Guardian.one",
		TitleId = "Wardenbane",
		Reward = capsule("Between"),
		BadgeId = 0,
	},
	{
		Id = "RiftTop",
		Group = "Rifts",
		Check = "RiftTop",
		Goal = Rifts.MaxTier,
		DescKey = "achievement.desc.RiftTop",
		TitleId = "SkyStormer",
		BadgeId = 0,
	},

	-- Arena ---------------------------------------------------------------------------
	{
		Id = "Arena1",
		Group = "Arena",
		Check = "ArenaMatches",
		Goal = 1,
		DescKey = "achievement.desc.ArenaMatch.one",
		Reward = dust(150),
		BadgeId = 0,
	},
	{
		Id = "Arena2",
		Group = "Arena",
		Check = "ArenaMatches",
		Goal = 100,
		DescKey = "achievement.desc.ArenaMatches",
		Reward = dust(600),
		BadgeId = 0,
	},
	{
		Id = "ArenaWins",
		Group = "Arena",
		Check = "ArenaWins",
		Goal = 10,
		DescKey = "achievement.desc.ArenaWins",
		TitleId = "ArenaStar",
		BadgeId = 0,
	},
	{
		Id = "Sharpshooter",
		Group = "Arena",
		Stat = "ArenaHit",
		Goal = 100,
		DescKey = "achievement.desc.ArenaHits",
		Reward = dust(400),
		BadgeId = 0,
	},
	{
		Id = "TimeHunter",
		Group = "Arena",
		Check = "TrialLevels",
		Goal = 5,
		DescKey = "achievement.desc.Trials",
		Reward = dust(300),
		BadgeId = 0,
	},
	{
		Id = "Galaxy",
		Group = "Arena",
		Check = "ArenaPeak",
		Goal = RankCore.galaxyPoints(),
		DescKey = "achievement.desc.Galaxy",
		TitleId = "Galactic",
		BadgeId = 0,
	},

	-- Himmelsinsel --------------------------------------------------------------------
	{
		Id = "Visitor",
		Group = "Island",
		Stat = "IslandVisit",
		Goal = 5,
		DescKey = "achievement.desc.IslandVisits",
		Reward = dust(150),
		BadgeId = 0,
	},
	{
		Id = "Gardener",
		Group = "Island",
		Stat = "IslandCollect",
		Goal = 5000,
		DescKey = "achievement.desc.IslandCollect",
		Reward = dust(400),
		BadgeId = 0,
	},
	{
		Id = "Islander",
		Group = "Island",
		Check = "IslandLevel",
		Goal = 3,
		DescKey = "achievement.desc.IslandLevel",
		TitleId = "Islander",
		BadgeId = 0,
	},
	{
		Id = "Host",
		Group = "Island",
		Check = "IslandLikes",
		Goal = 10,
		DescKey = "achievement.desc.IslandLikes",
		TitleId = "Host",
		BadgeId = 0,
	},

	-- Freunde -------------------------------------------------------------------------
	{
		Id = "Friend1",
		Group = "Friends",
		Stat = "FriendPlayed",
		Goal = 1,
		DescKey = "achievement.desc.Friend.one",
		Reward = dust(100),
		BadgeId = 0,
	},
	{
		Id = "Friend2",
		Group = "Friends",
		Stat = "FriendPlayed",
		Goal = 7,
		DescKey = "achievement.desc.Friends",
		TitleId = "StarFriend",
		BadgeId = 0,
	},
	{
		Id = "Coop1",
		Group = "Friends",
		Check = "CoopLevels",
		Goal = 5,
		DescKey = "achievement.desc.Coop",
		Reward = capsule("Normal"),
		BadgeId = 0,
	},
	{
		Id = "Coop2",
		Group = "Friends",
		Check = "CoopLevels",
		Goal = 25,
		DescKey = "achievement.desc.Coop",
		TitleId = "TeamStar",
		BadgeId = 0,
	},
	{
		Id = "Inviter",
		Group = "Friends",
		Check = "Invited",
		Goal = 1,
		DescKey = "achievement.desc.Invite.one",
		Reward = dust(150),
		BadgeId = 0,
	},

	-- Events --------------------------------------------------------------------------
	{
		Id = "Star1",
		Group = "Events",
		Stat = "ShootingStar",
		Goal = 1,
		DescKey = "achievement.desc.ShootingStar.one",
		Reward = dust(100),
		BadgeId = 0,
	},
	{
		Id = "Star2",
		Group = "Events",
		Stat = "ShootingStar",
		Goal = 25,
		DescKey = "achievement.desc.ShootingStars",
		TitleId = "StarCatcher",
		BadgeId = 0,
	},
	{
		Id = "Raid1",
		Group = "Events",
		Stat = "RaidJoined",
		Goal = 1,
		DescKey = "achievement.desc.Raid.one",
		Reward = dust(150),
		BadgeId = 0,
	},
	{
		Id = "Raid2",
		Group = "Events",
		Stat = "RaidWon",
		Goal = 5,
		DescKey = "achievement.desc.RaidWins",
		TitleId = "Lightbringer",
		BadgeId = 0,
	},

	-- Dranbleiben ---------------------------------------------------------------------
	{
		Id = "Daily7",
		Group = "Habit",
		Check = "DailyTotal",
		Goal = 7,
		DescKey = "achievement.desc.Daily",
		Reward = capsule("Normal"),
		BadgeId = 0,
	},
	{
		Id = "Daily30",
		Group = "Habit",
		Check = "DailyTotal",
		Goal = 30,
		DescKey = "achievement.desc.Daily",
		TitleId = "Regular",
		BadgeId = 0,
	},
	{
		Id = "Quests25",
		Group = "Habit",
		Check = "QuestsDone",
		Goal = 25,
		DescKey = "achievement.desc.Quests",
		Reward = dust(300),
		BadgeId = 0,
	},
	{
		Id = "Quests150",
		Group = "Habit",
		Check = "QuestsDone",
		Goal = 150,
		DescKey = "achievement.desc.Quests",
		TitleId = "QuestHero",
		BadgeId = 0,
	},
}

local groupIds: { [string]: boolean } = {}
for _, group in Groups do
	groupIds[group.Id] = true
	table.freeze(group)
end

local byId: { [string]: AchievementDef } = {}
for _, def in List do
	assert(not byId[def.Id], `Config.Achievements: Erfolg doppelt: {def.Id}`)
	assert(groupIds[def.Group], `Config.Achievements: {def.Id} hat eine unbekannte Gruppe`)
	assert((def.Stat == nil) ~= (def.Check == nil), `Config.Achievements: {def.Id} braucht Stat oder Check`)
	if def.Reward then
		assert(
			RewardCore.valid(def.Reward),
			`Config.Achievements: Belohnung von {def.Id} hat die falsche Form`
		)
		assert(def.Reward.Kind ~= "Creature", `Config.Achievements: {def.Id} darf kein Sternwesen vergeben`)
	end
	byId[def.Id] = table.freeze(def)
end

return table.freeze({
	Groups = table.freeze(Groups),
	List = table.freeze(List),
	ById = table.freeze(byId),
})
