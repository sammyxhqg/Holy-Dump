--!strict
-- Phase 9: Texte der Laternental-Mechaniken (Config.HollowMechanics) und des Bosskampfs
-- gegen Kürbert (Config.Boss.Kuerbert). Ladebildschirm-Tipps (tip.hw.*) und die Geschichte
-- stehen in Locale/Parts/HollowWorld.luau.
--   pip.hw.*         Pip sagt es beim ersten Mal, wenn die Figur einer Mechanik nahe kommt
--   pip.kuerbert.*   Pips Hinweise im Bosskampf
--   grusella.boss.*  Grusella ruft vom Besen (1 … 8 im Kampf, 9 nach dem Sieg)

return {
	de = {
		-- Pip beim ersten Mal
		["pip.hw.lantern"] = "Eine Kürbislaterne! Lauf hin – ich trag dir ihr Licht ein Stück.",
		["pip.hw.glass"] = "Geisterglas! Nur im Laternenlicht kann man darauf stehen. Erst Licht holen!",
		["pip.hw.bell"] = "Eine Spukglocke! Spring hinein – dann tauschen Orange und Lila die Plätze.",
		["pip.hw.candle"] = "Die Kerzen schmelzen, wenn du drauf stehst. Nicht trödeln!",
		["pip.hw.roller"] = "Rollende Kürbisse! Spring drüber – oder mitten drauf!",
		["pip.hw.shy"] = "Ein Schüchterling! Schau ihn an, dann traut er sich nicht näher.",
		["pip.hw.broom"] = "Ein Besen! Steig auf – lenken kannst du ganz von allein.",
		["pip.hw.bats"] = "Fledermäuse! Nicht anfassen – warte, bis der Schwarm vorbeigeflattert ist.",
		["pip.hw.cauldron"] = "Der Kessel dampft so stark – der trägt uns bestimmt nach oben!",

		-- Bosskampf
		["boss.kuerbert.name"] = "Kürbert",
		["boss.kuerbert.title"] = "Wächter des Kürbisschlosses",
		["boss.kuerbert.phase1"] = "Der Kürbiswächter",
		["boss.kuerbert.phase2"] = "Der Glockenturm",
		["boss.kuerbert.phase3"] = "Die gestohlenen Lichter",
		["boss.kuerbert.weak"] = "Sein Kern leuchtet – spring drauf!",
		["pip.kuerbert.lantern"] = "Sein Kern liegt im Schatten! Hol dir Licht an einer Laterne, dann spring drauf!",
		["pip.kuerbert.kneel"] = "Er ist müde! Schnell, mit Laternenlicht auf den leuchtenden Kern!",
		["pip.kuerbert.head"] = "Er öffnet seinen Deckel! Läute die Glocken und klettere hoch zu seinem Kopf!",
		["pip.kuerbert.glass"] = "Der Ring ist weg – nur Geisterglas! Mit Laternenlicht kommst du hinüber.",

		-- Grusella auf dem Besen
		["grusella.boss.1"] = "Hihihi! Kürbert, zeig ihnen, wem die Lichter gehören!",
		["grusella.boss.2"] = "Geht weg! Hier wird es nie wieder dunkel!",
		["grusella.boss.3"] = "Ihr wollt meine Lichter? Dann holt sie euch doch – hihi!",
		["grusella.boss.4"] = "Kürbert! Steh auf, du alter Strohkopf!",
		["grusella.boss.5"] = "Niemand hat mich je eingeladen … warum sollte ich teilen?",
		["grusella.boss.6"] = "Die Sterne haben über mich gelacht. Das hat mir die Stimme gesagt!",
		["grusella.boss.7"] = "Hui, mein Besen ist schneller als ihr!",
		["grusella.boss.8"] = "Lasst Kürbert in Ruhe! Er … er ist mein einziger Freund.",
		["grusella.boss.9"] = "Kürbert? … Ihr habt ihm gar nicht wehgetan. Ihr habt ihn nur beruhigt …",
	},
	en = {
		["pip.hw.lantern"] = "A pumpkin lantern! Run to it – I'll carry its light for you for a bit.",
		["pip.hw.glass"] = "Ghost glass! You can only stand on it in lantern light. Get some light first!",
		["pip.hw.bell"] = "A spook bell! Jump into it – orange and violet will swap places.",
		["pip.hw.candle"] = "The candles melt while you stand on them. Don't dawdle!",
		["pip.hw.roller"] = "Rolling pumpkins! Jump over them – or right on top!",
		["pip.hw.shy"] = "A Shyling! Look at it and it won't dare to come closer.",
		["pip.hw.broom"] = "A broom! Hop on – it flies by itself, you just steer.",
		["pip.hw.bats"] = "Bats! Don't touch them – wait until the swarm has fluttered past.",
		["pip.hw.cauldron"] = "That cauldron steams so much – it'll surely carry us up!",

		["boss.kuerbert.name"] = "Gourdon",
		["boss.kuerbert.title"] = "Guardian of the Pumpkin Castle",
		["boss.kuerbert.phase1"] = "The Pumpkin Guard",
		["boss.kuerbert.phase2"] = "The Bell Tower",
		["boss.kuerbert.phase3"] = "The Stolen Lights",
		["boss.kuerbert.weak"] = "His core is glowing – jump on it!",
		["pip.kuerbert.lantern"] = "His core is in shadow! Grab light from a lantern, then jump on it!",
		["pip.kuerbert.kneel"] = "He's tired! Quick, jump on the glowing core with lantern light!",
		["pip.kuerbert.head"] = "He's opening his lid! Ring the bells and climb up to his head!",
		["pip.kuerbert.glass"] = "The ring is gone – only ghost glass! With lantern light you can cross.",

		["grusella.boss.1"] = "Hee hee! Gourdon, show them who the lights belong to!",
		["grusella.boss.2"] = "Go away! It will never be dark here again!",
		["grusella.boss.3"] = "You want my lights? Come and get them – hee hee!",
		["grusella.boss.4"] = "Gourdon! Get up, you old straw-head!",
		["grusella.boss.5"] = "Nobody ever invited me … why should I share?",
		["grusella.boss.6"] = "The stars laughed at me. The voice told me so!",
		["grusella.boss.7"] = "Whee, my broom is faster than you!",
		["grusella.boss.8"] = "Leave Gourdon alone! He … he's my only friend.",
		["grusella.boss.9"] = "Gourdon? … You didn't hurt him at all. You just calmed him down …",
	},
}
