--!strict
-- Zentrale Remote-Definitionen. Der Server legt sie an, der Client wartet darauf.
-- Neue Remotes für spätere Phasen werden nur hier ergänzt.
-- Der Server hört über Net.on zu: jedes Remote hat ein Limit pro Spieler (Limits),
-- wer darüber sendet, wird für den Moment ignoriert.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local Events = table.freeze({
	-- Lobby
	RequestSpawn = "RequestSpawn", -- C->S: "Spielen" im Title Screen gedrückt
	RequestPlayLevel = "RequestPlayLevel", -- C->S: Level starten (levelId)
	TravelFailed = "TravelFailed", -- S->C: Teleport ging schief (Grund) – in jedem Place
	Language = "Language", -- C->S: Spracheinstellung (reist in den Teleport-Daten mit, Shared-Server Travel)
	Settings = "Settings", -- C->S: alle Einstellungen zum Speichern im Spielstand (Shared-Server SettingsSync)
	CutsceneSeen = "CutsceneSeen", -- C->S: Cutscene wurde angesehen (id)
	CutsceneFocus = "CutsceneFocus", -- C->S: große Lobby-Szene läuft (true) / ist vorbei (false): Streaming-Fokus auf die Sternwarte
	MapAction = "MapAction", -- C->S: Weltkarte (Enter | Leave | AtNode id | Revealed id)
	DevAction = "DevAction", -- C->S: Entwickler-Werkzeug (ResetData, Gift, Message ...), Server prüft die Berechtigung
	DevResult = "DevResult", -- S->C: Ergebnis eines Entwickler-Werkzeugs (Aktion, ok) | Received (Menge)
	DevMessage = "DevMessage", -- S->C: Nachricht eines Entwicklers an alle (UserId, Name, Display, Text)
	ServerUpdate = "ServerUpdate", -- S->C: Lobby startet nach einem Update neu (Restart | Go | Return | Failed)

	-- Party (Phase 4)
	PartyAction = "PartyAction", -- C->S: Invite | Accept | Decline | Kick | Leave | Promote | Ready | Cancel | Rejoin
	PartyState = "PartyState", -- S->C: eigener Party-Zustand (oder nil), Einladungen, Wiederbeitritt

	-- Gameplay
	LevelState = "LevelState", -- S->C: Level-Zustand (Start, Checkpoint, Ziel, Ergebnis)
	Collect = "Collect", -- C->S: Sammelobjekt berührt (id)
	Collected = "Collected", -- S->C: Sammelobjekt bestätigt (id, art)
	Checkpoint = "Checkpoint", -- C->S: Checkpoint berührt (id)
	ReachGoal = "ReachGoal", -- C->S: Ziel berührt
	Died = "Died", -- C->S: Abgrund/Gegner (Grund)
	LevelAction = "LevelAction", -- C->S: Pause-Menü (Restart | Lobby)
	Stomp = "Stomp", -- C->S: Gegner von oben getroffen (enemyId)
	Constellation = "Constellation", -- C->S: gezeichnete Form (Punkt-Ids)
	ConstellationCast = "ConstellationCast", -- S->C: Form wurde erzeugt (für Effekte)
	Boss = "Boss", -- S->C: Bosskampf (Angriffe mit Startzeit, Phasenwechsel, Treffer)
	BossAction = "BossAction", -- C->S: Bosskampf (IntroDone)

	-- Koop (Phase 4)
	-- Sternwesen (Phase 5)
	CreatureAction = "CreatureAction", -- C->S: Equip | Unequip | Lock | Open (Kapsel) | Forge | Claim | Sync
	CreatureState = "CreatureState", -- S->C: Sammlung (State), Opened, Forged, Gained, Claimed, Error
	TradeAction = "TradeAction", -- C->S: Allow | Request | Accept | Decline | Offer | Ready | Confirm | Cancel
	TradeState = "TradeState", -- S->C: Request, RequestGone, Session, Closed, Error
	Announce = "Announce", -- S->C: Banner für alle (z. B. jemand hat eine Supernova gefunden)
	CageAction = "CageAction", -- C->S: gefangenen Stern befreien (Level)
	DragonAction = "DragonAction", -- C->S: Flug als Sternbild-Drache (Fire Ursprung Richtung | Shield)
	-- Himmelsrisse und Himmelsinsel (Phase 6)
	RiftAction = "RiftAction", -- C->S (Lobby): Open | Start Stufe | StartDaily | Board Solo/Party
	RiftState = "RiftState", -- S->C (Lobby): State, Board, RankReward, Error
	GuardianState = "GuardianState", -- S->C (Level): Kampf gegen einen Riss-Wächter (Angriffe, Treffer)
	GuardianAction = "GuardianAction", -- C->S (Level): IntroDone
	IslandAction = "IslandAction", -- C->S (Lobby): Visit | Leave | Collect | Pedestal | Place | Move | Remove | Upgrade | Like | Board
	IslandState = "IslandState", -- S->C (Lobby): State, Island, Collected, Board, Error
	-- Arena und Rangsystem (Phase 7)
	ArenaAction = "ArenaAction", -- C->S (Arena-Place): Active (Eingabe-Lebenszeichen) | Sync | Start | Again | Lobby | Menu
	ArenaState = "ArenaState", -- S->C (Arena-Place): Match, Intro, Countdown, Go, Mode, Event, ModeMsg, Banner, Overtime, Push, Podium, Result, Afk
	ArenaIntent = "ArenaIntent", -- C->S (Arena-Place): Absicht für den Modus (Art, Daten) – rules.intent prüft sie
	ArenaFast = "ArenaFast", -- S->C (Arena-Place, unzuverlässig): schnelle Stände des Modus (Ball, Kometen ...)
	QueueAction = "QueueAction", -- C->S (Lobby): Open | Join | Leave | Confirm | Private | Code | Select | Board | Trial
	QueueState = "QueueState", -- S->C (Lobby): State, Queue, Found, Cancelled, Board, Private, Season, Error
	TrialAction = "TrialAction", -- C->S (Level): Ghost (Aufzeichnung der eigenen Zeitjagd, in Stücken)
	TrialState = "TrialState", -- S->C (Level): Trial (Start der Zeitjagd, Geist des Gegners), Saved
	-- Live-Events, Admin, Tägliches, Sternenpass, Shop (Phase 8)
	EventState = "EventState", -- S->C: laufende und kommende Events (State), einzelne Ereignisse (Star, Moment ...)
	EventAction = "EventAction", -- C->S: Sync | Claim (Sternschnuppe erreicht) | Seen (Server-Moment)
	RaidState = "RaidState", -- S->C (Lobby): Nox-Raid (Start, Phase, Angriffe mit Startzeit, Treffer, Ende, Belohnung)
	RaidAction = "RaidAction", -- C->S (Lobby): Light (Licht abgegeben) | Hit (getroffen worden) | Sync
	AdminAction = "AdminAction", -- C->S: Admin-Panel (Server prüft Config.Admins), Aktion + Daten
	AdminState = "AdminState", -- S->C: Ergebnis, Spielerdaten, Fehler-Log, Bug-Meldungen
	LiveAction = "LiveAction", -- C->S: Sync | Daily | Quest id | Achievement id | Code text | Notify | Invite
	LiveState = "LiveState", -- S->C: State (Kalender, Aufgaben, Erfolge), Claimed, Code, Error
	PassAction = "PassAction", -- C->S: Sync | Claim Stufe Spur | ClaimAll
	PassState = "PassState", -- S->C: State, Claimed, LevelUp, Error
	ShopAction = "ShopAction", -- C->S: Sync | Buy Angebot (Sternenstaub / Event-Währung) | Prompt Produkt
	ShopState = "ShopState", -- S->C: State (Angebote, Pässe, Richtlinien), Bought, Purchased, Error
	NameStyle = "NameStyle", -- C->S: VIP-Namensstil speichern ({ 0xRRGGBB, ... }, leer = ablegen)
	Report = "Report", -- C->S: Bug-Meldung (Text) | ClientError (gesammelte Client-Fehler)
	-- Laternental (Phase 9)
	HollowAction = "HollowAction", -- C->S (Level): Bell Glocke | Smash Rutsche Nr. | Lantern Pfosten | Broom Startplatz | BroomEnd
	HollowState = "HollowState", -- S->C (Level): Smash (Rutsche, Nr.) – zerschmetterter Rollkürbis für alle
	CutsceneVote = "CutsceneVote", -- C->S: Cutscene überspringen (Stimme) | Done
	CutsceneSync = "CutsceneSync", -- S->C: Cutscene für alle starten / Abstimmung / überspringen
})

