--!strict
-- Eigener Ladebildschirm beim Betreten eines Places (statt des Roblox-Standards), gebaut
-- aus einfachen Instanzen – React gibt es in ReplicatedFirst noch nicht.
--
-- Zwei Formen, für den Spieler immer EIN durchgehender Bildschirm:
--   * Neu beigetreten: Nachthimmel mit Sternenfeld, das STARFALL-Logo, unten ein
--     hüpfender Pip-Stern, Fortschrittsbalken mit Prozent und eine lustige Statuszeile.
--     Sobald AssetIds da sind (setImages), blendet die Key Art ein (keyart_main bzw. zur
--     Kürbisnacht keyart_halloween, gerendert mit tools/render_keyart.py); fehlt sie, bleibt
--     der Verlauf, zur Kürbisnacht mit Fledermäusen (und dem Kürbis-Icon als Mond).
--     Das Logo steht dort, wo gleich das Title-Logo erscheint, und geht vor der Übergabe.
--   * Ankunft per Teleport: der mitgebrachte Reise-Bildschirm (UI/Screens/LoadingScreen)
--     bleibt stehen; nur dessen Standbild-Spinner wird gegen dieselbe Fortschrittsleiste
--     getauscht, die direkt in seine CanvasGroup kommt – so blendet alles gemeinsam aus.
--
-- Bewegung läuft über endlos wiederholte Tweens (kein Code pro Frame); finish() blendet
-- aus, hält alle Tweens an und räumt alles weg.

local ContentProvider = game:GetService("ContentProvider")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Spinner = require(script.Parent.Spinner)
local Strings = require(script.Parent.Strings)
local Style = require(script.Parent.Style)

local Colors = Style.Colors
local make = Style.make
local holder = Style.holder
local blob = Style.blob

local DISPLAY_ORDER = 200 -- über allem, auch über dem Reise-Ladebildschirm (100)
local DOT_COUNT = 56 -- kleine Sternpunkte (ein Drittel funkelt)
local SPARKLE_COUNT = 16 -- große Kreuzsterne
local LOGO_Y = 0.25 -- wie das Title-Logo (LogoGroup 0.06 + halbe Höhe der Gruppe)
local ART_TIMEOUT = 6 -- so lange darf die Key Art laden, sonst bleibt der Verlauf
local LINE_TIME = 2.6 -- so lange steht eine Statuszeile
local FADE_TIME = 0.6 -- wie früher ArrivalScreen
local LOGO_FADE = 0.3 -- das eigene Logo geht vorher
local STRIP_WIDTH = 520
local STRIP_HEIGHT = 60
local STRIP_BOTTOM = 22
local PIP_SIZE = 40
local TEXT_SIZE = 19

export type JoinScreen = {
	Arrival: boolean, -- true: Teleport-Ankunft (mitgebrachter Bildschirm)
	setProgress: (self: JoinScreen, value: number) -> (),
	nudge: (self: JoinScreen, target: number) -> (),
	setHalloween: (self: JoinScreen) -> (),
	setImages: (self: JoinScreen, images: { [string]: string }) -> (),
	finish: (self: JoinScreen, doneText: string?, onLogoGone: (() -> ())?) -> (),
	destroy: (self: JoinScreen) -> (),
}

local JoinScreen = {}
JoinScreen.__index = JoinScreen

local function loopTween(list: { Tween }, instance: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(instance, info, goal)
	table.insert(list, tween)
	tween:Play()
	return tween
end

local function gradient(parent: Instance, top: Color3, mid: Color3, low: Color3)
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, top),
			ColorSequenceKeypoint.new(0.55, mid),
			ColorSequenceKeypoint.new(1, low),
		}),
	}, parent)
end

