--!strict
-- Deko für die Himmelsinsel. Jedes Objekt ist ein Eintrag hier plus ein Modell gleichen
-- Namens in der Asset-Bibliothek (assets/blender/build_island.py, build_deco_nature.py,
-- build_deco_furniture.py). Texte stehen in Locale unter "deco.<Id>".
--
--   Radius  Grundfläche für das Bausystem (Abstand zu anderen Objekten)
--   Flat    liegt flach am Boden (Wegplatten, Teppiche): darf unter anderem stehen
--   Light   leuchtet (Farbe des Lichts); das Bausystem setzt eine Lichtquelle hinein
--   Level   erst ab dieser Insel-Stufe kaufbar
--   Box     Kollision als Kasten (Breite, Höhe, Tiefe) statt als Säule – für Zäune und Mauern
--   Posts   Durchgang: nur zwei Pfosten im Abstand ±Posts stehen im Weg (Tore, Bögen)
--   Open    steht nie im Weg
--
-- Neues Objekt: Modell bauen (Ursprung unten Mitte, innerhalb von Radius), in
-- assets/catalog.json unter "Island/Deco/..." eintragen und importieren, Eintrag hier, Text
-- in Locale, dann im Lobby-Studio tools/studio/12_build_island.luau ausführen.

export type DecoDef = {
	Id: string,
	Category: "Light" | "Plant" | "Fence" | "Water" | "Seat" | "Path" | "Special",
	Price: number,
	Radius: number,
	Flat: boolean?,
	Light: Color3?,
	Level: number?,
	Box: Vector3?,
	Posts: number?,
	Open: boolean?,
	-- Besondere Deko (Sternenpass, Shop, Events): nicht zu kaufen, sondern freizuschalten
	-- (Belohnung { Kind = "Deco", Id }, Spielstand Live.Deco); danach beliebig oft aufstellbar.
	Exclusive: boolean?,
	Model: string?, -- nutzt das Modell eines anderen Objekts (Standard: Modell mit dem Namen Id)
	Tint: Color3?, -- färbt die leuchtenden Teile des Modells um
}

local rgb = Color3.fromRGB
local WARM = rgb(255, 205, 130)
local COOL = rgb(150, 220, 255)

