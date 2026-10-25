--!strict
-- Kometenjagd: acht Kometen in einem kleinen Sonnensystem, jeder für sich.
--   * Sternenstaub-Schwärme durchfliegen: der Schweif wächst (= was man trägt)
--   * in einem Schwarzen Loch abliefern: erst dann zählt der Staub (Punkte)
--   * die Sonne ist heiß: wer sie berührt, prallt ab und verliert seine ganze Last (sie bleibt
--     als Staubwolke liegen und kann aufgesammelt werden)
--   * wer einen Schweif von hinten rammt, stibitzt die Hälfte; frontal prallen beide ab
--   * alle 30 Sekunden ein Ereignis: Meteorschauer (Staubregen), Sonnensturm (Druckwellen,
--     größere Sonne), Doppel-Loch (Schwarze Löcher zählen doppelt); letzte 30 s: doppelt
-- Gewinnt, wer am meisten abgeliefert hat.
-- Wiederholung nach dem Spielende (Highlight): eine riesige Lieferung ins Schwarze Loch (mehr
-- bei Doppel-Loch/Endspurt), ein dicker Schweif-Raub (meldet der Modus selbst, damit der Dieb
-- der Akteur ist) oder ein voller Schweif, der an der Sonne verglüht. Die Ereignisse tragen
-- die Lage (P) für die Kamera.
--
-- Wer fliegt wie: Spieler steuern ihren Kometen selbst (der Client besitzt die Physik seiner
-- Figur, wie beim Laufen); der Server liest nur die Lage und entscheidet alles, was zählt –
-- Aufsammeln, Abliefern, Sonne, Rammen. Der Client meldet Sonne und Schwarzes Loch sofort
-- (intent, für das Gefühl ohne Verzögerung) – geprüft wird die Entfernung. Bots fliegen mit
-- derselben Rechnung (CometCore) auf dem Server; ihre Lage geht schnell und unzuverlässig an
-- die Clients (match.stream "Bots"), die sie daraus weich darstellen.
--
-- Die Map liefert (tools/studio/arena/comet_orbit.luau): Startrampen (ArenaSpawn, CometPad),
-- Körper und Schwärme als Marker (siehe CometCore.readSpace), Podest und Zuschauerplätze.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometCore = require(Shared.Gameplay.CometCore)
local Config = require(Shared.Config.Arena)
local RankCore = require(Shared.Gameplay.RankCore)

local BotBrain = require(script.Parent.Parent.Bots.CometChase)
local BotService = require(script.Parent.Parent.BotService)
local Types = require(script.Parent.Parent.Types)

local Tuning = Config.CometChase

type Swarm = {
	Index: number,
	Position: Vector3,
	Value: number,
	Alive: boolean,
	RespawnAt: number,
}

-- Staub außerhalb der festen Schwärme: Meteorschauer und verlorene Last
type Loose = {
	Id: number,
	Position: Vector3,
	Value: number,
	From: number, -- ab dann aufsammelbar (Meteor gelandet)
	Until: number,
	Kind: string, -- "Rain" | "Spill"
}

-- Notizen pro Teilnehmer (member.Data)
type Own = {
	Carry: number,
	Banked: number,
	Banks: number,
	Best: number, -- größte einzelne Lieferung
	Steals: number,
	Stolen: number,
	SunHits: number,
	Picks: number,
	Pos: Vector3?,
	Forward: Vector3,
	Speed: number,
	StealGuard: number, -- bis dahin kann ihm niemand etwas stibitzen
	StealCool: number, -- bis dahin stibitzt er selbst nichts
	SunGuard: number,
	BankGuard: number,
	Deed: number, -- Serverzeit der letzten Tat (sammeln, abliefern, stibitzen) – gegen Untätigkeit
	Bumps: { [number]: number }, -- andere Id -> Serverzeit des letzten Zusammenstoßes
	-- nur Bots
	Flight: CometCore.Flight?,
	Input: CometCore.Input?,
	Outcome: CometCore.Outcome?,
	Memory: BotBrain.Memory?,
	Spiral: { Hole: CometCore.Hole, Start: number, Radius: number, Angle: number }?,
}

