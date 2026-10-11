--!strict
-- Tauschen, Sternschmiede und Sternenkatalog: alle Regeln und Werte an einer Stelle.

local Trading = {
	-- Tauschen (lobby TradeService, Gameplay.TradeCore)
	MaxOffer = 8, -- so viele Sternwesen pro Seite
	Countdown = 5, -- Sekunden zwischen "Bestätigen" beider Seiten und dem Tausch
	RequestTimeout = 25, -- so lange gilt eine Anfrage
	RequestCooldown = 8, -- Sekunden zwischen zwei Anfragen desselben Spielers
	ChangeLock = 2, -- nach einer Änderung am Angebot kann so lange niemand "Bereit" drücken
	MinPlayTime = 30 * 60, -- Sekunden Spielzeit, bevor Tauschen freigeschaltet ist (0 = sofort)
	HistorySize = 20, -- so viele Tausche merkt sich der Spielstand
	-- Warnung bei ungleichem Tausch: eine Seite gibt mehr als das x-Fache an Wert
	UnevenFactor = 4,
	SettingId = "TradeRequests", -- Einstellung: Anfragen annehmen

	-- Sternschmiede
	Forge = {
		Need = 3, -- so viele gleiche Sternwesen derselben Stufe verschmelzen zur nächsten
		NovaChance = 1 / 50, -- Chance, dass dabei eine Supernova entsteht
	},

	-- Sternenkatalog: Belohnungen für Meilensteine.
	--   Count  so viele verschiedene Sternwesen entdeckt (Rarity = nur diese Seltenheit,
	--          Nova = als Supernova)
	--   Reward Stardust | Capsule (Kapsel-Id) | Title (Schlüssel "title.<Id>")
	Milestones = {
		{ Id = "First5", Count = 5, Reward = { Stardust = 150 } },
		{ Id = "First10", Count = 10, Reward = { Capsule = "Normal" } },
		{ Id = "First18", Count = 18, Reward = { Capsule = "Meadow" } },
		{ Id = "First25", Count = 25, Reward = { Title = "Collector" } },
		{ Id = "AllCommon", Rarity = "Common", Count = 10, Reward = { Stardust = 400 } },
		{ Id = "AllRare", Rarity = "Rare", Count = 8, Reward = { Capsule = "Meadow" } },
		{ Id = "AllEpic", Rarity = "Epic", Count = 5, Reward = { Title = "Stargazer" } },
		{ Id = "AllLegendary", Rarity = "Legendary", Count = 3, Reward = { Title = "Legend" } },
		{ Id = "FirstNova", Nova = true, Count = 1, Reward = { Title = "Supernova" } },
	} :: {
		{
			Id: string,
			Count: number,
			Rarity: string?,
			Nova: boolean?,
			Reward: { [string]: any },
		}
	},
}

return table.freeze(Trading)
