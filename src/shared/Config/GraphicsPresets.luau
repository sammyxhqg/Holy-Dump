--!strict
-- Grafik-Stufen. "Auto" wird clientseitig auf Low/Medium/High aufgelöst.

export type Preset = {
	Bloom: boolean,
	SunRays: boolean,
	DepthOfField: boolean,
	ParticleRate: number, -- Multiplikator auf die Basisrate jedes Emitters
	DecorLights: boolean, -- zusätzliche, rein dekorative Lichter
	LightShadows: boolean,
	ShootingStarInterval: NumberRange, -- Sekunden zwischen Sternschnuppen
	WorldAnimation: "Full" | "Reduced",
	-- Abstimmung der Welt je Stufe (GraphicsController). Schwächere Geräte rechnen das Licht
	-- einfacher: ohne Glühen wirkt Neon dort als grelle Fläche und lokale Lichter überstrahlen.
	Exposure: number, -- Versatz der Belichtung (negativ = dunkler)
	Neon: number, -- Faktor auf die Farbe leuchtender Teile der Welt
	LocalLights: number, -- Faktor auf die Helligkeit der Lichter in der Welt
	Halo: number, -- Faktor auf die Deckkraft der Lichtscheine um Sammelobjekte
	SmallShadows: number, -- Teile, deren größte Seite kleiner ist, werfen keinen Schatten
}

local Presets: { [string]: Preset } = {
	Low = {
		Bloom = false,
		SunRays = false,
		DepthOfField = false,
		ParticleRate = 0.25,
		DecorLights = false,
		LightShadows = false,
		ShootingStarInterval = NumberRange.new(9, 16),
		WorldAnimation = "Reduced",
		Exposure = -0.35,
		Neon = 0.5,
		LocalLights = 0.55,
		Halo = 0.5,
		SmallShadows = 60,
	},
	Medium = {
		Bloom = false,
		SunRays = false,
		DepthOfField = false,
		ParticleRate = 0.6,
		DecorLights = true,
		LightShadows = false,
		ShootingStarInterval = NumberRange.new(5, 10),
		WorldAnimation = "Full",
		Exposure = -0.25,
		Neon = 0.6,
		LocalLights = 0.65,
		Halo = 0.6,
		SmallShadows = 14,
	},
	High = {
		Bloom = true,
		SunRays = true,
		DepthOfField = true,
		ParticleRate = 1,
		DecorLights = true,
		LightShadows = true,
		ShootingStarInterval = NumberRange.new(2.5, 6),
		WorldAnimation = "Full",
		Exposure = 0,
		Neon = 0.8,
		LocalLights = 0.85,
		Halo = 0.8,
		SmallShadows = 5,
	},
}

for name, preset in Presets do
	Presets[name] = table.freeze(preset)
end

return table.freeze(Presets)
