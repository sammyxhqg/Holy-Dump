--!strict
-- Wolkenmeer unter den Leveln (game/client/Controllers/CloudSeaController).
-- Das Meer besteht aus wenigen Wolken-Meshes, die in Ringen um die Kamera verteilt
-- werden: nah kleine, dichte Wolken, weiter draußen immer größere Bänke. So reicht es
-- mit rund 550 Teilen bis in den Dunst am Horizont – es gibt keinen Rand. Nah liegen
-- zwei versetzte Schichten übereinander: die untere füllt die Täler der oberen mit
-- Wolken, sodass man nirgends hindurchsieht.
-- Das Meer driftet langsam (Wind je Schicht); der Controller rückt pro Frame nur einen
-- Teil der Wolken nach, weil alle auf einmal zu bewegen spürbar Bildrate kostet.

export type Layer = {
	Name: string,
	Cell: number, -- Kantenlänge einer Rasterzelle (eine Wolke pro Zelle)
	Inner: number, -- ab hier (Abstand zur Kamera) blendet die Schicht ein ...
	FadeIn: number, -- ... über diese Strecke
	Outer: number, -- bis hier reicht sie, davor blendet sie aus ...
	FadeOut: number, -- ... über diese Strecke
	Scale: NumberRange, -- Vergrößerung der Meshes (waagerecht)
	Height: number, -- Anteil davon in der Höhe (ferne Bänke sind flacher)
	Rise: NumberRange, -- Oberkante relativ zur Meereshöhe
	Meshes: { string },
	Chance: number, -- Anteil der Zellen, in denen eine Wolke steht
	Wind: number, -- Faktor auf die Driftgeschwindigkeit (0 = steht still; das Meer
	-- überall gleich, sonst verschieben sich seine Schichten gegeneinander)
	Transparency: number,
	Seed: number,
	Shift: number?, -- Raster um diesen Anteil einer Zelle versetzt (Füllschicht)
	Detail: boolean?, -- nur bei voller Grafik (Fetzen)
}

local CloudSea = {
	-- Mesh-Assets (assets/blender/build_clouds.py, hochgeladen über den Studio-Import)
	Meshes = {
		A = 138037864992288, -- runde Quellwolke
		B = 70659611178998, -- lange Bank
		C = 86899301190200, -- kleiner Bausch
	},
	Wind = Vector3.new(2.6, 0, 1.1), -- Drift in Studs/s
	Bob = 1.1, -- sanftes Heben und Senken (Studs)
	-- Dunstdecke tief unter den Kuppen, in der Schattenfarbe der Wolken: letzte
	-- Sicherheit, falls zwischen zwei Wolken doch ein Spalt bleibt – nie ein Abgrund.
	FloorDepth = 24,
	FloorShade = 0.5,
	FogMargin = 120, -- Wolken reichen so weit hinter das Ende des Dunsts
	Layers = {
		{
			Name = "Near",
			Cell = 50,
			Inner = 0,
			FadeIn = 0,
			Outer = 390,
			FadeOut = 40,
			Scale = NumberRange.new(4.2, 5.6),
			Height = 0.85,
			Rise = NumberRange.new(-3, 7),
			Meshes = { "A", "A", "B", "C", "A" },
			Chance = 1,
			Wind = 1,
			Transparency = 0,
			Seed = 11,
		},
		-- Füllschicht: größere Wolken, etwas tiefer und versetzt – schließt die Täler
		{
			Name = "NearFill",
			Cell = 66,
			Inner = 0,
			FadeIn = 0,
			Outer = 390,
			FadeOut = 40,
			Scale = NumberRange.new(5.2, 6.6),
			Height = 0.8,
			Rise = NumberRange.new(-10, -4),
			Meshes = { "A", "B", "A" },
			Chance = 1,
			Wind = 1,
			Transparency = 0,
			Seed = 17,
			Shift = 0.5,
		},
		{
			Name = "Mid",
			Cell = 125,
			Inner = 260,
			FadeIn = 70,
			Outer = 960,
			FadeOut = 80,
			Scale = NumberRange.new(9.5, 12.5),
			Height = 0.5,
			Rise = NumberRange.new(-1, 11),
			Meshes = { "A", "B", "A" },
			Chance = 1,
			Wind = 1,
			Transparency = 0,
			Seed = 23,
		},
		{
			Name = "Far",
			Cell = 300,
			Inner = 760,
			FadeIn = 100,
			Outer = 1760,
			FadeOut = 140,
			Scale = NumberRange.new(21, 27),
			Height = 0.3,
			Rise = NumberRange.new(2, 16),
			Meshes = { "A", "B" },
			Chance = 1,
			Wind = 1,
			Transparency = 0,
			Seed = 37,
		},
		-- einzelne Fetzen, die über dem Meer schneller ziehen (immer unter den Wegen)
		{
			Name = "Wisps",
			Cell = 210,
			Inner = 0,
			FadeIn = 0,
			Outer = 640,
			FadeOut = 160,
			Scale = NumberRange.new(1.6, 3.0),
			Height = 0.7,
			Rise = NumberRange.new(16, 30),
			Meshes = { "C", "C", "B" },
			Chance = 0.4,
			Wind = 2.8,
			Transparency = 0.5,
			Seed = 51,
			Detail = true,
		},
	} :: { Layer },
}

return table.freeze(CloudSea)
