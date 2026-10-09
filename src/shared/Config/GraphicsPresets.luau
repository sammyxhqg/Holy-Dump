--!strict
-- Grafik-Stufen. "Auto" wird clientseitig auf Low/Medium/High aufgelöst.

export type Preset = {
	Bloom: boolean,
	SunRays: boolean,
	DepthOfField: boolean,
	AtmosphereGlare: number,
	ParticleRate: number, -- Multiplikator auf die Basisrate jedes Emitters
	DecorLights: boolean, -- zusätzliche, rein dekorative Lichter
	LightShadows: boolean,
	ShootingStarInterval: NumberRange, -- Sekunden zwischen Sternschnuppen
	WorldAnimation: "Full" | "Reduced",
	UiStarCount: number, -- funkelnde Sterne im Title Screen
}

local Presets: { [string]: Preset } = {
	Low = {
		Bloom = false,
		SunRays = false,
		DepthOfField = false,
		AtmosphereGlare = 0,
		ParticleRate = 0.25,
		DecorLights = false,
		LightShadows = false,
		ShootingStarInterval = NumberRange.new(9, 16),
		WorldAnimation = "Reduced",
		UiStarCount = 14,
	},
	Medium = {
		Bloom = true,
		SunRays = false,
		DepthOfField = false,
		AtmosphereGlare = 0.4,
		ParticleRate = 0.6,
		DecorLights = true,
		LightShadows = false,
		ShootingStarInterval = NumberRange.new(5, 10),
		WorldAnimation = "Full",
		UiStarCount = 26,
	},
	High = {
		Bloom = true,
		SunRays = true,
		DepthOfField = true,
		AtmosphereGlare = 0.8,
		ParticleRate = 1,
		DecorLights = true,
		LightShadows = true,
		ShootingStarInterval = NumberRange.new(2.5, 6),
		WorldAnimation = "Full",
		UiStarCount = 40,
	},
}

for name, preset in Presets do
	Presets[name] = table.freeze(preset)
end

return table.freeze(Presets)
