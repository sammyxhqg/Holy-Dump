--!strict
-- Fortschritts-Meldungen: Services sagen hier, was ein Spieler gerade getan hat; Aufgaben,
-- Erfolge und der Sternenpass hören zu. So kennt kein Spiel-Service die Aufgaben – und eine
-- neue Aufgabe braucht nur einen Eintrag im Pool.
--
--   Progress.report(player, stat, amount?, detail?)
--   Progress.Reported   Signal (player, stat, amount, detail)
--
-- Stats (amount = 1, wenn nicht anders genannt; detail in Klammern):
--   LevelDone (Level-Id)          Story-Level geschafft          LevelFirst (Level-Id)  zum ersten Mal
--   ShardFound                    Kometenscherbe gefunden         SecretFound            Geheimausgang
--   BossDown                      Umbra besiegt                   StardustEarned (amount) im Level oder Riss gesammelt
--   RiftDone (Stufe)              Himmelsriss geschafft           RiftFlawless           ohne Scheitern
--   RiftDaily                     Tages-Riss gespielt             GuardianDown           Riss-Wächter besiegt
--   CapsuleOpened (Kapsel-Id)     Kapsel geöffnet                 NovaFound              Supernova gezogen
--   Forged                        Sternwesen verschmolzen         TradeDone              Tausch abgeschlossen
--   IslandVisit                   fremde Insel besucht            IslandCollect (amount) Sternenstaub der Insel
--   IslandLike                    Insel geliked                   CoopLevel              Level mit Party geschafft
--   ArenaMatch (Modus)            Match zu Ende gespielt          ArenaWin (Modus)       gewonnen
--   ArenaHit                      Gegner mit dem Sternenschuss getroffen
--   TrialDone (Level-Id)          Zeitjagd geschafft              TrialBest              neue eigene Bestzeit
--   ShootingStar                  Sternschnuppe erreicht          RaidJoined             am Nox-Raid teilgenommen
--   RaidWon                       Nox-Raid gewonnen               DailyClaimed           tägliche Belohnung abgeholt
--   QuestDone                     Aufgabe abgeschlossen           FriendPlayed           mit einem Freund gespielt
--   PlayMinutes (amount)          gespielte Minuten               PumpkinLight (amount)  Kürbislichter gefunden (Lobby)
-- RaidJoined nennt als detail die Beitragsstufe ("Bronze" | "Silver" | "Gold").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared").Util.Signal)

local Progress = {}

Progress.Reported = Signal.new() :: Signal.Signal<Player, string, number, string?>

function Progress.report(player: Player, stat: string, amount: number?, detail: string?)
	local count = amount or 1
	-- (NaN und unendlich landeten sonst in Aufgaben- und Erfolgs-Zählern im Spielstand)
	if count ~= count or count <= 0 or count >= math.huge or player.Parent == nil then
		return
	end
	Progress.Reported:Fire(player, stat, count, detail)
end

return Progress
