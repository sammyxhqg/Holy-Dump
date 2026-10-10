--!strict
-- Sternbilder: Spieler verbinden leuchtende Sternpunkte zu Formen.
-- Neue Formen brauchen nur einen Eintrag in Shapes (+ Effekt im
-- ConstellationService). Die Erkennung prüft die Regeln der Reihe nach,
-- die erste passende Form gewinnt.

export type ShapeDef = {
	Id: string,
	Points: number, -- Anzahl verschiedener Sternpunkte
	Closed: boolean, -- Linie endet wieder am ersten Punkt
	-- Winkel (Grad) an den inneren Ecken; bei geschlossenen Formen an allen Ecken
	MinAngle: number?,
	MaxAngle: number?,
	Duration: number, -- Sekunden, bevor die Form verblasst (0 = sofort)
	Cooldown: number, -- Sekunden bis dieselbe Form erneut geht
}

local Shapes: { ShapeDef } = {
	-- Dreieck: Schild um den Mittelpunkt, blockt Gegner und Geschosse
	{
		Id = "Shield",
		Points = 3,
		Closed = true,
		MinAngle = 15,
		Duration = 7,
		Cooldown = 1,
	},
	-- Pfeil: drei Punkte offen, spitzer Winkel in der Mitte = Spitze
	{
		Id = "Arrow",
		Points = 3,
		Closed = false,
		MaxAngle = 80,
		Duration = 0,
		Cooldown = 0.6,
	},
	-- Zwei Punkte: Lichtbrücke dazwischen
	{
		Id = "Bridge",
		Points = 2,
		Closed = false,
		Duration = 9,
		Cooldown = 0.3,
	},
	-- Sternenseil: wie die Brücke zwei Punkte, aber zwischen zwei Seilsternen
	-- (Attribut Rope am Sternpunkt). Steht hinter der Brücke und wird deshalb nie
	-- von der Erkennung gewählt – der Server macht aus einer Brücke zwischen
	-- Seilsternen ein Seil.
	{
		Id = "Rope",
		Points = 2,
		Closed = false,
		Duration = 16,
		Cooldown = 0.5,
	},
}

local byId: { [string]: ShapeDef } = {}
for _, shape in Shapes do
	byId[shape.Id] = table.freeze(shape)
end

return table.freeze({
	Shapes = table.freeze(Shapes),
	ById = table.freeze(byId),

	-- Ab dieser Entfernung (Spieler -> Punkt) leuchtet ein Sternpunkt und ist nutzbar
	ActivationRange = 55,
	-- Längste erlaubte Verbindung zwischen zwei Punkten
	MaxLinkLength = 62,
	-- Bildschirmradius (Referenz-Pixel), in dem der Zeiger einen Punkt "fängt"
	SnapRadius = 46,
	-- Gamepad: Geschwindigkeit des Zeichen-Cursors (Referenz-Pixel/s)
	GamepadCursorSpeed = 900,

	Bridge = table.freeze({
		Width = 6,
		Thickness = 1,
		Drop = 4.2, -- Mitte der Brücke liegt so weit unter den Sternpunkten
		FadeTime = 1.6, -- Blinken vor dem Verschwinden
	}),
	-- Sternenseil: hängt am höheren Seilstern, der Sitz schwingt bis zum tieferen
	Rope = table.freeze({
		SeatRadius = 3.4,
		Drop = 3.4, -- Sitz-Oberkante liegt am Umkehrpunkt so weit unter dem tieferen Stern
		MinPeriod = 3.2,
		MaxPeriod = 5.4,
	}),
	Shield = table.freeze({
		Padding = 5, -- Radius = größter Abstand Mitte->Ecke + Padding
		MinRadius = 10,
	}),
	Arrow = table.freeze({
		Range = 140,
		Radius = 3, -- Dicke des Treffer-Strahls
		Speed = 220, -- nur für den sichtbaren Strahl
	}),

	-- Farben der Effekte
	Colors = table.freeze({
		Line = Color3.fromRGB(255, 226, 150),
		Bridge = Color3.fromRGB(255, 236, 180),
		Shield = Color3.fromRGB(150, 226, 255),
		Arrow = Color3.fromRGB(255, 201, 60),
		Rope = Color3.fromRGB(120, 240, 220),
		Fizzle = Color3.fromRGB(160, 150, 210),
	}),
})