local function textStroke(label: Instance)
	make("UIStroke", {
		Color = Colors.Outline,
		Thickness = 1.5,
		Transparency = 0.35,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, label)
end

---------------------------------------------------------------------------
-- Fortschrittsleiste (beide Formen)
---------------------------------------------------------------------------

local function buildStrip(self: any, parent: Instance, zIndex: number)
	local strip = holder({
		Name = "SF_JoinProgress",
		ZIndex = zIndex,
		Size = UDim2.new(1, -44, 0, STRIP_HEIGHT),
		Position = UDim2.new(0.5, 0, 1, -STRIP_BOTTOM),
		AnchorPoint = Vector2.new(0.5, 1),
	}, parent)
	make("UISizeConstraint", { MaxSize = Vector2.new(STRIP_WIDTH, STRIP_HEIGHT) }, strip)

	self._spinner = Spinner.new(PIP_SIZE, {
		Name = "Pip",
		Position = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0, 1),
	}, strip)
	self._spinner:play()

	local left = PIP_SIZE + 14
	local status = make("TextLabel", {
		Name = "Status",
		BackgroundTransparency = 1,
		FontFace = Style.Fonts.Display,
		TextSize = TEXT_SIZE,
		TextColor3 = Colors.StarPale,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "",
		Size = UDim2.new(1, -(left + 72), 0, 24),
		Position = UDim2.fromOffset(left, 2),
	}, strip)
	textStroke(status)
	local percent = make("TextLabel", {
		Name = "Percent",
		BackgroundTransparency = 1,
		FontFace = Style.Fonts.Display,
		TextSize = TEXT_SIZE,
		TextColor3 = Colors.Brass,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "0 %",
		Size = UDim2.fromOffset(72, 24),
		Position = UDim2.new(1, 0, 0, 2),
		AnchorPoint = Vector2.new(1, 0),
	}, strip)
	textStroke(percent)

	local track = blob({
		Name = "Track",
		BackgroundColor3 = Colors.NightDeep,
		BackgroundTransparency = 0.2,
		Size = UDim2.new(1, -left, 0, 14),
		Position = UDim2.fromOffset(left, 34),
	}, 0.5, strip)
	make("UIStroke", {
		Color = Colors.BrassDark,
		Thickness = 2,
		Transparency = 0.15,
	}, track)
	local fill = blob({
		Name = "Fill",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(0, 1),
	}, 0.5, track)
	make("UIGradient", {
		Color = ColorSequence.new(Colors.StarWarm, Colors.Star),
	}, fill)
	-- heller Glanz oben auf dem Balken
	blob({
		Name = "Shine",
		BackgroundColor3 = Colors.StarPale,
		BackgroundTransparency = 0.45,
		Size = UDim2.new(1, -6, 0.3, 0),
		Position = UDim2.new(0, 3, 0.16, 0),
	}, 0.5, fill)

	self._strip = strip
	self._status = status
	self._percent = percent
	self._fill = fill
	local fadeInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	self._statusOut = TweenService:Create(status, fadeInfo, { TextTransparency = 1 })
	self._statusIn = TweenService:Create(status, fadeInfo, { TextTransparency = 0 })
end

