--!strict
-- Kometenjagd (Client-Modus, Vertrag: ../Types.luau). Teile:
--   Session  was alle wissen (Stand vom Server, Vorhersage, Anzeige-Store)
--   Flight   der eigene Komet: Steuerung, Vorhersage, Kamera, Speedlines
--   Riders   Kometen und Schweife unter allen Reitern, Bots weich aus dem schnellen Stand
--   World    bewegte Welt: Planeten, Asteroiden, Wirbel, Schwärme, Ereignisse, große Zahlen
--   Widget   Rangliste (rutscht beim Überholen weich), eigener Schweif, Schub, Ereignis
--   Replay   Highlight-Wiederholung: Aufnahme aller Kometen und der Welt, Abspielen, Effekte
-- Hier: Nachrichten des Servers verteilen und die Teile jedes Bild antreiben.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Theme = require(Shared.Theme)

local Types = require(script.Parent.Types)
local Flight = require(script.Flight)
local Replay = require(script.Replay)
local Riders = require(script.Riders)
local Session = require(script.Session)
local Widget = require(script.Widget)
local World = require(script.World)

local Mode = {} :: Types.Module

local ctx: Types.Ctx? = nil
local session: Session.Session? = nil
local pendingPhase: string? = nil
local lastLive: { [string]: any }? = nil

local function applyLive(current: Session.Session, live: { [string]: any })
	local riders = live.R
	if type(riders) == "table" then
		table.clear(current.banked)
		table.clear(current.carry)
		for _, row in riders do
			if type(row) == "table" and type(row[1]) == "number" then
				current.banked[row[1]] = row[2] or 0
				current.carry[row[1]] = row[3] or 0
			end
		end
	end
	if type(live.S) == "string" then
		current.alive = live.S
	end
	if type(live.X) == "table" then
		local seen = {}
		for _, row in live.X do
			if type(row) == "table" and type(row[1]) == "number" then
				local id = row[1]
				seen[id] = true
				if not current.loose[id] then
					current.loose[id] = {
						Id = id,
						Position = Vector3.new(row[2], row[3], row[4]),
						Value = row[5],
						From = row[6],
						Until = row[7],
					}
				end
			end
		end
		for id in current.loose do
			if not seen[id] then
				current.loose[id] = nil
			end
		end
		World.syncLoose(current.ctx.now())
	end
	current.multiplier = if type(live.M) == "number" then live.M else 1
	current.finale = live.F == true
	current.eventName = if type(live.E) == "string" then live.E else ""
	current.eventUntil = if type(live.EU) == "number" then live.EU else 0
	current.doubleUntil = if type(live.DU) == "number" then live.DU else 0
	Session.snapshot(current)
end

local function setPhase(phase: string)
	local current = session
	if not current then
		pendingPhase = phase
		return
	end
	current.phase = phase
	if phase == "Countdown" or phase == "Playing" then
		Riders.setVisible(true)
	elseif phase == "Podium" or phase == "Results" then
		Riders.setVisible(false)
	end
	Flight.phase(phase)
end

-- Sitzung anlegen, sobald die Map da ist
local function tryBegin(): boolean
	local context = ctx
	if session or not context then
		return session ~= nil
	end
	local level = context.level()
	if not level then
		return false
	end
	local current = Session.new(context, level)
	session = current
	Session.Active.current = current
	World.start(current)
	Riders.start(current)
	Flight.start(current)
	Replay.start(current)
	if lastLive then
		applyLive(current, lastLive)
	end
	local phase = pendingPhase or context.state().phase
	pendingPhase = nil
	if phase == "Playing" or phase == "Countdown" then
		-- (spät dazugekommen: erst Countdown, dann Runde)
		setPhase("Countdown")
	end
	if phase ~= "Countdown" then
		setPhase(phase)
	end
	return true
end

