--!strict
-- Weltkarten auf dem Client:
--   * Wechsel Sternwarte <-> Karte mit Abblende (der Server versetzt die Figur). Es gibt mehrere
--     Karten (Config.WorldMap.Maps): die Glühwiesen und – während der Kürbisnacht – das
--     Laternental (durchs Kürbistor, HollowGateController). Welche gerade gilt, sagt das
--     Spieler-Attribut SF_Map; die UI liest sie aus MapController.Store.
--   * feste Kamera von schräg oben, solange man auf einer Karte ist
--   * Level-Punkte: Zustand (gesperrt / offen / geschafft) als Farbe, Nähe zum
--     Punkt landet als nearbyNode im AppStore (Info-Panel)
--   * Wege aus Sternensteinen: versteckt, bis das Ziel-Level frei ist; beim
--     ersten Mal bauen sie sich Stein für Stein auf
--   * eigene Musik und Lichtstimmung je Karte (Config.LevelLooks, z. B. "Map.Hollow": violetter
--     Nebel, Kürbismond) – beim Verlassen ist das Licht exakt wie vorher
-- Die Karten werden per Streaming geladen – Bauteile können jederzeit dazukommen.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local LevelLooks = require(Shared.Config.LevelLooks)
local LightingLook = require(Shared.Client.LightingLook)
local Levels = require(Shared.Config.Levels)
local Music = require(Shared.Config.Music)
local Net = require(Shared.Net)
local Progress = require(Shared.Gameplay.Progress)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)
local ToastController = require(Shared.Client.Controllers.ToastController)
local WorldMap = require(Shared.Config.WorldMap)

local WorldFx = require(script.Parent.Parent.WorldFx)

local LOCATION_ATTRIBUTE = "SF_Location"
local FADE_TIME = 0.4
local SWITCH_TIMEOUT = 6
local LOOK_LAYER = "MapLook"
local LOOK_TIME = 1.2
local SKY_FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }

type MapDef = WorldMap.MapDef

-- Farben der Level-Punkte je Welt (Laternental: violett, Kürbis-Orange, Mondgrün)
local NODE_COLORS: { [number]: { Locked: Color3, Open: Color3, Completed: Color3 } } = {
	[1] = {
		Locked = Color3.fromRGB(44, 40, 76),
		Open = Color3.fromRGB(150, 112, 40),
		Completed = Color3.fromRGB(40, 120, 90),
	},
	[10] = {
		Locked = Color3.fromRGB(52, 30, 72),
		Open = Color3.fromRGB(196, 96, 30),
		Completed = Color3.fromRGB(70, 140, 96),
	},
}

export type State = { map: string } -- Id der Karte, auf der man steht (oder zuletzt stand)

local MapController = {}

-- Ein Weg wurde gerade aufgebaut (Ziel-Level) – für UI-Effekte
MapController.PathRevealed = Signal.new() :: Signal.Signal<string>
MapController.Store = Store.new({ map = WorldMap.Default } :: State)

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local switching = false
local revealing = false
local shownPaths: { [Instance]: boolean } = {}
local cameraFocus: Vector3? = nil
local cameraOverride: Vector3? = nil -- Blickpunkt während einer Weg-Animation
local cameraCFrame: CFrame? = nil -- zuletzt berechnete Kartenkamera
local lastReportedNode: string? = nil
local introStarted = false
local hollowHinted = false
local current: MapDef = WorldMap.Maps[WorldMap.Default]

-- Lichtstimmung der Karte: was vorher war (zum Zurückstellen)
type Saved = { lighting: { [string]: any }, sky: { [string]: string }? }
local saved: Saved? = nil
local lookMap: string? = nil

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function onMap(): boolean
	return AppStore:get().phase == "Map"
end

local function setCurrent(map: MapDef)
	current = map
	if MapController.Store:get().map ~= map.Id then
		MapController.Store:set({ map = map.Id })
	end
end

