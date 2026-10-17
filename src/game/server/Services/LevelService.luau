--!strict
-- Ablauf eines Levels auf dem Server:
--   Laden (Model aus ServerStorage.Levels), Spawn, Checkpoints, Sammeln,
--   Tod/Respawn, Zeitmessung, Ziel, Ergebnis speichern, Neustart/Lobby.
-- Clients melden Berührungen, der Server prüft Abstand und Zustand.
--
-- Alle Spieler eines Servers spielen einen gemeinsamen Lauf (Run) – allein ist das
-- eine Gruppe aus einem Spieler, im Koop bis zu vier:
--   * Checkpoints gelten für alle
--   * Kometenscherben, Lumis Botschaft und Freundessterne zählen für alle, egal wer
--     sie einsammelt; Sternenstaub sammelt jeder für sich
--   * wer scheitert, schwebt in einer Sternblase zum nächsten Mitspieler und wird durch
--     Berührung befreit; sind alle in Blasen, geht es gemeinsam zurück zum Checkpoint
--   * erreicht einer das Ziel, ist das Level für alle geschafft; das Ergebnis zeigt
--     die Beiträge aller
-- Pro Spieler gibt es daneben eine Session (eigener Sternenstaub, Tode, Rettungen).
--
-- Sonderläufe (Himmelsrisse, Zeitjagd, Arena): Level-Kennungen, die nicht in Config.Levels
-- stehen, kann ein anderer Service übernehmen (setSpecial) – er baut das Level, entscheidet
-- über den Zugang und wertet den Abschluss. Der Ablauf dazwischen ist derselbe.
-- Wettkampf (Arena, versus = true): jeder spielt für sich – keine Sternblase, kein gemeinsamer
-- Checkpoint, kein gemeinsames Ziel; Wiedereinstieg, Checkpoints und Ziel entscheidet der
-- zuständige Service, das Ende ruft er mit LevelService.complete() aus.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Capsules = require(Shared.Config.Capsules)
local Coop = require(Shared.Config.Coop)
local Halloween = require(Shared.Config.Halloween)
local DragonFlight = require(Shared.Config.DragonFlight)
local LevelTags = require(Shared.Config.LevelTags)
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Progress = require(Shared.Gameplay.Progress)
local Ragdoll = require(Shared.Gameplay.Ragdoll)
local Signal = require(Shared.Util.Signal)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local AdminService = require(SharedServer.AdminService)
local Analytics = require(SharedServer.Analytics)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local EventService = require(SharedServer.EventService)
local HollowWorld = require(SharedServer.HollowWorld)
local PartyService = require(SharedServer.Party.PartyService)
-- (Meldungen für Aufgaben, Erfolge und Sternenpass; "Progress" heißen hier schon die Regeln)
local Reports = require(SharedServer.Progress)
local Travel = require(SharedServer.Travel)

local SceneService = require(script.Parent.SceneService)

-- Was ein einzelner Spieler in diesem Lauf beigetragen hat
type Session = {
	collected: { [string]: boolean }, -- eigener Sternenstaub (Pickup-Ids)
	stardust: number,
	deaths: number,
	rescues: number, -- Mitspieler aus der Blase befreit
	shardsFound: number,
	messageFound: boolean,
	finished: boolean, -- Lauf ist beendet (gespiegelt, für andere Services)
	pausedAt: number?, -- Zeitpunkt der aktuellen Pause (nur allein)
	dying: boolean?, -- Sturz-Animation läuft
	bubble: boolean?, -- schwebt in der Sternblase
	out: boolean?, -- Wettkampf: ausgeschieden (schaut nur noch zu)
	bubbleSince: number?,
	shieldUntil: number?, -- Schonfrist nach der Befreiung
	-- Analytics: dieser Lauf ist als begonnen gemeldet und noch offen (nil = nichts zu melden)
	track: { Path: string, Id: string }?,
}

-- Der gemeinsame Lauf aller Spieler dieses Servers
type Run = {
	checkpoint: CFrame,
	checkpointOrder: number,
	shared: { [string]: boolean }, -- gemeinsam gesammelte Pickups (Ids)
	shards: { [string]: boolean },
	message: boolean,
	startTime: number,
	begun: boolean, -- ein Client hat das Level vollständig geladen, Zeit läuft
	finished: boolean,
	coop: boolean, -- irgendwann waren mindestens zwei gleichzeitig dabei
}

-- Dauer der Sturz-Inszenierung bis zum Wiedereinstieg (Sekunden)
local DEATH_DELAY = 1.5
local DEATH_DELAY_VOID = 1.2

-- Ein Service, der Sonderläufe übernimmt (siehe oben)
export type Special = {
	owns: (id: string) -> boolean,
	-- baut das Level-Model (noch nicht in der Welt); nil = geht nicht
	build: (id: string) -> Model?,
	allowed: (player: Player, data: any, id: string, withParty: boolean) -> boolean,
	-- wertet den Abschluss, speichert und liefert je Spieler Zusatzfelder fürs Ergebnis
	finish: (
		context: {
			Id: string,
			Time: number,
			Coop: boolean,
			Checkpoint: number,
			Sessions: { [Player]: any },
		}
	) -> { [Player]: { [string]: any } },
	-- "Nochmal": Kennung des nächsten Laufs
	again: (id: string) -> string?,
	-- Studio-Test: diese Kennung statt Places.StudioTestLevel laden (nil = normal)
	studio: () -> string?,

	-- Wettkampf (siehe oben)
	versus: boolean?,
	-- Startplatz eines Spielers (nil = Start des Levels)
	spawn: ((player: Player) -> CFrame?)?,
	-- Wiedereinstieg nach dem Scheitern; nil = ausgeschieden
	respawn: ((player: Player, reason: string) -> CFrame?)?,
	-- Checkpoint berührt: true = zählt für diesen Spieler
	checkpoint: ((player: Player, order: number, part: BasePart) -> boolean)?,
	goal: ((player: Player, part: BasePart) -> ())?,
	-- Aktion aus Pause-Menü oder Ergebnis: true = hier erledigt (oder nicht erlaubt)
	action: ((player: Player, action: string) -> boolean)?,
	-- Analytics: Pfad ("Rift", "Trial") und Kennung dieses Laufs. Fehlt die Funktion, meldet
	-- der LevelService nichts (die Arena meldet ihre Matches selbst).
	track: ((id: string) -> { Path: string, Id: string }?)?,
}

local LevelService = {}

LevelService.LevelLoaded = Signal.new() :: Signal.Signal<Model>
-- Die Gruppe hat einen Checkpoint erreicht (Spieler, Nummer)
LevelService.CheckpointReached = Signal.new() :: Signal.Signal<Player, number>
LevelService.PlayerRespawned = Signal.new() :: Signal.Signal<Player>
-- Neuer Lauf (Start oder Neustart): andere Services setzen ihren Zustand zurück
LevelService.RunStarted = Signal.new() :: Signal.Signal<Player>
-- Ein Spieler ist gestorben (Abgrund, Gegner, Hindernis ...), vor dem Wiedereinstieg
LevelService.Died = Signal.new() :: Signal.Signal<Player, string>
-- Der Lauf ist geschafft (Level-Id, Koop)
LevelService.Finished = Signal.new() :: Signal.Signal<string, boolean>
-- Wettkampf: ein Spieler ist ausgeschieden
LevelService.PlayerOut = Signal.new() :: Signal.Signal<Player>

