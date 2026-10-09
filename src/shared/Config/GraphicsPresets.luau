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
	},
	Medium = {
		Bloom = true,
		SunRays = false,
		DepthOfField = false,
		ParticleRate = 0.6,
		DecorLights = true,
		LightShadows = false,
		ShootingStarInterval = NumberRange.new(5, 10),
		WorldAnimation = "Full",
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
	},
}

for name, preset in Presets do
	Presets[name] = table.freeze(preset)
end

return table.freeze(Presets)
