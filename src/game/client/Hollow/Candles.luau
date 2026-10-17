--!strict
-- Schmelzkerze (Tag MeltCandle): eine dicke Kerze als Plattform. Solange jemand auf ihr
-- steht, sinkt sie (SinkSpeed), Wachs tropft, die Flamme flackert. Nach MaxSink verlöscht
-- sie mit einem Puff und fällt; kurz darauf wächst sie neu. Steht niemand darauf, wächst
-- sie langsam zurück.
-- Jeder Client rechnet die Kerzen selbst und zählt dafür alle Figuren, die auf ihnen
-- stehen – im Koop sinkt sie also bei allen, wenn einer darauf steht.
-- Das Model trägt PrimaryPart = Kollision, WorldPivot = Mitte der Oberkante.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local HollowMechanics = require(Shared.Config.HollowMechanics)

local Common = require(script.Parent.Common)

local Config = HollowMechanics.Candle

type CandleState = "Idle" | "Out" | "Grow"
type Candle = {
	model: Model,
	collider: BasePart,
	base: CFrame, -- Pivot in Ruhe
	sink: number,
	maxSink: number,
	sinkSpeed: number,
	state: CandleState,
	since: number,
	sinking: boolean,
	flame: BasePart?,
	flameLight: Light?,
	drips: { ParticleEmitter },
	visuals: { BasePart },
}

local Candles = {}

local candles: { [Instance]: Candle } = {}

local function setFlame(candle: Candle, on: boolean, strength: number)
	local flame = candle.flame
	if flame then
		local base = Common.base(flame)
		local target = if on then math.min(1, base + (1 - strength) * 0.5) else 1
		if flame.Transparency ~= target then
			flame.Transparency = target
		end
	end
	local light = candle.flameLight
	if light then
		light.Enabled = on
	end
end

local function setDrips(candle: Candle, on: boolean)
	for _, emitter in candle.drips do
		if emitter.Enabled ~= on then
			emitter.Enabled = on
		end
	end
end

local function setFaded(candle: Candle, faded: number)
	for _, part in candle.visuals do
		if part ~= candle.flame then
			part.Transparency = math.min(1, Common.base(part) + faded)
		end
	end
end

local function move(candle: Candle, sink: number, velocity: number)
	candle.sink = sink
	candle.model:PivotTo(candle.base * CFrame.new(0, -sink, 0))
	-- Geschwindigkeit setzen, damit die Figur sauber mitsinkt
	candle.collider.AssemblyLinearVelocity = Vector3.new(0, velocity, 0)
end

function Candles.add(instance: Instance)
	if not instance:IsA("Model") or candles[instance] then
		return
	end
	local collider = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart")
	if not collider then
		return
	end
	local flame = Common.glowPart(instance, { "HlMeltFlame", "HlCandleFlame", "Flame" })
	local drips = {}
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("ParticleEmitter") and descendant.Name == "Drips" then
			descendant.Enabled = false
			table.insert(drips, descendant)
		end
	end
	local visuals = {}
	for _, part in Common.parts(instance) do
		if part ~= collider then
			Common.base(part)
			table.insert(visuals, part)
		end
	end
	-- Ruhelage merken (ein Neustart soll nicht vom gesunkenen Stand aus weitermachen)
	local base = instance:GetAttribute("HwPivot")
	if typeof(base) ~= "CFrame" then
		base = instance:GetPivot()
		instance:SetAttribute("HwPivot", base)
	end
	candles[instance] = {
		model = instance,
		collider = collider,
		base = base :: CFrame,
		sink = 0,
		maxSink = Common.attr(instance, "MaxSink", Config.MaxSink),
		sinkSpeed = Common.attr(instance, "SinkSpeed", Config.SinkSpeed),
		state = "Idle",
		since = 0,
		sinking = false,
		flame = flame,
		flameLight = flame and flame:FindFirstChildWhichIsA("Light"),
		drips = drips,
		visuals = visuals,
	}
	move(candles[instance], 0, 0)
end

function Candles.remove(instance: Instance)
	candles[instance] = nil
end

function Candles.clear()
	table.clear(candles)
end

-- Alle Kerzen wieder ganz (Wiedereinstieg)
function Candles.reset()
	for _, candle in candles do
		candle.state = "Idle"
		candle.sinking = false
		candle.collider.CanCollide = true
		setFaded(candle, 0)
		setFlame(candle, true, 1)
		setDrips(candle, false)
		move(candle, 0, 0)
	end
end

local function anyoneOn(candle: Candle, roots: { BasePart }): boolean
	for _, root in roots do
		if Common.standsOn(candle.collider, root.Position, 0.4) then
			return true
		end
	end
	return false
end

function Candles.update(frame: Common.Frame)
	local dt, clock = frame.dt, frame.clock
	local reduced = GraphicsController.getPreset().WorldAnimation == "Reduced"
	for _, candle in candles do
		if not candle.model.Parent then
			continue
		end
		if candle.state == "Idle" then
			local on = anyoneOn(candle, frame.roots)
			if on then
				if not candle.sinking then
					candle.sinking = true
					AudioController.playAt("HwCandleSink", candle.base.Position, 1, 70)
					setDrips(candle, not reduced)
				end
				local sink = candle.sink + candle.sinkSpeed * dt
				if sink >= candle.maxSink then
					-- verlöscht mit einem Puff und fällt
					candle.state = "Out"
					candle.since = clock
					candle.sinking = false
					setDrips(candle, false)
					setFlame(candle, false, 0)
					AudioController.playAt("HwCandlePuff", candle.base.Position, 1, 90)
					move(candle, candle.maxSink, -candle.sinkSpeed)
				else
					move(candle, sink, -candle.sinkSpeed)
					-- die Flamme flackert, je tiefer, desto unruhiger
					local depth = sink / candle.maxSink
					setFlame(
						candle,
						true,
						1 - depth * 0.6 * (0.5 + 0.5 * math.sin(clock * (10 + depth * 18)))
					)
				end
			else
				if candle.sinking then
					candle.sinking = false
					setDrips(candle, false)
				end
				if candle.sink > 0 then
					local sink = math.max(0, candle.sink - Config.RegrowSpeed * dt)
					move(candle, sink, if sink > 0 then Config.RegrowSpeed else 0)
					setFlame(candle, true, 1)
				end
			end
		elseif candle.state == "Out" then
			local since = clock - candle.since
			if since < Config.DropTime then
				-- kurz noch fest (man spürt das Absacken), dann fällt sie weg
				local t = since / Config.DropTime
				local fall = candle.maxSink + t * t * 14
				move(candle, fall, -28 * t)
				setFaded(candle, t)
				if since > 0.2 and candle.collider.CanCollide then
					candle.collider.CanCollide = false
				end
			elseif since >= Config.Respawn then
				-- wächst neu aus dem Wachs (von MaxSink tiefer hinauf)
				candle.state = "Grow"
				candle.since = clock
				candle.collider.CanCollide = true
				setFaded(candle, 0)
				setFlame(candle, true, 1)
				move(candle, candle.maxSink, 0)
			end
		else
			local sink = math.max(0, candle.sink - Config.RegrowSpeed * 1.6 * dt)
			move(candle, sink, if sink > 0 then Config.RegrowSpeed * 1.6 else 0)
			if sink <= 0 then
				candle.state = "Idle"
			end
		end
	end
end

return Candles
