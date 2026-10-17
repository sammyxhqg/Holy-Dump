--!strict
-- Weltkarten im Lobby-Place: begehbare Miniaturen der Welten aus schwebenden Inselchen.
-- Jedes Level ist ein Inselchen mit Level-Punkt; Wege aus Sternensteinen verbinden sie und
-- erscheinen, sobald das Ziel-Level frei ist.
--
-- Es gibt mehrere Karten (Maps), jede an ihrem eigenen Ort weit weg von allem:
--   Meadow   Welt 1, die Glühwiesen – erreichbar über den Bereich "Story" der Sternwarte
--   Hollow   Welt 10, das Laternental (Kürbisnacht) – erreichbar durch das Kürbistor hinter
--            der Sternwarte, nur solange die Welt offen ist (Gameplay.HalloweenCore.worldOpen)
-- Die Felder der Glühwiesen-Karte stehen zusätzlich direkt in diesem Modul (WorldMap.Nodes,
-- WorldMap.Origin …), so wie vor den Event-Welten.
--
-- Das Bauskript (tools/studio/04_build_worldmap.luau) setzt Inseln, Punkte und Wegsteine aus
-- genau diesen Daten; Client und Server lesen dieselben Positionen. Positionen sind relativ zu
-- Origin und meinen die Lauffläche der Insel. Der Knoten "Hub" ist auf jeder Karte der Weg
-- zurück in die Sternwarte (auf dem Laternental: zurück durchs Kürbistor).

export type Node = {
	Id: string, -- Level-Id oder "Hub" (Rückweg zur Sternwarte)
	Position: Vector3,
	From: string?, -- Knoten, von dem der Weg hierher führt
	Theme: string, -- Deko-Motiv der Insel (siehe Bauskript)
}

export type CameraDef = {
	Yaw: number,
	Pitch: number,
	Distance: number,
	Sharpness: number,
	FocusOffset: Vector3,
}

export type RevealDef = { StoneDelay: number, StoneTime: number, Rise: number }

export type MapDef = {
	Id: string, -- "Meadow" | "Hollow"
	World: number, -- Welt-Nummer (Config.Levels)
	Root: string, -- Name des Models in workspace (Bauskript)
	Origin: Vector3,
	Nodes: { Node },
	ById: { [string]: Node },
	Music: string, -- Musik auf dieser Karte (Config.Sounds)
	Look: string?, -- Lichtstimmung (Config.LevelLooks), nil = wie die Sternwarte
	Anchor: string, -- Name des Cutscene-Ankers am Hub (CutscenePlayer.registerAnchor)
	ExitKey: string, -- Name des Rückwegs am Hub (Locale)
	-- Farben der Wegsteine und Level-Punkte (Bauskript und Client)
	StoneColor: Color3,
	StoneLight: Color3,
	IsletRadius: number, -- begehbarer Radius eines Level-Inselchens
	HubRadius: number,
	NodeRadius: number, -- so nah am Level-Punkt erscheint das Info-Panel
	StoneRadius: number, -- Wegsteine (überlappen leicht, man läuft ohne Springen)
	StoneSpacing: number,
	VoidDrop: number, -- so tief unter der tiefsten Insel wird zurückgesetzt
	Camera: CameraDef,
	Reveal: RevealDef,
}

local V = Vector3.new

-- Kamera auf der Karte: fester Blickwinkel von schräg oben
local CAMERA: CameraDef = table.freeze({
	Yaw = 0, -- Blick nach -Z (in Laufrichtung der Karte)
	Pitch = 42,
	Distance = 40,
	Sharpness = 6,
	-- Blickpunkt etwas zur Kamera hin: die Figur steht über dem Info-Panel
	FocusOffset = V(0, 2, 5),
})

-- Weg-Animation: Steine erscheinen nacheinander
local REVEAL: RevealDef = table.freeze({
	StoneDelay = 0.09,
	StoneTime = 0.45,
	Rise = 6, -- Steine steigen aus dieser Tiefe auf
})

local function map(def: {
	Id: string,
	World: number,
	Root: string,
	Origin: Vector3,
	Nodes: { Node },
	Music: string,
	Look: string?,
	Anchor: string,
	ExitKey: string,
	StoneColor: Color3,
	StoneLight: Color3,
}): MapDef
	local byId: { [string]: Node } = {}
	for _, node in def.Nodes do
		table.freeze(node)
		byId[node.Id] = node
	end
	return table.freeze({
		Id = def.Id,
		World = def.World,
		Root = def.Root,
		Origin = def.Origin,
		Nodes = table.freeze(def.Nodes),
		ById = table.freeze(byId),
		Music = def.Music,
		Look = def.Look,
		Anchor = def.Anchor,
		ExitKey = def.ExitKey,
		StoneColor = def.StoneColor,
		StoneLight = def.StoneLight,
		IsletRadius = 8,
		HubRadius = 13,
		NodeRadius = 7,
		StoneRadius = 2.6,
		StoneSpacing = 4.4,
		VoidDrop = 45,
		Camera = CAMERA,
		Reveal = REVEAL,
	})
end