-- Limit pro Spieler und Remote: Rate = Anfragen pro Sekunde auf Dauer, Burst = so
-- viele dürfen auf einmal kommen. Was nicht hier steht, bekommt DEFAULT_LIMIT.
local DEFAULT_LIMIT = { Rate = 6, Burst = 12 }
local Limits: { [string]: { Rate: number, Burst: number } } = {
	Collect = { Rate = 30, Burst = 60 }, -- Sternenstaub-Reihen
	Stomp = { Rate = 10, Burst = 20 },
	Constellation = { Rate = 4, Burst = 8 },
	Died = { Rate = 2, Burst = 4 },
	MapAction = { Rate = 6, Burst = 12 },
	RequestPlayLevel = { Rate = 1, Burst = 3 },
	RequestSpawn = { Rate = 1, Burst = 3 },
	Language = { Rate = 1, Burst = 4 },
	Settings = { Rate = 0.5, Burst = 3 },
	CutsceneFocus = { Rate = 1, Burst = 4 },
	PartyAction = { Rate = 3, Burst = 8 },
	CutsceneVote = { Rate = 2, Burst = 6 },
	DragonAction = { Rate = 4, Burst = 8 },
	CreatureAction = { Rate = 4, Burst = 10 },
	TradeAction = { Rate = 5, Burst = 12 },
	CageAction = { Rate = 1, Burst = 3 },
	DevAction = { Rate = 1, Burst = 3 },
	RiftAction = { Rate = 2, Burst = 5 },
	GuardianAction = { Rate = 1, Burst = 3 },
	IslandAction = { Rate = 6, Burst = 14 }, -- Bauen: mehrere Objekte kurz hintereinander
	ArenaAction = { Rate = 1, Burst = 4 },
	ArenaIntent = { Rate = 20, Burst = 40 }, -- Modus-Absichten (Lenken, Schub, Stampfer ...)
	QueueAction = { Rate = 2, Burst = 6 },
	TrialAction = { Rate = 4, Burst = 24 }, -- Geister-Aufzeichnung kommt am Ende in Stücken
	EventAction = { Rate = 3, Burst = 8 },
	RaidAction = { Rate = 8, Burst = 20 }, -- Lichtfunken in schneller Folge
	AdminAction = { Rate = 2, Burst = 6 },
	LiveAction = { Rate = 3, Burst = 8 },
	PassAction = { Rate = 3, Burst = 8 },
	ShopAction = { Rate = 2, Burst = 6 },
	NameStyle = { Rate = 0.5, Burst = 3 }, -- nur beim Übernehmen, nicht beim Schieben
	Report = { Rate = 0.2, Burst = 3 },
	HollowAction = { Rate = 6, Burst = 14 }, -- Glocken und Rollkürbisse in schneller Folge
}

