--!strict
-- Farben, Schriften und kleine Bau-Helfer für die Bildschirme in ReplicatedFirst.
-- Spiegelt Shared.Theme (Farben, Schriften, UI-Skalierung wie useViewport.scaleFor) –
-- das Theme selbst ist hier noch nicht ladbar. Bei Änderungen am Theme mitziehen.

local hex = Color3.fromHex

local function family(name: string, weight: Enum.FontWeight?): Font
	return Font.new("rbxasset://fonts/families/" .. name .. ".json", weight or Enum.FontWeight.Regular)
end

local Style = {}

Style.Colors = table.freeze({
	NightDeep = hex("#0B0828"),
	EnamelDeep = hex("#110F35"),
	Enamel = hex("#1D1B52"),
	Panel = hex("#120E33"),
	Brass = hex("#F0B848"),
	BrassDark = hex("#A16B22"),
	Cream = hex("#FFF2D9"),
	CreamMuted = hex("#B9B0D9"),
	Star = hex("#FFC93C"),
	StarShadow = hex("#D98A1C"),
	StarWarm = hex("#FFAE2E"),
	StarPale = hex("#FFF1BF"),
	StarWhite = hex("#FFFDF4"),
	StarBlue = hex("#D6E2FF"),
	Violet = hex("#A58CFF"),
	Outline = hex("#140A33"),
	-- Kürbisnacht
	SpookyTop = hex("#140A2A"),
	SpookyMid = hex("#2E1247"),
	SpookyLow = hex("#5A2A3A"),
	Pumpkin = hex("#FF9A3C"),
	PumpkinLight = hex("#FFC46B"),
	-- Fledermäuse lila wie das Sternwesen Batty (dunkel wären sie auf dem Nachthimmel unsichtbar)
	Bat = hex("#7A56C8"),
	BatWing = hex("#5E40A8"),
})

Style.Fonts = table.freeze({
	Logo = family("LuckiestGuy"),
	Display = family("FredokaOne"),
	BodyBold = family("BuilderSans", Enum.FontWeight.Bold),
})

-- wie useViewport.scaleFor (Theme.Scale: Referenzhöhe 720, Grenzen 0.62 … 1.6)
function Style.scaleFor(size: Vector2): number
	if size.X <= 0 or size.Y <= 0 then
		return 1
	end
	local byHeight = size.Y / 720
	local byWidth = size.X / (720 * 16 / 9)
	return math.clamp(math.min(byHeight, byWidth * 1.15), 0.62, 1.6)
end

-- Instanz mit Eigenschaften anlegen (Parent zuletzt, damit nichts halbfertig gezeichnet wird)
function Style.make(className: string, props: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for key, value in props do
		(instance :: any)[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

-- Unsichtbarer Rahmen (Halter für Gruppen)
function Style.holder(props: { [string]: any }, parent: Instance?): Frame
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	return Style.make("Frame", props, parent)
end

-- Gefüllte Fläche mit runden Ecken (radius als Anteil: 0.5 = Kreis/Pille)
function Style.blob(props: { [string]: any }, radius: number, parent: Instance?): Frame
	props.BorderSizePixel = 0
	local frame = Style.make("Frame", props, parent)
	Style.make("UICorner", { CornerRadius = UDim.new(radius, 0) }, frame)
	return frame
end

return table.freeze(Style)