-- Karte, die der Server zuletzt genannt hat (SF_Map)
local function serverMap(): MapDef?
	return WorldMap.get(player:GetAttribute(WorldMap.Attribute))
end

local function nodePosition(id: string): Vector3?
	local node = current.ById[id]
	return node and current.Origin + node.Position
end

-- Teile eines Bauteils lokal ein-/ausblenden (Originalwerte bleiben erhalten)
local function setVisible(instance: Instance, visible: boolean)
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("Gate") then
			-- Tor in der Absturzsicherung: verschließt den Wegansatz, bis der Weg da ist
			descendant.CanCollide = not visible
		elseif descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = if visible then 0 else 1
			if descendant:GetAttribute("BaseCollide") == nil then
				descendant:SetAttribute("BaseCollide", descendant.CanCollide)
			end
			descendant.CanCollide = visible and descendant:GetAttribute("BaseCollide") == true
		elseif
			descendant:IsA("Light")
			or descendant:IsA("ParticleEmitter")
			or descendant:IsA("BillboardGui")
		then
			(descendant :: any).Enabled = visible
		end
	end
end

local function stones(path: Instance): { BasePart }
	local list = {}
	for _, child in path:GetChildren() do
		if child:IsA("BasePart") and tonumber(child.Name) then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return (tonumber(a.Name) :: number) < (tonumber(b.Name) :: number)
	end)
	return list
end

---------------------------------------------------------------------------
-- Lichtstimmung und Musik der Karte
---------------------------------------------------------------------------

local LIGHTING_KEYS = { "Ambient", "OutdoorAmbient", "Brightness", "FogColor", "FogStart", "FogEnd" }

local function clearLook()
	local before = saved
	saved = nil
	lookMap = nil
	WorldFx.setTint(LOOK_LAYER, nil, LOOK_TIME)
	WorldFx.setMoon(LOOK_LAYER, nil, nil, LOOK_TIME)
	if not before then
		return
	end
	LightingLook.apply(nil, LOOK_TIME)
	TweenService:Create(Lighting, TweenInfo.new(LOOK_TIME, Enum.EasingStyle.Sine), before.lighting):Play()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky and before.sky then
		for face, image in before.sky do
			(sky :: any)[face] = image
		end
	end
end

local function applyLook(map: MapDef)
	if lookMap == map.Id then
		return
	end
	clearLook()
	local look = map.Look and LevelLooks[map.Look]
	if not look then
		return
	end
	lookMap = map.Id
	local before: Saved = { lighting = {} }
	local goal: { [string]: any } = {}
	for _, key in LIGHTING_KEYS do
		local value = (look :: any)[key]
		if value ~= nil then
			before.lighting[key] = (Lighting :: any)[key]
			goal[key] = value
		end
	end
	TweenService:Create(Lighting, TweenInfo.new(LOOK_TIME, Enum.EasingStyle.Sine), goal):Play()
	LightingLook.apply(look, LOOK_TIME)
	-- eigener Himmel, wenn er hochgeladen ist (sonst bleibt der Nachthimmel der Sternwarte)
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local images = AssetIds.Images :: { [string]: string }
	if sky and look.Sky and images[`sky_{look.Sky}_SkyboxBk`] then
		local faces: { [string]: string } = {}
		for _, face in SKY_FACES do
			local image = images[`sky_{look.Sky}_{face}`]
			if image then
				faces[face] = (sky :: any)[face];
				(sky :: any)[face] = image
			end
		end
		before.sky = faces
	end
	saved = before
	WorldFx.setTint(LOOK_LAYER, {
		Tint = look.Tint,
		Contrast = look.Contrast,
		Saturation = look.Saturation,
	}, LOOK_TIME)
	-- das Laternental hat seinen Kürbismond
	if map.World == 10 then
		WorldFx.setMoon(LOOK_LAYER, Color3.fromRGB(255, 150, 50), 230, LOOK_TIME)
	end
