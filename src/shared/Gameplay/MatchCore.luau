--!strict
-- Matchbildung (rein rechnerisch): aus den Einträgen einer Warteschlange werden Matches.
--   * nach Fähigkeit: zwei Einträge passen, wenn ihr Rating-Abstand im Fenster liegt; das
--     Fenster wächst mit der Wartezeit
--   * Parties bleiben zusammen (ein Eintrag = eine Party), in Team-Modi im selben Team
--   * wartet der Älteste zu lange, wird mit Bots aufgefüllt
-- Zahlen in Config.Arena.Queue. Die Warteschlange selbst (MemoryStore) führt der
-- QueueService der Lobby.

local Config = require(script.Parent.Parent.Config.Arena)

export type Ticket = {
	Id: string, -- eindeutig (UserId des Party-Leiters)
	Players: { number }, -- UserIds
	Rating: number, -- mittleres Skill-Rating der Party
	Since: number, -- Zeitpunkt des Beitritts (Serverzeit)
}

export type Match = {
	Tickets: { Ticket },
	Humans: number,
	Bots: number,
	Rating: number, -- mittleres Rating der Menschen
	Teams: { { Ticket } }?, -- Team-Modi: Aufteilung der Parties
}

local MatchCore = {}

-- Erlaubter Rating-Abstand nach dieser Wartezeit
function MatchCore.window(waited: number): number
	local queue = Config.Queue
	return math.min(queue.WindowMax, queue.Window + queue.WindowGrowth * math.max(0, waited))
end

-- Parties auf zwei Teams verteilen: jede Party bleibt zusammen, kein Team über teamSize,
-- möglichst gleiche Stärke. nil = passt nicht.
function MatchCore.split(tickets: { Ticket }, teamSize: number): { { Ticket } }?
	local order = table.clone(tickets)
	table.sort(order, function(a, b)
		if #a.Players ~= #b.Players then
			return #a.Players > #b.Players
		end
		return a.Rating > b.Rating
	end)
	local teams: { { Ticket } } = { {}, {} }
	local size = { 0, 0 }
	local strength = { 0, 0 }
	for _, ticket in order do
		local count = #ticket.Players
		-- das schwächere Team zuerst, sofern die Party dort noch Platz hat
		local first = if strength[1] <= strength[2] then 1 else 2
		local second = 3 - first
		local pick = if size[first] + count <= teamSize
			then first
			elseif size[second] + count <= teamSize then second
			else 0
		if pick == 0 then
			return nil
		end
		table.insert(teams[pick], ticket)
		size[pick] += count
		strength[pick] += ticket.Rating * count
	end
	return teams
end

local function summarize(group: { Ticket }, mode: Config.ModeDef): Match
	local humans, total = 0, 0
	for _, ticket in group do
		humans += #ticket.Players
		total += ticket.Rating * #ticket.Players
	end
	return {
		Tickets = group,
		Humans = humans,
		Bots = mode.Players - humans,
		Rating = if humans > 0 then total / humans else 0,
		Teams = if mode.TeamSize > 0 then MatchCore.split(group, mode.TeamSize) else nil,
	}
end

-- Matches aus einer Warteschlange bilden. Liefert die Matches und die Einträge, die
-- weiter warten.
function MatchCore.form(tickets: { Ticket }, now: number, mode: Config.ModeDef): ({ Match }, { Ticket })
	local order = table.clone(tickets)
	table.sort(order, function(a, b)
		return a.Since < b.Since
	end)
	local used: { [Ticket]: boolean } = {}
	local matches: { Match } = {}

	for _, anchor in order do
		if used[anchor] or #anchor.Players > mode.Players then
			continue
		end
		local group = { anchor }
		local size = #anchor.Players
		local waited = now - anchor.Since

		-- die passendsten zuerst
		local candidates = {}
		for _, other in order do
			if other ~= anchor and not used[other] then
				table.insert(candidates, other)
			end
		end
		table.sort(candidates, function(a, b)
			return math.abs(a.Rating - anchor.Rating) < math.abs(b.Rating - anchor.Rating)
		end)
		for _, other in candidates do
			if size >= mode.Players then
				break
			end
			local count = #other.Players
			local allowed = math.max(MatchCore.window(waited), MatchCore.window(now - other.Since))
			if size + count <= mode.Players and math.abs(other.Rating - anchor.Rating) <= allowed then
				table.insert(group, other)
				if mode.TeamSize > 0 and not MatchCore.split(group, mode.TeamSize) then
					table.remove(group)
				else
					size += count
				end
			end
		end

		if size >= mode.Players or (waited >= Config.Queue.FillAfter and size >= mode.MinHumans) then
			for _, ticket in group do
				used[ticket] = true
			end
			table.insert(matches, summarize(group, mode))
		end
	end

	local waiting = {}
	for _, ticket in order do
		if not used[ticket] then
			table.insert(waiting, ticket)
		end
	end
	return matches, waiting
end

-- Stärke der Bots für ein Match mit diesem mittleren Rating
function MatchCore.botLevel(rating: number): string
	local best, threshold = "Easy", -math.huge
	for id, from in Config.Queue.BotRating :: { [string]: number } do
		if rating >= from and from > threshold then
			best, threshold = id, from
		end
	end
	return best
end

return table.freeze(MatchCore)
