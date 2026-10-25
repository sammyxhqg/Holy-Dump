--!strict
-- Wie ein Abzeichen aussieht – im Namensschild über dem Kopf (NameplateController), im
-- Logbuch (Reiter Erfolge, Components.BadgeMedal) und beim Freischalten (Screens.BadgeUnlock). Welches Abzeichen jemand trägt, steht in
-- Gameplay.BadgeCore.
--
--   Erfolg          eigene Medaille badge_<Id> (tools/render_badges.py); solange sie nicht
--                   hochgeladen ist: das Gruppen-Icon auf einer Emaille-Scheibe
--   Saison / Rang   das Rang-Emblem auf einer Emaille-Scheibe mit Rand in der Rangfarbe,
--                   dazu "S1" (Saison) bzw. die Rangstufe ("II")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local BadgeCore = require(Shared.Gameplay.BadgeCore)
local Icons = require(Shared.Config.Icons)
local Ranks = require(Shared.Config.Ranks)
local Theme = require(Shared.Theme)

export type Look = {
	Image: string?,
	Medal: boolean, -- Image ist schon die fertige Medaille (badge_<Id>)
	Accent: Color3, -- Rand der Ersatz-Scheibe
	Tint: Color3?, -- Bild einfärben (nur einfärbbare Ersatzbilder)
	Note: string?, -- kleine Beschriftung unten rechts
	NameKey: string, -- Name des Abzeichens (Locale)
	NameSuffix: string?, -- hinter dem Namen ("II", "S1")
	-- Farbe(n) des Namens: eine = einfarbig, mehrere = Verlauf (seltene Abzeichen)
	Colors: { Color3 },
}

local ROMAN = { "I", "II", "III" }

-- Seltenheit der Erfolge (Name im Schild): legendär = dreifarbiger Verlauf, episch = zwei
-- Farben, sonst einfarbig in der Gruppenfarbe
local LEGENDARY = table.freeze({
	Galaxy = true,
	MeadowHero = true,
	RiftFlawless = true,
	RiftTop = true,
	SecretSeeker = true,
	Capsules3 = true,
	Rift3 = true,
	Quests150 = true,
	Daily30 = true,
})
local EPIC = table.freeze({
	Shadowbreaker = true,
	Guardian = true,
	ArenaWins = true,
	Sharpshooter = true,
	TimeHunter = true,
	Host = true,
	Islander = true,
	Dust2 = true,
	Capsules2 = true,
	Forge2 = true,
	Trade2 = true,
	Rift2 = true,
	Arena2 = true,
	Friend2 = true,
	Coop2 = true,
	Star2 = true,
	Raid2 = true,
})
local GOLD_RUSH =
	{ Color3.fromRGB(255, 214, 80), Color3.fromRGB(255, 104, 176), Color3.fromRGB(140, 110, 255) }

local function lighter(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

local function nameColors(id: string, accent: Color3): { Color3 }
	if LEGENDARY[id] then
		return GOLD_RUSH
	elseif EPIC[id] then
		return { lighter(accent, 0.15), Theme.Colors.Star }
	end
	return { lighter(accent, 0.35) }
end

local BadgeLook = {}

export type Rarity = "Legendary" | "Epic" | "Common"

-- Seltenheit eines Erfolgs-Abzeichens (Namensfarben oben; Freischalt-Hinweis BadgeUnlock)
function BadgeLook.rarity(id: string): Rarity
	if LEGENDARY[id] then
		return "Legendary"
	elseif EPIC[id] then
		return "Epic"
	end
	return "Common"
end

local function icon(name: string): (string?, boolean)
	local def = (Icons :: any)[name]
	if not def then
		return nil, false
	end
	return def.Image, def.Color == true
end

-- Hochgeladene Medaille eines Erfolgs (nil: noch nicht hochgeladen)
function BadgeLook.achievementImage(id: string): string?
	return AssetIds.Images["badge_" .. id]
end

-- Aussehen eines Abzeichens (nil: unbekannter Rang o. Ä. – dann wird nichts gezeigt)
function BadgeLook.of(shown: BadgeCore.Shown): Look?
	if shown.Kind == "Achievement" then
		local id = shown.Id :: string
		local medal = BadgeLook.achievementImage(id)
		local group = BadgeCore.groupOf(id)
		local accent = group and (Theme.Colors :: any)[group.Accent] or Theme.Colors.Brass
		local colors = nameColors(id, accent)
		if medal then
			return {
				Image = medal,
				Medal = true,
				Accent = Theme.Colors.Brass,
				NameKey = "achievement." .. id,
				Colors = colors,
			}
		end
		local image, colour = icon(if group then group.Icon else "Medal")
		return {
			Image = image,
			Medal = false,
			Accent = accent,
			Tint = if colour then nil else accent,
			NameKey = "achievement." .. id,
			Colors = colors,
		}
	end
	local rank = Ranks.ById[shown.Rank or ""]
	if not rank then
		return nil
	end
	local image, colour = icon(rank.Icon)
	local number = shown.Number or 0
	local note: string? = nil
	if shown.Kind == "Season" then
		note = "S" .. number
	elseif rank.Divisions > 0 and ROMAN[number] then
		note = ROMAN[number]
	end
	-- (hohe Ränge und Saison-Abzeichen schimmern im Verlauf)
	local high = rank.Id == "Galaxy" or rank.Id == "Supernova"
	return {
		Image = image,
		Medal = false,
		Accent = rank.Color,
		Tint = if colour then nil else rank.Color,
		Note = note,
		NameKey = rank.NameKey,
		NameSuffix = note,
		Colors = if high or shown.Kind == "Season"
			then { lighter(rank.Color, 0.5), rank.Color, lighter(rank.Color, 0.2) }
			else { lighter(rank.Color, 0.25) },
	}
end

-- Instanz-Fassung (für BillboardGuis): quadratischer Rahmen der Kantenlänge size
function BadgeLook.build(look: Look, size: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Badge"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size, size)
	if look.Medal then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = look.Image or ""
		image.Parent = frame
		return frame
	end
	-- Ersatz-Scheibe: Emaille mit Rand in der Akzentfarbe
	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.BackgroundColor3 = Theme.Colors.EnamelDeep
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5)
	disc.Size = UDim2.fromScale(0.9, 0.9)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = disc
	local rim = Instance.new("UIStroke")
	rim.Color = look.Accent
	rim.Thickness = math.max(2, size / 16)
	rim.Parent = disc
	disc.Parent = frame
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(0.8, 0.8)
	image.Image = look.Image or ""
	image.ImageColor3 = look.Tint or Color3.new(1, 1, 1)
	image.Parent = frame
	if look.Note then
		local note = Instance.new("TextLabel")
		note.Name = "Note"
		note.BackgroundTransparency = 1
		note.AnchorPoint = Vector2.new(1, 1)
		note.Position = UDim2.new(1, 4, 1, 2)
		note.Size = UDim2.fromOffset(size * 0.6, size * 0.4)
		note.FontFace = Theme.Fonts.Display
		note.TextSize = math.max(11, math.floor(size * 0.32))
		note.TextXAlignment = Enum.TextXAlignment.Right
		note.TextColor3 = look.Accent
		note.Text = look.Note
		note.ZIndex = 2
		local stroke = Instance.new("UIStroke")
		stroke.Color = Theme.Colors.Outline
		stroke.Thickness = 2
		stroke.Parent = note
		note.Parent = frame
	end
	return frame
end

return table.freeze(BadgeLook)