-- Remotes (und Aktionen darin), mit denen der Client eine Reise beginnt: er zeigt dabei schon
-- den Ladebildschirm. Wird so eine Anfrage wegen des Limits verworfen, bekommt er eine Absage
-- (TravelFailed) – sonst hinge der Ladebildschirm bis zur Sicherung.
local TRAVEL_ACTIONS: { [string]: { [string]: boolean } | boolean } = {
	RequestPlayLevel = true,
	LevelAction = { Lobby = true, Again = true, Next = true },
	ArenaAction = { Again = true, Lobby = true, Menu = true },
	RiftAction = { Start = true, StartDaily = true },
}

-- Unzuverlässige Remotes (UnreliableRemoteEvent): schnelle Stände, bei denen ein verlorenes
-- Paket nicht stört, weil gleich das nächste kommt. Zugriff über Net.unreliable.
local UNRELIABLE: { [string]: boolean } = {
	ArenaFast = true,
}

local Net = {}

Net.Events = Events

-- Nur auf dem Server: legt alle Remotes einmalig an.
function Net.setupServer()
	assert(RunService:IsServer(), "Net.setupServer darf nur auf dem Server laufen")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) or Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, name in Events do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new(if UNRELIABLE[name] then "UnreliableRemoteEvent" else "RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
	game:GetService("Players").PlayerRemoving:Connect(Net.forget)
end

-- Nur auf dem Server: hört auf ein Remote, mit Limit pro Spieler (Token-Bucket).
type Bucket = { tokens: number, at: number }
local buckets: { [string]: { [Player]: Bucket } } = {}

function Net.on(name: string, handler: (player: Player, ...any) -> ())
	assert(RunService:IsServer(), "Net.on darf nur auf dem Server laufen")
	assert(Events[name] ~= nil, `Unbekanntes Remote: {name}`)
	local limit = Limits[name] or DEFAULT_LIMIT
	local perPlayer: { [Player]: Bucket } = {}
	buckets[name] = perPlayer
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	local remote = folder:WaitForChild(name) :: RemoteEvent
	remote.OnServerEvent:Connect(function(player: Player, ...)
		local now = os.clock()
		local bucket = perPlayer[player]
		if not bucket then
			bucket = { tokens = limit.Burst, at = now }
			perPlayer[player] = bucket
		end
		bucket.tokens = math.min(limit.Burst, bucket.tokens + (now - bucket.at) * limit.Rate)
		bucket.at = now
		if bucket.tokens < 1 then
			local travel = TRAVEL_ACTIONS[name]
			local first = ...
			if travel == true or (type(travel) == "table" and type(first) == "string" and travel[first]) then
				local failed = folder:FindFirstChild(Events.TravelFailed)
				if failed and failed:IsA("RemoteEvent") then
					failed:FireClient(player, "travel.error.tooFast")
				end
			end
			return
		end
		bucket.tokens -= 1
		handler(player, ...)
	end)
end

-- Nur auf dem Server: Zähler eines Spielers vergessen (beim Verlassen)
function Net.forget(player: Player)
	for _, perPlayer in buckets do
		perPlayer[player] = nil
	end
end

function Net.event(name: string): RemoteEvent
	assert(Events[name] ~= nil, `Unbekanntes Remote: {name}`)
	assert(not UNRELIABLE[name], `{name} ist unzuverlässig: Net.unreliable benutzen`)
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.unreliable(name: string): UnreliableRemoteEvent
	assert(UNRELIABLE[name], `{name} ist kein unzuverlässiges Remote`)
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return folder:WaitForChild(name) :: UnreliableRemoteEvent
end

return table.freeze(Net)
