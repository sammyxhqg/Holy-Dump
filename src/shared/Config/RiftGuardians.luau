--!strict
-- Riss-Wächter: Mini-Bosse am Ende eines Himmelsrisses (Stufe 5 und 10, Config.Rifts.Tiers).
-- Jeder hat ein eigenes Modell, eine eigene Arena (Stück mit Slot "Arena" in
-- Config.RiftChunks) und eigene Angriffsmuster. Der Kampf läuft auf dem Server
-- (game/server/Services/RiftGuardianService), Angriffe werden mit Startzeit an die Clients
-- geschickt und dort angekündigt – jede Gefahr ist vorher am Boden zu sehen.
--
-- Ablauf: Der Wächter greift in Wellen an. Nach jeder Welle erscheinen Sternpunkte; wer sie
-- zum Sternenschuss verbindet, trifft ihn. Nach Hits Treffern ist er besiegt.
--
--   Attacks   Muster, die er der Reihe nach zeigt (Parameter je Muster, siehe Service)
--   Telegraph Sekunden Vorwarnung vor jedem Einschlag

export type Attack = { Type: string, [string]: any }

export type GuardianDef = {
	Id: string,
	NameKey: string,
	TitleKey: string,
	Model: string, -- Modell in ReplicatedStorage.Characters
	Arena: string, -- Stück in Config.RiftChunks
	Creature: string, -- sein Sternwesen als seltene Belohnung
	Hits: number,
	Telegraph: number,
	WavePause: number, -- Sekunden zwischen zwei Mustern
	OpenTime: number, -- so lange bleiben die Sternpunkte nach einer Welle sichtbar
	Waves: { { Attack } }, -- je Treffer-Stand eine Welle aus Mustern (letzte wiederholt sich)
	Accent: Color3,
}

local rgb = Color3.fromRGB

local List: { GuardianDef } = {
	-- Stufe 5: Der Rissgänger – ein Wächter aus Sternenglas, der Ringe und Splitter wirft
	{
		Id = "Warden",
		NameKey = "rift.guardian.Warden",
		TitleKey = "rift.guardian.Warden.title",
		Model = "RiftWarden",
		Arena = "A_Warden",
		Creature = "Wardling",
		Hits = 3,
		Telegraph = 1.1,
		WavePause = 1.6,
		OpenTime = 9,
		Accent = rgb(140, 220, 255),
		Waves = {
			{
				{ Type = "Ring", Count = 2, Gap = 1.5, Speed = 16 },
				{ Type = "Shards", Count = 5, Radius = 4.5 },
			},
			{
				{ Type = "Ring", Count = 3, Gap = 1.2, Speed = 18 },
				{ Type = "Sweep", Arms = 2, Speed = 40, Time = 5 },
				{ Type = "Shards", Count = 7, Radius = 4.5 },
			},
			{
				{ Type = "Sweep", Arms = 3, Speed = 46, Time = 5 },
				{ Type = "Ring", Count = 3, Gap = 1.0, Speed = 20 },
				{ Type = "Shards", Count = 9, Radius = 5 },
			},
		},
	},
	-- Stufe 10: Der Sternenschlinger – verschlingt Licht, lässt den Boden brechen
	{
		Id = "Devourer",
		NameKey = "rift.guardian.Devourer",
		TitleKey = "rift.guardian.Devourer.title",
		Model = "RiftDevourer",
		Arena = "A_Devourer",
		Creature = "Eclipse",
		Hits = 5,
		Telegraph = 0.95,
		WavePause = 1.3,
		OpenTime = 8,
		Accent = rgb(200, 120, 255),
		Waves = {
			{
				{ Type = "Shards", Count = 8, Radius = 5 },
				{ Type = "Ring", Count = 3, Gap = 1.1, Speed = 20 },
			},
			{
				{ Type = "Pull", Time = 4.5, Speed = 13 },
				{ Type = "Sweep", Arms = 3, Speed = 48, Time = 5 },
			},
			{
				{ Type = "Tiles", Count = 4, Time = 5 },
				{ Type = "Shards", Count = 10, Radius = 5 },
				{ Type = "Ring", Count = 4, Gap = 0.9, Speed = 22 },
			},
			{
				{ Type = "Pull", Time = 5, Speed = 15 },
				{ Type = "Tiles", Count = 5, Time = 5 },
				{ Type = "Sweep", Arms = 4, Speed = 52, Time = 6 },
			},
			{
				{ Type = "Ring", Count = 5, Gap = 0.8, Speed = 24 },
				{ Type = "Shards", Count = 12, Radius = 5 },
				{ Type = "Pull", Time = 5, Speed = 16 },
				{ Type = "Tiles", Count = 6, Time = 5 },
			},
		},
	},
}

local byId: { [string]: GuardianDef } = {}
for _, def in List do
	byId[def.Id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(byId),
	-- Radius der Arena-Fläche (beide Arenen sind runde Plattformen)
	ArenaRadius = 34,
})
