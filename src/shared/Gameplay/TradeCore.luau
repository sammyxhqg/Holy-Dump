--!strict
-- Regeln des Tauschens – ohne Roblox-Dienste, damit sich jeder Grenzfall für sich prüfen
-- lässt. Der Server (lobby TradeService) hält pro Tausch eine Session und ruft nur diese
-- Funktionen; der Client darf nichts davon selbst entscheiden.
--
-- Ablauf: beide legen Sternwesen hinein (setOffer) -> beide "Bereit" (setReady) -> beide
-- "Bestätigen" (confirm) -> Countdown -> execute. Jede Änderung am Angebot setzt beide
-- Bestätigungen zurück.
--
-- execute ist atomar: erst wird ALLES geprüft (Besitz, Sperren, Platz), dann ohne jede
-- weitere Fehlerquelle umgebucht. Das Ergebnis ist ein Record mit allen getauschten
-- Sternwesen; applySide bucht eine Seite daraus und ist wiederholbar (ein Record wird pro
-- Spielstand höchstens einmal angewendet) – so lässt sich ein Tausch nachholen, falls der
-- Server zwischen den beiden Speicherungen ausfällt (TradeJournal).

local CreatureCore = require(script.Parent.CreatureCore)
local Creatures = require(script.Parent.Parent.Config.Creatures)
local Trading = require(script.Parent.Parent.Config.Trading)

export type Side = {
	UserId: number,
	Offer: { string }, -- Sternwesen-Ids
	Ready: boolean,
	Confirmed: boolean,
}

export type Session = {
	Id: string,
	A: Side,
	B: Side,
	ChangedAt: number, -- letzte Änderung an einem Angebot
	ChangedBy: number?,
	CountdownEnd: number?, -- beide haben bestätigt: dann wird getauscht
}

export type Record = {
	Id: string,
	At: number,
	A: number,
	B: number,
	GiveA: { [string]: CreatureCore.Creature }, -- was A abgibt (Id -> Wesen)
	GiveB: { [string]: CreatureCore.Creature },
}

export type HistoryEntry = {
	Id: string,
	At: number,
	With: number, -- UserId des Tauschpartners
	Gave: { { Kind: string, Level: number, Nova: boolean? } },
	Got: { { Kind: string, Level: number, Nova: boolean? } },
}

-- Teil des Spielstands, den das Tauschen braucht
export type TradeData = CreatureCore.Collection & {
	AppliedTrades: { [string]: number }, -- Tausch-Id -> Zeitpunkt (schon gebucht)
	Trades: { HistoryEntry },
}

local APPLIED_KEEP = 60 -- so viele gebuchte Tausch-Ids merkt sich ein Spielstand

local TradeCore = {}

function TradeCore.new(id: string, userA: number, userB: number, now: number): Session
	return {
		Id = id,
		A = { UserId = userA, Offer = {}, Ready = false, Confirmed = false },
		B = { UserId = userB, Offer = {}, Ready = false, Confirmed = false },
		ChangedAt = now,
		ChangedBy = nil,
		CountdownEnd = nil,
	}
end

function TradeCore.sides(session: Session, userId: number): (Side?, Side?)
	if session.A.UserId == userId then
		return session.A, session.B
	elseif session.B.UserId == userId then
		return session.B, session.A
	end
	return nil, nil
end

local function resetConfirmations(session: Session)
	session.A.Ready, session.A.Confirmed = false, false
	session.B.Ready, session.B.Confirmed = false, false
	session.CountdownEnd = nil
end

-- Ist diese Liste als Angebot überhaupt zulässig (Form, nicht Besitz)?
local function cleanOffer(uuids: unknown): { string }?
	if type(uuids) ~= "table" then
		return nil
	end
	local list: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, uuid in uuids :: { any } do
		if type(uuid) ~= "string" or #uuid > 64 or seen[uuid] then
			return nil
		end
		seen[uuid] = true
		table.insert(list, uuid)
	end
	if #list > Trading.MaxOffer then
		return nil
	end
	return list
end

-- Darf der Spieler all das abgeben? busy(uuid) = steckt gerade woanders (Schmiede ...)
function TradeCore.validateOffer(
	data: CreatureCore.Collection,
	uuids: { string },
	busy: ((uuid: string) -> boolean)?
): (boolean, string?)
	for _, uuid in uuids do
		local ok, reason = CreatureCore.canGive(data, uuid)
		if not ok then
			return false, reason
		end
		if busy and busy(uuid) then
			return false, "Busy"
		end
	end
	return true, nil
