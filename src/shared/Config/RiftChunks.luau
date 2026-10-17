--!strict
-- Level-Stücke der Himmelsrisse. Jedes Stück ist ein Model gleichen Namens in
-- ServerStorage.RiftChunks (gebaut mit tools/studio/rifts/, siehe README dort): in sich
-- geschlossen, Eingang im Ursprung, Ausgang als Attribut "Exit" am Model. Länge und
-- Richtzeit misst der Bau und legt sie als Attribute "Length" und "ParTime" ab.
--
--   Slot        "Start" | "Mid" | "End" | "Arena" (Arena = Kampfplatz eines Riss-Wächters)
--   Theme       Thema (Config.Rifts.Themes) oder "Any"
--   Difficulty  1 (leicht) .. 5 (schwer) – die Stufe wählt passende Stücke
--   Tags        was das Stück verlangt oder enthält; das erste Tag ist seine Art
--               (nicht mehrmals hintereinander dieselbe): "Jump", "Moving", "Timing",
--               "Bridge", "Rope", "Shield", "Arrow", "Enemy", "Bounce", "Wind", "Glide"
--   Guardian    nur Arena: welcher Riss-Wächter hier wartet
--
-- Neues Stück: in tools/studio/rifts/ bauen und hier eintragen – mehr nicht.

export type ChunkDef = {
	Id: string,
	Slot: "Start" | "Mid" | "End" | "Arena",
	Theme: string,
	Difficulty: number,
	Tags: { string },
	Guardian: string?,
}

local List: { ChunkDef } = {}

local function add(
	theme: string,
	slot: any,
	id: string,
	difficulty: number,
	tags: { string },
	guardian: string?
)
	table.insert(
		List,
		table.freeze({
			Id = id,
			Slot = slot,
			Theme = theme,
			Difficulty = difficulty,
			Tags = table.freeze(tags),
			Guardian = guardian,
		})
	)
end

-- Glühwiesen-Risse ---------------------------------------------------------------------
add("Meadow", "Start", "M_Start", 1, {})
add("Meadow", "End", "M_End", 1, {})
add("Meadow", "Mid", "M_Petals", 1, { "Jump" })
add("Meadow", "Mid", "M_Drift", 1, { "Moving" })
add("Meadow", "Mid", "M_Shrooms", 1, { "Bounce" })
add("Meadow", "Mid", "M_Bridge", 2, { "Bridge" })
add("Meadow", "Mid", "M_Crumble", 2, { "Timing" })
add("Meadow", "Mid", "M_Patrol", 2, { "Enemy", "Jump" })
add("Meadow", "Mid", "M_Blink", 3, { "Timing" })
add("Meadow", "Mid", "M_Rope", 3, { "Rope" })
add("Meadow", "Mid", "M_Spin", 3, { "Moving", "Timing" })
add("Meadow", "Mid", "M_Volley", 4, { "Shield", "Enemy" })
add("Meadow", "Mid", "M_Gale", 4, { "Wind", "Jump" })
add("Meadow", "Mid", "M_Gauntlet", 5, { "Enemy", "Arrow" })
add("Meadow", "Mid", "M_Chaos", 5, { "Timing", "Moving" })

-- Zwischenhimmel -----------------------------------------------------------------------
add("Between", "Start", "B_Start", 1, {})
add("Between", "End", "B_End", 1, {})
add("Between", "Mid", "B_Shards", 1, { "Jump" })
add("Between", "Mid", "B_Glass", 1, { "Bridge" })
add("Between", "Mid", "B_Falls", 1, { "Glide" })
add("Between", "Mid", "B_Orbit", 2, { "Moving" })
add("Between", "Mid", "B_Flicker", 2, { "Timing" })
add("Between", "Mid", "B_Wisps", 2, { "Enemy", "Jump" })
add("Between", "Mid", "B_Ladder", 3, { "Bounce", "Jump" })
add("Between", "Mid", "B_Tether", 3, { "Rope" })
add("Between", "Mid", "B_Rings", 3, { "Moving", "Timing" })
add("Between", "Mid", "B_Eater", 4, { "Enemy", "Bridge" })
add("Between", "Mid", "B_Storm", 4, { "Wind", "Timing" })
add("Between", "Mid", "B_Mirror", 5, { "Shield", "Arrow" })
add("Between", "Mid", "B_Fracture", 5, { "Timing", "Jump" })

-- Kürbisnacht (Halloween; tools/studio/rifts/chunks_pumpkin.luau) ---------------------------
add("Pumpkin", "Start", "P_Start", 1, {})
add("Pumpkin", "End", "P_End", 1, {})
add("Pumpkin", "Mid", "P_Stumps", 1, { "Jump" })
add("Pumpkin", "Mid", "P_Carts", 1, { "Moving" })
add("Pumpkin", "Mid", "P_Hayride", 1, { "Bounce" })
add("Pumpkin", "Mid", "P_Planks", 2, { "Timing" })
add("Pumpkin", "Mid", "P_Lanterns", 2, { "Bridge" })
add("Pumpkin", "Mid", "P_Ghosts", 2, { "Enemy", "Jump" })
add("Pumpkin", "Mid", "P_Wheels", 3, { "Moving", "Timing" })
add("Pumpkin", "Mid", "P_Vines", 3, { "Rope" })
add("Pumpkin", "Mid", "P_GhostGlass", 3, { "Timing", "Jump" })
add("Pumpkin", "Mid", "P_Scarecrows", 4, { "Shield", "Enemy" })
add("Pumpkin", "Mid", "P_Gale", 4, { "Wind", "Jump" })
add("Pumpkin", "Mid", "P_Harvest", 5, { "Enemy", "Arrow" })
add("Pumpkin", "Mid", "P_Midnight", 5, { "Timing", "Moving" })

-- Arenen der Riss-Wächter (gehören zu keinem Thema) -----------------------------------------
add("Any", "Arena", "A_Warden", 3, {}, "Warden")
add("Any", "Arena", "A_Devourer", 5, {}, "Devourer")

local byId: { [string]: ChunkDef } = {}
for _, def in List do
	assert(not byId[def.Id], `Riss-Stück doppelt: {def.Id}`)
	byId[def.Id] = def
end

return table.freeze({
	List = table.freeze(List),
	ById = table.freeze(byId),
})