end

local function applyMusic(map: MapDef)
	AudioController.setPhaseMusic({ "Map" }, map.Music or Music.Lobby.Map, 1)
end

---------------------------------------------------------------------------
-- Zustand der Karte anwenden
---------------------------------------------------------------------------

local function nodeState(snapshot: Progress.Snapshot, levelId: string): "Locked" | "Open" | "Completed"
	if Progress.isCompleted(snapshot, levelId) then
		return "Completed"
	elseif Progress.isUnlocked(snapshot, levelId) and Levels.ById[levelId].Built then
		return "Open"
	end
	return "Locked"
end

local function applyNode(pad: Instance, snapshot: Progress.Snapshot)
	local levelId = pad:GetAttribute("LevelId")
	if not pad:IsA("BasePart") or type(levelId) ~= "string" or not Levels.ById[levelId] then
		return
	end
	local def = Levels.ById[levelId]
	local palette = NODE_COLORS[def.World] or NODE_COLORS[1]
	pad.Color = palette[nodeState(snapshot, levelId)]
	-- Geheimlevel: ganze Insel bleibt unsichtbar, bis der geheime Ausgang gefunden ist
	if def.RequiresSecret then
		local islet = pad:FindFirstAncestorWhichIsA("Model")
		if islet then
			setVisible(islet, snapshot.Secrets[def.RequiresSecret] == true)
		end
	end
end

local function applyPath(path: Instance, snapshot: Progress.Snapshot)
	local target = path:GetAttribute("To")
	if type(target) ~= "string" then
		return
	end
	local open = Progress.isPathOpen(snapshot, target)
	local show = open and snapshot.MapRevealed[target] == true
	if shownPaths[path] ~= show and not (revealing and open) then
		shownPaths[path] = show
		setVisible(path, show)
	end
end

local function applyAll()
	local state = ProgressStore:get()
	for _, pad in CollectionService:GetTagged(WorldMap.Tags.Node) do
		applyNode(pad, state.snapshot)
	end
	for _, path in CollectionService:GetTagged(WorldMap.Tags.Path) do
		applyPath(path, state.snapshot)
	end
end

---------------------------------------------------------------------------
-- Weg-Animation
---------------------------------------------------------------------------

local function sparkle(part: BasePart)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_sparkle or ""
	emitter.Color = ColorSequence.new(current.StoneLight)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(1.1, 0)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(6, 14)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = part
	emitter:Emit(8)
	task.delay(1, function()
		emitter:Destroy()
	end)
end