end

-- Liegt in dieser Liste ein Sternwesen aus einer Robux-Kapsel? (Der Server lehnt solche
-- Angebote ab, wenn Roblox einem der beiden Spieler den Handel mit Bezahltem verbietet.)
function TradeCore.hasPaid(data: CreatureCore.Collection, uuids: unknown): boolean
	if type(uuids) ~= "table" then
		return false
	end
	for _, uuid in uuids :: { any } do
		local creature = if type(uuid) == "string" then data.Creatures[uuid] else nil
		if creature and creature.Paid then
			return true
		end
	end
	return false
end

-- Angebot einer Seite neu setzen. Setzt beide Bestätigungen zurück.
function TradeCore.setOffer(
	session: Session,
	userId: number,
	uuids: unknown,
	data: CreatureCore.Collection,
	now: number,
	busy: ((uuid: string) -> boolean)?
): (boolean, string?)
	local side = TradeCore.sides(session, userId)
	local list = cleanOffer(uuids)
	if not side or not list then
		return false, "Invalid"
	end
	local ok, reason = TradeCore.validateOffer(data, list, busy)
	if not ok then
		return false, reason
	end
	side.Offer = list
	resetConfirmations(session)
	session.ChangedAt = now
	session.ChangedBy = userId
	return true, nil
end

function TradeCore.setReady(session: Session, userId: number, ready: boolean, now: number): (boolean, string?)
	local side = TradeCore.sides(session, userId)
	if not side then
		return false, "Invalid"
	end
	if ready then
		if #session.A.Offer == 0 and #session.B.Offer == 0 then
			return false, "Empty"
		end
		-- kurz nach einer Änderung: erst hinsehen, dann bestätigen
		if now - session.ChangedAt < Trading.ChangeLock then
			return false, "Wait"
		end
		side.Ready = true
	else
		resetConfirmations(session)
	end
	return true, nil
end

-- Zweiter Schritt: geht nur, wenn beide bereit sind. Haben beide bestätigt, läuft der Countdown.
function TradeCore.confirm(session: Session, userId: number, now: number): (boolean, string?)
	local side = TradeCore.sides(session, userId)
	if not side then
		return false, "Invalid"
	end
	if not (session.A.Ready and session.B.Ready) then
		return false, "NotReady"
	end
	side.Confirmed = true
	if session.A.Confirmed and session.B.Confirmed and not session.CountdownEnd then
		session.CountdownEnd = now + Trading.Countdown
	end
	return true, nil
end

-- Könnte der Tausch jetzt stattfinden? (Besitz, Sperren, Platz auf beiden Seiten)
function TradeCore.check(
	session: Session,
	dataA: CreatureCore.Collection,
	dataB: CreatureCore.Collection,
	busy: ((uuid: string) -> boolean)?
): (boolean, string?)
	local giveA, giveB = session.A.Offer, session.B.Offer
	if #giveA == 0 and #giveB == 0 then
		return false, "Empty"
	end
	local okA, reasonA = TradeCore.validateOffer(dataA, giveA, busy)
	if not okA then
		return false, reasonA
	end
	local okB, reasonB = TradeCore.validateOffer(dataB, giveB, busy)
	if not okB then
		return false, reasonB
	end
	-- dieselbe Id auf beiden Seiten kann es nicht geben – wenn doch, stimmt etwas nicht
	for _, uuid in giveA do
		if dataB.Creatures[uuid] ~= nil then
			return false, "Conflict"
		end
	end
	for _, uuid in giveB do
		if dataA.Creatures[uuid] ~= nil then
			return false, "Conflict"
		end
	end
	if CreatureCore.count(dataA) - #giveA + #giveB > CreatureCore.slots(dataA) then
		return false, "FullA"
	end
	if CreatureCore.count(dataB) - #giveB + #giveA > CreatureCore.slots(dataB) then
		return false, "FullB"
	end
	return true, nil
end

local function brief(creature: CreatureCore.Creature): { Kind: string, Level: number, Nova: boolean? }
	return { Kind = creature.Kind, Level = creature.Level, Nova = creature.Nova }
end

