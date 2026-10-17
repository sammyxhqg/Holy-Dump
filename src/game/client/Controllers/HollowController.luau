--!strict
-- Laternental (Welt 10) auf dem Client: verbindet die Mechaniken in src/game/client/Hollow/*
-- mit dem Level.
--   Lantern    Laternenlicht (Pfosten, getragene Laterne, Laternen der Mitspieler)
--   Glass      Geisterglas (fest im Licht der eigenen Laterne)
--   Bells      Spukglocke und Glockenblöcke (Phase vom Server)
--   Candles    Schmelzkerzen
--   Rollers    Rollkürbisse
--   Ghosts     Schüchterlinge
--   Bats       Fledermausschwärme
--   Broom      Besenflug
--   Cauldrons  Hexenkessel (Aufwind macht der ObstacleController)
-- Bausteine werden über ihre Tags gefunden – beim Laden (LevelReady) und danach über die
-- Added/Removed-Signale (falls Teile später kommen oder wieder gehen). Jeden Frame bekommt
-- jedes Modul dasselbe Lagebild (Common.Frame). Nach Sturz und Wiedereinstieg ist die
-- Laterne aus, der Besen weg, alle Kerzen ganz und die Schüchterlinge zu Hause.
-- Der Store füttert den Laternen-Ring im HUD (UI/Screens/LanternRing).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local LevelTags = require(Shared.Config.LevelTags)
local MovementController = require(Shared.Client.Controllers.MovementController)
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local LevelController = require(script.Parent.LevelController)
local LevelReady = require(script.Parent.Parent.LevelReady)

local Hollow = script.Parent.Parent.Hollow
local Common = require(Hollow.Common)
local Lantern = require(Hollow.Lantern)
local Glass = require(Hollow.Glass)
local Bells = require(Hollow.Bells)
local Candles = require(Hollow.Candles)
local Rollers = require(Hollow.Rollers)
local Ghosts = require(Hollow.Ghosts)
local Bats = require(Hollow.Bats)
local Broom = require(Hollow.Broom)
local Cauldrons = require(Hollow.Cauldrons)

export type HollowState = {
	lanternUntil: number, -- os.clock(), bis wann die eigene Laterne leuchtet (0 = aus)
	lanternDuration: number,
	riding: boolean, -- auf dem Besen
}

type Module = {
	add: (Instance) -> (),
	remove: (Instance) -> (),
	clear: () -> (),
}

local HollowController = {}

HollowController.Store = Store.new({
	lanternUntil = 0,
	lanternDuration = 12,
	riding = false,
} :: HollowState)

-- Welcher Tag gehört zu welchem Modul
local MODULES: { { tag: string, module: Module } } = {
	{ tag = LevelTags.LanternPost, module = Lantern :: any },
	{ tag = LevelTags.GhostGlass, module = Glass :: any },
	{ tag = LevelTags.SpookBell, module = Bells :: any },
	{ tag = LevelTags.BellBlock, module = Bells :: any },
	{ tag = LevelTags.MeltCandle, module = Candles :: any },
	{ tag = LevelTags.PumpkinRoller, module = Rollers :: any },
	{ tag = LevelTags.ShyGhost, module = Ghosts :: any },
	{ tag = LevelTags.BatSwarm, module = Bats :: any },
	{ tag = LevelTags.BroomStart, module = Broom :: any },
	{ tag = LevelTags.BroomRail, module = Broom :: any },
	{ tag = LevelTags.Cauldron, module = Cauldrons :: any },
}

-- Pip erklärt jede Mechanik einmal, wenn die Figur ihr zum ersten Mal nahe kommt
local HINTS: { [string]: string } = {
	[LevelTags.LanternPost] = "pip.hw.lantern",
	[LevelTags.GhostGlass] = "pip.hw.glass",
	[LevelTags.SpookBell] = "pip.hw.bell",
	[LevelTags.MeltCandle] = "pip.hw.candle",
	[LevelTags.PumpkinRoller] = "pip.hw.roller",
	[LevelTags.ShyGhost] = "pip.hw.shy",
	[LevelTags.BroomStart] = "pip.hw.broom",
	[LevelTags.BatSwarm] = "pip.hw.bats",
	[LevelTags.Cauldron] = "pip.hw.cauldron",
}
local HINT_RANGE = 30
local HINT_GAP = 7 -- Sekunden zwischen zwei Hinweisen
local HINT_INTERVAL = 0.5

local player = Players.LocalPlayer
local hinted: { [string]: boolean } = {} -- (für diese Sitzung)
local hintPlaces: { [string]: { Instance } } = {}
local hintElapsed = 0
local lastHint = 0
local frame = Common.newFrame()
local ready: Model? = nil -- Level, für das alles angemeldet ist
local active = false -- gibt es in diesem Level überhaupt etwas vom Laternental?
local dying = false

local function refreshPlayers()
	table.clear(frame.players)
	for _, other in Players:GetPlayers() do
		table.insert(frame.players, other)
	end
end

local function rememberHint(tag: string, instance: Instance)
	if HINTS[tag] and not hinted[tag] then
		local list = hintPlaces[tag]
		if not list then
			list = {}
			hintPlaces[tag] = list
		end
		table.insert(list, instance)
	end
end

local function placeOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

-- einige Male pro Sekunde: ist die Figur einer Mechanik zum ersten Mal nahe?
local function checkHints(dt: number)
	hintElapsed += dt
	if hintElapsed < HINT_INTERVAL or not frame.alive then
		return
	end
	hintElapsed = 0
	if frame.clock - lastHint < HINT_GAP then
		return
	end
	for tag, list in hintPlaces do
		for _, instance in list do
			local position = instance.Parent and placeOf(instance)
			if position and (position - frame.position).Magnitude < HINT_RANGE then
				hinted[tag] = true
				hintPlaces[tag] = nil
				lastHint = frame.clock
				CompanionController.say(HINTS[tag], 4.5)
				return
			end
		end
	end
end

local function register(level: Model)
	ready = level
	active = false
	for _, entry in MODULES do
		entry.module.clear()
	end
	table.clear(hintPlaces)
	for _, entry in MODULES do
		for _, instance in CollectionService:GetTagged(entry.tag) do
			if instance:IsDescendantOf(level) then
				entry.module.add(instance)
				rememberHint(entry.tag, instance)
				active = true
			end
		end
	end
end

-- Später angekommene Bausteine (z. B. mit Streaming): kurz warten, bis Kinder und
-- Attribute da sind, dann anmelden
local function watch(tag: string, module: Module)
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
		task.delay(0.15, function()
			local level = ready
			if level and level.Parent and instance.Parent and instance:IsDescendantOf(level) then
				module.add(instance)
				rememberHint(tag, instance)
				active = true
			end
		end)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
		module.remove(instance)
	end)
end

-- Wiedereinstieg / Levelstart: alles Persönliche zurück auf Anfang
local function resetPersonal()
	Broom.abort(false)
	Lantern.reset(true)
	Glass.reset()
	Candles.reset()
	Ghosts.reset()
end

local function fill(dt: number)
	frame.dt = dt
	frame.now = workspace:GetServerTimeNow()
	frame.clock = os.clock()
	frame.camera = workspace.CurrentCamera.CFrame
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	frame.root = root
	if root and humanoid then
		frame.position = root.Position
		frame.feet = root.Position.Y - humanoid.HipHeight - root.Size.Y * 0.5
		frame.velocity = root.AssemblyLinearVelocity
	end
	local state = LevelController.Store:get()
	frame.alive = root ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and not dying
		and not state.result
		and not state.fading
		and not state.bubble
	frame.pounding = MovementController.isPounding()
	frame.riding = Broom.isRiding()
	-- Wurzeln aller Figuren (Schmelzkerzen sinken für alle)
	local roots = frame.roots
	table.clear(roots)
	for _, other in frame.players do
		local otherCharacter = other.Character
		local otherRoot = otherCharacter and otherCharacter:FindFirstChild("HumanoidRootPart")
		if otherRoot and otherRoot:IsA("BasePart") then
			table.insert(roots, otherRoot)
		end
	end
end

local function update(dt: number)
	local level = ready
	if not active or not level or not level.Parent then
		return
	end
	fill(dt)
	-- Reihenfolge: erst die Laterne (setzt frame.lit / frame.light), dann was davon abhängt
	Lantern.update(frame)
	Glass.update(frame)
	Bells.update(frame)
	Candles.update(frame)
	Rollers.update(frame)
	Ghosts.update(frame)
	Bats.update(frame)
	Broom.update(frame)
	Cauldrons.update(frame)
	checkHints(dt)
	local riding = Broom.isRiding()
	if HollowController.Store:get().riding ~= riding then
		HollowController.Store:set({ riding = riding })
	end
end

-- Leuchtet die eigene Laterne gerade? (auch für den Boss Kürbert)
function HollowController.isLit(): boolean
	return Lantern.isLit()
end

-- Wo ihr Licht gerade ist
function HollowController.lightPosition(): Vector3
	return frame.light
end

function HollowController.start()
	Lantern.changed = function(litUntil, duration)
		HollowController.Store:set({ lanternUntil = litUntil, lanternDuration = duration })
	end
	refreshPlayers()
	Players.PlayerAdded:Connect(refreshPlayers)
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshPlayers)
	end)

	LevelReady.onReady(register)
	for _, entry in MODULES do
		watch(entry.tag, entry.module)
	end
	-- das Level wird gewechselt: alles vergessen
	workspace.ChildRemoved:Connect(function(child)
		if child == ready then
			ready = nil
			active = false
			for _, entry in MODULES do
				entry.module.clear()
			end
		end
	end)

	LevelController.Event:Connect(function(kind)
		if kind == "Start" or kind == "Respawn" then
			dying = false
			resetPersonal()
			if kind == "Start" then
				Rollers.reset()
			end
		elseif kind == "Died" or kind == "Bubble" then
			dying = true
			Broom.abort(false)
			Lantern.reset(false)
		elseif kind == "Result" then
			-- absteigen, aber stehen bleiben (das Ergebnis läuft)
			Broom.abort(true)
			MovementController.setEnabled(false)
		end
	end)

	Net.event(Net.Events.HollowState).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		if
			payload.Type == "Smash"
			and typeof(payload.Roller) == "Instance"
			and type(payload.Index) == "number"
		then
			Rollers.onSmash(payload.Roller, payload.Index)
		end
	end)

	-- vor der Physik: Kollision, Mitfahren und der Besen gelten noch in diesem Frame
	RunService.PreSimulation:Connect(update)
end

return HollowController
