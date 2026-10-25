--!strict
-- Alle Einstellungen datengetrieben. Das SettingsMenu baut sich daraus auf,
-- der SettingsStore nimmt die Defaults und validiert Werte.

export type Choice = { Value: string, LabelKey: string }

export type SettingDef = {
	Id: string,
	Kind: "Slider" | "Choice" | "Toggle",
	Category: string,
	LabelKey: string,
	Default: any,
	Min: number?,
	Max: number?,
	Step: number?,
	Format: ("Percent" | "Multiplier")?,
	Choices: { Choice }?,
}

local Categories = table.freeze({
	{ Id = "Audio", LabelKey = "settings.category.audio" },
	{ Id = "Graphics", LabelKey = "settings.category.graphics" },
	{ Id = "Controls", LabelKey = "settings.category.controls" },
	{ Id = "Language", LabelKey = "settings.category.language" },
})

local Settings: { SettingDef } = {
	{
		Id = "MusicVolume",
		Kind = "Slider",
		Category = "Audio",
		LabelKey = "settings.musicVolume",
		Default = 0.6,
		Min = 0,
		Max = 1,
		Step = 0.05,
		Format = "Percent",
	},
	{
		Id = "SfxVolume",
		Kind = "Slider",
		Category = "Audio",
		LabelKey = "settings.sfxVolume",
		Default = 0.8,
		Min = 0,
		Max = 1,
		Step = 0.05,
		Format = "Percent",
	},
	{
		Id = "GraphicsQuality",
		Kind = "Choice",
		Category = "Graphics",
		LabelKey = "settings.graphicsQuality",
		Default = "Auto",
		Choices = {
			{ Value = "Auto", LabelKey = "settings.quality.auto" },
			{ Value = "Low", LabelKey = "settings.quality.low" },
			{ Value = "Medium", LabelKey = "settings.quality.medium" },
			{ Value = "High", LabelKey = "settings.quality.high" },
		},
	},
	{
		Id = "ReduceMotion",
		Kind = "Toggle",
		Category = "Graphics",
		LabelKey = "settings.reduceMotion",
		Default = false,
	},
	-- eigenes Namensschild über dem Kopf zeigen (NameplateController)
	{
		Id = "OwnNameplate",
		Kind = "Toggle",
		Category = "Graphics",
		LabelKey = "settings.ownNameplate",
		Default = true,
	},
	{
		Id = "CameraSensitivity",
		Kind = "Slider",
		Category = "Controls",
		LabelKey = "settings.cameraSensitivity",
		Default = 1,
		Min = 0.2,
		Max = 2,
		Step = 0.1,
		Format = "Multiplier",
	},
	{
		Id = "Vibration",
		Kind = "Toggle",
		Category = "Controls",
		LabelKey = "settings.vibration",
		Default = true,
	},
	-- Tauschanfragen anderer Spieler annehmen (Config.Trading.SettingId)
	{
		Id = "TradeRequests",
		Kind = "Toggle",
		Category = "Controls",
		LabelKey = "settings.tradeRequests",
		Default = true,
	},
	{
		Id = "Language",
		Kind = "Choice",
		Category = "Language",
		LabelKey = "settings.language",
		Default = "en",
		Choices = {
			{ Value = "Auto", LabelKey = "settings.language.auto" },
			{ Value = "de", LabelKey = "settings.language.de" },
			{ Value = "en", LabelKey = "settings.language.en" },
		},
	},
}

local byId: { [string]: SettingDef } = {}
for _, def in Settings do
	byId[def.Id] = def
end

return table.freeze({
	Categories = Categories,
	List = Settings,
	ById = byId,
})