function Mode.start(context: Types.Ctx)
	ctx = context
	session = nil
	pendingPhase = nil
	lastLive = nil
	-- (die Reiter stellt der Modus in der Wiederholung selbst dar: auf ihren Kometen)
	context.replayActors(false)
	context.cleanup(RunService.PreSimulation:Connect(function(dt)
		if not tryBegin() then
			return
		end
		Flight.update(dt)
	end))
	context.cleanup(RunService.RenderStepped:Connect(function(dt)
		if not session then
			return
		end
		Replay.update(dt)
		World.update(dt)
		Riders.update(dt, nil)
	end))
	context.cleanup(function()
		Replay.stop()
		Flight.stop()
		Riders.stop()
		World.stop()
	end)
	tryBegin()
end

function Mode.stop()
	-- (alles Weitere räumt ctx.cleanup auf)
	Session.Active.current = nil
	ctx = nil
	session = nil
	pendingPhase = nil
	lastLive = nil
end

function Mode.onState(live: { [string]: any })
	lastLive = live
	local current = session
	-- (während der Wiederholung gilt der aufgenommene Stand; danach kommt dieser hier)
	if current and not current.replaying then
		applyLive(current, live)
	end
end

local function nameColor(context: Types.Ctx, id: number): Color3
	return if id == context.You then Theme.Colors.Star else Theme.Colors.Cream
end