local levelId: string? = nil
local level: Model? = nil
local startCFrame = CFrame.new(0, 10, 0)
local sessions: { [Player]: Session } = {}
local run: Run? = nil
local specials: { Special } = {}
-- der Sonderlauf-Service des geladenen Levels (nil = Story-Level)
local special: Special? = nil

local function specialFor(id: string?): Special?
	if id then
		for _, candidate in specials do
			if candidate.owns(id) then
				return candidate
			end
		end
	end
	return nil
end

local function isSpecial(id: string?): boolean
	return specialFor(id) ~= nil
end

local function versus(): Special?
	local owner = special
	return if owner and owner.versus then owner else nil
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.LevelState):FireClient(player, payload)
end

local function sendAll(payload: { [string]: any })
	for player in sessions do
		send(player, payload)
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function count(): number
	local n = 0
	for _ in sessions do
		n += 1
	end
	return n
end

local LAG_SECONDS = 0.25
local MAX_LAG_REACH = 20

local function nearCharacter(player: Player, part: BasePart, magnet: boolean?): boolean
	local root = rootOf(player)
	if not root then
		return false
	end
	-- (Sternwesen mit Magnet ziehen Sternenstaub von weiter her an). Wer schnell unterwegs ist
	-- (Drache, Besen, Weitsprung), ist beim Server ein Stück zurück: etwas Spielraum je Tempo,
	-- gedeckelt – sonst verschwände Gesammeltes beim Client, ohne zu zählen
	local lag = math.min(MAX_LAG_REACH, root.AssemblyLinearVelocity.Magnitude * LAG_SECONDS)
	local reach = LevelTags.TouchTolerance
		+ part.Size.Magnitude / 2
		+ lag
		+ (if magnet then CreatureService.bonus(player, "Magnet") else 0)
	return (root.Position - part.Position).Magnitude <= reach
end

local function inLevel(instance: Instance): boolean
	return level ~= nil and instance:IsDescendantOf(level)
end

local PICKUP_TAGS = { LevelTags.Stardust, LevelTags.Shard, LevelTags.Message }

-- Id -> Teil, beim ersten Fehlgriff für das ganze Level aufgebaut (jedes Sammeln durchsuchte
-- sonst alle Sammel-Tags; bei Hunderten Sternenstaub-Teilen und vielen Meldungen pro Sekunde)
local pickupIndex: { [string]: BasePart } = {}
local pickupLevel: Instance? = nil

local function findPickup(id: string): BasePart?
	if not level then
		return nil
	end
	if pickupLevel ~= level then
		pickupLevel = level
		table.clear(pickupIndex)
	end
	local cached = pickupIndex[id]
	if cached and cached:GetAttribute(LevelTags.PickupIdAttribute) == id and inLevel(cached) then
		return cached
	end
	-- neu aufbauen (erster Treffer je Id gewinnt, wie bisher in Tag-Reihenfolge)
	table.clear(pickupIndex)
	for _, tag in PICKUP_TAGS do
		for _, part in CollectionService:GetTagged(tag) do
			if part:IsA("BasePart") and inLevel(part) then
				local pickupId = part:GetAttribute(LevelTags.PickupIdAttribute)
				if type(pickupId) == "string" and pickupIndex[pickupId] == nil then
					pickupIndex[pickupId] = part
				end
			end
		end
	end
	return pickupIndex[id]
end

-- Spawnpunkt auf den Boden setzen: Marker liegen teils mitten in der Luft
-- (Checkpoint-Zonen), der Spieler soll aber stehen statt herunterzufallen.
local STAND_HEIGHT = 3.2

local function standCFrame(marker: CFrame): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level :: Instance }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(marker.Position + Vector3.new(0, 2, 0), Vector3.new(0, -40, 0), params)
	local position = if hit then hit.Position + Vector3.new(0, STAND_HEIGHT, 0) else marker.Position
	return CFrame.new(position) * marker.Rotation
end

-- Mehrere Spieler am selben Punkt: nebeneinander statt ineinander
local function spread(cframe: CFrame, player: Player): CFrame
	if count() <= 1 then
		return cframe
	end
	local slot = PartyService.slotOf(player)
	local side = (slot - 2.5) * 3.4
	return cframe * CFrame.new(side, 0, 0)
end