-- Eine Seite eines Tauschs buchen. Wiederholbar: ein schon gebuchter Record ändert nichts.
function TradeCore.applySide(data: TradeData, record: Record, userId: number): boolean
	if data.AppliedTrades[record.Id] then
		return false
	end
	local gives, gets, other
	if record.A == userId then
		gives, gets, other = record.GiveA, record.GiveB, record.B
	elseif record.B == userId then
		gives, gets, other = record.GiveB, record.GiveA, record.A
	else
		return false
	end
	local entry: HistoryEntry = { Id = record.Id, At = record.At, With = other, Gave = {}, Got = {} }
	for uuid, creature in gives do
		CreatureCore.take(data, uuid)
		table.insert(entry.Gave, brief(creature))
	end
	for uuid, creature in gets do
		if data.Creatures[uuid] == nil and Creatures.ById[creature.Kind] then
			CreatureCore.grant(
				data,
				uuid,
				creature.Kind,
				"Trade",
				tostring(other),
				record.At,
				creature.Nova,
				creature.Level
			)
			-- aus einer Robux-Kapsel geschlüpft: der Vermerk wandert mit
			if creature.Paid then
				data.Creatures[uuid].Paid = true
			end
		end
		table.insert(entry.Got, brief(creature))
	end
	data.AppliedTrades[record.Id] = record.At
	table.insert(data.Trades, 1, entry)
	while #data.Trades > Trading.HistorySize do
		table.remove(data.Trades)
	end
	-- alte Buchungsvermerke ausdünnen (die ältesten zuerst)
	local ids = {}
	for id, at in data.AppliedTrades do
		table.insert(ids, { id, at })
	end
	if #ids > APPLIED_KEEP then
		table.sort(ids, function(a, b)
			return a[2] > b[2]
		end)
		for index = APPLIED_KEEP + 1, #ids do
			data.AppliedTrades[ids[index][1]] = nil
		end
	end
	return true
end

-- Den Record eines Tauschs bilden (prüft vorher alles). Bucht noch nichts.
function TradeCore.prepare(
	session: Session,
	dataA: CreatureCore.Collection,
	dataB: CreatureCore.Collection,
	now: number,
	busy: ((uuid: string) -> boolean)?
): (Record?, string?)
	local ok, reason = TradeCore.check(session, dataA, dataB, busy)
	if not ok then
		return nil, reason
	end
	local record: Record = {
		Id = session.Id,
		At = now,
		A = session.A.UserId,
		B = session.B.UserId,
		GiveA = {},
		GiveB = {},
	}
	for _, uuid in session.A.Offer do
		record.GiveA[uuid] = table.clone(dataA.Creatures[uuid])
	end
	for _, uuid in session.B.Offer do
		record.GiveB[uuid] = table.clone(dataB.Creatures[uuid])
	end
	return record, nil
end

-- Tausch ausführen: prüfen, dann beide Seiten buchen. Entweder alles oder nichts.
function TradeCore.execute(
	session: Session,
	dataA: TradeData,
	dataB: TradeData,
	now: number,
	busy: ((uuid: string) -> boolean)?
): (Record?, string?)
	if not (session.A.Confirmed and session.B.Confirmed) then
		return nil, "NotConfirmed"
	end
	local record, reason = TradeCore.prepare(session, dataA, dataB, now, busy)
	if not record then
		return nil, reason
	end
	TradeCore.applySide(dataA, record, record.A)
	TradeCore.applySide(dataB, record, record.B)
	return record, nil
end

-- Warnungen für eine Seite: sehr ungleicher Tausch, Supernova oder Saison-Wesen abgeben
function TradeCore.warnings(
	session: Session,
	dataA: CreatureCore.Collection,
	dataB: CreatureCore.Collection,
	userId: number
): { string }
	local mine, theirs = TradeCore.sides(session, userId)
	if not mine or not theirs then
		return {}
	end
	local myData = if mine == session.A then dataA else dataB
	local theirData = if mine == session.A then dataB else dataA
	local result = {}
	local give, get = 0, 0
	local nova, season = false, false
	for _, uuid in mine.Offer do
		local creature = myData.Creatures[uuid]
		if creature then
			give += CreatureCore.value(creature)
			nova = nova or creature.Nova == true
			local def = Creatures.ById[creature.Kind]
			season = season or (def ~= nil and def.Rarity == "Season")
		end
	end
	for _, uuid in theirs.Offer do
		local creature = theirData.Creatures[uuid]
		if creature then
			get += CreatureCore.value(creature)
		end
	end
	if give > 0 and give > get * Trading.UnevenFactor then
		table.insert(result, "Uneven")
	end
	if nova then
		table.insert(result, "Nova")
	end
	if season then
		table.insert(result, "Season")
	end
	return result
end

return table.freeze(TradeCore)
