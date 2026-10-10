--!strict
-- Weltkarte auf dem Client:
--   * Wechsel Sternwarte <-> Karte mit Abblende (der Server versetzt die Figur)
--   * feste Kamera von schräg oben, solange man auf der Karte ist
--   * Level-Punkte: Zustand (gesperrt / offen / geschafft) als Farbe, Nähe zum
--     Punkt landet als nearbyNode im AppStore (Info-Panel)
--   * Wege aus Sternensteinen: versteckt, bis das Ziel-Level frei ist; beim
--     ersten Mal bauen sie sich Stein für Stein auf
-- Die Karte wird per Streaming geladen – Bauteile können jederzeit dazukommen.

local CollectionService = game:GetService("CollectionService")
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
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Progress = require(Shared.Gameplay.Progress)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)
local ToastController = require(Shared.Client.Controllers.ToastController)
local WorldMap = require(Shared.Config.WorldMap)

local LOCATION_ATTRIBUTE = "SF_Location"
local FADE_TIME = 0.4
local SWITCH_TIMEOUT = 6

local NODE_COLORS = {
	Locked = Color3.fromRGB(44, 40, 76),
	Open = Color3.fromRGB(150, 112, 40),
	Completed = Color3.fromRGB(40, 120, 90),
}

local MapController = {}

-- Ein Weg wurde gerade aufgebaut (Ziel-Level) – für UI-Effekte
MapController.PathRevealed = Signal.new() :: Signal.Signal<string>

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

local function nodePosition(id: string): Vector3?
	local node = WorldMap.ById[id]
	return node and WorldMap.Origin + node.Position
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
	pad.Color = NODE_COLORS[nodeState(snapshot, levelId)]
	-- Geheimlevel: ganze Insel bleibt unsichtbar, bis der geheime Ausgang gefunden ist
	local def = Levels.ById[levelId]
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
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170))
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
	local config = WorldMap.Reveal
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

-- Sucht offene Wege, die ihre Animation noch nicht hatten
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
				if target ~= "1-1" then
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
	local bestDistance = WorldMap.NodeRadius
	for _, node in WorldMap.Nodes do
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
	local config = WorldMap.Camera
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

-- Beim allerersten Betreten der Karte spielt die Intro-Cutscene (blockiert bis
-- zum Ende). Der Bildschirm ist dabei schon schwarz; die Cutscene übernimmt
-- die Abblende und gibt am Ende den Blick auf die Karte frei.
local function playIntroIfNew()
	local state = ProgressStore:get()
	if introStarted or not state.loaded or state.snapshot.Cutscenes.Intro then
		return
	end
	introStarted = true
	task.delay(0.15, function()
		AppStore:set({ fade = false })
	end)
	CutscenePlayer.play("Intro")
	introStarted = false
	-- danach zeigt Pip, wo es losgeht (der erste Weg baut sich gerade auf)
	task.delay(3.5, function()
		if onMap() then
			CompanionController.say("pip.hint.map", 5)
		end
	end)
end

-- Geheim-Szene: wer in Welt 1 alles gefunden hat (100 %), sieht beim nächsten
-- Betreten der Karte einmalig die Erinnerung an die Schwarzen Sterne.
local SECRET_CUTSCENE = "BlackStars"

local function playSecretIfComplete()
	local state = ProgressStore:get()
	if
		not state.loaded
		or state.snapshot.Cutscenes[SECRET_CUTSCENE]
		or CutscenePlayer.isPlaying()
		or not Progress.isWorldComplete(state.snapshot, WorldMap.World)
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

local function switch(action: "Enter" | "Leave")
	local targetLocation = if action == "Enter" then "Map" else "Lobby"
	local targetPhase = if action == "Enter" then "Map" else "Lobby"
	if switching or AppStore:get().phase == targetPhase or AppStore:get().travel then
		return
	end
	switching = true
	AudioController.play("Whoosh")
	AppStore:set({ fade = true, modal = Store.None, nearbyNode = Store.None, nearbyArea = Store.None })
	task.wait(FADE_TIME)

	Net.event(Net.Events.MapAction):FireServer(action)
	local deadline = os.clock() + SWITCH_TIMEOUT
	while player:GetAttribute(LOCATION_ATTRIBUTE) ~= targetLocation and os.clock() < deadline do
		task.wait(0.05)
	end
	if player:GetAttribute(LOCATION_ATTRIBUTE) == targetLocation then
		cameraFocus = nil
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
	end
	AppStore:set({ fade = false })
	switching = false
	if action == "Enter" then
		playSecretIfComplete()
	end
end

function MapController.enter()
	if AppStore:get().phase == "Lobby" and not CutsceneStore:get().active then
		task.spawn(switch, "Enter")
	end
end

function MapController.leave()
	if AppStore:get().phase == "Map" and not CutsceneStore:get().active then
		task.spawn(switch, "Leave")
	end
end

-- Ankunft aus einem Level: Server hat den Spieler schon auf die Karte gesetzt
function MapController.arriveOnMap()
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
		playSecretIfComplete()
	end)
end

function MapController.isOnMapByServer(): boolean
	return player:GetAttribute(LOCATION_ATTRIBUTE) == "Map"
end

function MapController.start()
	-- Nach einer Cutscene fährt die Kamera in die Kartenansicht zurück
	CutscenePlayer.setGameplayCamera(function()
		return if onMap() then cameraCFrame else nil
	end)
	-- Cutscenes können am Tor der Weltkarte spielen
	CutscenePlayer.registerAnchor("MapHub", function()
		return CFrame.new(WorldMap.Origin + WorldMap.ById.Hub.Position)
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