-- Baut einen Weg Stein für Stein auf (blockiert, bis er steht)
local function revealPath(path: Instance, target: string)
	local config = current.Reveal
	local list = stones(path)
	if #list == 0 then
		return
	end
	-- Kamera blickt während des Aufbaus auf die Mitte des Wegs
	cameraOverride = (list[1].Position + list[#list].Position) / 2
	task.wait(0.5)

	for index, stone in list do
		local base = stone.CFrame
		stone.CFrame = base - Vector3.new(0, config.Rise, 0)
		stone.LocalTransparencyModifier = 0
		for _, descendant in stone:GetDescendants() do
			if descendant:IsA("Light") then
				descendant.Enabled = true
			end
		end
		local tween = TweenService:Create(
			stone,
			TweenInfo.new(config.StoneTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ CFrame = base }
		)
		tween:Play()
		tween.Completed:Once(function()
			stone.CFrame = base
			stone.CanCollide = stone:GetAttribute("BaseCollide") ~= false
		end)
		sparkle(stone)
		AudioController.play("Snap", 0.9 + index * 0.05)
		task.wait(config.StoneDelay)
	end
	task.wait(config.StoneTime + 0.3)
	AudioController.play("Sparkle")
	shownPaths[path] = true
	setVisible(path, true)
	cameraOverride = nil
	Net.event(Net.Events.MapAction):FireServer("Revealed", target)
	MapController.PathRevealed:Fire(target)
end

-- Sucht offene Wege der aktuellen Karte, die ihre Animation noch nicht hatten
local function revealPending()
	if revealing or switching or not onMap() or AppStore:get().fade or CutsceneStore:get().active then
		return
	end
	local state = ProgressStore:get()
	if not state.loaded then
		return
	end
	for _, path in CollectionService:GetTagged(WorldMap.Tags.Path) do
		local target = path:GetAttribute("To")
		if
			type(target) == "string"
			and WorldMap.forLevel(target) == current
			and Progress.isPathOpen(state.snapshot, target)
			and not state.snapshot.MapRevealed[target]
			and not shownPaths[path]
		then
			revealing = true
			task.spawn(function()
				local ok, err = pcall(revealPath, path, target)
				if not ok then
					warn("[Map] Weg-Animation fehlgeschlagen:", err)
					setVisible(path, true)
					shownPaths[path] = true
					cameraOverride = nil
				end
				-- (der erste Weg jeder Karte ist kein "neues Level frei")
				local first = current.ById[target]
				if not (first and first.From == "Hub") then
					ToastController.show("map.unlocked")
				end
				revealing = false
			end)
			return
		end
	end
end

---------------------------------------------------------------------------
-- Nähe zu Level-Punkten
---------------------------------------------------------------------------

local function updateNearby()
	local root = rootPart()
	if not root or not onMap() then
		if AppStore:get().nearbyNode ~= nil then
			AppStore:set({ nearbyNode = Store.None })
		end
		return
	end
	local state = ProgressStore:get()
	local best: string? = nil
	local bestDistance = current.NodeRadius
	for _, node in current.Nodes do
		local position = nodePosition(node.Id) :: Vector3
		local flat = Vector3.new(root.Position.X - position.X, 0, root.Position.Z - position.Z).Magnitude
		local visible = node.Id == "Hub" or Progress.isPathOpen(state.snapshot, node.Id)
		if visible and flat < bestDistance and math.abs(root.Position.Y - position.Y) < 12 then
			best, bestDistance = node.Id, flat
		end
	end
	if best ~= AppStore:get().nearbyNode then
		AppStore:set({ nearbyNode = if best then best else Store.None })
	end
	if best and best ~= lastReportedNode then
		lastReportedNode = best
		Net.event(Net.Events.MapAction):FireServer("AtNode", best)
	end
end

---------------------------------------------------------------------------
-- Kamera
---------------------------------------------------------------------------

local function updateCamera(dt: number)
	if not onMap() then
		return
	end
	local root = rootPart()
	if not root then
		return
	end
	local config = current.Camera
	local target = cameraOverride or (root.Position + config.FocusOffset)
	if not cameraFocus then
		cameraFocus = target
	end
	local focus = (cameraFocus :: Vector3):Lerp(target, 1 - math.exp(-config.Sharpness * dt))
	cameraFocus = focus
	local rotation = CFrame.Angles(0, math.rad(config.Yaw), 0) * CFrame.Angles(-math.rad(config.Pitch), 0, 0)
	local cframe = CFrame.lookAt(focus - rotation.LookVector * config.Distance, focus)
	cameraCFrame = cframe
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = cframe
	camera.Focus = CFrame.new(focus)
end

---------------------------------------------------------------------------
-- Intro
---------------------------------------------------------------------------

-- Beim allerersten Betreten der Glühwiesen-Karte spielt die Eröffnung "Opening" (blockiert bis
-- zum Ende; wer noch das alte Intro gesehen hat, bekommt sie nicht nachgereicht). Der
-- Bildschirm ist dabei schon schwarz; die Cutscene übernimmt die Abblende und gibt am Ende
-- den Blick auf die Karte frei. (Fehlt der Regisseur der Eröffnung, spielt das alte Intro.)
local function playIntroIfNew()
	local state = ProgressStore:get()
	local seen = state.snapshot.Cutscenes
	if current.World ~= 1 or introStarted or not state.loaded or seen.Intro or seen.Opening then
		return
	end
	introStarted = true
	task.delay(0.15, function()
		AppStore:set({ fade = false })
	end)
	CutscenePlayer.play(if CutscenePlayer.hasRunner("Opening") then "Opening" else "Intro")
	introStarted = false
	-- danach zeigt Pip, wo es losgeht (der erste Weg baut sich gerade auf)
	task.delay(3.5, function()
		if onMap() then
			CompanionController.say("pip.hint.map", 5)
		end
	end)
end

-- Laternental: beim ersten Betreten (bis H-1 geschafft ist) sagt Pip, wohin es geht
local function hintHollow()
	local state = ProgressStore:get()
	if current.World == 1 or hollowHinted or not state.loaded then
		return
	end
	local first = current.Nodes[2]
	if first and Progress.isCompleted(state.snapshot, first.Id) then
		return
	end
	hollowHinted = true
	task.delay(1.5, function()
		if onMap() and current.World ~= 1 then
			CompanionController.say("pip.hint.hollowmap", 5)
		end
	end)
end

-- Geheim-Szene: wer in Welt 1 alles gefunden hat (100 %), sieht beim nächsten
-- Betreten der Karte einmalig die Erinnerung an die Schwarzen Sterne.
local SECRET_CUTSCENE = "BlackStars"

local function playSecretIfComplete()
	local state = ProgressStore:get()
	if
		current.World ~= 1
		or not state.loaded
		or state.snapshot.Cutscenes[SECRET_CUTSCENE]
		or CutscenePlayer.isPlaying()
		or not Progress.isWorldComplete(state.snapshot, current.World)
	then
		return
	end
	-- kurz ankommen lassen, dann beginnt die Szene
	task.wait(1.2)
	if onMap() and not CutscenePlayer.isPlaying() then
		CutscenePlayer.play(SECRET_CUTSCENE)
	end
end

---------------------------------------------------------------------------
-- Wechsel Sternwarte <-> Karte
---------------------------------------------------------------------------

local function switch(action: "Enter" | "Leave", target: MapDef?)
	local targetLocation = if action == "Enter" then "Map" else "Lobby"
	local targetPhase = if action == "Enter" then "Map" else "Lobby"
	if switching or AppStore:get().phase == targetPhase or AppStore:get().travel then
		return
	end
	switching = true
	AudioController.play("Whoosh")
	AppStore:set({ fade = true, modal = Store.None, nearbyNode = Store.None, nearbyArea = Store.None })
	task.wait(FADE_TIME)

	if action == "Enter" and target then
		-- Musik und Stimmung schon setzen, solange der Bildschirm schwarz ist
		setCurrent(target)
		applyMusic(target)
		Net.event(Net.Events.MapAction):FireServer(action, target.Id)
	else
		Net.event(Net.Events.MapAction):FireServer(action)
	end
	local function arrived(): boolean
		if player:GetAttribute(LOCATION_ATTRIBUTE) ~= targetLocation then
			return false
		end
		return action == "Leave" or (target ~= nil and player:GetAttribute(WorldMap.Attribute) == target.Id)
	end
	local deadline = os.clock() + SWITCH_TIMEOUT
	while not arrived() and os.clock() < deadline do
		task.wait(0.05)
	end
	if arrived() then
		cameraFocus = nil
		if action == "Enter" and target then
			applyLook(target)
		else
			clearLook()
		end
		AppStore:set({ phase = targetPhase })
		if action == "Leave" then
			camera.CameraType = Enum.CameraType.Custom
		end
		-- kurz warten, bis die neue Umgebung gestreamt ist
		task.wait(0.35)
		applyAll()
		if action == "Enter" then
			playIntroIfNew()
		end
	elseif action == "Enter" then
		-- (der Server hat abgelehnt, z. B. weil das Laternental gerade zu ist)
		ToastController.show("map.enterFailed")
	end
	AppStore:set({ fade = false })
	switching = false
	if action == "Enter" and arrived() then
		hintHollow()
		playSecretIfComplete()
	end
end

-- Karte betreten (ohne Angabe: die Glühwiesen)
function MapController.enter(mapId: string?)
	local target = WorldMap.get(mapId or WorldMap.Default)
	if target and AppStore:get().phase == "Lobby" and not CutsceneStore:get().active then
		task.spawn(switch, "Enter", target)
	end
end

function MapController.leave()
	if AppStore:get().phase == "Map" and not CutsceneStore:get().active then
		task.spawn(switch, "Leave", nil)
	end
end

-- Karte, auf der man gerade steht (oder zuletzt stand)
function MapController.current(): MapDef
	return current
end

-- Ankunft aus einem Level: Server hat den Spieler schon auf die Karte gesetzt
function MapController.arriveOnMap()
	local map = serverMap() or WorldMap.Maps[WorldMap.Default]
	setCurrent(map)
	applyMusic(map)
	applyLook(map)
	cameraFocus = nil
	AppStore:set({ phase = "Map", modal = Store.None })
	applyAll()
	-- nur zur Sicherheit (z. B. Studio-Start direkt auf der Karte): wer hier
	-- ankommt, hat das Intro normalerweise längst gesehen
	task.spawn(function()
		local deadline = os.clock() + 10
		while not ProgressStore:get().loaded and os.clock() < deadline do
			task.wait(0.1)
		end
		playIntroIfNew()
		hintHollow()
		playSecretIfComplete()
	end)
end

-- Läuft gerade etwas Eigenes der Karte (Wechsel, Weg-Animation, Eröffnung)? Andere Abläufe
-- (z. B. der Teaser NextWorld) warten dann.
function MapController.isBusy(): boolean
	return switching or revealing or introStarted
end

function MapController.isOnMapByServer(): boolean
	return player:GetAttribute(LOCATION_ATTRIBUTE) == "Map"
end

function MapController.start()
	-- Nach einer Cutscene fährt die Kamera in die Kartenansicht zurück
	CutscenePlayer.setGameplayCamera(function()
		return if onMap() then cameraCFrame else nil
	end)
	-- Cutscenes können am Tor jeder Weltkarte spielen ("MapHub", "HollowHub")
	for _, map in WorldMap.List do
		CutscenePlayer.registerAnchor(map.Anchor, function()
			return CFrame.new(map.Origin + map.ById.Hub.Position)
		end)
	end

	-- Der Server hat einen auf eine andere Karte gesetzt (Ankunft, Rückweg): mitgehen
	player:GetAttributeChangedSignal(WorldMap.Attribute):Connect(function()
		local map = serverMap()
		if map and not switching then
			setCurrent(map)
			if onMap() then
				applyMusic(map)
				applyLook(map)
			end
		end
	end)
	-- Verlassen der Karte ohne Wechsel (z. B. Spielstand zurückgesetzt): Licht zurück
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase and state.phase ~= "Map" and lookMap then
			clearLook()
		end
	end)

	ProgressStore.Changed:Connect(applyAll)
	for _, tag in { WorldMap.Tags.Node, WorldMap.Tags.Path } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
			-- Atomare Models: Kinder sind da, sobald das Model gestreamt ist
			task.defer(function()
				local snapshot = ProgressStore:get().snapshot
				if tag == WorldMap.Tags.Node then
					applyNode(instance, snapshot)
				else
					shownPaths[instance] = nil
					applyPath(instance, snapshot)
				end
			end)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
			shownPaths[instance] = nil
		end)
	end
	applyAll()

	RunService:BindToRenderStep("SF_MapCamera", Enum.RenderPriority.Camera.Value + 1, updateCamera)

	task.spawn(function()
		while true do
			task.wait(0.15)
			updateNearby()
			revealPending()
		end
	end)
end

return MapController
