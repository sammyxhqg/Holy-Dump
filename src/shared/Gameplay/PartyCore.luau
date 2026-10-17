--!strict
-- Party-Regeln als reine Zustandslogik (ohne Roblox-Dienste): wer ist dabei, wer
-- leitet, wer ist bereit, welches Level ist gewählt. Arbeitet nur mit UserIds –
-- der PartyService (Server) hängt Spieler, Speicher und Remotes daran; der Client
-- bekommt denselben Zustand zur Anzeige. Dadurch lässt sich alles ohne echte
-- Mitspieler prüfen.

local Config = require(script.Parent.Parent.Config.Party)

export type Member = {
	UserId: number,
	Name: string,
	Slot: number, -- Platz 1..4, bestimmt die Sternfarbe; bleibt über Teleports gleich
	Online: boolean, -- gerade auf dem Server der Party
	Ready: boolean,
	OfflineSince: number?, -- os.time(), seit wann die Verbindung fehlt
}

export type Party = {
	Id: string,
	Leader: number,
	Members: { Member },
	Selected: string?, -- vom Leiter gewähltes Level (Bereit-Abfrage läuft)
	CountdownEnd: number?, -- Serverzeit (workspace:GetServerTimeNow), zu der es losgeht
	Host: string, -- JobId des Servers, auf dem die Party gerade ist ("" = keiner)
	Where: string, -- "Lobby" | "Level"
	Code: string?, -- Zugangscode des reservierten Level-Servers (für den Wiederbeitritt)
	LevelId: string?, -- Level, das die Party gerade spielt
	Lobby: string?, -- JobId des Lobby-Servers, aus dem die Party ins Level gereist ist
}

local PartyCore = {}

function PartyCore.find(party: Party, userId: number): Member?
	for _, member in party.Members do
		if member.UserId == userId then
			return member
		end
	end
	return nil
end

local function freeSlot(party: Party): number?
	for slot = 1, Config.MaxSize do
		local taken = false
		for _, member in party.Members do
			if member.Slot == slot then
				taken = true
				break
			end
		end
		if not taken then
			return slot
		end
	end
	return nil
end

function PartyCore.create(id: string, leaderId: number, name: string, host: string): Party
	return {
		Id = id,
		Leader = leaderId,
		Members = { { UserId = leaderId, Name = name, Slot = 1, Online = true, Ready = false } },
		Selected = nil,
		CountdownEnd = nil,
		Host = host,
		Where = "Lobby",
		Code = nil,
		LevelId = nil,
		Lobby = nil,
	}
end

function PartyCore.isFull(party: Party): boolean
	return #party.Members >= Config.MaxSize
end

function PartyCore.onlineCount(party: Party): number
	local count = 0
	for _, member in party.Members do
		if member.Online then
			count += 1
		end
	end
	return count
end

-- Auswahl und Bereit-Status zurücksetzen (wenn sich die Besetzung ändert)
function PartyCore.clearSelection(party: Party)
	party.Selected = nil
	party.CountdownEnd = nil
	for _, member in party.Members do
		member.Ready = false
	end
end

function PartyCore.add(party: Party, userId: number, name: string): (boolean, string?)
	if PartyCore.find(party, userId) then
		return false, "party.error.already"
	end
	local slot = freeSlot(party)
	if not slot then
		return false, "party.error.full"
	end
	table.insert(party.Members, { UserId = userId, Name = name, Slot = slot, Online = true, Ready = false })
	PartyCore.clearSelection(party)
	return true, nil
end

-- Die Leitung geht an das dienstälteste Mitglied, das online ist
local function passLeadership(party: Party)
	for _, member in party.Members do
		if member.Online then
			party.Leader = member.UserId
			return
		end
	end
	local first = party.Members[1]
	if first then
		party.Leader = first.UserId
	end
end

-- Entfernt ein Mitglied. Zweiter Rückgabewert: die Party ist jetzt leer.
function PartyCore.remove(party: Party, userId: number): (boolean, boolean)
	for index, member in party.Members do
		if member.UserId == userId then
			table.remove(party.Members, index)
			if party.Leader == userId then
				passLeadership(party)
			end
			PartyCore.clearSelection(party)
			return true, #party.Members == 0
		end
	end
	return false, #party.Members == 0
end

function PartyCore.promote(party: Party, by: number, target: number): (boolean, string?)
	if party.Leader ~= by then
		return false, "party.error.notLeader"
	end
	local member = PartyCore.find(party, target)
	if not member or not member.Online or target == by then
		return false, "party.error.notMember"
	end
	party.Leader = target
	PartyCore.clearSelection(party)
	return true, nil
end

function PartyCore.kick(party: Party, by: number, target: number): (boolean, string?)
	if party.Leader ~= by then
		return false, "party.error.notLeader"
	end
	if target == by or not PartyCore.find(party, target) then
		return false, "party.error.notMember"
	end
	PartyCore.remove(party, target)
	return true, nil
end