local List: { DecoDef } = {
	-- Lichter
	{ Id = "IsleLantern", Category = "Light", Price = 120, Radius = 1.2, Light = WARM },
	{ Id = "IsleStarLamp", Category = "Light", Price = 260, Radius = 1.4, Light = COOL },
	{ Id = "IsleCandles", Category = "Light", Price = 90, Radius = 1.0, Light = WARM },
	{
		Id = "IsleLampArch",
		Category = "Light",
		Price = 480,
		Radius = 2.6,
		Light = WARM,
		Level = 2,
		Posts = 2.1,
	},
	{ Id = "IsleCampfire", Category = "Light", Price = 340, Radius = 2.0, Light = rgb(255, 160, 90) },
	-- Pflanzen
	{ Id = "IsleFlowerBed", Category = "Plant", Price = 80, Radius = 1.8 },
	{ Id = "IsleGlowBush", Category = "Plant", Price = 110, Radius = 1.6 },
	{ Id = "IsleSapling", Category = "Plant", Price = 200, Radius = 1.8 },
	{ Id = "IsleMoonTree", Category = "Plant", Price = 650, Radius = 3.2, Level = 2 },
	{ Id = "IsleShroomRing", Category = "Plant", Price = 240, Radius = 2.4 },
	{ Id = "IsleReeds", Category = "Plant", Price = 70, Radius = 1.2 },
	{ Id = "IsleFernPot", Category = "Plant", Price = 95, Radius = 1.0 },
	{ Id = "IsleVineArch", Category = "Plant", Price = 520, Radius = 2.6, Level = 2, Posts = 1.9 },
	-- Zäune und Mauern
	{ Id = "IsleFence", Category = "Fence", Price = 45, Radius = 1.6, Box = Vector3.new(3, 1.3, 0.4) },
	{ Id = "IsleStoneWall", Category = "Fence", Price = 75, Radius = 1.6, Box = Vector3.new(3, 1.1, 1) },
	{ Id = "IsleHedge", Category = "Fence", Price = 60, Radius = 1.6, Box = Vector3.new(3, 1.35, 1.1) },
	{ Id = "IsleGate", Category = "Fence", Price = 380, Radius = 2.4, Posts = 1.76 },
	-- Wasser
	{ Id = "IsleFountain", Category = "Water", Price = 1200, Radius = 3.4, Level = 3 },
	{ Id = "IsleBirdbath", Category = "Water", Price = 280, Radius = 1.4 },
	{ Id = "IsleWell", Category = "Water", Price = 700, Radius = 2.2, Level = 2 },
	{ Id = "IslePondlet", Category = "Water", Price = 900, Radius = 3.6, Flat = true, Level = 3 },
	-- Sitzen
	{ Id = "IsleStarBench", Category = "Seat", Price = 220, Radius = 2.0 },
	{ Id = "IsleSwing", Category = "Seat", Price = 560, Radius = 2.4, Level = 2 },
	{ Id = "IslePicnic", Category = "Seat", Price = 420, Radius = 2.6 },
	{ Id = "IsleHammock", Category = "Seat", Price = 640, Radius = 2.8, Level = 3 },
	-- Wege
	{ Id = "IslePathStone", Category = "Path", Price = 25, Radius = 1.4, Flat = true },
	{ Id = "IslePathStar", Category = "Path", Price = 60, Radius = 1.6, Flat = true },
	{ Id = "IsleRug", Category = "Path", Price = 180, Radius = 2.4, Flat = true },
	-- Besonderes
	{ Id = "IsleSignpost", Category = "Special", Price = 150, Radius = 1.0 },
	{ Id = "IsleStatuePip", Category = "Special", Price = 1500, Radius = 2.0, Level = 3 },
	{ Id = "IsleTelescope", Category = "Special", Price = 850, Radius = 1.6, Level = 2 },
	{ Id = "IsleWindchime", Category = "Special", Price = 300, Radius = 1.0 },
	{ Id = "IsleFlag", Category = "Special", Price = 200, Radius = 1.0 },
	{
		Id = "IsleCrystal",
		Category = "Special",
		Price = 950,
		Radius = 1.8,
		Light = rgb(190, 150, 255),
		Level = 4,
	},
	{ Id = "IsleMailbox", Category = "Special", Price = 160, Radius = 0.9 },
	{ Id = "IsleStarGlobe", Category = "Special", Price = 2400, Radius = 2.2, Light = COOL, Level = 5 },
	-- Besondere Deko: vorhandene Modelle in eigener Farbe. Kostet nichts, sobald sie
	-- freigeschaltet ist (P1 = Sternenpass Saison 1, Sh = Shop).
	{
		Id = "P1StarLampRose",
		Category = "Light",
		Price = 0,
		Radius = 1.4,
		Light = rgb(255, 150, 200),
		Exclusive = true,
		Model = "IsleStarLamp",
		Tint = rgb(255, 150, 200),
	},
	{
		Id = "P1LanternMoon",
		Category = "Light",
		Price = 0,
		Radius = 1.2,
		Light = rgb(170, 200, 255),
		Exclusive = true,
		Model = "IsleLantern",
		Tint = rgb(170, 200, 255),
	},
	{
		Id = "P1CrystalGold",
		Category = "Special",
		Price = 0,
		Radius = 1.8,
		Light = rgb(255, 205, 90),
		Exclusive = true,
		Model = "IsleCrystal",
		Tint = rgb(255, 205, 90),
	},
	{
		Id = "P1GlobeAurora",
		Category = "Special",
		Price = 0,
		Radius = 2.2,
		Light = rgb(120, 235, 190),
		Exclusive = true,
		Model = "IsleStarGlobe",
		Tint = rgb(120, 235, 190),
	},
	{
		Id = "ShCampfireViolet",
		Category = "Light",
		Price = 0,
		Radius = 2.0,
		Light = rgb(190, 140, 255),
		Exclusive = true,
		Model = "IsleCampfire",
		Tint = rgb(190, 140, 255),
	},
	-- Kürbisnacht (Halloween): eigene Modelle (assets/blender/build_halloween_deco.py),
	-- freizuschalten im Event-Shop für Kürbislichter (Config.Halloween.Shop)
	{
		Id = "IslePumpkinLantern",
		Category = "Light",
		Price = 0,
		Radius = 1.3,
		Light = rgb(255, 160, 70),
		Exclusive = true,
	},
	{ Id = "IslePumpkinPatch", Category = "Plant", Price = 0, Radius = 2.8, Exclusive = true },
	{
		Id = "IsleGhostLamp",
		Category = "Light",
		Price = 0,
		Radius = 1.2,
		Light = rgb(200, 180, 255),
		Exclusive = true,
	},
	{
		Id = "IsleCauldron",
		Category = "Special",
		Price = 0,
		Radius = 1.7,
		Light = rgb(150, 235, 140),
		Exclusive = true,
	},
}

local byId: { [string]: DecoDef } = {}
for _, def in List do
	assert(not byId[def.Id], `Deko doppelt: {def.Id}`)
	byId[def.Id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(byId),
	Categories = table.freeze({ "Light", "Plant", "Fence", "Water", "Seat", "Path", "Special" }),
})