-- Wiederholung: ab so viel ist ein Moment würdig (Staub im Loch / gestohlen / verglüht)
local HIGHLIGHT_BANK = 16
local HIGHLIGHT_STEAL = 6
local HIGHLIGHT_SUN = 14

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

return function(match: Types.Match): Types.Rules
	local level = match.Level
	local space = CometCore.readSpace(level)
	local random = match.Random

	local spawns: { [number]: CFrame } = {}
	local pads: { BasePart } = {}
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			local slot = item:GetAttribute("ArenaSpawn")
			if type(slot) == "number" then
				spawns[slot] = item.CFrame
			end
			if item:GetAttribute("CometPad") == true then
				table.insert(pads, item)
			end
		end
	end

	local swarms: { Swarm } = {}
	for _, spot in space.Swarms do
		table.insert(swarms, {
			Index = spot.Index,
			Position = spot.Position,
			Value = if spot.Big then Tuning.BigValue else Tuning.SwarmValue,
			Alive = true,
			RespawnAt = 0,
		})
	end
	local loose: { Loose } = {}
	local looseSerial = 0

	-- Ereignisse
	local eventOrder: { string } = {}
	local nextEvent = math.huge -- Serverzeit
	local eventName = "" -- laufendes Ereignis ("" = keins)
	local eventUntil = 0
	local doubleUntil = 0
	local waves: { number } = {} -- Sonnensturm: Startzeiten der Druckwellen
	local storm = { From = 0, Until = 0 }
	local finale = false
	local snapshotAt = 0

	local function now(): number
		return match.now()
	end

	local function own(member: Types.Member): Own
		local data = member.Data
		if data.Comet == nil then
			data.Comet = {
				Carry = 0,
				Banked = 0,
				Banks = 0,
				Best = 0,
				Steals = 0,
				Stolen = 0,
				SunHits = 0,
				Picks = 0,
				Pos = nil,
				Forward = Vector3.new(0, 0, -1),
				Speed = 0,
				StealGuard = 0,
				StealCool = 0,
				SunGuard = 0,
				BankGuard = 0,
				Deed = 0,
				Bumps = {},
				Flight = nil,
				Input = nil,
				Outcome = nil,
				Memory = nil,
				Spiral = nil,
			} :: Own
		end
		return data.Comet :: Own
	end

	local function active(member: Types.Member): boolean
		return not member.Left and not member.Out
	end

	local function multiplier(t: number): number
		return if finale or t < doubleUntil then Tuning.Multiplier else 1
	end

	local function sunGrow(t: number): number
		return if t >= storm.From and t < storm.Until then Tuning.StormGrow else 0
	end

	-- Lage eines Teilnehmers: Mitte der Figur
	local function riderPosition(member: Types.Member): Vector3?
		local mine = own(member)
		if member.Bot then
			local flight = mine.Flight
			return if flight then flight.Position else member.Bot.Position + Vector3.new(0, 3, 0)
		end
		local character = member.Player and member.Player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		return root and root.Position
	end

	local function riderMotion(member: Types.Member): (Vector3, number)
		local mine = own(member)
		if member.Bot then
			local flight = mine.Flight
			if flight then
				return CometCore.forward(flight.Heading), flight.Speed + flight.Extra
			end
			return mine.Forward, 0
		end
		local character = member.Player and member.Player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return mine.Forward, 0
		end
		local velocity = flat(root.AssemblyLinearVelocity)
		if velocity.Magnitude > 8 then
			return velocity.Unit, velocity.Magnitude
		end
		local look = flat(root.CFrame.LookVector)
		return if look.Magnitude > 0.01 then look.Unit else mine.Forward, velocity.Magnitude
	end

	-- Stoß: Spieler bekommen ihn als Nachricht (ihr Client fliegt), Bots direkt
	local function bump(member: Types.Member, impulse: Vector3)
		local mine = own(member)
		if member.Bot then
			local flight = mine.Flight
			if flight then
				CometCore.push(flight, impulse)
				flight.Stun = now() + Tuning.BumpStun
			end
		else
			match.message("Bump", { Impulse = impulse }, member)
		end
	end

	---------------------------------------------------------------------------
	-- Staub: aufsammeln, verlieren, abliefern
	---------------------------------------------------------------------------

	local function addLoose(position: Vector3, value: number, from: number, life: number, kind: string)
		looseSerial += 1
		table.insert(loose, {
			Id = looseSerial,
			Position = position,
			Value = value,
			From = from,
			Until = from + life,
			Kind = kind,
		})
	end

	local function gain(member: Types.Member, value: number): boolean
		local mine = own(member)
		if mine.Carry >= Tuning.Cap then
			return false
		end
		mine.Carry = math.min(Tuning.Cap, mine.Carry + value)
		mine.Picks += 1
		mine.Deed = now()
		return true
	end

	local function bank(member: Types.Member, hole: CometCore.Hole, t: number)
		local mine = own(member)
		if mine.Carry <= 0 or t < mine.BankGuard then
			return
		end
		local dust = mine.Carry
		local mult = multiplier(t)
		local points = dust * mult
		mine.Carry = 0
		mine.Banked += points
		mine.Banks += 1
		mine.Deed = t
		mine.Best = math.max(mine.Best, points)
		mine.BankGuard = t + 1.2
		match.event("Bank", {
			Id = member.Id,
			Value = points,
			Dust = dust,
			Mult = mult,
			Hole = hole.Index,
			P = riderPosition(member) or hole.Position,
		})
		-- Bots: Spirale ins Loch, danach Auswurf
		local flight = mine.Flight
		if member.Bot and flight then
			local offset = flat(flight.Position - hole.Position)
			mine.Spiral = {
				Hole = hole,
				Start = t,
				Radius = math.max(4, offset.Magnitude),
				Angle = math.atan2(offset.Z, offset.X),
			}
		end
	end

	local function burn(member: Types.Member, at: Vector3, t: number)
		local mine = own(member)
		if t < mine.SunGuard then
			return
		end
		mine.SunGuard = t + Tuning.SunGuard
		mine.SunHits += 1
		local lost = mine.Carry
		mine.Carry = 0
		if lost > 0 then
			-- die Last bleibt als Staubwolken vor der Sonne liegen (wer traut sich?)
			local outward = flat(at - space.Sun)
			outward = if outward.Magnitude > 0.01 then outward.Unit else Vector3.new(1, 0, 0)
			local parts = math.min(Tuning.SpillParts, lost)
			local base = math.floor(lost / parts)
			local rest = lost - base * parts
			for index = 1, parts do
				local spread = (index - (parts + 1) / 2) * 0.45
				local direction = (CFrame.Angles(0, spread, 0) * CFrame.new(outward)).Position
				local distance = space.SunRadius + sunGrow(t) + random:NextNumber(26, 40)
				local position = Vector3.new(space.Sun.X, at.Y, space.Sun.Z) + direction * distance
				addLoose(
					position,
					base + (if index <= rest then 1 else 0),
					t + 0.4,
					Tuning.SpillLife,
					"Spill"
				)
			end
		end
		-- (in den Feed nur, wenn wirklich etwas verloren ging)
		if lost > 0 then
			match.event("Sun", { Id = member.Id, Lost = lost, P = at })
		else
			match.message("Sun", { Id = member.Id, Lost = 0 })
		end
	end

	local function steal(thief: Types.Member, victim: Types.Member, t: number)
		local a, b = own(thief), own(victim)
		if t < b.StealGuard or t < a.StealCool or b.Carry < Tuning.StealMin or a.Carry >= Tuning.Cap then
			return
		end
		local amount = math.min(math.ceil(b.Carry / 2), Tuning.Cap - a.Carry)
		b.Carry -= amount
		a.Carry += amount
		a.Steals += 1
		a.Deed = t
		b.Stolen += amount
		b.StealGuard = t + Tuning.StealGuard
		a.StealCool = t + 1
		local pos = riderPosition(victim)
		match.event("Steal", { Id = victim.Id, By = thief.Id, Value = amount, P = pos })
		-- (für die Wiederholung ist der Dieb der Akteur – das Feed-Ereignis nennt das Opfer zuerst)
		if amount >= HIGHLIGHT_STEAL then
			match.highlight("Steal", {
				Id = thief.Id,
				By = victim.Id,
				Value = amount,
				P = riderPosition(thief) or pos,
			}, math.min(90, 26 + amount * 1.6))
		end
		-- der Bestohlene wird nach vorn geschubst (weg vom Dieb)
		if pos then
			local forward = riderMotion(victim)
			bump(victim, forward * Tuning.BumpImpulse * 0.6)
		end
	end

	---------------------------------------------------------------------------
	-- Ereignisse
	---------------------------------------------------------------------------

	local function shuffleEvents()
		local list = table.clone(Tuning.Events) :: { string }
		for index = #list, 2, -1 do
			local other = random:NextInteger(1, index)
			list[index], list[other] = list[other], list[index]
		end
		for _, name in list do
			table.insert(eventOrder, name)
		end
	end

	local function startEvent(name: string, t: number)
		eventName = name
		if name == "MeteorShower" then
			eventUntil = t + Tuning.RainTime
			for index = 1, Tuning.RainCount do
				local angle = random:NextNumber(0, math.pi * 2)
				local distance = random:NextNumber(space.SunRadius + 60, space.Bound - 40)
				local layer = random:NextInteger(-space.Layers, space.Layers)
				local position = space.Sun
					+ Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
				position = Vector3.new(position.X, CometCore.layerY(space, layer), position.Z)
				local at = t + (index - 1) / Tuning.RainCount * Tuning.RainTime + Tuning.RainFall
				addLoose(position, Tuning.RainValue, at, Tuning.RainLife, "Rain")
			end
			match.banner(
				"arena.CometChase.banner.MeteorShower",
				nil,
				{ Icon = "Stardust", Sub = "arena.CometChase.banner.MeteorShower.sub" }
			)
		elseif name == "SolarStorm" then
			eventUntil = t + Tuning.StormTime
			storm.From, storm.Until = t + 0.8, t + Tuning.StormTime
			table.clear(waves)
			for index = 1, Tuning.StormWaves do
				table.insert(waves, t + 0.8 + (index - 1) * (Tuning.StormTime - 1) / Tuning.StormWaves)
			end
			match.banner("arena.CometChase.banner.SolarStorm", nil, {
				Tone = "Danger",
				Icon = "Fire",
				Sub = "arena.CometChase.banner.SolarStorm.sub",
				Shake = 0.3,
			})
		elseif name == "DoubleHole" then
			eventUntil = t + Tuning.DoubleTime
			doubleUntil = eventUntil
			match.banner(
				"arena.CometChase.banner.DoubleHole",
				nil,
				{ Tone = "Accent", Icon = "Glow", Sub = "arena.CometChase.banner.DoubleHole.sub" }
			)
		end
		match.event(
			"Phenomenon",
			{ Name = name, Until = eventUntil, Waves = if name == "SolarStorm" then waves else nil }
		)
	end

	local function updateEvents(t: number)
		if eventName ~= "" and t >= eventUntil then
			eventName = ""
		end
		local finaleAt = match.EndAt - Tuning.Finale
		if not finale and t >= finaleAt then
			finale = true
			match.banner(
				"arena.CometChase.banner.Finale",
				nil,
				{ Size = "Huge", Icon = "Star", Sub = "arena.CometChase.banner.Finale.sub", Shake = 0.4 }
			)
			match.event("Finale", { Until = match.EndAt })
		end
		-- kein neues Ereignis mehr, wenn das Finale naht
		if t >= nextEvent then
			if t < finaleAt - 6 then
				if #eventOrder == 0 then
					shuffleEvents()
				end
				startEvent(table.remove(eventOrder, 1) :: string, t)
			end
			nextEvent += Tuning.EventEvery
		end
	end

	---------------------------------------------------------------------------
	-- Treffen in jedem Schritt
	---------------------------------------------------------------------------

	local function checkRider(member: Types.Member, t: number)
		local mine = own(member)
		local position = riderPosition(member)
		if not position then
			mine.Pos = nil
			return
		end
		local previous = mine.Pos or position
		mine.Pos = position
		mine.Forward, mine.Speed = riderMotion(member)
		-- ein unplausibler Sprung sammelt nicht entlang des Weges (nur am Ziel)
		local step = (position - previous).Magnitude
		if step > CometCore.maxSpeed() * 0.5 + 20 then
			previous = position
		end

		-- Schwärme
		if mine.Carry < Tuning.Cap then
			for _, swarm in swarms do
				if swarm.Alive and math.abs(position.Y - swarm.Position.Y) <= Tuning.SwarmHeight then
					local distance =
						CometCore.segmentDistance(flat(swarm.Position), flat(previous), flat(position))
					if distance <= Tuning.SwarmRadius and gain(member, swarm.Value) then
						swarm.Alive = false
						swarm.RespawnAt = t
							+ random:NextNumber(Tuning.SwarmRespawn[1], Tuning.SwarmRespawn[2])
						match.message("Pick", { Id = member.Id, Swarm = swarm.Index, Value = swarm.Value })
					end
				end
			end
			for index = #loose, 1, -1 do
				local dust = loose[index]
				if t >= dust.From and math.abs(position.Y - dust.Position.Y) <= Tuning.SwarmHeight then
					local distance =
						CometCore.segmentDistance(flat(dust.Position), flat(previous), flat(position))
					if distance <= Tuning.SwarmRadius * 0.85 and gain(member, dust.Value) then
						table.remove(loose, index)
						match.message("Pick", { Id = member.Id, Loose = dust.Id, Value = dust.Value })
					end
				end
			end
		end

		-- Schwarze Löcher (der Client meldet sie sofort; das hier fängt alles andere)
		if mine.Carry > 0 then
			for _, hole in space.Holes do
				local distance =
					CometCore.segmentDistance(flat(hole.Position), flat(previous), flat(position))
				if distance <= hole.Horizon + 2 then
					bank(member, hole, t)
				end
			end
		end

		-- Sonne: wer tief hinein gerät (der Client prallt vorher ab und meldet es selbst)
		local sunDistance = flat(position - space.Sun).Magnitude
		if sunDistance < space.SunRadius + sunGrow(t) + Tuning.CometRadius - 2 then
			burn(member, position, t)
		end
	end

	local function checkPairs(t: number)
		local list = match.Members
		for i = 1, #list do
			local a = list[i]
			local ownA = own(a)
			local posA = ownA.Pos
			if not active(a) or not posA then
				continue
			end
			for j = i + 1, #list do
				local b = list[j]
				local ownB = own(b)
				local posB = ownB.Pos
				if not active(b) or not posB then
					continue
				end
				local delta = posB - posA
				if delta.Magnitude > 45 or math.abs(delta.Y) > 7 then
					continue
				end
				-- beide eben erst gestartet: nichts
				if t < match.GoAt + Tuning.Protect then
					continue
				end
				local ab = CometCore.ram(posA, ownA.Forward, posB, ownB.Forward, ownB.Carry)
				local ba = CometCore.ram(posB, ownB.Forward, posA, ownA.Forward, ownA.Carry)
				if ab == "Steal" then
					steal(a, b, t)
				elseif ba == "Steal" then
					steal(b, a, t)
				elseif ab == "Bump" or ba == "Bump" then
					local last = ownA.Bumps[b.Id] or 0
					if t - last >= Tuning.BumpCooldown then
						ownA.Bumps[b.Id] = t
						local normal = flat(delta)
						normal = if normal.Magnitude > 0.01 then normal.Unit else Vector3.new(1, 0, 0)
						bump(a, -normal * Tuning.BumpImpulse)
						bump(b, normal * Tuning.BumpImpulse)
						match.message("Clash", { A = a.Id, B = b.Id, At = (posA + posB) / 2 })
					end
				end
			end
		end
	end

	---------------------------------------------------------------------------
	-- Bots
	---------------------------------------------------------------------------

	local riderCache: { BotBrain.Rider } = {}
	local targetCache: { BotBrain.Target } = {}
	local cacheAt = -1

	local function refreshCaches(t: number)
		if cacheAt == t then
			return
		end
		cacheAt = t
		table.clear(riderCache)
		for _, member in match.Members do
			local mine = own(member)
			if active(member) and mine.Pos then
				table.insert(riderCache, {
					Id = member.Id,
					Position = mine.Pos :: Vector3,
					Forward = mine.Forward,
					Speed = mine.Speed,
					Carry = mine.Carry,
					Guarded = t < mine.StealGuard,
				})
			end
		end
		table.clear(targetCache)
		for _, swarm in swarms do
			if swarm.Alive then
				table.insert(targetCache, { Position = swarm.Position, Value = swarm.Value })
			end
		end
		for _, dust in loose do
			if t >= dust.From - 0.5 then
				table.insert(targetCache, { Position = dust.Position, Value = dust.Value })
			end
		end
	end

	local world: BotBrain.World = {
		space = space,
		riders = function()
			return riderCache
		end,
		targets = function()
			return targetCache
		end,
		multiplier = function()
			return multiplier(now())
		end,
		timeLeft = function()
			return match.EndAt - now()
		end,
	}

	local function startBot(member: Types.Member)
		local bot = member.Bot
		if not bot then
			return
		end
		local mine = own(member)
		local start = spawns[member.Slot] or CFrame.new(space.Sun + Vector3.new(0, 0, space.Bound * 0.6))
		local position = bot.Position + Vector3.new(0, 3, 0)
		local flight = CometCore.newFlight(position, CometCore.headingOf(start.LookVector), 0)
		flight.Scale = BotBrain.scale(match.BotLevel)
		flight.Speed = Tuning.Cruise * 0.5
		mine.Flight = flight
		mine.Input = CometCore.newInput()
		mine.Outcome = CometCore.newOutcome()
		mine.Memory = BotBrain.memory(match.BotLevel, bot.Random)
	end

	-- Sonnensturm: Druckwellen, die von der Sonne nach außen laufen
	local function stormPush(flight: CometCore.Flight, before: number, t: number)
		for _, start in waves do
			if t >= start and before < start + space.Bound / Tuning.StormSpeed then
				local radiusBefore = (before - start) * Tuning.StormSpeed + space.SunRadius
				local radiusNow = (t - start) * Tuning.StormSpeed + space.SunRadius
				local outward = flat(flight.Position - space.Sun)
				local distance = outward.Magnitude
				if distance > radiusBefore and distance <= radiusNow and distance > 0.01 then
					CometCore.push(flight, outward.Unit * Tuning.StormPush)
				end
			end
		end
	end

	local function driveBot(bot: BotService.Bot, dt: number, t: number): boolean
		local member = match.ById[bot.Id]
		if not member or match.State ~= "Playing" then
			return false
		end
		local mine = own(member)
		local flight, input, outcome, memory = mine.Flight, mine.Input, mine.Outcome, mine.Memory
		if not flight or not input or not outcome or not memory then
			return false
		end
		flight.Carry = mine.Carry
		local spiral = mine.Spiral
		if spiral then
			-- ins Loch hineindrehen, dann auf der anderen Seite hinaus
			local alpha = math.clamp((t - spiral.Start) / Tuning.Spiral, 0, 1)
			local angle = spiral.Angle + alpha * math.pi * 3
			local radius = spiral.Radius * (1 - alpha * 0.85)
			local hole = spiral.Hole.Position
			flight.Position = Vector3.new(
				hole.X + math.cos(angle) * radius,
				flight.Position.Y,
				hole.Z + math.sin(angle) * radius
			)
			if alpha >= 1 then
				mine.Spiral = nil
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				flight.Heading = CometCore.headingOf(out)
				-- (aus der Mitte hinaus, ohne Sprung: das Loch nimmt mit leerem Schweif nichts mehr)
				flight.Extra = Tuning.SpiralEject
				flight.Speed = math.max(flight.Speed, Tuning.Cruise)
			end
		else
			refreshCaches(t)
			local self: BotBrain.Rider = {
				Id = member.Id,
				Position = flight.Position,
				Forward = CometCore.forward(flight.Heading),
				Speed = flight.Speed + flight.Extra,
				Carry = mine.Carry,
				Guarded = false,
			}
			BotBrain.think(world, memory, self, flight, input, match.BotLevel, bot.Random, t)
			stormPush(flight, t - dt, t)
			CometCore.step(space, flight, input, dt, t, outcome, sunGrow(t))
			if outcome.Sun then
				burn(member, flight.Position, t)
			end
		end
		-- (die Figur auf dem Server folgt nur grob – die Clients zeichnen sie aus dem Stream)
		local data = bot.Data
		if t - (data.CometPivot or 0) >= 0.25 then
			data.CometPivot = t
			bot.Position = flight.Position - Vector3.new(0, 3, 0)
			bot.Facing = CometCore.forward(flight.Heading)
		end
		return true
	end

	local function streamBots(t: number)
		if t - snapshotAt < Tuning.BotSnapshot then
			return
		end
		snapshotAt = t
		local list = {}
		for _, member in match.Members do
			local flight = own(member).Flight
			if member.Bot and flight and active(member) then
				-- je Bot: Id, Lage, (Kurs, Lenkung, Tempo)
				table.insert(list, member.Id)
				table.insert(list, flight.Position)
				table.insert(list, Vector3.new(flight.Heading, flight.Steer, flight.Speed + flight.Extra))
			end
		end
		if #list > 0 then
			match.stream("Bots", { T = t, B = list })
		end
	end

	---------------------------------------------------------------------------
	-- Regeln
	---------------------------------------------------------------------------

	local rules = {} :: Types.Rules

	function rules.spawn(member: Types.Member): CFrame
		own(member)
		return spawns[member.Slot]
			or spawns[1]
			or CFrame.new(space.Sun + Vector3.new(0, 4, space.Bound * 0.6))
	end

	function rules.begin()
		local t = now()
		nextEvent = match.GoAt + Tuning.EventFirst
		-- die Startrampen tragen nicht mehr (man fliegt; die untere Stufe ginge sonst hindurch nicht)
		for _, pad in pads do
			pad.CanCollide = false
		end
		for _, member in match.Members do
			local mine = own(member)
			mine.StealGuard = t + Tuning.Protect
			if member.Bot then
				startBot(member)
			end
		end
	end

	function rules.step(_dt: number)
		if match.State ~= "Playing" then
			return
		end
		local t = now()
		for _, swarm in swarms do
			if not swarm.Alive and t >= swarm.RespawnAt then
				swarm.Alive = true
			end
		end
		for index = #loose, 1, -1 do
			if t >= loose[index].Until then
				table.remove(loose, index)
			end
		end
		updateEvents(t)
		for _, member in match.Members do
			if active(member) then
				checkRider(member, t)
			end
		end
		checkPairs(t)
		streamBots(t)
	end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		-- (im Weltraum fällt niemand – falls doch: zurück auf die Rampe, die Last ist weg)
		local mine = own(member)
		mine.Carry = 0
		mine.Pos = nil
		return rules.spawn(member), nil
	end

	function rules.hit(_attacker: Types.Member?, _victim: Types.Member) end

	function rules.left(member: Types.Member)
		own(member).Carry = 0
	end

	function rules.done(): boolean
		return now() >= match.EndAt
	end

	local function ordered(): { Types.Member }
		local list = table.clone(match.Members)
		table.sort(list, function(a, b)
			if a.Left ~= b.Left then
				return not a.Left
			end
			local x, y = own(a), own(b)
			if x.Banked ~= y.Banked then
				return x.Banked > y.Banked
			elseif x.Carry ~= y.Carry then
				return x.Carry > y.Carry
			elseif x.Steals ~= y.Steals then
				return x.Steals > y.Steals
			end
			return a.Slot < b.Slot
		end)
		return list
	end

	function rules.standings(): { Types.Standing }
		local list: { Types.Standing } = {}
		local order = ordered()
		for place, member in order do
			local mine = own(member)
			table.insert(list, {
				Member = member,
				Place = place,
				Score = RankCore.placeScore(place, #order),
				Detail = {
					Points = mine.Banked,
					Banks = mine.Banks,
					Best = mine.Best,
					Steals = mine.Steals,
					Hits = mine.Steals,
					Stars = mine.Banks,
				},
			})
		end
		return list
	end

	function rules.mvp(): Types.Mvp?
		local best: Types.Member? = nil
		for _, member in ordered() do
			if not member.Left then
				best = member
				break
			end
		end
		if not best or own(best).Banked <= 0 then
			return nil
		end
		return { Member = best, Stat = "arena.CometChase.mvp", Value = own(best).Banked }
	end

	-- Untätigkeit: der Komet fliegt von selbst – wer in letzter Zeit gesammelt, abgeliefert oder
	-- stibitzt hat, spielt (Lenken und Schub zählen ohnehin über die Eingaben des Clients)
	function rules.active(member: Types.Member): boolean
		return now() - own(member).Deed < Tuning.ActiveWindow
	end

	function rules.speedLimit(_member: Types.Member): number?
		return CometCore.maxSpeed() * Tuning.SpeedSlack
	end

	function rules.intent(member: Types.Member, kind: string, data: any)
		if match.State ~= "Playing" or not active(member) or member.Bot then
			return
		end
		local t = now()
		local position = riderPosition(member)
		if not position then
			return
		end
		-- (Spielraum: die Lage auf dem Server hängt etwas hinterher)
		local slack = Tuning.BankSlack + own(member).Speed * 0.2
		if kind == "Bank" then
			local index = type(data) == "table" and data.Hole
			local hole = type(index) == "number" and space.Holes[index]
			if hole and flat(position - hole.Position).Magnitude <= hole.Horizon + slack then
				bank(member, hole, t)
			end
		elseif kind == "Sun" then
			local reach = space.SunRadius + sunGrow(t) + Tuning.CometRadius + slack
			if flat(position - space.Sun).Magnitude <= reach then
				burn(member, position, t)
			end
		end
	end

	-- Wiederholung: wie würdig ist ein Ereignis? (Stibitzen meldet steal selbst, siehe oben)
	function rules.highlightScore(kind: string, data: { [string]: any }): number?
		if kind == "Bank" then
			local dust = if type(data.Dust) == "number" then data.Dust else 0
			if dust < HIGHLIGHT_BANK then
				return nil
			end
			-- voller Schweif (80) ~ 88, doppelt (Doppel-Loch, Endspurt) noch einmal mehr
			local score = 12 + dust * 0.95
			if type(data.Mult) == "number" and data.Mult > 1 then
				score += 18
			end
			return math.min(score, 110)
		elseif kind == "Sun" then
			-- (je voller der Schweif, desto lustiger der Absturz)
			local lost = if type(data.Lost) == "number" then data.Lost else 0
			if lost < HIGHLIGHT_SUN then
				return nil
			end
			return math.min(22 + lost * 0.9, 95)
		end
		return nil
	end

	function rules.state(): { [string]: any }
		local t = now()
		local riders = {}
		for _, member in match.Members do
			if not member.Left then
				local mine = own(member)
				table.insert(riders, { member.Id, mine.Banked, mine.Carry })
			end
		end
		local alive = table.create(#swarms, "0")
		for index, swarm in swarms do
			alive[index] = if swarm.Alive then "1" else "0"
		end
		-- (nur Zahlen: der Stand wird zum Vergleich als JSON verpackt)
		local extra = {}
		for _, dust in loose do
			table.insert(extra, {
				dust.Id,
				math.floor(dust.Position.X * 10) / 10,
				math.floor(dust.Position.Y * 10) / 10,
				math.floor(dust.Position.Z * 10) / 10,
				dust.Value,
				dust.From,
				dust.Until,
			})
		end
		return {
			R = riders,
			S = table.concat(alive),
			X = extra,
			E = eventName,
			EU = if eventName ~= "" then eventUntil else 0,
			M = multiplier(t),
			F = finale,
			DU = doubleUntil,
		}
	end

	rules.brain = {
		think = function(_bot)
			return nil
		end,
		arrived = function(_bot, _node) end,
		fell = function(bot)
			-- (fliegt nie ins Leere; sicherheitshalber zurück auf die Rampe)
			local member = match.ById[bot.Id]
			if member then
				startBot(member)
			end
			return nil, nil
		end,
		drive = driveBot,
	}

	return rules
end
