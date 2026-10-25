--!strict
-- Schritte: Klangfamilien und wie der Untergrund einer Familie zugeordnet wird.
-- Die Klänge sind eigene (tools/gen_footsteps.py -> assets/sounds/fs_<familie>_<n>.wav),
-- in Config.Sounds als "Fs<Familie><n>" eingetragen; bis zum Upload bleiben sie stumm.
--
-- Zuordnung (Shared.Client.Footsteps.Surface), die erste passende Regel gewinnt:
--   1. Attribut SF_Step = "<familie>" am getroffenen Teil oder seinem Model (Level-Bau)
--   2. Terrain: Material des Treffers (Wasser = Platschen)
--   3. sichtbares Teil: Name (Wort für Wort, siehe Words), dann MaterialVariant (SF_*), dann Material
--   4. unsichtbarer Collider mit eigenem Material (Sternwarte: Slate, WoodPlanks, Grass):
--      wie 3.; mit Standard-Plastik (Level-Collider): Name, dann das sichtbare Mesh an dieser
--      Stelle (angeschweißte Kinder, eigenes Model, Level-Ordner, ganzes Level) – Auflagen wie
--      Gras, Holz, Blüten schlagen den Felsen darunter –, dann der Name des Models
--   5. sonst Default
-- Neue Level brauchen nichts Besonderes; wo die Erkennung danebenliegt, hilft SF_Step.

-- Familien: grass, dirt, stone, wood, metal, sand, snow, glass, cloud, water, carpet, star
-- (Schlüssel von Families)
export type Family = string

export type FamilyDef = {
	Volume: number, -- Faktor auf Base.Volume
	Pitch: number, -- Grund-Tonhöhe (Wiedergabe)
	Thud: number, -- Anteil des dumpfen Aufprall-Schlags bei hohen Landungen (0 = keiner)
}

local Footsteps = {}

-- so viele Varianten je Familie (fs_<familie>_1 … _n)
Footsteps.Variants = 4

local FAMILIES: { [Family]: FamilyDef } = {
	grass = { Volume = 1, Pitch = 1, Thud = 0.7 },
	dirt = { Volume = 1, Pitch = 1, Thud = 0.9 },
	stone = { Volume = 0.95, Pitch = 1, Thud = 1 },
	wood = { Volume = 0.95, Pitch = 1, Thud = 1 },
	metal = { Volume = 0.8, Pitch = 1, Thud = 0.9 },
	sand = { Volume = 1, Pitch = 1, Thud = 0.6 },
	snow = { Volume = 0.95, Pitch = 1, Thud = 0.6 },
	glass = { Volume = 0.8, Pitch = 1, Thud = 0.8 },
	cloud = { Volume = 1, Pitch = 1, Thud = 0.35 },
	water = { Volume = 0.95, Pitch = 1, Thud = 0.4 },
	carpet = { Volume = 1, Pitch = 1, Thud = 0.8 },
	star = { Volume = 0.75, Pitch = 1, Thud = 0.6 },
}
Footsteps.Families = table.freeze(FAMILIES)

-- unsichtbarer Plastik-Collider ohne erkennbares Mesh
Footsteps.Default = "stone" :: Family

-- Roblox-Material (auch Terrain) -> Familie; fehlt eins, gilt "stone"
local MATERIALS: { [string]: Family } = {
	Grass = "grass",
	LeafyGrass = "grass",
	Ground = "dirt",
	Mud = "dirt",
	Sand = "sand",
	Salt = "sand",
	Snow = "snow",
	Ice = "glass",
	Glacier = "glass",
	Glass = "glass",
	ForceField = "glass",
	Neon = "star",
	Wood = "wood",
	WoodPlanks = "wood",
	Cardboard = "wood",
	Metal = "metal",
	CorrodedMetal = "metal",
	DiamondPlate = "metal",
	Foil = "metal",
	Fabric = "carpet",
	Carpet = "carpet",
	Leather = "carpet",
	Rubber = "cloud",
	Water = "water",
}
Footsteps.Materials = table.freeze(MATERIALS)

-- eigene MaterialVariants (tools/studio/10_build_materials.luau)
local MATERIAL_VARIANTS: { [string]: Family } = {
	SF_Wood = "wood",
	SF_Stone = "stone",
	SF_Rock = "stone",
	SF_Plaster = "stone",
	SF_Roof = "stone",
	SF_Shadow = "stone",
	SF_Brass = "metal",
	SF_Iron = "metal",
	SF_Cloth = "carpet",
	SF_Grass = "grass",
	SF_Leaf = "grass",
	SF_Path = "dirt",
	-- Figuren, Pilze, Wachs; Blüten und Kürbisse; Wolken
	SF_Soft = "cloud",
	SF_Petal = "cloud",
	SF_Fluff = "cloud",
}
Footsteps.MaterialVariants = table.freeze(MATERIAL_VARIANTS)

