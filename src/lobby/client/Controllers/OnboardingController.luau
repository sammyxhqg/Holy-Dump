--!strict
-- Einstieg eines neuen Spielers auf dem Client (Config.Onboarding, Config.Unlocks):
--   * "Spielen" im Title Screen: wer noch kein Level geschafft hat, landet nicht in der
--     Sternwarte, sondern am Anfang der Weltkarte – dort spielt die Eröffnung ("Opening",
--     Client.Opening; wer noch das alte Intro gesehen hat, bekommt sie nicht nachgereicht), und
--     aus ihrer Weißblende geht es ohne weiteren Klick ins erste Level (beforePlay)
--   * die Runde mit Pip durch die Sternwarte: Pip fliegt voraus und sagt je Schritt einen
--     Satz, eine Lichtsäule mit Sternenspur zeigt das Ziel, HUD-Knöpfe leuchten auf. Nichts
--     wird gesperrt, die Kamera bleibt frei; "Überspringen" beendet die Runde sofort.
--   * Freischaltungen: welche HUD-Knöpfe und Bereiche schon da sind (Store.open), die
--     kleinen Vorstellungs-Karten (Store.card) und der Hinweis an gesperrten Bereichen
-- Der Stand kommt vom Server als Spieler-Attribut "SF_Onboarding" (OnboardingService);
-- gerechnet wird mit denselben Regeln wie dort (Gameplay.UnlockCore, Gameplay.TourCore).
-- Kommt der Stand gar nicht an, bleibt nach kurzer Frist alles offen – lieber zu viel
-- zeigen als einem alten Hasen die Knöpfe wegnehmen.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local CreatureController = require(Shared.Client.Controllers.CreatureController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local HudMenus = require(Shared.Config.HudMenus)
local Net = require(Shared.Net)
local Onboarding = require(Shared.Config.Onboarding)
local PartyStore = require(Shared.Client.Stores.PartyStore)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Store = require(Shared.Util.Store)
local Theme = require(Shared.Theme)
local ToastController = require(Shared.Client.Controllers.ToastController)
local TourCore = require(Shared.Gameplay.TourCore)
local TravelController = require(Shared.Client.Controllers.TravelController)
local UnlockCore = require(Shared.Gameplay.UnlockCore)
local Unlocks = require(Shared.Config.Unlocks)

local Opening = require(script.Parent.Parent.Opening)

local IslandController = require(script.Parent.IslandController)
local MapController = require(script.Parent.MapController)
local RaidController = require(script.Parent.RaidController)

export type State = {
	loaded: boolean, -- der Stand vom Server ist da
	tour: number, -- laufender Schritt der Runde (0 = nicht begonnen, -1 = vorbei)
	veteran: boolean,
	seen: { [string]: boolean }, -- Funktion (Config.Unlocks) -> schon vorgestellt
	open: { [string]: boolean }, -- Funktion -> für den Spieler da
	near: boolean, -- Runde: der Spieler steht am Ziel des Schritts
	quiet: boolean, -- Runde ruht gerade (Raid, Himmelsinsel, Reise, Cutscene, nicht in der Sternwarte)
	highlight: string?, -- HUD-Knopf (Config.HudMenus), auf den Pip gerade zeigt
	card: string?, -- Funktion, die gerade mit einer Karte vorgestellt wird
}

local ATTRIBUTE = "SF_Onboarding"
-- die Szenen, mit denen das Spiel beginnt: die Eröffnung und das ältere Intro
local INTROS = { Intro = true, Opening = true }
local SINK_ACTION = "SF_LockedArea"

local TICK = 0.2
local DATA_WAIT = 2.5 -- "Spielen": so lange wartet der Knopf höchstens auf den Spielstand
local FAIL_OPEN = 8 -- Sekunden ohne Stand vom Server, dann ist alles offen
local RESEND = 2.5 -- Abstand zwischen zwei gleichen Meldungen an den Server
local FIRST_CARD_DELAY = 2.5 -- erst ankommen lassen, dann die erste Karte
local SPEECH_HOLD = 4 -- nach einer Kapsel-Öffnung spricht Pip erst, wenn sie vorbei ist
local ACT_COOLDOWN = 3

-- Lichtsäule am Ziel und Sternenspur dorthin
local PILLAR_HEIGHT = 60
local STAR_HEIGHT = 7
local BEAM_MIN_DISTANCE = 12
local LEAD_AHEAD = 9 -- so weit fliegt Pip voraus
local LEAD_STOP = 14 -- ab hier schwebt Pip über dem Ziel

local OnboardingController = {}

OnboardingController.Store = Store.new({
	loaded = false,
	tour = 0,
	veteran = false,
	seen = {},
	open = {},
	near = false,
	quiet = true,
} :: State)

local player = Players.LocalPlayer

-- direkter Start ins erste Level
local preparing = false
local directStart = false
local awaitingIntro = false

-- Runde und Karten
local reported: { [string]: boolean } = {} -- als vorgestellt gemeldet, Bestätigung steht noch aus
local skipped = false
local serverTour = 0 -- Stand der Runde, wie ihn der Server zuletzt gemeldet hat
local celebrate = false
local visiting = false
local announced = 0
local announcedNear = false
local speechHold = 0
local lastSent = 0
local lastSkipSent = 0
local actedAt = 0
local cardSince = 0
local nextCardAt = 0
local cardsShown = 0
local guideArea: string? = nil
local guideUntil = 0
local sinkBound = false

local function send(payload: { [string]: any })
	Net.event(Net.Events.LiveAction):FireServer(payload)
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function count(map: { [string]: any }): number
	local n = 0
	for _, value in map do
		if value then
			n += 1
		end
	end
	return n
end

---------------------------------------------------------------------------
-- Freischaltungen
---------------------------------------------------------------------------

-- Sicht des Spielers für Gameplay.UnlockCore (wie UnlockCore.fromData auf dem Server)
local function context(): UnlockCore.Context
	local state = OnboardingController.Store:get()
	local collection = CreatureController.Store:get()
	local seen = state.seen
	if next(reported) ~= nil then
		seen = table.clone(seen)
		for id in reported do
			seen[id] = true
		end
	end
	return {
		Veteran = state.veteran,
		Tour = state.tour,
		Seen = seen,
		Creatures = math.max(count(collection.creatures), count(collection.catalog.Seen)),
		Reached = UnlockCore.reached(ProgressStore:get().snapshot.Levels),
	}
end

local function recompute()
	local state = OnboardingController.Store:get()
	if not state.loaded then
		return
	end
	local open = UnlockCore.openSet(context())
	for id, value in open do
		if state.open[id] ~= value then
			OnboardingController.Store:set({ open = open })
			return
		end
	end
end

-- Ist dieser HUD-Knopf (Config.HudMenus-Id) schon da? Solange der Stand fehlt, nur das,
-- was immer da ist – so blitzen bei neuen Spielern nicht kurz alle Knöpfe auf.
function OnboardingController.hudOpen(state: State, menuId: string): boolean
	local def = Unlocks.ByHud[menuId]
	return def == nil or (state.loaded and state.open[def.Id] == true)
end

-- Ist dieser Bereich (Config.LobbyAreas-Id) schon da? Solange der Stand fehlt: ja.
function OnboardingController.areaOpen(state: State, areaId: string): boolean
	local def = Unlocks.ByArea[areaId]
	return def == nil or not state.loaded or state.open[def.Id] == true
end

-- Hinweis an einem gesperrten Bereich: Locale-Schlüssel und Wert für {name} (nil = offen)
function OnboardingController.areaHint(areaId: string): (string?, string?)
	local def = Unlocks.ByArea[areaId]
	if not def or not OnboardingController.Store:get().loaded then
		return nil, nil
	end
	return UnlockCore.hint(def.Id, context())
end

-- Gesperrter Bereich in der Nähe: die Betreten-Taste erklärt freundlich, wann er aufgeht
-- (höhere Priorität als die Bindung des AreaControllers, die sonst das Menü öffnete)
local function updateSink()
	local app = AppStore:get()
	local state = OnboardingController.Store:get()
	local locked = app.phase == "Lobby"
		and app.modal == nil
		and app.nearbyArea ~= nil
		and not OnboardingController.areaOpen(state, app.nearbyArea)
	if locked == sinkBound then
		return
	end
	sinkBound = locked
	if not locked then
		ContextActionService:UnbindAction(SINK_ACTION)
		return
	end
	ContextActionService:BindActionAtPriority(SINK_ACTION, function(_, inputState: Enum.UserInputState)
		-- während einer Cutscene blättert dieselbe Taste nur im Dialog weiter
		if CutsceneStore:get().active then
			return Enum.ContextActionResult.Pass
		end
		if inputState == Enum.UserInputState.Begin then
			local areaId = AppStore:get().nearbyArea
			local key: string?, name: string? = nil, nil
			if areaId then
				key, name = OnboardingController.areaHint(areaId)
			end
			if key then
				ToastController.show(key, name)
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
end

---------------------------------------------------------------------------
-- Direkt ins erste Level
---------------------------------------------------------------------------

-- Hat dieser Spieler noch gar nichts geschafft (und ist allein unterwegs)?
local function isFresh(): boolean
	local progress = ProgressStore:get()
	local party = PartyStore:get()
	return progress.loaded
		and UnlockCore.reached(progress.snapshot.Levels) == 0
		and party.party == nil
		and party.rejoin == nil
end

local function beginFirstLevel()
	local app = AppStore:get()
	if app.phase ~= "Map" or app.travel ~= nil or not isFresh() then
		return
	end
	local levelId = Onboarding.FirstLevel
	TravelController.begin({ Destination = "Level", LevelId = levelId }, function()
		Net.event(Net.Events.RequestPlayLevel):FireServer(levelId)
	end)
end

local function introSeen(): boolean
	local seen = ProgressStore:get().snapshot.Cutscenes
	return seen.Intro == true or seen.Opening == true
end

-- Auf der Karte angekommen: nach dem Intro (oder sofort, wenn es schon gesehen ist) geht es los
local function afterArrival()
	directStart = false
	if introSeen() then
		beginFirstLevel()
		return
	end
	awaitingIntro = true
	-- Sicherheitsnetz: startet das Intro aus irgendeinem Grund nicht, trotzdem weiter
	task.delay(3, function()
		if awaitingIntro and not CutscenePlayer.isPlaying() then
			awaitingIntro = false
			beginFirstLevel()
		end
	end)
end

local function onIntroEnd(id: string)
	if INTROS[id] and awaitingIntro then
		awaitingIntro = false
		beginFirstLevel()
	end
end

-- Die Eröffnung fragt vor ihrem Schluss, ob danach die Reise ins erste Level folgt (dann
-- endet sie in einer Weißblende, aus der heraus die Reise beginnt – Opening.Finale)
local function travelsAfterOpening(): boolean
	local app = AppStore:get()
	return awaitingIntro and app.phase == "Map" and app.travel == nil and isFresh()
end

-- Vom Play-Button aufgerufen, bevor der Übergang beginnt. Für einen neuen Spieler setzt der
-- Server die Figur gleich an den Anfang der Weltkarte (die Anfrage geht vor dem Spawn raus),
-- so sieht er die Sternwarte erst, wenn er sein erstes Level hinter sich hat.
-- false = es läuft schon eine Vorbereitung (Doppelklick): nichts tun.
function OnboardingController.beforePlay(): boolean
	if preparing then
		return false
	end
	preparing = true
	-- der Spielstand ist fast immer längst da; sonst kurz warten (der Knopf hat schon geklungen)
	local deadline = os.clock() + DATA_WAIT
	while not ProgressStore:get().loaded and os.clock() < deadline do
		task.wait(0.05)
	end
	directStart = isFresh()
	if directStart then
		Net.event(Net.Events.MapAction):FireServer("Enter")
		-- nach einer Weile gilt der Wunsch nicht mehr (z. B. Spawn fehlgeschlagen, zurück im Title)
		task.delay(25, function()
			directStart = false
		end)
	end
	preparing = false
	return true
end

---------------------------------------------------------------------------
-- Lichtsäule, Sternenspur und Pip als Wegweiser
---------------------------------------------------------------------------

type Marker = {
	folder: Folder,
	pillar: Part,
	core: Part,
	ring: Part,
	star: Part,
	feet: Part,
	beam: Beam,
}

local marker: Marker? = nil
local markerTarget: Vector3? = nil
local markerBase = Vector3.zero
local markerNear = false
local markerConnection: RBXScriptConnection? = nil
local leading = false

local function glowPart(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	transparency: number
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Theme.Colors.Star
	part.Transparency = transparency
	part.Parent = parent
	return part
end

local function buildMarker(): Marker
	local folder = Instance.new("Folder")
	folder.Name = "SF_TourMarker"

	local pillar =
		glowPart(folder, "Pillar", Enum.PartType.Cylinder, Vector3.new(PILLAR_HEIGHT, 3.2, 3.2), 0.82)
	local core = glowPart(folder, "Core", Enum.PartType.Cylinder, Vector3.new(PILLAR_HEIGHT, 1, 1), 0.55)
	core.Color = Theme.Colors.StarPale
	local ring = glowPart(folder, "Ring", Enum.PartType.Cylinder, Vector3.new(0.25, 9, 9), 0.6)
	local star = glowPart(folder, "Star", Enum.PartType.Ball, Vector3.one * 1.7, 0.05)
	star.Color = Theme.Colors.StarPale

	local light = Instance.new("PointLight")
	light.Color = Theme.Colors.StarPale
	light.Range = 16
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = star

	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = AssetIds.Images.fx_sparkle or ""
	sparkle.Color = ColorSequence.new(Theme.Colors.StarPale)
	sparkle.LightEmission = 1
	sparkle.LightInfluence = 0
	sparkle.Size = NumberSequence.new(0.9, 0)
	sparkle.Lifetime = NumberRange.new(0.6, 1.1)
	sparkle.Speed = NumberRange.new(2, 5)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Rate = 7
	sparkle.Parent = star

	-- Sternenspur von den Füßen des Spielers zum Ziel
	local feet = glowPart(folder, "Feet", Enum.PartType.Ball, Vector3.one * 0.2, 1)
	local from = Instance.new("Attachment")
	from.Parent = feet
	local to = Instance.new("Attachment")
	to.Parent = ring
	local texture = AssetIds.Images.fx_star or AssetIds.Images.fx_sparkle or ""
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Width0 = 1.5
	beam.Width1 = 1.5
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(Theme.Colors.Star)
	beam.Texture = texture
	beam.TextureMode = Enum.TextureMode.Static
	beam.TextureLength = 4
	beam.TextureSpeed = 1.3
	-- ohne Bild bliebe ein voller Streifen: dann nur ein Hauch
	beam.Transparency = NumberSequence.new(if texture == "" then 0.75 else 0.15)
	beam.Parent = feet

	return {
		folder = folder,
		pillar = pillar,
		core = core,
		ring = ring,
		star = star,
		feet = feet,
		beam = beam,
	}
end

-- Boden unter einem Bereichs-Anker (dort steht die Säule)
local function groundBelow(position: Vector3, ignore: Instance): Vector3
	local exclude: { Instance } = { ignore }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	-- vom Anker aus nach unten: steckt er in einem Bauteil, trifft der Strahl erst den Boden darunter
	local hit = workspace:Raycast(position, Vector3.new(0, -16, 0), params)
	return if hit then hit.Position else position
end

local function stopLeading()
	if leading then
		leading = false
		CompanionController.setDrawTarget(nil)
	end
end

local function animateMarker()
	local current = marker
	if not current then
		return
	end
	local clock = os.clock()
	local base = markerBase
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local pulse = 0.5 + 0.5 * math.sin(clock * 2.6)
	current.star.CFrame = CFrame.new(base + Vector3.new(0, STAR_HEIGHT + math.sin(clock * 3) * 0.8, 0))
	local diameter = 8 + pulse * 2.5
	current.ring.Size = Vector3.new(0.25, diameter, diameter)
	current.ring.CFrame = CFrame.new(base + Vector3.new(0, 0.2, 0)) * upright
	current.ring.Transparency = 0.45 + pulse * 0.3
	current.pillar.Transparency = 0.8 + pulse * 0.08

	local root = rootPart()
	if not root then
		current.beam.Enabled = false
		stopLeading()
		return
	end
	local feet = root.Position - Vector3.new(0, 2.4, 0)
	current.feet.CFrame = CFrame.new(feet)
	local flat = Vector3.new(base.X - root.Position.X, 0, base.Z - root.Position.Z)
	local distance = flat.Magnitude
	current.beam.Enabled = not markerNear and distance > BEAM_MIN_DISTANCE

	-- Pip fliegt voraus und wartet über dem Ziel
	leading = true
	if distance > LEAD_STOP then
		local ahead = flat.Unit * math.min(LEAD_AHEAD, distance - 4)
		CompanionController.setDrawTarget(root.Position + ahead + Vector3.new(0, 3, 0))
	else
		CompanionController.setDrawTarget(base + Vector3.new(0, STAR_HEIGHT - 2.5, 0))
	end
end

-- Ziel in der Welt zeigen (nil = nichts). near: der Spieler steht schon dort.
local function setMarker(target: Vector3?, near: boolean)
	markerNear = near
	if not target then
		if markerConnection then
			markerConnection:Disconnect()
			markerConnection = nil
		end
		if marker then
			marker.folder.Parent = nil
		end
		markerTarget = nil
		stopLeading()
		return
	end
	local current = marker
	if not current then
		current = buildMarker()
		marker = current
	end
	if not markerTarget or (markerTarget - target).Magnitude > 0.5 then
		markerTarget = target
		markerBase = groundBelow(target, current.folder)
		local upright = CFrame.Angles(0, 0, math.rad(90))
		local middle = CFrame.new(markerBase + Vector3.new(0, PILLAR_HEIGHT / 2, 0)) * upright
		current.pillar.CFrame = middle
		current.core.CFrame = middle
	end
	current.folder.Parent = workspace
	if not markerConnection then
		markerConnection = RunService.RenderStepped:Connect(animateMarker)
	end
end

local function areaPosition(areaId: string): Vector3?
	for _, area in CollectionService:GetTagged("SF_Area") do
		if area:GetAttribute("AreaId") == areaId then
			local anchor = area:FindFirstChild("PromptAnchor", true)
			if anchor and anchor:IsA("BasePart") then
				return anchor.Position
			elseif area:IsA("PVInstance") then
				return area:GetPivot().Position
			end
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Runde mit Pip
---------------------------------------------------------------------------

local function say(key: string)
	if CompanionController.isEnabled() then
		CompanionController.say(key, 7)
	end
end

-- Ruht die Runde gerade? (nicht in der Sternwarte, Reise, Cutscene, Raid, Himmelsinsel)
local function isQuiet(app: AppStore.AppState): boolean
	return app.phase ~= "Lobby"
		or app.travel ~= nil
		or app.fade
		or CutsceneStore:get().active ~= nil
		or RaidController.Store:get().active
		or IslandController.Store:get().viewing ~= nil
end

function OnboardingController.skipTour()
	local state = OnboardingController.Store:get()
	if not TourCore.isRunning(state.tour) then
		return
	end
	skipped = true
	lastSkipSent = os.clock()
	send({ Type = "Tour", Action = "Skip" })
	-- gleich weg damit; der Server bestätigt über das Attribut
	OnboardingController.Store:set({ tour = TourCore.Done })
	recompute()
end

-- Knopf auf der Karte der Runde (nur am Ziel): die geschenkte Kapsel gleich hier öffnen
function OnboardingController.act()
	local state = OnboardingController.Store:get()
	local step = TourCore.step(state.tour)
	if not step or os.clock() - actedAt < ACT_COOLDOWN then
		return
	end
	actedAt = os.clock()
	if step.Check == "Capsule" then
		local owned = CreatureController.Store:get().capsules[Onboarding.FreeCapsule] or 0
		if owned > 0 then
			CreatureController.open(Onboarding.FreeCapsule, 1, "Owned")
		else
			-- keine geschenkte Kapsel (mehr) da: das Menü zeigt, was geht
			AppStore:set({ modal = "Capsules" })
		end
	elseif step.Hud then
		AppStore:set({ modal = step.Hud })
	end
end

---------------------------------------------------------------------------
-- Vorstellungs-Karten
---------------------------------------------------------------------------

-- "Zeig mir": Menü öffnen, zur eigenen Insel reisen oder den Weg zum Bereich zeigen
local function showMe(def: Unlocks.UnlockDef)
	if def.Area then
		guideArea = def.Area
		guideUntil = os.clock() + Onboarding.GuideTime
		return
	end
	for _, menu in HudMenus do
		if menu.Id == def.Hud then
			if menu.Screen == "Island" then
				IslandController.visitOwn()
			else
				AppStore:set({ modal = menu.Id })
			end
			return
		end
	end
end

-- Karte schließen. show = der Spieler will es gezeigt bekommen.
function OnboardingController.dismissCard(show: boolean)
	local id = OnboardingController.Store:get().card
	if not id then
		return
	end
	OnboardingController.Store:set({ card = Store.None })
	nextCardAt = os.clock() + Onboarding.CardGap
	reported[id] = true
	send({ Type = "Tour", Action = "Seen", Ids = { id }, Show = show })
	local def = Unlocks.ById[id]
	if show and def then
		showMe(def)
	end
end

local function updateCards(app: AppStore.AppState, state: State, now: number)
	if state.card then
		if now - cardSince > Onboarding.CardTime then
			OnboardingController.dismissCard(false)
		end
		return
	end
	if
		state.veteran
		or state.tour ~= TourCore.Done
		or app.modal ~= nil
		or app.nearbyArea ~= nil
		or now < nextCardAt
	then
		return
	end
	local pending: { Unlocks.UnlockDef } = {}
	for _, def in UnlockCore.fresh(context()) do
		if def.Card then
			table.insert(pending, def)
		end
	end
	if #pending == 0 then
		return
	end
	if cardsShown >= Onboarding.CardsPerVisit then
		-- genug für diesen Besuch: der Rest taucht still auf
		local ids: { string } = {}
		for _, def in pending do
			reported[def.Id] = true
			table.insert(ids, def.Id)
		end
		send({ Type = "Tour", Action = "Seen", Ids = ids })
		return
	end
	cardsShown += 1
	cardSince = now
	OnboardingController.Store:set({ card = pending[1].Id })
	AudioController.play("Sparkle")
end

---------------------------------------------------------------------------
-- Takt
---------------------------------------------------------------------------

local function tick()
	local app = AppStore:get()
	local state = OnboardingController.Store:get()
	local now = os.clock()
	local calm = not isQuiet(app)

	-- ein neuer Besuch der Sternwarte: Pip sagt den Schritt noch einmal, Karten zählen neu
	if app.phase ~= "Lobby" then
		if visiting then
			visiting = false
			announced = 0
			cardsShown = 0
			guideArea = nil
			if state.card then
				-- (wird beim nächsten Besuch wieder gezeigt)
				OnboardingController.Store:set({ card = Store.None })
			end
		end
	elseif not visiting then
		visiting = true
		nextCardAt = now + FIRST_CARD_DELAY
	end

	-- übersprungen, aber der Server weiß es noch nicht (Meldung verloren): noch einmal
	if skipped and TourCore.isRunning(serverTour) and now - lastSkipSent > RESEND then
		lastSkipSent = now
		send({ Type = "Tour", Action = "Skip" })
	end

	local step = TourCore.step(state.tour)
	local target: string? = nil
	local highlight: string? = nil
	local near = false

	if step then
		-- melden, was nur der Client sieht: am Ziel angekommen bzw. Menü geöffnet
		local done = false
		if step.Check == "Place" and step.Area then
			done = (calm and app.nearbyArea == step.Area) or (step.Area == "Story" and app.phase == "Map")
		elseif step.Check == "Menu" and step.Hud then
			done = app.modal == step.Hud
		end
		if done and now - lastSent > RESEND then
			lastSent = now
			send({ Type = "Tour", Action = "Done", Step = state.tour })
		end

		if calm then
			target = step.Area
			highlight = step.Hud
			near = step.Area ~= nil and app.nearbyArea == step.Area
			if now >= speechHold and app.modal == nil then
				if announced ~= state.tour then
					announced = state.tour
					announcedNear = false
					AudioController.play("Notice")
					say(step.TextKey)
				elseif near and step.NearKey and not announcedNear then
					announcedNear = true
					say(step.NearKey)
				end
			end
		end
	elseif calm then
		if celebrate and app.modal == nil and now >= speechHold then
			celebrate = false
			AudioController.play("Fanfare")
			if CompanionController.isEnabled() then
				CompanionController.react("Happy", 2)
				CompanionController.say(Onboarding.DoneKey, 7)
			end
		end
		if guideArea then
			if now > guideUntil or app.nearbyArea == guideArea then
				guideArea = nil
			else
				target = guideArea
			end
		end
		if state.loaded then
			updateCards(app, state, now)
		end
	end

	setMarker(if target then areaPosition(target) else nil, near)
	local quiet = not calm
	if state.near ~= near or state.highlight ~= highlight or state.quiet ~= quiet then
		OnboardingController.Store:set({
			near = near,
			highlight = if highlight then highlight else Store.None,
			quiet = quiet,
		})
	end
end

---------------------------------------------------------------------------
-- Stand vom Server
---------------------------------------------------------------------------

local function read()
	local raw = player:GetAttribute(ATTRIBUTE)
	if type(raw) ~= "string" then
		return
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(decoded) ~= "table" then
		return
	end
	local seen: { [string]: boolean } = {}
	if type(decoded.Seen) == "table" then
		for id, value in decoded.Seen do
			if type(id) == "string" and value == true then
				seen[id] = true
				reported[id] = nil
			end
		end
	end
	local previous = OnboardingController.Store:get()
	local tour = if type(decoded.Tour) == "number" then decoded.Tour else TourCore.Done
	serverTour = tour
	if skipped and TourCore.isRunning(tour) then
		-- der Server hat das Überspringen noch nicht verbucht: die Runde bleibt weg (tick meldet nach)
		tour = TourCore.Done
	end
	-- die Runde ist gerade zu Ende gegangen (nicht übersprungen): Pip freut sich, sobald Platz ist
	if previous.loaded and TourCore.isRunning(previous.tour) and tour == TourCore.Done and not skipped then
		celebrate = true
	end
	if not TourCore.isRunning(serverTour) then
		-- verbucht (oder der Spielstand wurde zurückgesetzt): eine spätere Runde zählt wieder
		skipped = false
	end
	OnboardingController.Store:set({
		loaded = true,
		tour = tour,
		veteran = decoded.Veteran == true,
		seen = seen,
	})
	recompute()
end

function OnboardingController.start()
	player:GetAttributeChangedSignal(ATTRIBUTE):Connect(read)
	read()

	-- Kommt der Stand nicht (Service fehlt, Fehler beim Laden): nichts verstecken
	task.spawn(function()
		while not ProgressStore:get().loaded do
			task.wait(0.5)
		end
		task.wait(FAIL_OPEN)
		if not OnboardingController.Store:get().loaded then
			warn("[Onboarding] kein Stand vom Server – alle Funktionen bleiben offen")
			OnboardingController.Store:set({ loaded = true, veteran = true, tour = TourCore.Done })
			recompute()
		end
	end)

	ProgressStore.Changed:Connect(recompute)
	CreatureController.Store.Changed:Connect(recompute)
	-- während die Kapsel aufgeht, wartet Pip mit dem nächsten Satz
	CreatureController.Opened:Connect(function()
		speechHold = os.clock() + SPEECH_HOLD
	end)
	OnboardingController.Store.Changed:Connect(updateSink)

	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase and directStart then
			if state.phase == "Map" then
				afterArrival()
			elseif state.phase == "Lobby" then
				-- der Server hatte die Figur noch nicht auf der Karte: auf dem üblichen Weg hin
				MapController.enter()
			end
		end
		updateSink()
	end)
	CutscenePlayer.Returning:Connect(onIntroEnd)
	CutscenePlayer.Finished:Connect(function(id: string)
		onIntroEnd(id)
	end)
	Opening.setTravelCheck(travelsAfterOpening)
	-- mitten in der Weißblende der Eröffnung: schon jetzt ins erste Level aufbrechen
	Opening.Finale:Connect(function()
		onIntroEnd("Opening")
	end)

	task.spawn(function()
		local lastError = ""
		while true do
			task.wait(TICK)
			local ok, err = pcall(tick)
			-- (derselbe Fehler nur einmal: die Schleife läuft fünfmal pro Sekunde)
			if not ok and tostring(err) ~= lastError then
				lastError = tostring(err)
				warn("[Onboarding] " .. lastError)
			end
		end
	end)
end

return OnboardingController
