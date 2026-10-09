--!strict
-- Musik und Effekte. "Asset" verweist auf selbst erzeugte Sounds in AssetIds
-- (tools/upload_assets.py), "Id" auf lizenzierte Sounds aus dem Creator Store.

local AssetIds = require(script.Parent.AssetIds)

export type SoundDef = {
	Id: string,
	Group: "Music" | "Sfx",
	Volume: number,
	Looped: boolean?,
	PlaybackSpeed: number?,
}

local function rbx(id: number): string
	return "rbxassetid://" .. id
end

-- Selbst erzeugte Sounds: leere Id, solange sie noch nicht hochgeladen sind.
local function own(name: string): string
	return AssetIds.Audio[name] or ""
end

local Sounds: { [string]: SoundDef } = {
	-- Musik (Distrokid / Roblox-lizenziert)
	TitleTheme = { Id = rbx(138884762073511), Group = "Music", Volume = 0.5, Looped = true },
	LobbyTheme = { Id = rbx(102086390292070), Group = "Music", Volume = 0.45, Looped = true },
	-- Ambiente (Pro Sound Effects)
	NightAmbience = { Id = rbx(9112764573), Group = "Sfx", Volume = 0.12, Looped = true },

	-- UI (eigene Sounds; Hover/Close sind tonhöhen-verschobene Varianten)
	Hover = { Id = own("ui_click"), Group = "Sfx", Volume = 0.2, PlaybackSpeed = 1.6 },
	Click = { Id = own("ui_click"), Group = "Sfx", Volume = 0.55 },
	Open = { Id = own("ui_open"), Group = "Sfx", Volume = 0.5 },
	Close = { Id = own("ui_open"), Group = "Sfx", Volume = 0.45, PlaybackSpeed = 0.8 },
	Sparkle = { Id = own("sparkle"), Group = "Sfx", Volume = 0.4 },
	Whoosh = { Id = own("transition_whoosh"), Group = "Sfx", Volume = 0.7 },
	Notice = { Id = own("ui_notice"), Group = "Sfx", Volume = 0.45 },
}

return table.freeze(Sounds)