-- Verbindung verloren / wieder da. Der Leiter gibt die Leitung ab, wenn er weg ist.
function PartyCore.setOnline(party: Party, userId: number, online: boolean, now: number)
	local member = PartyCore.find(party, userId)
	if not member or member.Online == online then
		return
	end
	member.Online = online
	member.Ready = false
	member.OfflineSince = if online then nil else now
	if not online then
		if party.Leader == userId then
			passLeadership(party)
		end
		-- eine laufende Bereit-Abfrage gilt für die neue Besetzung nicht mehr
		PartyCore.clearSelection(party)
	end
end

-- Wirft Mitglieder hinaus, die zu lange weg sind. Liefert deren UserIds.
function PartyCore.prune(party: Party, now: number): { number }
	local removed = {}
	for index = #party.Members, 1, -1 do
		local member = party.Members[index]
		if not member.Online and now - (member.OfflineSince or now) > Config.OfflineGrace then
			table.insert(removed, member.UserId)
			table.remove(party.Members, index)
		end
	end
	if #removed > 0 and not PartyCore.find(party, party.Leader) then
		passLeadership(party)
	end
	return removed
end

-- Der Leiter wählt ein Level (nil = Auswahl zurücknehmen). Er selbst gilt als bereit.
function PartyCore.select(party: Party, by: number, levelId: string?): (boolean, string?)
	if party.Leader ~= by then
		return false, "party.error.notLeader"
	end
	PartyCore.clearSelection(party)
	party.Selected = levelId
	if levelId then
		local leader = PartyCore.find(party, by)
		if leader then
			leader.Ready = true
		end
	end
	return true, nil
end

function PartyCore.setReady(party: Party, userId: number, ready: boolean): (boolean, string?)
	local member = PartyCore.find(party, userId)
	if not member or not member.Online then
		return false, "party.error.notMember"
	end
	if not party.Selected then
		return false, "party.error.nothingSelected"
	end
	if userId == party.Leader then
		return true, nil -- der Leiter ist mit seiner Auswahl bereit
	end
	member.Ready = ready
	if not ready then
		party.CountdownEnd = nil
	end
	return true, nil
end

-- Sind alle, die online sind, bereit?
function PartyCore.allReady(party: Party): boolean
	if not party.Selected then
		return false
	end
	for _, member in party.Members do
		if member.Online and not member.Ready then
			return false
		end
	end
	return true
end

-- Für Speicher und Client: nur einfache Werte
function PartyCore.serialize(party: Party): { [string]: any }
	local members = {}
	for index, member in party.Members do
		members[index] = {
			UserId = member.UserId,
			Name = member.Name,
			Slot = member.Slot,
			Online = member.Online,
			Ready = member.Ready,
			OfflineSince = member.OfflineSince,
		}
	end
	return {
		Id = party.Id,
		Leader = party.Leader,
		Members = members,
		Selected = party.Selected,
		CountdownEnd = party.CountdownEnd,
		Host = party.Host,
		Where = party.Where,
		Code = party.Code,
		LevelId = party.LevelId,
		Lobby = party.Lobby,
	}
end

-- Aus dem Speicher: prüft Typen, unbrauchbare Einträge fallen weg (nil = kaputt)
function PartyCore.deserialize(raw: any): Party?
	if type(raw) ~= "table" or type(raw.Id) ~= "string" or type(raw.Members) ~= "table" then
		return nil
	end
	local members: { Member } = {}
	local slots: { [number]: boolean } = {}
	local users: { [number]: boolean } = {} -- (niemand zweimal)
	for _, entry in raw.Members do
		if
			type(entry) == "table"
			and type(entry.UserId) == "number"
			and type(entry.Slot) == "number"
			and entry.Slot >= 1
			and entry.Slot <= Config.MaxSize
			and not slots[entry.Slot]
			and not users[entry.UserId]
			and #members < Config.MaxSize
		then
			slots[entry.Slot] = true
			users[entry.UserId] = true
			table.insert(members, {
				UserId = entry.UserId,
				Name = if type(entry.Name) == "string" then entry.Name else "?",
				Slot = entry.Slot,
				Online = entry.Online == true,
				Ready = entry.Ready == true,
				OfflineSince = if type(entry.OfflineSince) == "number" then entry.OfflineSince else nil,
			})
		end
	end
	if #members == 0 then
		return nil
	end
	local party: Party = {
		Id = raw.Id,
		Leader = if type(raw.Leader) == "number" then raw.Leader else members[1].UserId,
		Members = members,
		Selected = if type(raw.Selected) == "string" then raw.Selected else nil,
		CountdownEnd = if type(raw.CountdownEnd) == "number" then raw.CountdownEnd else nil,
		Host = if type(raw.Host) == "string" then raw.Host else "",
		Where = if raw.Where == "Level" then "Level" else "Lobby",
		Code = if type(raw.Code) == "string" then raw.Code else nil,
		LevelId = if type(raw.LevelId) == "string" then raw.LevelId else nil,
		Lobby = if type(raw.Lobby) == "string" then raw.Lobby else nil,
	}
	if not PartyCore.find(party, party.Leader) then
		party.Leader = members[1].UserId
	end
	return party
end

return table.freeze(PartyCore)
