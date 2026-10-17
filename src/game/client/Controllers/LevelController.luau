--!strict
-- Client-Seite eines Levels: erkennt Berührungen (Sammeln, Checkpoint, Ziel,
-- Gefahren) und meldet sie dem Server, verarbeitet Level-Ereignisse und hält
-- den Level-Zustand für das HUD im LevelStore.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local ArrivalScreen = require(Shared.Client.ArrivalScreen)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local Cutscenes = require(Shared.Config.Cutscenes)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local DevController = require(Shared.Client.Controllers.DevController)
local Levels = require(Shared.Config.Levels)
local TravelController = require(Shared.Client.Controllers.TravelController)
local AudioController = require(Shared.Client.Controllers.AudioController)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)
local Ragdoll = require(Shared.Gameplay.Ragdoll)
local RiftCore = require(Shared.Gameplay.RiftCore)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)

local CameraController = require(script.Parent.CameraController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local InputController = require(Shared.Client.Controllers.InputController)
local LevelReady = require(script.Parent.Parent.LevelReady)
local MovementController = require(Shared.Client.Controllers.MovementController)

export type LevelState = {
	levelId: string?,
	startTime: number,
	endTime: number?,
	stardust: number,
	shards: { [string]: boolean }, -- in diesem Lauf gefunden
	knownShards: { [string]: boolean }, -- früher schon gefunden
	message: boolean,
	checkpoint: number,
	result: { [string]: any }?,
	fading: boolean,
	coop: boolean, -- mindestens zwei spielen gerade zusammen
	bubble: boolean, -- die eigene Figur schwebt in der Sternblase
}

local LevelController = {}

LevelController.Store = Store.new({
	levelId = nil,
	startTime = 0,
	endTime = nil,
	stardust = 0,
	shards = {},
	knownShards = {},
	message = false,
	checkpoint = 0,
	result = nil,
	fading = false,
	coop = false,
	bubble = false,
} :: LevelState)

-- Für Effekte/UI: (art, Position)
LevelController.PickedUp = Signal.new() :: Signal.Signal<string, Vector3>
LevelController.MessageFound = Signal.new() :: Signal.Signal<string?>
-- Sammelobjekt bestätigt: (Art, UserId dessen, der es geholt hat)
LevelController.Collected = Signal.new() :: Signal.Signal<string, number?>
-- Level-Ereignis vom Server ist verarbeitet: (Type, payload) – z. B. für Pip
LevelController.Event = Signal.new() :: Signal.Signal<string, { [string]: any }>

local player = Players.LocalPlayer
local reported: { [Instance]: number } = {}
local hiddenPickups: { BasePart } = {}
-- Sammelobjekte, die lokal schon ausgeblendet sind, deren Bestätigung aber noch aussteht
-- (Teil -> Zeitpunkt der Meldung). Lehnt der Server ab (z. B. Verzug bei hohem Tempo),
-- erscheinen sie wieder – sonst wären sie bis zum Neustart verloren.
local pending: { [BasePart]: number } = {}
local CONFIRM_TIMEOUT = 3
-- Die eigene Figur stürzt gerade (zwischen "Died" und Wiedereinstieg bzw. Sternblase)
local dying = false

local function level(): Model?
	return workspace:FindFirstChild("Level") :: Model?
end

local function hidePickup(part: BasePart)
	part:SetAttribute("Collected", true)
	part.Transparency = 1
	part.CanTouch = false
	for _, child in part:GetDescendants() do
		if child:IsA("BasePart") then
			child.Transparency = 1
		elseif child:IsA("ParticleEmitter") or child:IsA("Light") or child:IsA("BillboardGui") then
			(child :: any).Enabled = false
		end
	end
	table.insert(hiddenPickups, part)
end

-- Ein lokal ausgeblendetes Sammelobjekt wieder zeigen (der Server hat es nicht bestätigt)
local function showPickup(part: BasePart)
	local index = table.find(hiddenPickups, part)
	if index then
		table.remove(hiddenPickups, index)
	end
	part:SetAttribute("Collected", nil)
	part.CanTouch = true
	part.Transparency = part:GetAttribute("BaseTransparency") or 0
	for _, child in part:GetDescendants() do
		if child:IsA("BasePart") then
			child.Transparency = child:GetAttribute("BaseTransparency") or 0
		elseif child:IsA("ParticleEmitter") or child:IsA("Light") or child:IsA("BillboardGui") then
			(child :: any).Enabled = true
		end
	end
end

local function resetPickups()
	for _, part in hiddenPickups do
		part:SetAttribute("Collected", nil)
		part.CanTouch = true
		-- Originaltransparenzen liegen als Attribut vor (beim ersten Verstecken gesetzt)
		part.Transparency = part:GetAttribute("BaseTransparency") or 0
		for _, child in part:GetDescendants() do
			if child:IsA("BasePart") then
				child.Transparency = child:GetAttribute("BaseTransparency") or 0
			elseif child:IsA("ParticleEmitter") or child:IsA("Light") or child:IsA("BillboardGui") then
				(child :: any).Enabled = true
			end
		end
	end
	table.clear(hiddenPickups)
	table.clear(pending)
end

-- Sammelobjekte drehen sich langsam und schweben (rein lokal, nur Optik).
-- Mesh-Teile sind an den markierten Teil geschweißt und drehen mit.
local spinning: { { part: BasePart, base: CFrame, phase: number } } = {}

local function collectSpinners(model: Model)
	table.clear(spinning)
	for _, part in model:GetDescendants() do
		if
			part:IsA("BasePart")
			and (
				CollectionService:HasTag(part, LevelTags.Stardust)
				or CollectionService:HasTag(part, LevelTags.Shard)
			)
		then
			-- Ausgangslage merken, sonst wandert sie bei jedem Neustart mit
			local base = part:GetAttribute("SpinBase")
			if typeof(base) ~= "CFrame" then
				base = part.CFrame
				part:SetAttribute("SpinBase", base)
			end
			table.insert(
				spinning,
				{ part = part, base = base :: CFrame, phase = math.random() * math.pi * 2 }
			)
		end
	end
end

-- Jeden Frame bewegt wird nur, was in Kameranähe und noch nicht eingesammelt ist: ein
-- Level hat einige hundert Sammelobjekte, und jedes Versetzen bewegt seine Meshes mit.
-- Wer nah genug ist, wird einige Male pro Sekunde neu bestimmt.
local SPIN_RANGE = 170
local SPIN_REFRESH = 0.4
local spinNear: { { part: BasePart, base: CFrame, phase: number } } = {}
local spinRefreshedAt = 0

local function spin()
	local t = os.clock()
	if t - spinRefreshedAt >= SPIN_REFRESH then
		spinRefreshedAt = t
		table.clear(spinNear)
		local eye = workspace.CurrentCamera.CFrame.Position
		for _, entry in spinning do
			if
				(entry.base.Position - eye).Magnitude <= SPIN_RANGE
				and entry.part.Parent
				and not entry.part:GetAttribute("Collected")
			then
				table.insert(spinNear, entry)
			end
		end
	end
	for _, entry in spinNear do
		if entry.part.Parent then
			local bob = math.sin(t * 2 + entry.phase) * 0.35
			entry.part.CFrame = entry.base
				* CFrame.new(0, bob, 0)
				* CFrame.Angles(0, t * 1.6 + entry.phase, 0)
		end
	end
end

local function rememberTransparency(model: Model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("BaseTransparency") == nil then
			part:SetAttribute("BaseTransparency", part.Transparency)
		end
	end
end

-- Meldungen entprellen (Touched feuert oft mehrfach)
local function once(instance: Instance, cooldown: number): boolean
	local now = os.clock()
	if now - (reported[instance] or 0) < cooldown then
		return false
	end
	reported[instance] = now
	return true
end

-- Checkpoint und Ziel: Touched kommt nur beim Hineinlaufen. Lehnt der Server die erste Meldung
-- ab (er sieht die Figur mit etwas Verzug noch ein Stück davor, z. B. nach einem Sprung oder
-- Abschuss hinein), bliebe man sonst ohne Checkpoint mitten in der Zone stehen. Darum ein
-- paar Mal nachfragen, solange die Figur noch dort ist und nichts bestätigt wurde.
local RETRY_GAP = 0.8
local RETRY_COUNT = 3

local function retryWhileInside(part: BasePart, unconfirmed: () -> boolean, send: () -> ())
	task.spawn(function()
		for _ = 1, RETRY_COUNT do
			task.wait(RETRY_GAP)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root or not part.Parent or not unconfirmed() then
				return
			end
			local localPoint = part.CFrame:PointToObjectSpace(root.Position)
			local half = part.Size / 2 + Vector3.new(4, 4, 4)
			if
				math.abs(localPoint.X) > half.X
				or math.abs(localPoint.Y) > half.Y
				or math.abs(localPoint.Z) > half.Z
			then
				return
			end
			send()
		end
	end)
end

local function onTouched(hit: BasePart)
	local currentLevel = level()
	if not currentLevel or not hit:IsDescendantOf(currentLevel) then
		return
	end
	local state = LevelController.Store:get()
	-- (aus der Sternblase heraus zählt nichts: der Server lehnt Sammeln, Checkpoint und Ziel ab)
	if state.result or state.bubble then
		return
	end
	if
		CollectionService:HasTag(hit, LevelTags.Stardust)
		or CollectionService:HasTag(hit, LevelTags.Shard)
		or CollectionService:HasTag(hit, LevelTags.Message)
	then
		local id = hit:GetAttribute(LevelTags.PickupIdAttribute)
		if type(id) == "string" and not hit:GetAttribute("Collected") and once(hit, 1) then
			-- sofort lokal ausblenden (fühlt sich direkt an), Server bestätigt
			hidePickup(hit)
			local at = os.clock()
			pending[hit] = at
			Net.event(Net.Events.Collect):FireServer(id)
			task.delay(CONFIRM_TIMEOUT, function()
				-- keine Bestätigung gekommen: wieder zeigen (nur, solange es derselbe Lauf ist)
				if pending[hit] == at then
					pending[hit] = nil
					if hit.Parent and hit:GetAttribute("Collected") then
						showPickup(hit)
					end
				end
			end)
		end
	elseif CollectionService:HasTag(hit, LevelTags.Checkpoint) then
		local order = hit:GetAttribute("Order")
		if type(order) == "number" and order > state.checkpoint and once(hit, 2) then
			Net.event(Net.Events.Checkpoint):FireServer(order)
			retryWhileInside(hit, function()
				return LevelController.Store:get().checkpoint < order
			end, function()
				Net.event(Net.Events.Checkpoint):FireServer(order)
			end)
		end
	elseif CollectionService:HasTag(hit, LevelTags.Goal) then
		if once(hit, 2) then
			Net.event(Net.Events.ReachGoal):FireServer()
			retryWhileInside(hit, function()
				return LevelController.Store:get().result == nil
			end, function()
				Net.event(Net.Events.ReachGoal):FireServer()
			end)
		end
	elseif CollectionService:HasTag(hit, LevelTags.KillZone) then
		if once(hit, 1.5) then
			Net.event(Net.Events.Died):FireServer("Hazard")
		end
	end
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Touched:Connect(function(hit)
		onTouched(hit)
	end)
end

-- Checkpoint-Laternen leuchten auf, sobald sie erreicht sind
local LANTERN_ON = Color3.fromRGB(186, 124, 52)

local function setLantern(trigger: Instance, on: boolean)
	for _, part in trigger:GetDescendants() do
		if part:IsA("MeshPart") and part.Name == "Glow" then
			if part:GetAttribute("OffColor") == nil then
				part:SetAttribute("OffColor", part.Color)
			end
			part.Color = if on then LANTERN_ON else part:GetAttribute("OffColor")
			local light = part:FindFirstChildOfClass("PointLight")
			if light then
				light.Enabled = on
			end
		end
	end
end

local function lightLantern(order: number)
	local model = level()
	if not model then
		return
	end
	for _, part in model:GetDescendants() do
		if CollectionService:HasTag(part, LevelTags.Checkpoint) and part:GetAttribute("Order") == order then
			setLantern(part, true)
		end
	end
end

local function resetLanterns(model: Model)
	for _, part in model:GetDescendants() do
		if CollectionService:HasTag(part, LevelTags.Checkpoint) then
			setLantern(part, false)
		end
	end
end

-- Spielt die Cutscene eines Levels (Config.Levels: CutsceneBefore/-After),
-- wenn der Spieler sie noch nicht gesehen hat. Blockiert bis zum Ende.
local function playLevelCutscene(levelId: string?, field: "CutsceneBefore" | "CutsceneAfter", force: boolean?)
	local def = levelId and Levels.ById[levelId]
	local id = def and (def :: any)[field]
	if type(id) ~= "string" or not Cutscenes.ById[id] then
		return
	end
	-- force: der Server lässt sie für die ganze Gruppe spielen (ein Mitspieler kennt
	-- sie noch nicht), auch wenn man selbst sie schon gesehen hat
	if not force and ProgressStore:get().snapshot.Cutscenes[id] then
		return
	end
	-- (ein Fehler in der Szene darf den Level-Start nicht aufhalten; konnte sie nicht
	-- spielen, trotzdem als fertig melden – sonst wartet die Abstimmung der anderen)
	local ok, played = pcall(CutscenePlayer.play, id)
	if not ok then
		warn(`[Level] Cutscene {id}: {played}`)
	end
	if not ok or not played then
		Net.event(Net.Events.CutsceneVote):FireServer(id, "Done")
	end
end

-- Stand eines laufenden Gruppen-Laufs anwenden: gemeinsam Gesammeltes ausblenden,
-- erreichte Checkpoints leuchten
local function applyRunState(model: Model, payload: { [string]: any })
	local shared = payload.Shared
	if type(shared) == "table" and next(shared) ~= nil then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				local id = part:GetAttribute(LevelTags.PickupIdAttribute)
				if type(id) == "string" and shared[id] then
					hidePickup(part)
				end
			end
		end
	end
	local reached = payload.Checkpoint
	if type(reached) == "number" then
		for _, part in model:GetDescendants() do
			local order = part:GetAttribute("Order")
			if
				CollectionService:HasTag(part, LevelTags.Checkpoint)
				and type(order) == "number"
				and order <= reached
			then
				setLantern(part, true)
			end
		end
	end
end

local function onLevelState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "Start" then
		-- Ladebildschirm bleibt, bis das Level vollständig angekommen ist
		local model = LevelReady.wait()
		-- beim Beitritt auch, bis seine Inhalte vorgeladen sind (die Zeit läuft erst danach)
		ArrivalScreen.awaitPreload()
		if model then
			rememberTransparency(model)
			collectSpinners(model)
			resetLanterns(model)
		end
		resetPickups()
		dying = false
		-- (Entprell-Zeiten des alten Laufs: hielten sonst zerstörte Teile aller Level fest)
		table.clear(reported)
		-- jedes Level hat sein eigenes Musikstück
		local levelDef = Levels.ById[payload.LevelId]
		AudioController.setPhaseMusic(
			{ "Playing", "Paused" },
			(levelDef and levelDef.Music)
				or (if RiftCore.isRift(payload.LevelId) then "RiftTheme" else "LevelTheme"),
			1.2
		)
		LevelController.Store:set({
			levelId = payload.LevelId,
			startTime = payload.StartTime,
			endTime = Store.None,
			stardust = 0,
			shards = if type(payload.Shards) == "table" then payload.Shards else {},
			knownShards = payload.KnownShards or {},
			message = payload.Message == true,
			checkpoint = if type(payload.Checkpoint) == "number" then payload.Checkpoint else 0,
			result = Store.None,
			fading = false,
			coop = payload.Coop == true,
			bubble = false,
		})
		-- wer zu einem laufenden Lauf dazukommt: schon Gesammeltes und erreichte
		-- Checkpoints der Gruppe übernehmen
		if model then
			applyRunState(model, payload)
		end
		AppStore:set({ phase = "Playing", modal = Store.None })
		InputController.setEnabled(true)
		MovementController.setEnabled(true)
		if typeof(payload.Spawn) == "CFrame" then
			-- erst die Gelenke wieder fassen (Ragdoll aus der Todes-Animation), sonst
			-- bleibt beim Versetzen der halbe Körper zurück
			local character = Players.LocalPlayer.Character
			if character and Ragdoll.isLimp(character) then
				Ragdoll.set(character, false)
			end
			MovementController.teleport(payload.Spawn)
		end
		CameraController.snap()
		TravelController.arrived()
		ArrivalScreen.markReady()
		-- (vor der Einstiegs-Cutscene: Lichtstimmung und Himmel des Levels stehen schon, die
		-- Cutscene spielt im Licht des Levels – "Start" kommt erst, wenn sie vorbei ist)
		LevelController.Event:Fire("Arrive", payload)
		playLevelCutscene(payload.LevelId, "CutsceneBefore", payload.PlayBefore == true)
		-- erst jetzt läuft die Zeit (Server setzt die Startzeit neu und meldet sie mit "Resumed").
		-- Bis dahin zeigt die Uhr ab jetzt – sonst stünde dort kurz die Ladezeit mit drin.
		-- (Wer zu einem laufenden Lauf dazukommt, übernimmt dessen Zeit, die stimmt schon.)
		if payload.Checkpoint == 0 and payload.Coop ~= true then
			LevelController.Store:set({ startTime = workspace:GetServerTimeNow() })
		end
		Net.event(Net.Events.LevelAction):FireServer("Begin")
	elseif kind == "Respawn" then
		-- Position, Blickrichtung und Schwung selbst setzen, Kamera dahinter
		if typeof(payload.Spawn) == "CFrame" then
			-- erst die Gelenke wieder fassen (Ragdoll aus der Todes-Animation), sonst
			-- bleibt beim Versetzen der halbe Körper zurück
			local character = Players.LocalPlayer.Character
			if character and Ragdoll.isLimp(character) then
				Ragdoll.set(character, false)
			end
			MovementController.teleport(payload.Spawn)
		end
		CameraController.snap()
		dying = false
		LevelController.Store:set({ bubble = false })
		if payload.Revived then
			AudioController.play("Sparkle")
		end
		task.delay(0.25, function()
			LevelController.Store:set({ fading = false })
		end)
	elseif kind == "Checkpoint" then
		LevelController.Store:set({ checkpoint = payload.Order })
		AudioController.play("Notice")
		HapticsController.pulse(0.35, 0.12, true)
		lightLantern(payload.Order)
	elseif kind == "Died" then
		dying = true
		-- der DeathController zeigt den Sturz; kurz vor dem Wiedereinstieg wird abgeblendet
		local delay = if type(payload.Delay) == "number" then payload.Delay else 0.5
		-- im Koop geht es ohne Abblende in die Sternblase
		if not payload.Bubble then
			task.delay(math.max(0, delay - 0.4), function()
				LevelController.Store:set({ fading = true })
			end)
		end
	elseif kind == "Bubble" then
		dying = false
		LevelController.Store:set({ bubble = true, fading = false })
	elseif kind == "Coop" then
		LevelController.Store:set({ coop = payload.Coop == true })
	elseif kind == "GroupTravel" then
		-- der Leiter bringt die Gruppe weiter: Ladebildschirm zeigen, der Server reist
		TravelController.begin({
			Destination = if payload.Destination == "Level" then "Level" else "Lobby",
			LevelId = if type(payload.LevelId) == "string" then payload.LevelId else nil,
		}, function() end)
	elseif kind == "Award" then
		local partial: { [string]: any } = { stardust = payload.Stardust }
		if type(payload.Shard) == "string" then
			local shards = table.clone(LevelController.Store:get().shards)
			shards[payload.Shard] = true
			partial.shards = shards
		end
		LevelController.Store:set(partial)
		AudioController.play("Sparkle")
	elseif kind == "Resumed" then
		LevelController.Store:set({ startTime = payload.StartTime })
	elseif kind == "TravelFailed" then
		TravelController.fail(payload.Reason or "travel.error.failed")
	elseif kind == "Result" then
		dying = false
		LevelController.Store:set({ result = payload, endTime = workspace:GetServerTimeNow() })
		InputController.setEnabled(false)
		MovementController.setEnabled(false)
		-- Story geht weiter, bevor das Ergebnis erscheint
		playLevelCutscene(payload.LevelId, "CutsceneAfter", payload.PlayAfter == true)
		AppStore:set({ phase = "Results", modal = Store.None })
		InputController.setEnabled(false)
		MovementController.setEnabled(false)
	end
	if type(kind) == "string" then
		LevelController.Event:Fire(kind, payload)
	end
end

-- Id -> Sammelobjekt, beim ersten Fehlgriff fürs ganze Level aufgebaut (sonst durchsuchte
-- jedes Einsammeln – Magnet, Drache und Besen oft mehrmals pro Bild – das ganze Level)
local pickupIndex: { [string]: BasePart } = {}

local function findPickup(model: Model, id: string): BasePart?
	local cached = pickupIndex[id]
	if cached and cached:IsDescendantOf(model) and cached:GetAttribute(LevelTags.PickupIdAttribute) == id then
		return cached
	end
	table.clear(pickupIndex)
	local found: BasePart? = nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local pickupId = descendant:GetAttribute(LevelTags.PickupIdAttribute)
			if type(pickupId) == "string" and pickupIndex[pickupId] == nil then
				pickupIndex[pickupId] = descendant
				if pickupId == id and not found then
					found = descendant
				end
			end
		end
	end
	return found
end

local function onCollected(id: string, kind: string, stardust: number, by: number?)
	local state = LevelController.Store:get()
	local model = level()
	local part: BasePart? = if model then findPickup(model, id) else nil
	if part then
		-- bestätigt (eigener Sternenstaub nur für den, der ihn geholt hat – hier also immer)
		pending[part] = nil
	end
	-- gemeinsame Sammelobjekte verschwinden bei allen, egal wer sie geholt hat
	if part and kind ~= "Stardust" and not part:GetAttribute("Collected") then
		hidePickup(part)
	end
	if kind == "Shard" and part then
		local shardId = part:GetAttribute("ShardId")
		local shards = table.clone(state.shards)
		shards[if type(shardId) == "string" then shardId else id] = true
		LevelController.Store:set({ shards = shards })
		AudioController.play("Sparkle")
	elseif kind == "Message" then
		LevelController.Store:set({ message = true })
		AudioController.play("Notice")
		LevelController.MessageFound:Fire(state.levelId)
	else
		LevelController.Store:set({ stardust = stardust })
		AudioController.play("Coin")
	end
	if part then
		LevelController.PickedUp:Fire(kind, part.Position)
	end
	LevelController.Collected:Fire(kind, by)
end

-- Berührung von außen melden: der Sternbild-Drache sammelt in größerem Umkreis ein und
-- fliegt durch Himmelstore, ohne dass die (unsichtbare) Figur sie wirklich streift
function LevelController.touch(hit: BasePart)
	onTouched(hit)
end

-- Aktionen aus dem Pause-Menü / Ergebnis-Screen
function LevelController.restart()
	Net.event(Net.Events.LevelAction):FireServer("Restart")
end

function LevelController.toLobby()
	TravelController.begin({ Destination = "Lobby" }, function()
		Net.event(Net.Events.LevelAction):FireServer("Lobby")
	end)
end

-- Himmelsriss gleich nochmal: der Server lädt hier einen neuen Riss derselben Stufe
function LevelController.again()
	local levelId = LevelController.Store:get().levelId
	TravelController.begin({ Destination = "Level", LevelId = levelId }, function()
		Net.event(Net.Events.LevelAction):FireServer("Again")
	end)
end

function LevelController.nextLevel()
	local result = LevelController.Store:get().result
	local nextId = result and result.NextLevel
	if type(nextId) ~= "string" or not Levels.ById[nextId] then
		return
	end
	TravelController.begin({ Destination = "Level", LevelId = nextId }, function()
		Net.event(Net.Events.LevelAction):FireServer("Next")
	end)
end

-- Pause: Eingaben sperren, Server hält die Zeitmessung an
function LevelController.pause()
	-- (während einer Cutscene nicht: "Weiter" gäbe sonst mitten in der Szene die Steuerung frei)
	if AppStore:get().phase ~= "Playing" or CutscenePlayer.isPlaying() then
		return
	end
	AppStore:set({ modal = "Pause" })
	InputController.setEnabled(false)
	MovementController.setEnabled(false)
	Net.event(Net.Events.LevelAction):FireServer("Pause")
end

function LevelController.resume()
	AppStore:set({ modal = Store.None })
	-- Steuerung nur zurückgeben, wenn sie nicht ohnehin gesperrt ist: im Sturz (Ragdoll), in
	-- der Sternblase, nach dem Ziel und während einer Cutscene geben sie die zuständigen
	-- Controller selbst wieder frei
	local state = LevelController.Store:get()
	if
		not dying
		and not state.bubble
		and not state.result
		and AppStore:get().phase == "Playing"
		and not CutscenePlayer.isPlaying()
	then
		InputController.setEnabled(true)
		MovementController.setEnabled(true)
	end
	Net.event(Net.Events.LevelAction):FireServer("Resume")
end

function LevelController.start()
	AppStore:set({ phase = "Loading" })
	Net.event(Net.Events.LevelState).OnClientEvent:Connect(onLevelState)
	Net.event(Net.Events.Collected).OnClientEvent:Connect(onCollected)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	RunService.RenderStepped:Connect(spin)

	-- "Figur zurücksetzen" im Roblox-Menü: statt die Figur zu zerlegen (sie lädt hier nicht von
	-- selbst neu) wie ein Sturz zurück zum Checkpoint bzw. in die Sternblase
	local resetEvent = Instance.new("BindableEvent")
	resetEvent.Event:Connect(function()
		local state = LevelController.Store:get()
		if AppStore:get().phase == "Playing" and not state.result and not state.bubble and not dying then
			Net.event(Net.Events.Died):FireServer("Reset")
		end
	end)
	task.spawn(function()
		-- (SetCore ist kurz nach dem Start oft noch nicht bereit)
		for _ = 1, 20 do
			if pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", resetEvent) then
				return
			end
			task.wait(0.5)
		end
	end)

	-- Entwickler haben ihren Spielstand zurückgesetzt: raus aus dem Level
	DevController.DataReset:Connect(function()
		AppStore:set({ modal = Store.None })
		LevelController.toLobby()
	end)

	-- Cutscenes: am Ende fährt die Kamera hinter die Spielfigur zurück
	CutscenePlayer.setGameplayCamera(CameraController.getCFrame)
	CutscenePlayer.Returning:Connect(CameraController.alignBehind)
	-- Cutscenes: Figur steht still, danach geht es normal weiter
	CutscenePlayer.Started:Connect(function()
		InputController.setEnabled(false)
		MovementController.setEnabled(false)
	end)
	CutscenePlayer.Finished:Connect(function()
		local state = AppStore:get()
		if state.phase == "Playing" and state.modal == nil then
			InputController.setEnabled(true)
			MovementController.setEnabled(true)
		end
	end)

	-- P / Select-Taste am Controller öffnet und schließt die Pause
	ContextActionService:BindAction("SF_Pause", function(_, state)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local modal = AppStore:get().modal
		if modal == "Pause" then
			LevelController.resume()
		elseif modal == nil then
			LevelController.pause()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.P, Enum.KeyCode.ButtonSelect)
end

return LevelController
