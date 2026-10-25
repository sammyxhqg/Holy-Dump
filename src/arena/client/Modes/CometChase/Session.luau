--!strict
-- Kometenjagd (Client): was Flug, Welt und Anzeige gemeinsam wissen. Eine Sitzung pro Match.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometCore = require(Shared.Gameplay.CometCore)
local Store = require(Shared.Util.Store)

local Types = require(script.Parent.Parent.Types)

-- schneller Stand eines Bots (ArenaFast "Bots")
export type BotSnap = {
	Position: Vector3,
	Heading: number,
	Steer: number,
	Speed: number,
	At: number, -- Serverzeit des Stands
}

-- Staub außerhalb der Schwärme (Meteorschauer, verlorene Last)
export type Loose = {
	Id: number,
	Position: Vector3,
	Value: number,
	From: number,
	Until: number,
}

-- Stand der Welt für die Wiederholung (eine neue Tabelle bei jeder Änderung, sonst dieselbe:
-- die Aufnahme merkt sich nur Verweise)
export type WorldSnap = {
	alive: string,
	loose: { [number]: Loose },
	multiplier: number,
	finale: boolean,
	eventName: string,
	eventUntil: number,
	doubleUntil: number,
	waves: { number },
	stormUntil: number,
}

export type Session = {
	ctx: Types.Ctx,
	level: Model,
	space: CometCore.Space,
	phase: string,
	-- Stand vom Server (rules.state)
	banked: { [number]: number },
	carry: { [number]: number },
	alive: string, -- "1101…" je Schwarm
	loose: { [number]: Loose },
	multiplier: number,
	finale: boolean,
	eventName: string,
	eventUntil: number,
	doubleUntil: number,
	-- Sonnensturm: Startzeiten der Druckwellen, Ende des Sturms
	waves: { number },
	stormUntil: number,
	-- Bots
	bots: { [number]: BotSnap },
	-- eigene Vorhersage: aufgesammelt, aber vom Server noch nicht bestätigt
	predicted: number,
	hidden: { [string]: number }, -- "s<Index>" / "l<Id>" -> os.clock, bis wann ausgeblendet
	-- Wiederholung: läuft gerade (Flug ruht, Kometen fahren die Aufnahme), letzter Schnappschuss
	replaying: boolean,
	snap: WorldSnap,
	-- für die Anzeige (Widget): eigener Flug
	Store: Store.Store<{
		carry: number,
		boostReady: number, -- Serverzeit
		boostCooldown: number,
		layer: number,
		speed: number,
		hint: boolean,
	}>,
}

local Session = {}

-- laufende Sitzung (das Widget liest daraus den Anzeige-Store)
Session.Active = {} :: { current: Session? }

local function snapOf(session: Session): WorldSnap
	return {
		alive = session.alive,
		loose = table.clone(session.loose),
		multiplier = session.multiplier,
		finale = session.finale,
		eventName = session.eventName,
		eventUntil = session.eventUntil,
		doubleUntil = session.doubleUntil,
		waves = session.waves,
		stormUntil = session.stormUntil,
	}
end

function Session.new(ctx: Types.Ctx, level: Model): Session
	local session: Session = {
		ctx = ctx,
		level = level,
		space = CometCore.readSpace(level),
		phase = ctx.state().phase,
		banked = {},
		carry = {},
		alive = "",
		loose = {},
		multiplier = 1,
		finale = false,
		eventName = "",
		eventUntil = 0,
		doubleUntil = 0,
		waves = {},
		stormUntil = 0,
		bots = {},
		predicted = 0,
		hidden = {},
		replaying = false,
		snap = nil :: any,
		Store = Store.new({
			carry = 0,
			boostReady = 0,
			boostCooldown = CometCore.Tuning.BoostCooldown,
			layer = 0,
			speed = 0,
			hint = true,
		}),
	}
	session.snap = snapOf(session)
	return session
end

-- Stand der Welt geändert (neuer Stand vom Server, Ereignis): neuen Schnappschuss merken
function Session.snapshot(session: Session)
	session.snap = snapOf(session)
end

-- Schnappschuss zurück in die Sitzung (Wiederholung; die Brocken als eigene Kopie)
function Session.restore(session: Session, snap: WorldSnap)
	session.alive = snap.alive
	session.loose = table.clone(snap.loose)
	session.multiplier = snap.multiplier
	session.finale = snap.finale
	session.eventName = snap.eventName
	session.eventUntil = snap.eventUntil
	session.doubleUntil = snap.doubleUntil
	session.waves = snap.waves
	session.stormUntil = snap.stormUntil
end

-- Ist ein Schwarm gerade da? (Server sagt ja und keine eigene Vorhersage blendet ihn aus)
function Session.swarmAlive(session: Session, index: number): boolean
	if string.sub(session.alive, index, index) ~= "1" then
		return false
	end
	local until_ = session.hidden["s" .. index]
	return not until_ or os.clock() >= until_
end

function Session.looseVisible(session: Session, dust: Loose, now: number): boolean
	local until_ = session.hidden["l" .. dust.Id]
	return now >= dust.From and now < dust.Until and (not until_ or os.clock() >= until_)
end

-- eigene Last (Server + Vorhersage)
function Session.ownCarry(session: Session): number
	return math.min(CometCore.Tuning.Cap, (session.carry[session.ctx.You] or 0) + session.predicted)
end

return Session
