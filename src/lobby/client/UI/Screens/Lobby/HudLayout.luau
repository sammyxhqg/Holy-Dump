--!strict
-- Maße der Menü-Leiste oben rechts im Lobby-HUD – rein rechnend, damit sich die Aufteilung
-- für jede Bildschirmbreite nachprüfen lässt.
--
-- Die Leiste teilt sich die obere Kante mit der Boss-Plakette des Nox-Raids (Mitte bei 36 %
-- der Breite, 440 breit), den Hinweisen und dem Arena-Banner (mittig, eine Zeile höher) und
-- der Party-Leiste links. Darum passen je nach Breite nur drei bis fünf Knöpfe in die
-- Hauptreihe; was nicht hineinpasst, liegt hinter "Mehr" in einer zweiten Reihe.
--
--   Canvas-Breite (Referenz-Pixel, Höhe 720)   Knöpfe   linke Kante der Reihe   Raid-Plakette endet
--   1113  (4:3 – alles schmaler als 16:10)        4          709                    621
--   1210  (19,5:9-Handy mit Safe Area)            5          710                    656
--   1280  (16:9)                                  5          780                    681

local HudLayout = {}

HudLayout.Button = 82 -- Durchmesser eines Knopfs (Theme.Size.IconButton)
HudLayout.Gap = 14 -- Abstand zwischen zwei Knöpfen (Theme.Spacing.M)
HudLayout.Margin = 14 -- Abstand zum rechten Rand
HudLayout.Overhang = 20 -- so weit ragt eine Beschriftung über ihren Knopf hinaus
HudLayout.Breathing = 10 -- Luft zwischen Raid-Plakette und Leiste
HudLayout.MinMain = 2
HudLayout.MaxMain = 5

-- Zweite Reihe ("Mehr"): kleinere Knöpfe mit eigener, schmalerer Beschriftung
HudLayout.MoreButton = 64
HudLayout.MoreCell = 112
HudLayout.MorePadding = 12

-- Rechte Kante der Raid-Plakette (RaidHud: Mitte bei 0,36 der Breite, 440 breit)
local function raidEdge(width: number): number
	return width * 0.36 + 220
end

-- Breite einer Reihe aus n Knöpfen
function HudLayout.rowWidth(count: number): number
	return count * HudLayout.Button + math.max(0, count - 1) * HudLayout.Gap
end

-- So viele Knöpfe passen bei dieser Canvas-Breite in die Hauptreihe
function HudLayout.maxMain(width: number): number
	local free = width - raidEdge(width) - HudLayout.Breathing - HudLayout.Overhang - HudLayout.Margin
	local count = math.floor((free + HudLayout.Gap) / (HudLayout.Button + HudLayout.Gap))
	return math.clamp(count, HudLayout.MinMain, HudLayout.MaxMain)
end

-- Teilt die sichtbaren Menüs (in ihrer Reihenfolge) auf: Hauptreihe und "Mehr".
-- pinned (z. B. der Knopf, auf den Pip gerade zeigt) bleibt immer in der Hauptreihe.
function HudLayout.split(ids: { string }, width: number, pinned: string?): ({ string }, { string })
	local limit = HudLayout.maxMain(width)
	if #ids <= limit then
		return table.clone(ids), {}
	end
	-- ein Platz gehört dem "Mehr"-Knopf
	local slots = limit - 1
	local main: { string } = {}
	local more: { string } = {}
	local pinIndex = if pinned then table.find(ids, pinned) else nil
	-- liegt der angepinnte Knopf weiter hinten, macht der letzte der vorderen ihm Platz
	local front = if pinIndex and pinIndex > slots then slots - 1 else slots
	for index, id in ids do
		if index <= front or index == pinIndex then
			table.insert(main, id)
		else
			table.insert(more, id)
		end
	end
	return main, more
end

return table.freeze(HudLayout)