-- Wörter in Teil- und Model-Namen ("BzIceGlass" -> bz, ice, glass): das erste Wort mit
-- Eintrag entscheidet. Vor der MaterialVariant geprüft – so klingt Eis gläsern, Stroh
-- raschelnd und ein Kürbis hohl, auch wenn sein Material anders heißt.
local WORDS: { [string]: Family } = {
	water = "water",
	puddle = "water",
	pond = "water",
	river = "water",
	lake = "water",
	splash = "water",
	star = "star",
	stars = "star",
	starlight = "star",
	comet = "star",
	constellation = "star",
	cloud = "cloud",
	clouds = "cloud",
	fluff = "cloud",
	mist = "cloud",
	cotton = "cloud",
	wool = "cloud",
	marshmallow = "cloud",
	jelly = "cloud",
	shroom = "cloud",
	mushroom = "cloud",
	bouncer = "cloud",
	glass = "glass",
	crystal = "glass",
	ice = "glass",
	gem = "glass",
	prism = "glass",
	mirror = "glass",
	carpet = "carpet",
	rug = "carpet",
	cushion = "carpet",
	pillow = "carpet",
	blanket = "carpet",
	chequer = "carpet",
	cloth = "carpet",
	hay = "grass",
	straw = "grass",
	wheat = "grass",
	grass = "grass",
	leaf = "grass",
	leaves = "grass",
	moss = "grass",
	lily = "grass",
	clover = "grass",
	meadow = "grass",
	fern = "grass",
	sod = "grass",
	wood = "wood",
	plank = "wood",
	planks = "wood",
	deck = "wood",
	bark = "wood",
	log = "wood",
	stump = "wood",
	trunk = "wood",
	raft = "wood",
	crate = "wood",
	barrel = "wood",
	pumpkin = "wood",
	wagon = "wood",
	dirt = "dirt",
	path = "dirt",
	earth = "dirt",
	mud = "dirt",
	soil = "dirt",
	peat = "dirt",
	sand = "sand",
	beach = "sand",
	dune = "sand",
	snow = "snow",
	frost = "snow",
	stone = "stone",
	rock = "stone",
	brick = "stone",
	tile = "stone",
	tiles = "stone",
	castle = "stone",
	tower = "stone",
	ruin = "stone",
	marble = "stone",
	ash = "stone",
	metal = "metal",
	iron = "metal",
	steel = "metal",
	brass = "metal",
	copper = "metal",
	gold = "metal",
	silver = "metal",
	gear = "metal",
}
Footsteps.Words = table.freeze(WORDS)

-- Lautstärke und Tonhöhe (Faktoren auf Config.Sounds)
Footsteps.Base = table.freeze({
	Volume = 0.05, -- (Grundlautstärke aller Schritte, Landungen und Aufschläge)
	Sprint = 1.18, -- Sprint: etwas lauter …
	SprintPitch = 1.05, -- … und heller
	Jitter = 0.05, -- zufällige Tonhöhe ±
	VolumeJitter = 0.1, -- zufällige Lautstärke ±
	Side = 0.015, -- links etwas tiefer, rechts etwas höher
	Scuff = 0.5, -- Anlaufen / Abbremsen: leiser Schritt …
	ScuffPitch = 0.86, -- … und tiefer (Schleifen statt Auftreten)
})

-- Landung: Aufprall-Tempo (Studs/s) -> Stärke 0..1. Ein normaler Sprung landet mit ~65.
Footsteps.Land = table.freeze({
	MinImpact = 18, -- darunter (kleine Stufe) nur ein normaler Schritt
	FullImpact = 95, -- Config.Movement.MaxFallSpeed
	Volume = 1.35, -- beide Füße zusammen, bei voller Stärke
	ThudFrom = 0.55, -- ab dieser Stärke kommt der dumpfe Schlag dazu
	ThudVolume = 0.55,
})

-- Andere Spieler: leiser, räumlich, sparsam
Footsteps.Others = table.freeze({
	Volume = 0.6,
	MinDistance = 8, -- bis hier volle Lautstärke
	MaxDistance = 60, -- ab hier nichts mehr
	PerSecond = 14, -- höchstens so viele fremde Schritte pro Sekunde (alle zusammen)
})

return table.freeze(Footsteps)
