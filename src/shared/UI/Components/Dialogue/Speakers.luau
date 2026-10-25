--!strict
-- Figuren, die im Dialog sprechen können: Name (Locale), Farbe von Namensschild und Porträt-
-- Rand, Hintergrund des Porträts und die Gesichter (AssetIds face_*). Einzige Liste für alle
-- Dialoge (Cutscenes, Eröffnung, Teaser, Server-Momente, Raid).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local AssetIds = require(Shared.Config.AssetIds)
local Theme = require(Shared.Theme)

export type Speaker = {
	NameKey: string,
	Color: Color3, -- Namensschild, Porträt-Rand, Schein
	Back: Color3, -- Hintergrund des Porträts
	FaceSet: string, -- Bild-Präfix der Gesichter
	Face: string, -- Ausdruck, wenn der gewünschte fehlt
	Voice: string, -- Fantasie-Stimme (Config.Sounds)
}

local Speakers = {}

Speakers.ById = {
	Pip = {
		NameKey = "name.pip",
		Color = Theme.Colors.Star,
		Back = Color3.fromRGB(255, 205, 96),
		FaceSet = "face_",
		Face = "happy",
		Voice = "VoicePip",
	},
	Lumi = {
		NameKey = "name.lumi",
		Color = Theme.Colors.Pink,
		Back = Color3.fromRGB(255, 214, 232),
		FaceSet = "face_lumi_",
		Face = "happy",
		Voice = "VoiceLumi",
	},
	Nox = {
		NameKey = "name.nox",
		Color = Theme.Colors.Violet,
		Back = Color3.fromRGB(70, 44, 120),
		FaceSet = "face_nox_",
		Face = "smug",
		Voice = "VoiceNox",
	},
	Umbra = {
		NameKey = "name.umbra",
		Color = Theme.Colors.Coral,
		Back = Color3.fromRGB(58, 36, 96),
		FaceSet = "face_umbra_",
		Face = "idle",
		Voice = "VoiceUmbra",
	},
	-- Laternental (Kürbisnacht): die kleine Hexe und ihr Kürbis-Wächter
	Grusella = {
		NameKey = "name.grusella",
		Color = Color3.fromRGB(255, 150, 60),
		Back = Color3.fromRGB(96, 56, 150),
		FaceSet = "face_grusella_",
		Face = "happy",
		Voice = "VoiceGrusella",
	},
	Kuerbert = {
		NameKey = "name.kuerbert",
		Color = Color3.fromRGB(255, 196, 90),
		Back = Color3.fromRGB(120, 64, 30),
		FaceSet = "face_kuerbert_",
		Face = "happy",
		Voice = "VoiceKuerbert",
	},
	-- Erinnerung an ein Sternenkind (Geheim-Szene)
	Memory = {
		NameKey = "name.memory",
		Color = Theme.Colors.CreamMuted,
		Back = Color3.fromRGB(96, 84, 150),
		FaceSet = "face_",
		Face = "happy",
		Voice = "VoicePip",
	},
} :: { [string]: Speaker }

function Speakers.get(id: string): Speaker
	return Speakers.ById[id] or Speakers.ById.Pip
end

-- Bild des Ausdrucks; fehlt er, der Standard-Ausdruck der Figur (sonst "")
function Speakers.face(id: string, expression: string?): string
	local speaker = Speakers.get(id)
	local images = AssetIds.Images :: { [string]: string }
	return images[speaker.FaceSet .. string.lower(expression or speaker.Face)]
		or images[speaker.FaceSet .. speaker.Face]
		or ""
end

return Speakers
