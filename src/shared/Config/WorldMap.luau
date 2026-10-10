--!strict
-- Weltkarte im Lobby-Place: eine begehbare Miniatur der Glühwiesen aus
-- schwebenden Inselchen. Jedes Level ist ein Inselchen mit Level-Punkt; Wege
-- aus Sternensteinen verbinden sie und erscheinen, sobald das Ziel-Level frei ist.
--
-- Das Bauskript (tools/studio/04_build_worldmap.luau) setzt Inseln, Punkte und
-- Wegsteine aus genau diesen Daten; Client und Server lesen dieselben Positionen.
-- Positionen sind relativ zu Origin und meinen die Lauffläche der Insel.

export type Node = {
	Id: string, -- Level-Id oder "Hub" (Rückweg zur Sternwarte)
	Position: Vector3,
	From: string?, -- Knoten, von dem der Weg hierher führt
	Theme: string, -- Deko-Motiv der Insel (siehe Bauskript)
}

local Nodes: { Node } = {
	{ Id = "Hub", Position = Vector3.new(0, 0, 0), Theme = "Hub" },
	{ Id = "1-1", Position = Vector3.new(0, 2, -44), From = "Hub", Theme = "Meadow" },
	{ Id = "1-2", Position = Vector3.new(-38, 4, -72), From = "1-1", Theme = "Stars" },
	{ Id = "1-3", Position = Vector3.new(-72, 8, -106), From = "1-2", Theme = "Forest" },
	{ Id = "1-4", Position = Vector3.new(-42, 14, -144), From = "1-3", Theme = "Dandelion" },
	{ Id = "1-5", Position = Vector3.new(4, 18, -154), From = "1-4", Theme = "Rope" },
	{ Id = "1-6", Position = Vector3.new(46, 22, -130), From = "1-5", Theme = "Shadow" },
	{ Id = "1-7", Position = Vector3.new(80, 28, -162), From = "1-6", Theme = "Windmill" },
	{ Id = "1-8", Position = Vector3.new(60, 34, -208), From = "1-7", Theme = "Night" },
	{ Id = "1-B", Position = Vector3.new(16, 42, -240), From = "1-8", Theme = "Tower" },
	{ Id = "1-S", Position = Vector3.new(124, 32, -150), From = "1-7", Theme = "Secret" },
	{ Id = "1-D", Position = Vector3.new(-80, 22, -186), From = "1-4", Theme = "Dragon" },
}

local byId: { [string]: Node } = {}
for _, node in Nodes do
	byId[node.Id] = table.freeze(node)
end

return table.freeze({
	World = 1,
	-- Weit weg von der Sternwarte (eigene "Szene", wird per Streaming geladen)
	Origin = Vector3.new(0, 0, 3000),
	Nodes = table.freeze(Nodes),
	ById = table.freeze(byId),

	IsletRadius = 8, -- begehbarer Radius eines Level-Inselchens
	HubRadius = 13,
	NodeRadius = 7, -- so nah am Level-Punkt erscheint das Info-Panel
	StoneRadius = 2.6, -- Wegsteine (überlappen leicht, man läuft ohne Springen)
	StoneSpacing = 4.4,
	VoidDrop = 45, -- so tief unter der tiefsten Insel wird zurückgesetzt

	-- Tags der Bauteile
	Tags = table.freeze({
		Node = "SF_MapNode", -- Part (Level-Punkt), Attribut LevelId
		Path = "SF_MapPath", -- Model mit Wegsteinen "1".."N", Attribut To
		Exit = "SF_MapExit", -- Part: Rückweg zur Sternwarte
	}),

	-- Kamera auf der Karte: fester Blickwinkel von schräg oben
	Camera = table.freeze({
		Yaw = 0, -- Blick nach -Z (in Laufrichtung der Karte)
		Pitch = 42,
		Distance = 40,
		Sharpness = 6,
		-- Blickpunkt etwas zur Kamera hin: die Figur steht über dem Info-Panel
		FocusOffset = Vector3.new(0, 2, 5),
	}),

	-- Weg-Animation: Steine erscheinen nacheinander
	Reveal = table.freeze({
		StoneDelay = 0.09,
		StoneTime = 0.45,
		Rise = 6, -- Steine steigen aus dieser Tiefe auf
	}),
})