local function loadLevel(id: string): boolean
	local clone: Model
	special = specialFor(id)
	if special then
		local built = special.build(id)
		if not built then
			warn(`[LevelService] Sonderlauf lässt sich nicht bauen: {id}`)
			return false
		end
		clone = built
		startCFrame = CFrame.new(0, 10, 0)
	else
		local folder = ServerStorage:FindFirstChild("Levels")
		local template = folder and folder:FindFirstChild(id)
		if not template or not template:IsA("Model") then
			warn(`[LevelService] Level-Model fehlt: ServerStorage.Levels.{id}`)
			return false
		end
		clone = template:Clone()
	end
	clone.Name = "Level"
	clone:SetAttribute("LevelId", id)

	-- Eindeutige Ids für Sammelobjekte vergeben
	local counter = 0
	for _, part in clone:GetDescendants() do
		for _, tag in PICKUP_TAGS do
			if CollectionService:HasTag(part, tag) then
				counter += 1
				part:SetAttribute(LevelTags.PickupIdAttribute, tostring(counter))
				break
			end
		end
		if CollectionService:HasTag(part, LevelTags.Start) and part:IsA("BasePart") then
			startCFrame = part.CFrame
		end
	end

	-- Der Client wartet, bis so viele Teile angekommen sind (siehe client/LevelReady)
	clone:SetAttribute("DescendantCount", #clone:GetDescendants())
	clone.Parent = workspace
	level = clone
	levelId = id
	startCFrame = standCFrame(startCFrame)
	LevelService.LevelLoaded:Fire(clone)
	return true
end

local function newRun(): Run
	return {
		checkpoint = startCFrame,
		checkpointOrder = 0,
		shared = {},
		shards = {},
		message = false,
		startTime = now(),
		begun = false,
		finished = false,
		coop = count() >= 2,
	}
end

local function newSession(): Session
	return {
		collected = {},
		stardust = 0,
		deaths = 0,
		rescues = 0,
		shardsFound = 0,
		messageFound = false,
		finished = false,
	}
end

---------------------------------------------------------------------------
-- Analytics: jeder Lauf eines Spielers wird einmal als begonnen und genau einmal als
-- geschafft oder abgebrochen gemeldet (Abbruch = Neustart, zurück zur Lobby, Verlassen)
---------------------------------------------------------------------------

-- Einstiegs-Funnel: die ersten beiden Level
local FUNNEL_LEVEL = "1-1"
local FUNNEL_DONE: { [string]: string } = { ["1-1"] = "Level11Done", ["1-2"] = "Level12Done" }

local function trackStart(player: Player)
	local id = levelId
	local session = sessions[player]
	if not id or not session or session.track then
		return
	end
	local info = { Path = "Story", Id = id }
	local owner = special
	if owner then
		local own = owner.track and owner.track(id)
		if not own then
			return
		end
		info = own
	end
	session.track = info
	Analytics.level(player, "Start", info.Id, info.Path)
	if info.Path == "Story" and id == FUNNEL_LEVEL then
		Analytics.funnel(player, "Level11Started")
	elseif info.Path == "Rift" then
		Analytics.custom(player, "RiftStarted", 1, { info.Id })
		Analytics.funnel(player, "FirstRift")
	end
end

local function trackEnd(player: Player, session: Session?, status: "Complete" | "Fail")
	local info = session and session.track
	if not session or not info then
		return
	end
	session.track = nil
	Analytics.level(player, status, info.Id, info.Path)
	Analytics.custom(player, "LevelDeaths", session.deaths, { info.Id, info.Path })
end

local function sendStart(player: Player, current: Run, spawn: CFrame, playBefore: boolean?)
	local data = DataService.get(player)
	local progress = data and data.Levels[levelId :: string]
	send(player, {
		Type = "Start",
		LevelId = levelId,
		StartTime = current.startTime,
		Spawn = spawn,
		-- schon früher gefundene Scherben/Botschaft (werden als "Geist" angezeigt)
		KnownShards = progress and progress.Shards or {},
		KnownMessage = progress and progress.Message or false,
		BestTime = progress and progress.BestTime,
		-- Stand des laufenden Laufs (wer später dazukommt, sieht ihn sofort)
		Coop = count() >= 2,
		Checkpoint = current.checkpointOrder,
		Shards = current.shards,
		Message = current.message,
		Shared = current.shared,
		-- Cutscene vor dem Level: spielt für alle, sobald einer sie noch nicht kennt
		PlayBefore = playBefore == true,
	})
end

local function setBubble(player: Player, value: boolean)
	local character = player.Character
	if character then
		character:SetAttribute(Coop.Attributes.Bubble, if value then true else nil)
	end
	local root = rootOf(player)
	if root then
		root.Anchored = value
		if not value then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

local function placeCharacter(player: Player, cframe: CFrame)
	local character = player.Character
	if character then
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
		character:PivotTo(cframe)
	end
end

local function spawnPlayer(player: Player, cframe: CFrame, extra: { [string]: any }?)
	if not player.Character or not player.Character:FindFirstChildOfClass("Humanoid") then
		player:LoadCharacter()
	end
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		player:LoadCharacter()
	end
	-- nach der Todes-Animation: Gelenke wieder fassen, bevor die Figur versetzt wird
	local current = player.Character
	if current and Ragdoll.isLimp(current) then
		Ragdoll.set(current, false)
	end
	local session = sessions[player]
	if session then
		session.bubble = nil
		session.bubbleSince = nil
		session.dying = nil
	end
	setBubble(player, false)
	placeCharacter(player, cframe)
	-- Sternwesen können eine Schonfrist nach dem Wiedereinstieg geben
	local guard = CreatureService.bonus(player, "RespawnGuard")
	if session and guard > 0 then
		session.shieldUntil = math.max(session.shieldUntil or 0, os.clock() + guard)
	end
	-- Der Client besitzt die Physik seiner Figur: er setzt Position, Blickrichtung
	-- und Geschwindigkeit selbst (sonst fällt er mit altem Schwung weiter)
	local payload: { [string]: any } = { Type = "Respawn", Spawn = cframe }
	if extra then
		for key, value in extra do
			payload[key] = value
		end
	end
	send(player, payload)
	LevelService.PlayerRespawned:Fire(player)
end

-- Spieler, die gerade wirklich spielen (nicht in der Blase, nicht im Sturz)
function LevelService.alivePlayers(): { Player }
	local list = {}
	for player, session in sessions do
		if
			not session.finished
			and not session.bubble
			and not session.dying
			and not session.out
			and rootOf(player)
		then
			table.insert(list, player)
		end
	end
	return list
end

-- Der Spieler spielt dieses Level: merken, wo er auf der Weltkarte wieder auftaucht
-- (auch bei Abbruch), und dass es für ihn frei ist. Wer mit Freunden in ein Level
-- kommt, das nur der Leiter frei hatte, kann es danach auch allein spielen.
local function remember(player: Player)
	local id = levelId
	if not id or not Levels.ById[id] then
		return
	end
	-- im Studio-Test (echter Spielstand) nichts freischalten: dort darf man alles laden
	local unlock = not RunService:IsStudio() or Places.StudioMockData
	DataService.update(player, function(data)
		data.LastLevel = id
		if unlock then
			DataService.levelProgress(data, id).Unlocked = true
		end
	end)
end

-- Wo ein Spieler in den Lauf einsteigt (Wettkampf: eigener Startplatz)
local function startPoint(player: Player, current: Run): CFrame
	local owner = versus()
	local own = owner and owner.spawn and owner.spawn(player)
	return own or spread(current.checkpoint, player)
end

-- Neuer Lauf für alle (Level-Start, Neustart, nächstes Level)
local function startRun()
	local current = newRun()
	run = current
	for player, old in sessions do
		-- (ein noch offener Lauf endet hier ohne Ziel: Neustart)
		trackEnd(player, old, "Fail")
		sessions[player] = newSession()
	end
	local def = levelId and Levels.ById[levelId]
	-- (über eine Kopie: spawnPlayer wartet auf LoadCharacter, währenddessen kann jemand
	-- dazukommen oder gehen – die Tabelle selbst darf sich beim Durchlaufen nicht ändern)
	local starting: { Player } = {}
	for player in sessions do
		table.insert(starting, player)
	end
	-- (die Szene sehen genau die, die jetzt starten – wer später dazukommt, nicht)
	local playBefore = SceneService.open(def and def.CutsceneBefore, starting)
	for _, player in starting do
		if not player.Parent or sessions[player] == nil or run ~= current then
			continue
		end
		remember(player)
		LevelService.RunStarted:Fire(player)
		local spawn = startPoint(player, current)
		spawnPlayer(player, spawn)
		sendStart(player, current, spawn, playBefore)
		trackStart(player)
	end
end

-- Spieler kommt zu einem laufenden Lauf dazu (später angekommen, Wiederbeitritt)
local function joinRun(player: Player, current: Run)
	sessions[player] = newSession()
	if count() >= 2 then
		current.coop = true
	end
	remember(player)
	local spawn = startPoint(player, current)
	spawnPlayer(player, spawn)
	sendStart(player, current, spawn)
	trackStart(player)
	-- die anderen erfahren, dass jetzt gemeinsam gespielt wird
	for other in sessions do
		if other ~= player then
			send(other, { Type = "Coop", Coop = count() >= 2 })
		end
	end
end

---------------------------------------------------------------------------
-- Scheitern: allein zurück zum Checkpoint, im Koop in die Sternblase
---------------------------------------------------------------------------

-- Alle sind gescheitert: gemeinsam zurück zum Checkpoint
local function wipe()
	local current = run
	if not current or current.finished then
		return
	end
	for player, session in sessions do
		if session.bubble or session.dying then
			spawnPlayer(player, spread(current.checkpoint, player), { Wipe = true })
		end
	end
end

local function enterBubble(player: Player, session: Session)
	local character = player.Character
	local root = rootOf(player)
	if not character or not root then
		return
	end
	-- wirklich gestorbene Figur (Lebenspunkte 0): an derselben Stelle neu laden, die Blase
	-- trägt dann die neue (sonst schwebten Trümmer, und die Befreiung lüde sie erst neu)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		local at = root.Position
		-- (während des Ladens zählt er weiter als stürzend: kein zweites Scheitern)
		session.dying = true
		player:LoadCharacter()
		session.dying = nil
		character = player.Character
		root = rootOf(player)
		if not character or not root or sessions[player] ~= session then
			return
		end
		character:PivotTo(CFrame.new(at))
	end
	if Ragdoll.isLimp(character) then
		Ragdoll.set(character, false)
	end
	session.bubble = true
	session.bubbleSince = os.clock()
	-- nie unter dem Level erscheinen: mindestens auf Höhe des Checkpoints schweben
	local current = run
	local floorY = if current then current.checkpoint.Position.Y else root.Position.Y
	local position = Vector3.new(root.Position.X, math.max(root.Position.Y, floorY), root.Position.Z)
	character:PivotTo(CFrame.new(position))
	setBubble(player, true)
	send(player, { Type = "Bubble" })
end

-- Tod: allein zurück zum letzten Checkpoint (Client blendet kurz ab); im Koop in
-- die Sternblase, solange noch jemand spielt
function LevelService.kill(player: Player, reason: string)
	local session = sessions[player]
	local current = run
	if not session or not current or current.finished or session.dying or session.bubble then
		return
	end
	if session.shieldUntil and os.clock() < session.shieldUntil then
		return
	end
	session.dying = true
	session.deaths += 1
	-- so lange zeigt der Client den Sturz (Kamera bleibt stehen, Figur fällt)
	local delay = if reason == "Void" then DEATH_DELAY_VOID else DEATH_DELAY
	-- die Figur fällt schlaff (für alle sichtbar; der Client macht es bei sich sofort)
	local character = player.Character
	if character then
		Ragdoll.set(character, true)
	end
	-- Wettkampf: keine Sternblase – der zuständige Service nennt den Wiedereinstieg
	local owner = versus()
	if owner then
		send(player, { Type = "Died", Reason = reason, Delay = delay, Bubble = false })
		LevelService.Died:Fire(player, reason)
		task.delay(delay, function()
			if sessions[player] ~= session or run ~= current or not session.dying then
				return
			end
			local cframe = owner.respawn and owner.respawn(player, reason)
			if cframe then
				spawnPlayer(player, cframe)
			else
				session.dying = nil
				session.out = true
				send(player, { Type = "Out" })
				LevelService.PlayerOut:Fire(player)
			end
		end)
		return
	end
	local others = #LevelService.alivePlayers() > 0
	send(player, { Type = "Died", Reason = reason, Delay = delay, Bubble = others })
	LevelService.Died:Fire(player, reason)
	task.delay(delay, function()
		if sessions[player] ~= session or run ~= current or not session.dying then
			return
		end
		-- (der Stürzende selbst zählt hier noch nicht als spielend)
		if #LevelService.alivePlayers() > 0 then
			session.dying = nil
			enterBubble(player, session)
		else
			-- niemand spielt mehr: diesen und alle in Blasen zurück zum Checkpoint
			wipe()
		end
	end)
end

local function revive(player: Player, session: Session, rescuer: Player)
	local rescuerRoot = rootOf(rescuer)
	if not rescuerRoot then
		return
	end
	session.shieldUntil = os.clock() + Coop.Bubble.Shield
	local helper = sessions[rescuer]
	if helper then
		helper.rescues += 1
	end
	DataService.update(rescuer, function(data)
		data.Coop.Rescues += 1
	end)
	local cframe = CFrame.new(rescuerRoot.Position + Vector3.new(0, 1.5, 0)) * rescuerRoot.CFrame.Rotation
	spawnPlayer(player, cframe, { Revived = true, By = rescuer.UserId })
	send(rescuer, { Type = "Rescued", UserId = player.UserId })
end

-- Blasen schweben zum nächsten Mitspieler; berührt er sie, ist der Freund befreit
local function updateBubbles(dt: number)
	local current = run
	if not current or current.finished then
		return
	end
	-- (die Liste erst bauen, wenn wirklich jemand in einer Blase steckt – sonst jedes Bild umsonst)
	local alive: { Player }? = nil
	local bubbles = 0
	for player, session in sessions do
		if not session.bubble then
			continue
		end
		bubbles += 1
		if not alive then
			alive = LevelService.alivePlayers()
		end
		local root = rootOf(player)
		local character = player.Character
		if not root or not character then
			continue
		end
		local nearest: Player? = nil
		local nearestDistance = math.huge
		for _, other in alive :: { Player } do
			local otherRoot = rootOf(other)
			if otherRoot then
				local distance = (otherRoot.Position - root.Position).Magnitude
				if distance < nearestDistance then
					nearest, nearestDistance = other, distance
				end
			end
		end
		if not nearest then
			continue
		end
		local targetRoot = rootOf(nearest) :: BasePart
		local armed = os.clock() - (session.bubbleSince or 0) > Coop.Bubble.Arm
		if armed and nearestDistance < Coop.Bubble.Touch then
			revive(player, session, nearest)
			continue
		end
		-- Heranschweben, bis sie nah beim Mitspieler ist – dann bleibt sie stehen. Sie weicht
		-- nie zurück: wer auf sie zuläuft oder hineinspringt, berührt sie auch.
		local flat =
			Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
		-- Fliegt der Mitspieler als Sternbild-Drache, holt die Blase ihn ein und berührt ihn
		-- von selbst (er kann im Flug nicht stehen bleiben, um sie abzuholen)
		local targetCharacter = nearest.Character
		local flying = targetCharacter ~= nil
			and targetCharacter:GetAttribute(DragonFlight.Attributes.Flying) ~= nil
		local follow = if flying then 0 else Coop.Bubble.Follow
		local speed = if flying
			then math.max(Coop.Bubble.Speed, targetRoot.AssemblyLinearVelocity.Magnitude * 1.3 + 12)
			else Coop.Bubble.Speed
		local goalY = targetRoot.Position.Y + (if flying then 0 else Coop.Bubble.Height)
		local move = Vector3.new(0, goalY - root.Position.Y, 0)
		if flat.Magnitude > follow then
			move += flat.Unit * (flat.Magnitude - follow)
		end
		if move.Magnitude > 0.05 then
			local step = math.min(move.Magnitude, speed * dt)
			character:PivotTo(CFrame.new(root.Position + move.Unit * step))
		end
	end
	-- alle in Blasen (z. B. der letzte Spielende ist gegangen): gemeinsam neu beginnen
	if bubbles > 0 and #(alive :: { Player }) == 0 then
		local anyDying = false
		for _, session in sessions do
			if session.dying then
				anyDying = true
			end
		end
		if not anyDying then
			wipe()
		end
	end
end

---------------------------------------------------------------------------
-- Sammeln, Checkpoints, Ziel
---------------------------------------------------------------------------

local function onCollect(player: Player, id: unknown)
	local session = sessions[player]
	local current = run
	if not session or not current or current.finished or type(id) ~= "string" or session.bubble then
		return
	end
	if session.collected[id] or current.shared[id] then
		return
	end
	local part = findPickup(id)
	if not part or not nearCharacter(player, part, CollectionService:HasTag(part, LevelTags.Stardust)) then
		return
	end

	local collected = Net.event(Net.Events.Collected)
	if CollectionService:HasTag(part, LevelTags.Stardust) then
		-- Sternenstaub sammelt jeder für sich
		session.collected[id] = true
		local value = part:GetAttribute("Value")
		session.stardust += if type(value) == "number" then value else 1
		collected:FireClient(player, id, "Stardust", session.stardust, player.UserId)
		return
	end

	-- alles andere zählt für die ganze Gruppe
	local kind: string
	if CollectionService:HasTag(part, LevelTags.Shard) then
		kind = "Shard"
		local shardId = part:GetAttribute("ShardId")
		current.shards[if type(shardId) == "string" then shardId else id] = true
		session.shardsFound += 1
	else
		kind = "Message"
		current.message = true
		session.messageFound = true
	end
	current.shared[id] = true
	for other, otherSession in sessions do
		collected:FireClient(other, id, kind, otherSession.stardust, player.UserId)
	end
end

local function onCheckpoint(player: Player, order: unknown)
	local session = sessions[player]
	local current = run
	-- (auch nicht im Sturz: wer getroffen nach vorn geschleudert wird, stiege sonst hinter
	-- dem Hindernis wieder ein)
	if not session or not current or current.finished or session.bubble or session.dying then
		return
	end
	if type(order) ~= "number" then
		return
	end
	-- Wettkampf: jeder hat seine eigenen Checkpoints
	local owner = versus()
	if owner then
		for _, part in CollectionService:GetTagged(LevelTags.Checkpoint) do
			if part:IsA("BasePart") and inLevel(part) and part:GetAttribute("Order") == order then
				if
					nearCharacter(player, part)
					and owner.checkpoint
					and owner.checkpoint(player, order, part)
				then
					send(player, { Type = "Checkpoint", Order = order, By = player.UserId })
				end
				return
			end
		end
		return
	end
	if order <= current.checkpointOrder then
		return
	end
	-- Läufe mit gewerteter Zeit (Himmelsrisse): Checkpoints zählen nur der Reihe nach
	if level and level:GetAttribute("StrictCheckpoints") == true and order ~= current.checkpointOrder + 1 then
		return
	end
	for _, part in CollectionService:GetTagged(LevelTags.Checkpoint) do
		if part:IsA("BasePart") and inLevel(part) and part:GetAttribute("Order") == order then
			if nearCharacter(player, part) then
				current.checkpointOrder = order
				current.checkpoint = standCFrame(part.CFrame)
				sendAll({ Type = "Checkpoint", Order = order, By = player.UserId })
				LevelService.CheckpointReached:Fire(player, order)
				if not special and levelId == FUNNEL_LEVEL then
					for member in sessions do
						Analytics.funnel(member, "Level11Checkpoint")
					end
				end
			end
			return
		end
	end
end

local function nextLevelId(id: string): string?
	local current = Levels.ById[id]
	-- Geheim- und Speziallevel stehen außerhalb der Reihe: von dort geht es zur Karte
	if not current or current.Kind == "Secret" or current.Kind == "Special" then
		return nil
	end
	for _, def in Levels.List do
		if
			def.World == current.World
			and def.Order == current.Order + 1
			and (def.Kind == "Level" or def.Kind == "Boss")
		then
			return def.Id
		end
	end
	return nil
end

-- Zusätzlicher Sternenstaub am Levelende: gemeinsam im Ziel und durch Sternwesen
local function stardustBonus(player: Player, session: Session, coop: boolean): number
	local share = (if coop then Coop.StardustBonus else 0) + CreatureService.bonus(player, "StardustBonus")
	-- Event (nur Story-Level): der Faktor auf den gesammelten Sternenstaub zählt als Bonus,
	-- so zeigt ihn auch das Ergebnis. Faktor 1 ändert nichts.
	if not special then
		share += math.max(0, EventService.modifier("LevelStardust")) - 1
	end
	return math.floor(session.stardust * share + 0.5)
end

-- Einmalige Belohnungen nach einem geschafften Level: eine Kapsel für alle Scherben,
-- nach dem Bosskampf ein festes Sternwesen und eine besondere Kapsel
local function grantRewards(player: Player, id: string)
	local def = Levels.ById[id]
	local data = DataService.get(player)
	local progress = data and data.Levels[id]
	if not def or not progress then
		return
	end
	local found = 0
	for _, has in progress.Shards do
		found += if has then 1 else 0
	end
	if def.Kind ~= "Boss" and def.Shards > 0 and found >= def.Shards then
		CreatureService.once(player, "Shards:" .. id, function()
			return CreatureService.grantCapsule(player, Capsules.Rewards.LevelComplete100, 1, "Shards:" .. id)
		end)
	end
	-- Laternental: wer alle 13 Irrlichter hat und Kürbert besiegt hat, bekommt Willo (egal, in
	-- welchem Level das letzte Irrlicht lag). Der Titel für Kürbert kommt vom Boss-Dienst.
	local hollow = Halloween.World
	if def.World == hollow.Number and data then
		local snapshot = DataService.snapshot(data)
		local boss = nil :: string?
		for _, other in Levels.List do
			if other.World == hollow.Number and other.Kind == "Boss" then
				boss = other.Id
			end
		end
		if
			boss
			and Progress.isCompleted(snapshot, boss)
			and Progress.shardCount(snapshot, hollow.Number) >= Progress.shardTotal(hollow.Number)
		then
			CreatureService.once(player, "Hollow:" .. hollow.Creature, function()
				return CreatureService.grant(player, hollow.Creature, "Reward", id) ~= nil
			end)
		end
	end
	-- Umbras feste Belohnungen (Ritter-Stern, Glühwiesen-Kapsel) gibt es nur in den Welten der
	-- Geschichte – Kürbert hat seine eigenen (Willo, Titel)
	if def.Kind == "Boss" and not Levels.isEventWorld(def.World) then
		CreatureService.once(player, "BossStar:" .. id, function()
			return CreatureService.grant(player, Capsules.Rewards.BossCreature, "Reward", id) ~= nil
		end)
		CreatureService.once(player, "BossCapsule:" .. id, function()
			return CreatureService.grantCapsule(player, Capsules.Rewards.BossVictory, 1, "Boss:" .. id)
		end)
	end
end

-- Auszeichnungen für das gemeinsame Ergebnis: wer hat was am meisten gemacht?
local function awards(): { [Player]: { string } }
	local result: { [Player]: { string } } = {}
	for player in sessions do
		result[player] = {}
	end
	local function best(id: string, value: (session: Session) -> number, least: boolean?)
		local winner: Player? = nil
		local top = if least then math.huge else 0
		local tie = false
		for player, session in sessions do
			local amount = value(session)
			if (least and amount < top) or (not least and amount > top) then
				winner, top, tie = player, amount, false
			elseif amount == top then
				tie = true
			end
		end
		if winner and not tie then
			table.insert(result[winner], id)
		end
	end
	best("Stardust", function(session)
		return session.stardust
	end)
	best("Rescuer", function(session)
		return session.rescues
	end)
	best("Shards", function(session)
		return session.shardsFound
	end)
	best("Bubbles", function(session)
		return session.deaths
	end)
	for player, session in sessions do
		if session.deaths == 0 then
			table.insert(result[player], "Flawless")
		end
	end
	return result
end

local function finish(secretExit: boolean)
	local current = run
	if not current or current.finished or not levelId then
		return
	end
	current.finished = true
	local time = now() - current.startTime
	local id = levelId
	local def = Levels.ById[id]
	local coop = count() >= 2
	-- Wettkampf: Platzierungen, Ränge und Belohnungen wertet der zuständige Service allein
	local rules = versus()
	if rules then
		for _, session in sessions do
			session.finished = true
		end
		rules.finish({
			Id = id,
			Time = time,
			Coop = coop,
			Checkpoint = current.checkpointOrder,
			Sessions = sessions,
		})
		LevelService.Finished:Fire(id, coop)
		return
	end
	local earned = if coop then awards() else {}
	-- Cutscene nach dem Ziel: für alle, sobald einer sie noch nicht kennt
	local finishing: { Player } = {}
	for player in sessions do
		table.insert(finishing, player)
	end
	local playAfter = SceneService.open(def and def.CutsceneAfter, finishing)

	-- Beiträge aller für den gemeinsamen Ergebnis-Screen
	local members = {}
	for player, session in sessions do
		session.finished = true
		local bonus = stardustBonus(player, session, coop)
		table.insert(members, {
			UserId = player.UserId,
			Name = player.DisplayName,
			Slot = PartyService.slotOf(player),
			Stardust = session.stardust,
			Bonus = bonus,
			Deaths = session.deaths,
			Rescues = session.rescues,
			Shards = session.shardsFound,
			Message = session.messageFound,
			Awards = earned[player] or {},
		})
	end
	table.sort(members, function(a, b)
		return a.Slot < b.Slot
	end)

	-- Sonderlauf: der zuständige Service wertet und speichert seinen Teil, hier nur das,
	-- was jedes Level bucht (gesammelter Sternenstaub, Statistik)
	local owner = special
	if owner then
		local extras = owner.finish({
			Id = id,
			Time = time,
			Coop = coop,
			Checkpoint = current.checkpointOrder,
			Sessions = sessions,
		})
		for player, session in sessions do
			if session.bubble or session.dying then
				spawnPlayer(player, spread(current.checkpoint, player))
			end
			local bonus = stardustBonus(player, session, coop)
			local result: { [string]: any } = {
				Type = "Result",
				LevelId = id,
				Time = time,
				BestTime = time,
				NewBest = false,
				Stardust = session.stardust,
				Bonus = bonus,
				Shards = {},
				ShardsTotal = 0,
				Message = false,
				Deaths = session.deaths,
				SecretExit = false,
				Unlocked = {},
				Coop = coop,
				Players = members,
				Leader = PartyService.isLeader(player),
				PlayAfter = false,
			}
			for key, value in extras[player] or {} do
				result[key] = value
			end
			local saved = DataService.update(player, function(data)
				data.Stardust += session.stardust + bonus
				data.Stats.Deaths += session.deaths
				if coop then
					data.Coop.Levels += 1
				end
			end)
			send(player, result)
			-- Meldungen: unterwegs gesammelter Sternenstaub (die Belohnung meldet der Sonderlauf)
			local after = DataService.get(player)
			if saved and after then
				local credited = session.stardust + bonus
				Analytics.economy(player, "Source", "Stardust", credited, after.Stardust, "Level")
				Reports.report(player, "StardustEarned", credited)
			end
			trackEnd(player, session, "Complete")
		end
		LevelService.Finished:Fire(id, coop)
		return
	end

	local shardCount = 0
	for _ in current.shards do
		shardCount += 1
	end

	for player, session in sessions do
		-- wer noch in der Blase hängt, steht fürs Ergebnis wieder auf den Beinen
		if session.bubble or session.dying then
			spawnPlayer(player, spread(current.checkpoint, player))
		end
		local bonus = stardustBonus(player, session, coop)
		local result = {
			Type = "Result",
			LevelId = id,
			Time = time,
			BestTime = time,
			NewBest = true,
			Stardust = session.stardust,
			Bonus = bonus,
			Shards = current.shards,
			ShardsTotal = def and def.Shards or 3,
			Message = current.message,
			MessageKey = def and def.MessageKey,
			Deaths = session.deaths,
			NextLevel = nextLevelId(id),
			SecretExit = secretExit,
			Unlocked = {} :: { string }, -- durch diesen Abschluss neu freigeschaltete Level
			Coop = coop,
			Players = members,
			Leader = PartyService.isLeader(player),
			PlayAfter = playAfter,
		}

		local first = false
		local saved = DataService.update(player, function(data)
			local before = Progress.unlockedSet(DataService.snapshot(data))
			local progress = DataService.levelProgress(data, id)
			if secretExit then
				data.Secrets[id] = true
			end
			first = not progress.Completed
			progress.Completed = true
			for shardId in current.shards do
				progress.Shards[shardId] = true
			end
			progress.Message = progress.Message or current.message
			if progress.BestTime == nil or time < progress.BestTime then
				progress.BestTime = time
			else
				result.NewBest = false
			end
			result.BestTime = progress.BestTime
			data.Stardust += session.stardust + bonus
			data.Stats.Deaths += session.deaths
			if coop then
				data.Coop.Levels += 1
			end
			for unlockedId in Progress.unlockedSet(DataService.snapshot(data)) do
				if not before[unlockedId] then
					table.insert(result.Unlocked, unlockedId)
				end
			end
		end)
		send(player, result)
		grantRewards(player, id)

		-- Meldungen (erst nach dem Speichern): Aufgaben/Erfolge/Pass, Wirtschaft, Funnel
		local after = DataService.get(player)
		if saved and after then
			local credited = session.stardust + bonus
			Analytics.economy(player, "Source", "Stardust", credited, after.Stardust, "Level")
			Reports.report(player, "LevelDone", 1, id)
			if first then
				Reports.report(player, "LevelFirst", 1, id)
			end
			Reports.report(player, "ShardFound", shardCount, id)
			if secretExit then
				Reports.report(player, "SecretFound", 1, id)
			end
			Reports.report(player, "StardustEarned", credited)
			if coop then
				Reports.report(player, "CoopLevel", 1, id)
			end
			local step = FUNNEL_DONE[id]
			if step then
				Analytics.funnel(player, step)
			end
		end
		trackEnd(player, session, "Complete")
	end
	LevelService.Finished:Fire(id, coop)
end

local function onGoal(player: Player)
	local session = sessions[player]
	local current = run
	if not session or not current or current.finished or session.bubble or not levelId then
		return
	end
	-- Ein Level kann mehrere Ziele haben (normales Tor + geheimer Ausgang):
	-- es zählt das, an dem der Spieler steht.
	local goalPart: BasePart? = nil
	for _, part in CollectionService:GetTagged(LevelTags.Goal) do
		if part:IsA("BasePart") and inLevel(part) and nearCharacter(player, part) then
			goalPart = part
			break
		end
	end
	if not goalPart then
		return
	end
	local owner = versus()
	if owner then
		if owner.goal and not session.out and not session.dying then
			owner.goal(player, goalPart)
		end
		return
	end
	finish(goalPart:GetAttribute("Secret") == true)
end

local function unloadLevel()
	if level then
		level:Destroy()
		level = nil
	end
end

---------------------------------------------------------------------------
-- Pause-Menü und Ergebnis-Screen
---------------------------------------------------------------------------

local function travelFailed(player: Player)
	send(player, {
		Type = "TravelFailed",
		Reason = if RunService:IsStudio() then "travel.studio" else "travel.error.failed",
	})
end

-- Die ganze Gruppe gemeinsam zurück auf die Weltkarte
local function groupToLobby(leader: Player)
	local party = PartyService.partyOf(leader)
	local current = run
	local players = if party then PartyService.playersOf(party) else { leader }
	for _, player in players do
		if player ~= leader then
			send(player, { Type = "GroupTravel", Destination = "Lobby" })
		end
	end
	if #players > 1 then
		-- Frist: die Mitspieler melden erst ihren Ladebildschirm als Teleport-Bild an
		-- (der Leiter hat das schon getan, bevor er die Rückreise angefragt hat)
		task.wait(Travel.PrepareTime)
		players = if party then PartyService.playersOf(party) else { leader }
	end
	local completed = current ~= nil and current.finished
	local ok, err
	if party and PartyService.isStored(party) then
		PartyService.beginTransit(party, "Lobby", nil, levelId)
		ok, err = Travel.partyToLobby(players, levelId, completed, party.Id, PartyService.lobbyOf(party))
		if not ok then
			PartyService.cancelTransit(party)
		end
	else
		ok, err = Travel.toLobby(leader, levelId, completed)
	end
	if not ok then
		warn(`[LevelService] Zurück zur Lobby nicht möglich: {err}`)
		for _, player in players do
			travelFailed(player)
		end
	end
end

local function onAction(player: Player, action: unknown)
	local session = sessions[player]
	local current = run
	local alone = count() <= 1
	local leader = PartyService.isLeader(player)
	local owner = special
	if owner and owner.action and type(action) == "string" and owner.action(player, action) then
		return
	end
	if action == "Restart" then
		-- im Koop entscheidet der Leiter über den Neustart für alle
		if session and (alone or leader) then
			startRun()
		end
	elseif action == "Begin" and session and current then
		-- Level ist beim Client vollständig geladen: erst jetzt läuft die Zeit
		if not current.begun then
			current.begun = true
			current.startTime = now()
			sendAll({ Type = "Resumed", StartTime = current.startTime })
		else
			send(player, { Type = "Resumed", StartTime = current.startTime })
		end
	elseif action == "Pause" and session and current and not current.finished then
		-- nur allein hält die Pause die Zeit an – und nicht in gewerteten Läufen (Himmelsrisse,
		-- Zeitjagd: Ranglisten). Dort ließe sich sonst pausiert weiterlaufen (die Sperre der
		-- Steuerung macht nur der Client), und die Zeit stünde still.
		local ranked = level ~= nil and level:GetAttribute("StrictCheckpoints") == true
		if alone and not ranked then
			session.pausedAt = session.pausedAt or now()
		end
	elseif action == "Resume" and session and current and session.pausedAt then
		-- Pausenzeit zählt nicht zur Levelzeit
		current.startTime += now() - session.pausedAt
		session.pausedAt = nil
		send(player, { Type = "Resumed", StartTime = current.startTime })
	elseif action == "Next" and levelId then
		local nextId = nextLevelId(levelId)
		local data = DataService.get(player)
		if not nextId or not data or not DataService.isUnlocked(data, nextId) then
			return
		end
		-- Laternental: das nächste Level nur, solange die Welt offen ist (Admins immer – zum Testen)
		if
			not RunService:IsStudio()
			and not HollowWorld.levelOpen(nextId)
			and not AdminService.isAdmin(player)
		then
			return
		end
		if not alone and not leader then
			return
		end
		if RunService:IsStudio() or not alone then
			-- Studio: kein Teleport möglich. Koop: die Gruppe bleibt auf ihrem Server
			-- zusammen. In beiden Fällen das nächste Level direkt hier laden.
			for other in sessions do
				if other ~= player then
					send(other, { Type = "GroupTravel", Destination = "Level", LevelId = nextId })
				end
			end
			local previous = levelId
			unloadLevel()
			-- (lässt es sich nicht laden: dasselbe noch einmal, statt ohne Level dazustehen)
			if loadLevel(nextId) or (previous ~= nil and loadLevel(previous)) then
				startRun()
			else
				for other in sessions do
					travelFailed(other)
				end
			end
		else
			local ok, err = Travel.toLevel(player, nextId)
			if not ok then
				-- sonst bliebe der Ladebildschirm des Clients stehen
				warn(`[LevelService] Nächstes Level nicht erreichbar: {err}`)
				travelFailed(player)
			end
		end
	elseif action == "Again" and levelId and special then
		-- Sonderlauf gleich nochmal (neuer Riss derselben Stufe): die Gruppe bleibt hier.
		-- (Der Client zeigt schon den Ladebildschirm: wer abgewiesen wird, bekommt das gesagt,
		-- sonst bliebe er dort stehen.)
		if not session or not current or not current.finished or not (alone or leader) then
			travelFailed(player)
			return
		end
		local nextId = special.again(levelId)
		if not nextId then
			travelFailed(player)
			return
		end
		for other in sessions do
			if other ~= player then
				send(other, { Type = "GroupTravel", Destination = "Level", LevelId = nextId })
			end
		end
		local previous = levelId :: string
		unloadLevel()
		-- (neuer Lauf ließ sich nicht bauen: derselbe noch einmal, statt ohne Level dazustehen)
		if loadLevel(nextId) or loadLevel(previous) then
			startRun()
		else
			for other in sessions do
				travelFailed(other)
			end
		end
	elseif action == "Lobby" then
		if alone or leader then
			groupToLobby(player)
		else
			-- Mitglied geht allein: es bleibt in der Party und kann zurückkehren
			local ok, err = Travel.toLobby(player, levelId, current ~= nil and current.finished)
			if not ok then
				warn(`[LevelService] Zurück zur Lobby nicht möglich: {err}`)
				travelFailed(player)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Kommen und Gehen
---------------------------------------------------------------------------

local function resolveLevelFor(player: Player): string?
	if RunService:IsStudio() then
		local arrival = Travel.arrivalData(player)
		if arrival and arrival.LevelId then
			return arrival.LevelId
		end
		for _, candidate in specials do
			local id = candidate.studio()
			if id then
				return id
			end
		end
		return Places.StudioTestLevel
	end
	local arrival = Travel.arrivalData(player)
	return arrival and arrival.LevelId
end

local function onPlayerAdded(player: Player)
	local id = resolveLevelFor(player)
	-- In Studio dürfen auch reine Test-Level (ohne Config-Eintrag) geladen werden
	if not id or (not Levels.ById[id] and not isSpecial(id) and not RunService:IsStudio()) then
		Travel.toLobby(player)
		return
	end
	local data = DataService.waitFor(player, 20)
	if not data then
		return
	end
	-- Gruppe des Spielers steht fest, bevor er spawnt (Platz bestimmt Farbe und Spawn)
	local party = PartyService.waitFor(player, 8)
	if not player.Parent then
		return
	end
	-- Freischaltung prüfen (im Studio-Testmodus dürfen alle Level getestet werden).
	-- In einer Party zählt, was der Leiter freigeschaltet hat: die Lobby hat das vor
	-- dem Start geprüft und das Level in der Party vermerkt.
	local withParty = party ~= nil and PartyService.isStored(party) and party.LevelId == id
	local open: boolean
	local owner = specialFor(id)
	if owner then
		open = owner.allowed(player, data, id, withParty)
	else
		open = withParty or DataService.isUnlocked(data, id)
	end
	-- Event-Welt (Laternental): nur, solange sie offen ist (Kürbisnacht läuft, Tor steht). Admins
	-- und Entwickler dürfen immer hinein: so lässt sich das Tal schon vor dem Event testen (in der
	-- Lobby reicht dafür die Kürbisnacht "Nur hier" – dieser Server wüsste davon nichts)
	if
		open
		and not RunService:IsStudio()
		and not HollowWorld.levelOpen(id)
		and not AdminService.isAdmin(player)
	then
		open = false
	end
	if not RunService:IsStudio() and not open then
		Travel.toLobby(player)
		return
	end
	if not level then
		if not loadLevel(id) then
			Travel.toLobby(player)
			return
		end
	end
	-- (die Prüfungen oben warten auf Speicher und Laden: ist er inzwischen gegangen, nicht
	-- mehr anmelden – sonst bliebe er in sessions und LoadCharacter schlüge fehl)
	if not player.Parent then
		return
	end
	local current = run
	if current and not current.finished then
		joinRun(player, current)
	else
		sessions[player] = newSession()
		startRun()
	end
end

local function onPlayerRemoving(player: Player)
	-- (wer mitten im Lauf geht – auch zurück zur Lobby –, hat ihn abgebrochen)
	trackEnd(player, sessions[player], "Fail")
	sessions[player] = nil
	local remaining = count()
	if remaining == 0 then
		return
	end
	sendAll({ Type = "Coop", Coop = remaining >= 2 })
end

-- Fall ins Leere
local function watchVoid()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		updateBubbles(dt)
		elapsed += dt
		if elapsed < 0.25 or not level then
			return
		end
		elapsed = 0
		local current = run
		if not current or current.finished then
			return
		end
		local void = level:GetAttribute("VoidHeight")
		local height = if type(void) == "number" then void else LevelTags.DefaultVoidHeight
		for player, session in sessions do
			local root = rootOf(player)
			if root and root.Position.Y < height and not session.bubble and not session.dying then
				LevelService.kill(player, "Void")
			end
		end
	end)
