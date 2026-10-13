--!strict
-- Wegenetz einer Arena-Map für die Bots. Die Bau-Skripte (tools/studio/arena) legen es an:
-- jedes Teil mit dem Attribut Node (Nummer) ist ein Knoten – der Punkt, an dem eine Figur
-- steht –, Links ("2,3,7") nennt die Knoten, zu denen man von dort laufen oder springen kann.
--
-- Knoten können auf beweglichen oder verschwindenden Plattformen liegen; das Netz rechnet
-- ihre Lage wie der Client aus der Serverzeit (PlatformController):
--   MovingPlatform  Offset, Period, Phase      Blinker  Period, Phase, OnTime
-- Dazu trägt der Knoten das Attribut Platform = "Mover" | "Blinker" und dieselben Werte.
-- Gone = true am Teil: die Plattform gibt es gerade nicht (Letzter Stern).
--   Top      der Standpunkt liegt so weit über der Mitte des Teils (Knoten, die selbst die
--            Plattform sind, z. B. die Kacheln von Letzter Stern)
--   Surface  Knoten mit derselben Nummer liegen auf derselben festen Fläche: dazwischen
--            wird gelaufen, nicht gesprungen – egal wie weit

export type Node = {
	Id: number,
	Part: BasePart,
	Base: Vector3, -- Ruhelage
	Links: { number },
	Surface: number, -- 0 = eigene Fläche
	Platform: string?,
	Offset: Vector3,
	Period: number,
	Phase: number,
	OnTime: number,
}

export type Graph = {
	Nodes: { [number]: Node },
	Count: number,
}

local Nav = {}

local function numbers(text: unknown): { number }
	local list = {}
	if type(text) == "string" then
		for item in string.gmatch(text, "[^,]+") do
			local value = tonumber(item)
			if value then
				table.insert(list, value)
			end
		end
	end
	return list
end

function Nav.load(level: Instance): Graph
	local nodes: { [number]: Node } = {}
	local count = 0
	for _, item in level:GetDescendants() do
		local id = item:GetAttribute("Node")
		if item:IsA("BasePart") and type(id) == "number" then
			local offset = item:GetAttribute("Offset")
			local top = item:GetAttribute("Top")
			nodes[id] = {
				Id = id,
				Part = item,
				Base = item.Position + Vector3.new(0, if type(top) == "number" then top else 0, 0),
				Links = numbers(item:GetAttribute("Links")),
				Surface = (item:GetAttribute("Surface") :: number?) or 0,
				Platform = item:GetAttribute("Platform") :: string?,
				Offset = if typeof(offset) == "Vector3" then offset else Vector3.zero,
				Period = (item:GetAttribute("Period") :: number?) or 4,
				Phase = (item:GetAttribute("Phase") :: number?) or 0,
				OnTime = (item:GetAttribute("OnTime") :: number?) or 0.5,
			}
			count += 1
		end
	end
	return { Nodes = nodes, Count = count }
end

-- Wo der Knoten zur Zeit t (Serverzeit) liegt
function Nav.position(node: Node, t: number): Vector3
	if node.Platform == "Mover" then
		local w = 2 * math.pi / node.Period
		return node.Base + node.Offset * (0.5 + 0.5 * math.sin(t * w + node.Phase * 2 * math.pi))
	end
	return node.Base
end

-- Kann man zur Zeit t auf dem Knoten stehen?
function Nav.solid(node: Node, t: number): boolean
	if not node.Part.Parent or node.Part:GetAttribute("Gone") == true then
		return false
	end
	if node.Platform == "Blinker" then
		local cycle = (t / node.Period + node.Phase) % 1
		return cycle < node.OnTime
	end
	return true
end

-- Wie lange bleibt der Knoten ab t noch stehen? (nur blinkende Plattformen haben eine Frist)
function Nav.remaining(node: Node, t: number): number
	if node.Platform ~= "Blinker" then
		return math.huge
	end
	local cycle = (t / node.Period + node.Phase) % 1
	return if cycle < node.OnTime then (node.OnTime - cycle) * node.Period else 0
end

-- Kürzester Weg (über möglichst wenige Knoten) von a nach b; usable filtert Knoten heraus.
-- Liefert die Knoten nach a bis einschließlich b – oder nil.
function Nav.path(graph: Graph, from: number, to: number, usable: ((node: Node) -> boolean)?): { number }?
	if from == to then
		return {}
	end
	local previous: { [number]: number } = { [from] = from }
	local queue = { from }
	local head = 1
	while head <= #queue do
		local current = queue[head]
		head += 1
		local node = graph.Nodes[current]
		if node then
			for _, nextId in node.Links do
				local nextNode = graph.Nodes[nextId]
				if
					nextNode
					and previous[nextId] == nil
					and (not usable or nextId == to or usable(nextNode))
				then
					previous[nextId] = current
					if nextId == to then
						local path = {}
						local step = to
						while step ~= from do
							table.insert(path, 1, step)
							step = previous[step]
						end
						return path
					end
					table.insert(queue, nextId)
				end
			end
		end
	end
	return nil
end

-- Nächster Knoten zu einem Punkt (usable filtert)
function Nav.nearest(graph: Graph, position: Vector3, usable: ((node: Node) -> boolean)?): Node?
	local best: Node? = nil
	local bestDistance = math.huge
	for _, node in graph.Nodes do
		if not usable or usable(node) then
			local distance = (node.Base - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = node, distance
			end
		end
	end
	return best
end

return table.freeze(Nav)