-- Statuszeilen reihum; zur Kürbisnacht abwechselnd mit den gruseligen
local function nextLine(self: any): string
	local strings: Strings.Strings = self._strings
	self._lineIndex += 1
	if self._spooky and self._lineIndex % 2 == 0 then
		local spooky = strings.SpookyLines
		return spooky[(self._spookyStart + self._lineIndex // 2) % #spooky + 1]
	end
	local lines = strings.Lines
	return lines[(self._lineStart + self._lineIndex) % #lines + 1]
end

local function startLines(self: any)
	self._status.Text = nextLine(self)
	self._lineThread = task.spawn(function()
		while true do
			task.wait(LINE_TIME)
			self._statusOut:Play()
			task.wait(0.18)
			self._status.Text = nextLine(self)
			self._statusIn:Play()
		end
	end)
end

---------------------------------------------------------------------------
-- Volle Form: Himmel, Key Art, Sterne, Logo
---------------------------------------------------------------------------

-- Sternenfeld: viele kleine Punkte (oben dichter, ein Teil funkelt) und große Kreuzsterne
local function buildStars(self: any, root: Instance)
	local random = Random.new(17)
	local dots = holder({ Name = "Dots", Size = UDim2.fromScale(1, 1), ZIndex = 3 }, root)
	local tints = { Colors.StarWhite, Colors.StarPale, Colors.StarBlue }
	for i = 1, DOT_COUNT do
		local size = math.floor(random:NextNumber(2, 5.5))
		local dot = blob({
			BackgroundColor3 = tints[i % #tints + 1],
			BackgroundTransparency = random:NextNumber(0, 0.35),
			Size = UDim2.fromOffset(size, size),
			Position = UDim2.fromScale(random:NextNumber(0.01, 0.99), random:NextNumber() ^ 1.5 * 0.8),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, 0.5, dots)
		if i % 3 == 0 then
			local tween = loopTween(
				self._loops,
				dot,
				TweenInfo.new(
					random:NextNumber(0.9, 2),
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					-1,
					true,
					random:NextNumber(0, 1.5)
				),
				{ BackgroundTransparency = 0.85 }
			)
			table.insert(self._dotTweens, tween)
		end
	end
	self._dots = dots

	-- Kreuzsterne bleiben auch über der Key Art (nur im Himmel, oberhalb der Insel)
	local sparkles = holder({ Name = "Sparkles", Size = UDim2.fromScale(1, 1), ZIndex = 4 }, root)
	for i = 1, SPARKLE_COUNT do
		local size = random:NextNumber(16, 38)
		local star = make("TextLabel", {
			Name = "S" .. i,
			BackgroundTransparency = 1,
			Text = "✦",
			TextScaled = true,
			FontFace = Style.Fonts.Display,
			TextColor3 = if i % 4 == 0 then Colors.Star else Colors.StarPale,
			TextTransparency = 0.05,
			Rotation = -12,
			Size = UDim2.fromOffset(size, size),
			Position = UDim2.fromScale(random:NextNumber(0.04, 0.96), random:NextNumber(0.04, 0.5)),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, sparkles)
		loopTween(
			self._loops,
			star,
			TweenInfo.new(
				random:NextNumber(0.9, 1.9),
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut,
				-1,
				true,
				random:NextNumber(0, 1.4)
			),
			{ TextTransparency = 0.85, Rotation = 12 }
		)
	end
end

local function buildSky(self: any, root: Instance)
	local sky = make("Frame", {
		Name = "Sky",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
	}, root)
	gradient(sky, Colors.NightDeep, Colors.EnamelDeep, Colors.Enamel)

	-- Kürbisnacht-Himmel liegt bereit und wird bei Bedarf eingeblendet
	local spooky = make("Frame", {
		Name = "SpookySky",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, root)
	gradient(spooky, Colors.SpookyTop, Colors.SpookyMid, Colors.SpookyLow)
	self._spookySky = spooky

	buildStars(self, root)

	-- weiches Leuchten hinter dem Logo; das Bild kommt erst mit AssetIds (setImages)
	self._glow = make("ImageLabel", {
		Name = "Glow",
		BackgroundTransparency = 1,
		ImageColor3 = Colors.Violet,
		ImageTransparency = 1,
		Size = UDim2.fromOffset(820, 420),
		Position = UDim2.fromScale(0.5, LOGO_Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 4,
	}, root)
end

-- Key Art (assets/keyart): blendet über dem Verlauf ein, sobald das Bild geladen ist
local function showArt(self: any, image: string)
	self._artId = image
	task.spawn(function()
		local ok = false
		local done = false
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync({ image }, function(_, status)
					ok = status == Enum.AssetFetchStatus.Success
				end)
			end)
			done = true
		end)
		local deadline = os.clock() + ART_TIMEOUT
		while not done and os.clock() < deadline do
			task.wait(0.05)
		end
		if not ok or self._finished or self._artId ~= image then
			return
		end
		local art = make("ImageLabel", {
			Name = "Art",
			BackgroundTransparency = 1,
			Image = image,
			ImageTransparency = 1,
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}, self._root)
		local info = TweenInfo.new(0.8, Enum.EasingStyle.Sine)
		TweenService:Create(art, info, { ImageTransparency = 0 }):Play()
		-- was die Key Art schon zeigt, weicht: kleine Sterne, Leuchten, Mond, Fledermäuse
		self._dots.Visible = false
		for _, tween in self._dotTweens do
			tween:Pause()
		end
		TweenService:Create(self._glow, info, { ImageTransparency = 1 }):Play()
		local old = self._art
		self._art = art
		local decor = self._decor
		self._decor = nil
		if decor then
			TweenService:Create(decor, info, { Position = UDim2.fromScale(0, -0.6) }):Play()
		end
		task.delay(info.Time, function()
			if old then
				old:Destroy()
			end
			if decor then
				decor:Destroy()
			end
		end)
	end)
end

local function refreshArt(self: any)
	local images = self._images
	if self.Arrival or self._finished or not images then
		return
	end
	local image = (if self._spooky then images.keyart_halloween else nil) or images.keyart_main
	if type(image) == "string" and image ~= "" and image ~= self._artId then
		showArt(self, image)
	end
end

local function buildLogo(self: any, root: Instance)
	local logo = holder({
		Name = "Logo",
		Size = UDim2.new(1, 0, 0, 110),
		Position = UDim2.fromScale(0.5, LOGO_Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 5,
	}, root)
	local function layer(name: string, color: Color3, z: number)
		local label = make("TextLabel", {
			Name = name,
			BackgroundTransparency = 1,
			Text = "STARFALL",
			FontFace = Style.Fonts.Logo,
			TextColor3 = color,
			Size = UDim2.fromScale(1, 1),
			ZIndex = z,
		}, logo)
		local stroke = make("UIStroke", {
			Color = Colors.Outline,
			LineJoinMode = Enum.LineJoinMode.Round,
		}, label)
		return label, stroke
	end
	-- wie das Title-Logo: Sternengold mit dunkler Extrusion
	local depth, depthStroke = layer("Depth", Colors.StarShadow, 1)
	local face, faceStroke = layer("Face", Colors.Star, 2)
	local sparkle = make("TextLabel", {
		Name = "Sparkle",
		BackgroundTransparency = 1,
		Text = "✦",
		TextScaled = true,
		FontFace = Style.Fonts.Display,
		TextColor3 = Colors.StarPale,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 3,
	}, logo)
	loopTween(
		self._loops,
		sparkle,
		TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ TextTransparency = 0.6, Rotation = 25 }
	)
	-- sanftes Schweben
	loopTween(
		self._loops,
		logo,
		TweenInfo.new(2.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Position = UDim2.new(0.5, 0, LOGO_Y, -8) }
	)
	-- zum Ausblenden vor der Übergabe an den Title Screen (finish)
	self._logoFade = {
		{ depth, "TextTransparency" },
		{ face, "TextTransparency" },
		{ sparkle, "TextTransparency" },
		{ depthStroke, "Transparency" },
		{ faceStroke, "Transparency" },
	}

	self._layoutLogo = function(canvasWidth: number)
		local size = math.floor(math.clamp(canvasWidth * 0.1, 64, 120))
		logo.Size = UDim2.new(1, 0, 0, size)
		depth.TextSize = size
		face.TextSize = size
		depth.Position = UDim2.fromOffset(0, math.floor(size * 0.075))
		depthStroke.Thickness = math.max(2, size * 0.035)
		faceStroke.Thickness = math.max(2, size * 0.035)
		local width =
			TextService:GetTextSize("STARFALL", size, Enum.Font.LuckiestGuy, Vector2.new(4000, 4000)).X
		local sparkleSize = size * 0.42
		sparkle.Size = UDim2.fromOffset(sparkleSize, sparkleSize)
		sparkle.Position = UDim2.new(0.5, width / 2 + sparkleSize * 0.1, 0, -sparkleSize * 0.05)
	end
end

---------------------------------------------------------------------------
-- Kürbisnacht ohne Key Art: Fledermäuse und (falls hochgeladen) ein Kürbis als Mond
---------------------------------------------------------------------------

local BATS = {
	-- von (außerhalb) -> A, dann endlos A <-> B
	{
		from = Vector2.new(-0.12, 0.3),
		a = Vector2.new(0.14, 0.16),
		b = Vector2.new(0.3, 0.1),
		time = 7,
		scale = 1.2,
	},
	{
		from = Vector2.new(1.12, 0.2),
		a = Vector2.new(0.7, 0.44),
		b = Vector2.new(0.58, 0.38),
		time = 8.5,
		scale = 0.95,
	},
	{
		from = Vector2.new(1.12, 0.55),
		a = Vector2.new(0.9, 0.18),
		b = Vector2.new(0.8, 0.12),
		time = 6,
		scale = 0.8,
	},
}

-- Fröhliche lila Fledermaus (wie das Sternwesen Batty): gut lesbar auf dem dunklen Himmel
local function buildBat(self: any, parent: Instance, spec: any, index: number)
	local s = spec.scale
	local bat = holder({
		Name = "Bat" .. index,
		Size = UDim2.fromOffset(96 * s, 48 * s),
		Position = UDim2.fromScale(spec.from.X, spec.from.Y),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, parent)
	local flap =
		TweenInfo.new(0.17 + index * 0.02, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	for side = -1, 1, 2 do
		-- GUI-Drehung geht immer um die Mitte: ein doppelt breiter Halter mit der Mitte am
		-- Körper wirkt als Gelenk, der Flügel liegt in seiner einen Hälfte
		local hinge = holder({
			Size = UDim2.fromOffset(92 * s, 30 * s),
			Position = UDim2.fromScale(0.5, 0.42),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = side * 16,
		}, bat)
		local wing = holder({
			Size = UDim2.fromScale(0.46, 1),
			Position = UDim2.fromScale(if side < 0 then 0.04 else 0.96, 0),
			AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 0),
		}, hinge)
		-- Flügel: breite Haut oben, drei Bögen unten (die typischen Zacken)
		blob({
			BackgroundColor3 = Colors.BatWing,
			Size = UDim2.fromScale(1, 0.62),
		}, 0.5, wing)
		for k = 0, 2 do
			blob({
				BackgroundColor3 = Colors.BatWing,
				Size = UDim2.fromScale(0.36, 0.62),
				Position = UDim2.fromScale(0.04 + k * 0.3, 0.3),
			}, 0.5, wing)
		end
		loopTween(self._loops, hinge, flap, { Rotation = -side * 14 })
	end
	local body = blob({
		BackgroundColor3 = Colors.Bat,
		Size = UDim2.fromOffset(26 * s, 30 * s),
		Position = UDim2.fromScale(0.5, 0.52),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 2,
	}, 0.5, bat)
	for side = -1, 1, 2 do
		-- Ohren
		blob({
			BackgroundColor3 = Colors.Bat,
			Size = UDim2.fromScale(0.3, 0.4),
			Position = UDim2.fromScale(0.5 + side * 0.24, 0.02),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = side * 22,
		}, 0.3, body)
		-- Augen mit Lichtpunkt
		local eye = blob({
			BackgroundColor3 = Colors.PumpkinLight,
			Size = UDim2.fromScale(0.24, 0.22),
			Position = UDim2.fromScale(0.5 + side * 0.18, 0.4),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 3,
		}, 0.5, body)
		blob({
			BackgroundColor3 = Colors.Outline,
			Size = UDim2.fromScale(0.55, 0.6),
			Position = UDim2.fromScale(0.5, 0.55),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 4,
		}, 0.5, eye)
	end

	local entry = TweenService:Create(
		bat,
		TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
		{ Position = UDim2.fromScale(spec.a.X, spec.a.Y) }
	)
	entry.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and not self._finished and bat.Parent then
			loopTween(
				self._loops,
				bat,
				TweenInfo.new(spec.time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Position = UDim2.fromScale(spec.b.X, spec.b.Y) }
			)
		end
	end)
	table.insert(self._loops, entry)
	entry:Play()
end

-- Ersatz-Deko der Kürbisnacht, solange (oder falls) es keine Key Art gibt
local function buildDecor(self: any)
	if self._decor or self._art then
		return
	end
	local decor = holder({ Name = "SpookyDecor", Size = UDim2.fromScale(1, 1), ZIndex = 4 }, self._root)
	self._decor = decor
	for index, spec in BATS do
		buildBat(self, decor, spec, index)
	end
end

-- gerenderter Kürbis als Mond (Icon-Bild art_pumpkin), nur ohne Key Art; sonst kein Mond
local function addPumpkinMoon(self: any)
	local decor = self._decor
	local images = self._images
	local pumpkin = images and images.art_pumpkin
	if not decor or self._moon or type(pumpkin) ~= "string" or pumpkin == "" then
		return
	end
	-- mit Key Art kein Ersatz-Mond (sie bringt ihren eigenen mit)
	if images.keyart_halloween or images.keyart_main then
		return
	end
	local moon = make("ImageLabel", {
		Name = "PumpkinMoon",
		BackgroundTransparency = 1,
		Image = pumpkin,
		Size = UDim2.fromOffset(170, 170),
		Position = UDim2.fromScale(0.2, -0.3),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, decor)
	self._moon = moon
	TweenService:Create(moon, TweenInfo.new(1.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(0.2, 0.2),
	}):Play()
end

---------------------------------------------------------------------------
-- Öffentlich
---------------------------------------------------------------------------

function JoinScreen.new(playerGui: Instance, arriving: ScreenGui?): JoinScreen
	local self: any = setmetatable({
		Arrival = false,
		_strings = Strings.get(),
		_loops = {} :: { Tween },
		_dotTweens = {} :: { Tween },
		_progress = 0,
		_lastNudge = 0,
		_lineIndex = 0,
		_lineStart = math.random(0, 50),
		_spookyStart = math.random(0, 50),
		_spooky = false,
		_finished = false,
	}, JoinScreen)

	-- Teleport-Ankunft: den mitgebrachten Bildschirm übernehmen
	local arrivalRoot = nil
	if arriving then
		arriving.DisplayOrder = 100
		arriving.Parent = playerGui
		arrivalRoot = arriving:FindFirstChildWhichIsA("CanvasGroup", true)
		self._arriving = arriving
	end

	if arrivalRoot then
		self.Arrival = true
		self._root = arrivalRoot
		self._zoom = arrivalRoot:FindFirstChild("Zoom")
		-- der Standbild-Spinner des Reise-Bildschirms weicht der lebendigen Leiste
		local still = arrivalRoot:FindFirstChild("Spinner")
		if still and still:IsA("GuiObject") then
			still.Visible = false
		end
		buildStrip(self, arrivalRoot, 5)
	else
		local gui = make("ScreenGui", {
			Name = "SF_Join",
			DisplayOrder = DISPLAY_ORDER,
			IgnoreGuiInset = true,
			ScreenInsets = Enum.ScreenInsets.None,
			ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		})
		local canvas = holder({ Name = "Canvas", Size = UDim2.fromScale(1, 1) }, gui)
		local scale = make("UIScale", { Scale = 1 }, canvas)
		local root = make("CanvasGroup", {
			Name = "Root",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, canvas)
		self._zoom = make("UIScale", { Name = "Zoom", Scale = 1 }, root)
		self._root = root
		self._gui = gui

		buildSky(self, root)
		buildLogo(self, root)
		buildStrip(self, root, 4)

		-- Referenz-Canvas wie ScaledScreen: Inhalte in 720p-Pixeln, per UIScale angepasst
		local function layout()
			local size = gui.AbsoluteSize
			local factor = Style.scaleFor(size)
			scale.Scale = factor
			canvas.Size = UDim2.fromScale(1 / factor, 1 / factor)
			self._layoutLogo(if size.X > 0 then size.X / factor else 1280)
		end
		self._layoutConnection = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
		gui.Parent = playerGui
		layout()
	end

	startLines(self)
	return self :: JoinScreen
end

-- Fortschritt 0 … 1 (geht nur vorwärts)
function JoinScreen.setProgress(self: any, value: number)
	value = math.clamp(value, 0, 1)
	if value <= self._progress + 0.002 or self._finished then
		return
	end
	self._progress = value
	if self._fillTween then
		self._fillTween:Cancel()
	end
	self._fillTween = TweenService:Create(
		self._fill,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromScale(value, 1) }
	)
	self._fillTween:Play()
	self._percent.Text = string.format("%d %%", math.floor(value * 100 + 0.5))
end

-- Während auf etwas ohne messbaren Fortschritt gewartet wird: Balken kriecht langsam
-- auf target zu (nie ganz hin). Darf oft aufgerufen werden.
function JoinScreen.nudge(self: any, target: number)
	local now = os.clock()
	if now - self._lastNudge < 0.4 or target <= self._progress then
		return
	end
	self._lastNudge = now
	self:setProgress(self._progress + (target - self._progress) * 0.12)
end

-- Kürbisnacht-Variante (nur in der vollen Form; mehrfach aufrufen schadet nicht)
function JoinScreen.setHalloween(self: any)
	if self.Arrival or self._spooky or self._finished then
		return
	end
	self._spooky = true
	TweenService:Create(self._spookySky, TweenInfo.new(1.2, Enum.EasingStyle.Sine), {
		BackgroundTransparency = 0,
	}):Play()
	-- das Leuchten hinter dem Logo wird kürbisorange
	self._glow.ImageColor3 = Colors.Pumpkin
	-- mit Key Art (schon da oder unterwegs) wechselt nur das Bild, sonst Ersatz-Deko
	local images = self._images
	if self._art or (images and (images.keyart_halloween or images.keyart_main)) then
		refreshArt(self)
	else
		buildDecor(self)
		addPumpkinMoon(self)
	end
end

-- Bilder aus AssetIds.Images, sobald ReplicatedStorage da ist: Leuchten und Key Art
function JoinScreen.setImages(self: any, images: { [string]: string })
	if self.Arrival or self._finished then
		return
	end
	self._images = images
	local glow = images.fx_glow
	if type(glow) == "string" and glow ~= "" and not self._art then
		self._glow.Image = glow
		TweenService:Create(self._glow, TweenInfo.new(0.8, Enum.EasingStyle.Sine), {
			ImageTransparency = 0.82,
		}):Play()
	end
	addPumpkinMoon(self)
	refreshArt(self)
end

-- Voll machen, kurz stehen lassen, ausblenden, alles wegräumen (wartet bis zum Ende)
-- onLogoGone: sobald das eigene Logo weg ist – erst dann darf das Title-Logo kommen (sonst
-- stünden während des Überblendens zwei Logos übereinander)
function JoinScreen.finish(self: any, doneText: string?, onLogoGone: (() -> ())?)
	if self._finished then
		return
	end
	self:setProgress(1)
	self._finished = true
	if self._lineThread then
		task.cancel(self._lineThread)
		self._lineThread = nil
	end
	self._statusIn:Play()
	self._status.Text = doneText or self._strings.Done
	task.wait(0.3)

	if self._logoFade then
		local info = TweenInfo.new(LOGO_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		for _, entry in self._logoFade do
			TweenService:Create(entry[1], info, { [entry[2]] = 1 }):Play()
		end
		task.wait(LOGO_FADE)
	end
	if onLogoGone then
		task.spawn(onLogoGone)
	end

	local info = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local zoom = self._zoom
	if zoom and zoom:IsA("UIScale") then
		TweenService:Create(zoom, info, { Scale = 1.08 }):Play()
	end
	local fade = TweenService:Create(self._root, info, { GroupTransparency = 1 })
	fade:Play()
	fade.Completed:Wait()

	self._spinner:stop()
	for _, tween in self._loops do
		tween:Cancel()
	end
	table.clear(self._loops)
	if self._layoutConnection then
		self._layoutConnection:Disconnect()
	end
	if self._gui then
		self._gui:Destroy()
	end
	if self._arriving then
		self._arriving:Destroy()
	end
end

-- Sofort weg (Fehlerfall)
function JoinScreen.destroy(self: any)
	self._finished = true
	if self._lineThread then
		task.cancel(self._lineThread)
	end
	for _, tween in self._loops do
		tween:Cancel()
	end
	if self._gui then
		self._gui:Destroy()
	end
	if self._arriving then
		self._arriving:Destroy()
	end
end

return JoinScreen