end

---------------------------------------------------------------------------
-- Schnittstelle für andere Services (Boss, Gegner, Sternbilder)
---------------------------------------------------------------------------

-- Wiedereinstiegspunkt der Gruppe setzen (z. B. zwischen den Phasen eines Bosskampfs)
function LevelService.setCheckpoint(_player: Player?, cframe: CFrame)
	local current = run
	if current then
		current.checkpoint = cframe
	end
end

-- Belohnung außerhalb von Sammelobjekten (z. B. Sternenregen nach dem Boss).
-- Sternenstaub für diesen Spieler, die Scherbe für alle.
function LevelService.award(player: Player, stardust: number, shardId: string?)
	local session = sessions[player]
	local current = run
	if not session or not current or current.finished then
		return
	end
	session.stardust += stardust
	if shardId then
		current.shards[shardId] = true
	end
	send(player, { Type = "Award", Stardust = session.stardust, Shard = shardId })
end

-- Level ohne Sternentor abschließen (Bosskampf gewonnen)
function LevelService.complete(_player: Player?)
	finish(false)
end

-- Alle, die im laufenden Lauf dabei sind (auch wer gerade in der Blase schwebt)
function LevelService.players(): { Player }
	local list = {}
	local current = run
	if current and not current.finished then
		for player in sessions do
			table.insert(list, player)
		end
	end
	return list