function Mode.onEvent(kind: string, data: { [string]: any })
	local context = ctx
	if not context then
		return
	end
	if kind == "Phase" then
		setPhase(data.Phase)
		return
	end
	local current = session
	if not current or current.replaying then
		return
	end
	local you = context.You
	if kind == "Bots" then
		-- schneller Stand der Bots: Id, Lage, (Kurs, Lenkung, Tempo) hintereinander
		local list = data.B
		local at = data.T
		if type(list) == "table" and type(at) == "number" then
			for index = 1, #list - 2, 3 do
				local id, position, motion = list[index], list[index + 1], list[index + 2]
				if type(id) == "number" and typeof(position) == "Vector3" and typeof(motion) == "Vector3" then
					local snap = current.bots[id]
					if not snap or snap.At <= at then
						current.bots[id] = {
							Position = position,
							Heading = motion.X,
							Steer = motion.Y,
							Speed = motion.Z,
							At = at,
						}
					end
				end
			end
		end
	elseif kind == "Pick" then
		if data.Id == you then
			Flight.confirmPick(data.Value or 0)
		else
			-- bei anderen: Funken am Schwarm
			local index = data.Swarm
			local spot = type(index) == "number" and current.space.Swarms[index]
			if spot then
				World.burst(spot.Position, Color3.fromRGB(255, 230, 140), 10, 12)
			end
		end
		if type(data.Swarm) == "number" then
			-- (sofort aus, nicht erst mit dem nächsten Stand)
			local alive = current.alive
			local index = data.Swarm
			if #alive >= index then
				current.alive = string.sub(alive, 1, index - 1) .. "0" .. string.sub(alive, index + 1)
			end
		elseif type(data.Loose) == "number" then
			current.hidden["l" .. data.Loose] = os.clock() + 3
		end
		Session.snapshot(current)
	elseif kind == "Bank" then
		local hole = current.space.Holes[data.Hole or 0]
		local position = if hole then hole.Position else Riders.positionOf(data.Id or 0)
		if position then
			local mult = data.Mult or 1
			local text = `+{data.Value or 0}` .. (if mult > 1 then ` x{mult}` else "")
			World.pop(
				position,
				text,
				if data.Id == you then Theme.Colors.Star else nameColor(context, data.Id),
				data.Id == you
			)
			World.burst(position, Color3.fromRGB(200, 160, 255), 40, 30)
			context.soundAt("Ar2Bank", position, "Sparkle", 1, 260)
		end
		if data.Id == you then
			context.hitStop(0.08)
			context.flash(Theme.Colors.Star, 0.35, 0.4)
			context.shake(0.3, 0.4)
			context.banner("arena.CometChase.banner.Bank", { value = data.Value or 0 }, {
				Size = "Small",
				Icon = "Stardust",
				Duration = 1.4,
				Sound = false,
			})
		end
	elseif kind == "Steal" then
		local position = Riders.positionOf(data.Id or 0)
		if position then
			World.burst(position, Theme.Colors.Pink, 30, 26)
			context.soundAt("Ar2Steal", position, "Sparkle", 1, 200)
		end
		if data.By == you then
			context.banner(
				"arena.CometChase.banner.Stole",
				{ value = data.Value or 0, name = context.nameOf(data.Id) },
				{
					Size = "Small",
					Tone = "Mint",
					Icon = "Sparkle",
					Duration = 1.4,
					Sound = false,
				}
			)
			context.fov(8, 0.5)
		elseif data.Id == you then
			context.shake(0.45, 0.4)
			context.flash(Theme.Colors.Pink, 0.4, 0.3)
			context.banner(
				"arena.CometChase.banner.Robbed",
				{ value = data.Value or 0, name = context.nameOf(data.By) },
				{
					Size = "Small",
					Tone = "Danger",
					Duration = 1.4,
					Sound = false,
				}
			)
			current.carry[you] = math.max(0, (current.carry[you] or 0) - (data.Value or 0))
		end
	elseif kind == "Sun" then
		local position = Riders.positionOf(data.Id or 0)
		if position then
			World.burst(position, Color3.fromRGB(255, 140, 60), 26, 24)
			if (data.Lost or 0) > 0 then
				World.pop(position, `-{data.Lost}`, Theme.Colors.Coral, data.Id == you)
			end
		end
	elseif kind == "Bump" then
		local impulse = data.Impulse
		if typeof(impulse) == "Vector3" then
			Flight.bump(impulse)
		end
	elseif kind == "Clash" then
		local at = data.At
		if typeof(at) == "Vector3" then
			World.burst(at, Theme.Colors.StarPale, 16, 22)
			context.soundAt("Ar2Bump", at, "Impact", 1, 160)
		end
		if data.A == you or data.B == you then
			context.shake(0.3, 0.3)
		end
		Riders.bump(data.A or 0)
		Riders.bump(data.B or 0)
	elseif kind == "Phenomenon" then
		current.eventName = data.Name or ""
		current.eventUntil = data.Until or 0
		if data.Name == "SolarStorm" and type(data.Waves) == "table" then
			current.waves = data.Waves
			current.stormUntil = data.Until or 0
			for _, start in data.Waves do
				World.stormWave(start)
			end
			context.tint(Color3.fromRGB(255, 170, 110), 6, 0.35)
		elseif data.Name == "DoubleHole" then
			current.doubleUntil = data.Until or 0
			context.tint(Color3.fromRGB(255, 220, 140), 1.5, 0.25)
		elseif data.Name == "MeteorShower" then
			context.sound("Ar2Meteor", "Impact", 0.8)
		end
		Session.snapshot(current)
	elseif kind == "Finale" then
		current.finale = true
		context.tint(Color3.fromRGB(255, 210, 120), 2, 0.3)
		Session.snapshot(current)
	end
end

---------------------------------------------------------------------------
-- Wiederholung (Replay.luau)
---------------------------------------------------------------------------

function Mode.onReplay(stage: Types.ReplayStage, highlight: { [string]: any })
	local current = session
	if not current then
		return
	end
	if stage == "Begin" then
		Replay.begin(highlight)
	elseif stage == "Moment" then
		Replay.moment(highlight)
	elseif stage == "End" then
		-- Kometen nur weiter zeigen, solange die Runde bzw. ihr Abschluss läuft
		local phase = current.phase
		Replay.finish(phase == "Countdown" or phase == "Playing" or phase == "Ending" or phase == "Replay")
		-- (was während der Wiederholung vom Server kam, gilt jetzt)
		if lastLive then
			applyLive(current, lastLive)
		end
	end
end

function Mode.onReplayEvent(kind: string, data: { [string]: any })
	Replay.event(kind, data)
end

function Mode.replayFocus(highlight: { [string]: any }): Vector3?
	return Replay.focus(highlight)
end

Mode.widget = Widget

return Mode