-- Welt 1: die Glühwiesen
local Meadow = map({
	Id = "Meadow",
	World = 1,
	Root = "WorldMap",
	-- Weit weg von der Sternwarte (eigene "Szene", wird per Streaming geladen)
	Origin = V(0, 0, 3000),
	Music = "MapTheme",
	Anchor = "MapHub",
	ExitKey = "map.exit.name",
	StoneColor = Color3.fromRGB(255, 226, 150),
	StoneLight = Color3.fromRGB(255, 226, 150),
	Nodes = {
		{ Id = "Hub", Position = V(0, 0, 0), Theme = "Hub" },
		{ Id = "1-1", Position = V(0, 2, -44), From = "Hub", Theme = "Meadow" },
		{ Id = "1-2", Position = V(-38, 4, -72), From = "1-1", Theme = "Stars" },
		{ Id = "1-3", Position = V(-72, 8, -106), From = "1-2", Theme = "Forest" },
		{ Id = "1-4", Position = V(-42, 14, -144), From = "1-3", Theme = "Dandelion" },
		{ Id = "1-5", Position = V(4, 18, -154), From = "1-4", Theme = "Rope" },
		{ Id = "1-6", Position = V(46, 22, -130), From = "1-5", Theme = "Shadow" },
		{ Id = "1-7", Position = V(80, 28, -162), From = "1-6", Theme = "Windmill" },
		{ Id = "1-8", Position = V(60, 34, -208), From = "1-7", Theme = "Night" },
		{ Id = "1-B", Position = V(16, 42, -240), From = "1-8", Theme = "Tower" },
		{ Id = "1-S", Position = V(124, 32, -150), From = "1-7", Theme = "Secret" },
		{ Id = "1-D", Position = V(-80, 22, -186), From = "1-4", Theme = "Dragon" },
	},
})

-- Welt 10: das Laternental. Der Weg windet sich vom Kürbistor durch Kürbisfelder, Wald und
-- Sumpf über die Dächer der Gruselgasse hinauf zu Grusellas Kürbisschloss.
local Hollow = map({
	Id = "Hollow",
	World = 10,
	Root = "WorldMapHollow",
	-- noch weiter draußen als die Glühwiesen, auf der anderen Seite
	Origin = V(-3000, 40, 3000),
	Music = "MusicHwMap",
	Look = "Map.Hollow",
	Anchor = "HollowHub",
	ExitKey = "map.hollow.exit.name",
	StoneColor = Color3.fromRGB(255, 168, 74),
	StoneLight = Color3.fromRGB(255, 150, 60),
	Nodes = {
		{ Id = "Hub", Position = V(0, 0, 0), Theme = "HollowHub" },
		{ Id = "H-1", Position = V(6, 2, -46), From = "Hub", Theme = "Patch" },
		{ Id = "H-2", Position = V(-38, 6, -82), From = "H-1", Theme = "Woods" },
		{ Id = "H-3", Position = V(-8, 10, -124), From = "H-2", Theme = "Bog" },
		{ Id = "H-4", Position = V(40, 16, -152), From = "H-3", Theme = "Rooftops" },
		{ Id = "H-5", Position = V(10, 26, -196), From = "H-4", Theme = "Castle" },
	},
})

local Maps: { [string]: MapDef } = { Meadow = Meadow, Hollow = Hollow }
local List: { MapDef } = { Meadow, Hollow }

-- Level-Id -> Karte, auf der sein Punkt liegt
local byLevel: { [string]: MapDef } = {}
for _, def in List do
	for _, node in def.Nodes do
		if node.Id ~= "Hub" then
			assert(not byLevel[node.Id], `Config.WorldMap: Level {node.Id} liegt auf zwei Karten`)
			byLevel[node.Id] = def
		end
	end
end

-- Karte zu einer Id ("Meadow" | "Hollow"); unbekannt = nil
local function get(id: unknown): MapDef?
	return if type(id) == "string" then Maps[id] else nil
end

-- Karte, auf der dieses Level liegt (nil = keins der Karten)
local function forLevel(levelId: unknown): MapDef?
	return if type(levelId) == "string" then byLevel[levelId] else nil
end

-- Karte einer Welt-Nummer
local function forWorld(world: number): MapDef?
	for _, def in List do
		if def.World == world then
			return def
		end
	end
	return nil
end

return table.freeze({
	-- alle Karten
	Maps = table.freeze(Maps),
	List = table.freeze(List),
	get = get,
	forLevel = forLevel,
	forWorld = forWorld,
	Default = "Meadow",

	-- Die Glühwiesen-Karte wie früher direkt im Modul (bestehender Code liest das)
	World = Meadow.World,
	Origin = Meadow.Origin,
	Nodes = Meadow.Nodes,
	ById = Meadow.ById,
	IsletRadius = Meadow.IsletRadius,
	HubRadius = Meadow.HubRadius,
	NodeRadius = Meadow.NodeRadius,
	StoneRadius = Meadow.StoneRadius,
	StoneSpacing = Meadow.StoneSpacing,
	VoidDrop = Meadow.VoidDrop,
	Camera = CAMERA,
	Reveal = REVEAL,

	-- Tags der Bauteile (gelten auf allen Karten; jedes Teil trägt zusätzlich Attribut Map)
	Tags = table.freeze({
		Node = "SF_MapNode", -- Part (Level-Punkt), Attribut LevelId
		Path = "SF_MapPath", -- Model mit Wegsteinen "1".."N", Attribut To
		Exit = "SF_MapExit", -- Part: Rückweg zur Sternwarte
	}),
	-- Spieler-Attribut: auf welcher Karte er gerade steht (MapService, nur mit SF_Location = "Map")
	Attribute = "SF_Map",
})
