--!strict
-- Freunde: kleiner Bonus fürs gemeinsame Spielen und eine einmalige Belohnung für eine
-- Einladung, der ein neuer Spieler gefolgt ist. Bewusst klein gehalten und gedeckelt, damit
-- sich nichts davon mit Zweit-Konten ernten lässt. Vergeben wird auf dem Server
-- (ServerScriptService.Shared.Live.Social).

local RewardCore = require(script.Parent.Parent.Gameplay.RewardCore)

local Social = {
	-- Freunde-Bonus: einmal pro UTC-Tag, wenn ein Roblox-Freund auf demselben Server spielt
	FriendBonus = {
		{ Kind = "Stardust", Amount = 40 },
		{ Kind = "PassPoints", Amount = 20 },
	} :: { RewardCore.Reward },

	Invite = {
		-- Belohnung für den, der eingeladen hat – je neuem Spieler einmal, insgesamt höchstens Max
		Inviter = {
			{ Kind = "Stardust", Amount = 150 },
			{ Kind = "PassPoints", Amount = 50 },
		} :: { RewardCore.Reward },
		Max = 10,
		-- Willkommensgeschenk für den neuen Spieler
		Welcome = {
			{ Kind = "Stardust", Amount = 100 },
		} :: { RewardCore.Reward },
		-- Als "neu" gilt, wer höchstens so viele Sekunden gespielt hat
		NewPlayTime = 15 * 60,
	},

	-- Community: wer der Roblox-Gruppe des Spiels beitritt, bekommt einmal ein Geschenk – mit
	-- Titel und Spur, die es nur hier gibt. Geprüft wird beim Laden und auf Knopfdruck im Logbuch.
	Community = {
		GroupId = 771496583,
		Rewards = {
			{ Kind = "Stardust", Amount = 500 },
			{ Kind = "Capsule", Id = "Meadow" },
			{ Kind = "Cosmetic", Id = "CmTitleStarFriend" },
			{ Kind = "Cosmetic", Id = "CmTrailCommunity" },
		} :: { RewardCore.Reward },
		Cooldown = 8, -- Sekunden zwischen zwei Prüfungen auf Knopfdruck
	},
}

for _, list in { Social.FriendBonus, Social.Invite.Inviter, Social.Invite.Welcome, Social.Community.Rewards } do
	for _, reward in list do
		assert(RewardCore.valid(reward), "Config.Social: eine Belohnung hat die falsche Form")
		assert(reward.Kind ~= "Creature", "Config.Social: keine Sternwesen als Belohnung")
	end
end

return table.freeze(Social)