end

-- Schonfrist: so lange kann der Spieler nicht scheitern
function LevelService.protect(player: Player, seconds: number)
	local session = sessions[player]
	if session then
		session.shieldUntil = os.clock() + seconds
	end
end

-- Nummer des Checkpoints, an dem die Gruppe wieder einsteigt (0 = Start)
function LevelService.getCheckpointOrder(): number
	local current = run
	return if current then current.checkpointOrder else 0
end

function LevelService.isCoop(): boolean
	return count() >= 2
end

function LevelService.isBubbled(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and (session.bubble == true or session.dying == true)
end

function LevelService.getLevelId(): string?
	return levelId
end

function LevelService.getLevel(): Model?
	return level
end

function LevelService.getSession(player: Player): Session?
	return sessions[player]
end

-- Sonderläufe (Himmelsrisse, Zeitjagd, Arena) anmelden – vor start()
function LevelService.setSpecial(value: Special)
	table.insert(specials, value)
end

-- Spieler an einen Ort stellen (Wettkampf: Zuschauerplatz, Podest)
function LevelService.place(player: Player, cframe: CFrame, extra: { [string]: any }?)
	if sessions[player] then
		spawnPlayer(player, cframe, extra)
	end
end

-- Wettkampf: einen Spieler ausscheiden lassen oder wieder mitspielen lassen
function LevelService.setOut(player: Player, out: boolean)
	local session = sessions[player]
	if session then
		session.out = if out then true else nil
	end
end

function LevelService.isOut(player: Player): boolean
	local session = sessions[player]
	return session ~= nil and session.out == true
end

function LevelService.start()
	Net.on(Net.Events.Collect, onCollect)
	Net.on(Net.Events.Checkpoint, onCheckpoint)
	Net.on(Net.Events.ReachGoal, onGoal)
	Net.on(Net.Events.LevelAction, onAction)
	Net.on(Net.Events.Died, function(player, reason)
		LevelService.kill(player, if type(reason) == "string" then reason else "Hazard")
	end)

	-- Die Figur stirbt wirklich (Lebenspunkte 0 – z. B. "Figur zurücksetzen" aus dem Roblox-Menü
	-- oder ein Fremdskript): Figuren laden hier nicht von selbst neu (CharacterAutoLoads aus),
	-- ohne das läge man als Trümmerhaufen im Level fest. Wie jedes Scheitern behandeln
	-- (die Schonfrist zählt dabei nicht – die Figur ist ja schon hin).
	local function watchCharacter(player: Player, character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid or not humanoid:IsA("Humanoid") then
			return
		end
		humanoid.Died:Connect(function()
			local session = sessions[player]
			if not session or player.Character ~= character then
				return
			end
			if session.dying or session.bubble then
				return -- (der laufende Wiedereinstieg lädt die Figur ohnehin neu)
			end
			session.shieldUntil = nil
			LevelService.kill(player, "Reset")
		end)
	end
	local function watchPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			task.spawn(watchCharacter, player, player.Character)
		end
	end

	Players.PlayerAdded:Connect(function(player)
		watchPlayer(player)
		onPlayerAdded(player)
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	watchVoid()
end

return LevelService
