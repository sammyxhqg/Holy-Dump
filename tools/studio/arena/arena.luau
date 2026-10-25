-- Starfall – Baukasten für Arena-Maps (Studio, Edit-Mode, per Studio-MCP).
-- Setzt auf dem Level-Baukasten (levels/kit.luau) auf und ergänzt, was nur die Arena braucht:
-- Startplätze, Wegenetz der Bots, Podest, Tribünen mit Zuschauern, Schuss-Stationen,
-- Kamerafahrt der Vorstellung. Was eine Map dem Spiel liefern muss, steht in README.md
-- (dieser Ordner).
--
--   local Arena = require(<dieses Modul>)(Kit, Track)
--   local a = Arena.new("Moon_Plateau", { SeaColor = ..., SeaBase = ... })
--   ... bauen (a.b ist der Level-Baukasten) ...
--   return a:finish()                 -- legt die Map in ServerStorage.ArenaMaps ab
--
-- Wegenetz: jeder Knoten ist ein Punkt, an dem eine Figur steht. a:node hängt den neuen
-- Knoten an den zuletzt gesetzten (eine Kette); Plattformen, die über den Baukasten gesetzt
-- werden (platform, mover, blinker, faller, rotor, bouncer), bekommen ihren Knoten von selbst.
-- Bodenstücke (Inseln) haben einen Knoten am Eintritt und einen am Austritt; dazwischen
-- laufen die Bots (gleiches Attribut Surface), sonst springen sie.

return function(Kit, _Track)
	local CollectionService = game:GetService("CollectionService")
	local ServerStorage = game:GetService("ServerStorage")

	local Arena = {}
	Arena.__index = Arena

	local STAND_HEIGHT = 3.2 -- Körpermitte einer Figur über dem Boden (wie ArenaService)
	local RIM = 3.2 -- so weit vom Rand einer Insel stehen ihre Knoten
	local REACH = 23 -- weiter sollte kein Sprung im Wegenetz sein (Sprint und voller Sprung)
	local HALF = { S = 7.6, M = 12.3, L = 18.9 }

	-- Bunte Zuschauer: Körper und Fähnchen (Tokens AcFanBody / AcFanFlag)
	local FAN_BODIES = {
		Color3.fromRGB(255, 214, 92),
		Color3.fromRGB(255, 150, 190),
		Color3.fromRGB(128, 214, 255),
		Color3.fromRGB(164, 236, 160),
		Color3.fromRGB(206, 170, 255),
		Color3.fromRGB(255, 176, 120),
	}
	local FAN_FLAGS = {
		Color3.fromRGB(255, 96, 96),
		Color3.fromRGB(92, 170, 255),
		Color3.fromRGB(255, 226, 110),
		Color3.fromRGB(255, 255, 255),
	}
	-- Ränge der Tribünen im Modell: { Höhe der Sitzfläche, Abstand nach vorn (+Z) }
	local STANDS = {
		ArenaStandS = { HalfWidth = 8.3, Tiers = { { 1.5, 2.8 }, { 3.0, 0.2 }, { 4.5, -2.4 } } },
		ArenaStandL = {
			HalfWidth = 17.3,
			Tiers = { { 1.5, 4.5 }, { 3.0, 2.3 }, { 4.5, 0.1 }, { 6.0, -2.1 }, { 7.5, -4.3 } },
		},
	}

	local function rot(deg: number?): CFrame
		return CFrame.Angles(0, math.rad(deg or 0), 0)
	end

	local function flat(v: Vector3): Vector3
		return Vector3.new(v.X, 0, v.Z)
	end

	local function marker(name: string, cframe: CFrame, parent: Instance, size: Vector3?): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size or Vector3.new(1, 0.2, 1)
		part.CFrame = cframe
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.CastShadow = false
		part.Parent = parent
		return part
	end
	Arena.marker = marker

	local function folder(name: string, parent: Instance): Folder
		local created = Instance.new("Folder")
		created.Name = name
		created.Parent = parent
		return created
	end

	-- options: VoidHeight, Sea ("Clouds" | "None"), SeaColor, SeaBase, Tint (Token -> Farbe),
	-- TwoWay (Verbindungen gelten in beide Richtungen – Standard in der Arena 2.0)
	function Arena.new(name: string, options: { [string]: any }?)
		local o = options or {}
		local self = setmetatable({}, Arena)
		self.name = name
		self.b = Kit.new(name, {
			VoidHeight = o.VoidHeight or -45,
			Tint = o.Tint,
			-- Sea = "None": kein Wolkenmeer (z. B. im Weltall)
			Ground = { Sea = o.Sea or "Clouds", SeaColor = o.SeaColor, SeaBase = o.SeaBase },
		})
		self.model = self.b.model
		self.nav = folder("Nav", self.model)
		self.b.folders.Nav = self.nav
		self.twoWay = o.TwoWay ~= false
		self.nodes = {} -- Nummer -> { Part, Position, Links }
		self.count = 0
		self.surfaces = 0
		self.last = nil -- Knoten, an die der nächste anschließt
		self.ground = nil -- Insel, deren Austritt noch fehlt
		self.stands = 0
		self.fans = 0
		self.random = Random.new(#name * 977)

		-- Plattformen aus dem Baukasten bekommen ihren Knoten von selbst
		local a = self
		local b = self.b
		b.stardust = function() end -- kein Sternenstaub in der Arena
		b.platform = function(kit, platformName, position, platformOptions)
			local result = Kit.platform(kit, platformName, position, platformOptions)
			a:node(position)
			return result
		end
		b.mover = function(kit, platformName, position, offset, period, phase, platformOptions)
			Kit.mover(kit, platformName, position, offset, period, phase, platformOptions)
			a:node(
				position,
				{ Platform = "Mover", Offset = offset, Period = period or 4, Phase = phase or 0 }
			)
		end
		b.blinker = function(kit, platformName, position, period, phase, onTime, platformOptions)
			Kit.blinker(kit, platformName, position, period, phase, onTime, platformOptions)
			a:node(position, { Platform = "Blinker", Period = period, Phase = phase, OnTime = onTime or 0.6 })
		end
		b.faller = function(kit, platformName, position, delay, respawn, platformOptions)
			Kit.faller(kit, platformName, position, delay, respawn, platformOptions)
			a:node(position)
		end
		b.rotor = function(kit, platformName, position, speed, platformOptions)
			Kit.rotor(kit, platformName, position, speed, platformOptions)
			a:node(position)
		end
		b.bouncer = function(kit, platformName, top, height, platformOptions)
			Kit.bouncer(kit, platformName, top, height, platformOptions)
			a:node(top)
		end
		return self
	end

	---------------------------------------------------------------------------
	-- Wegenetz
	---------------------------------------------------------------------------

	function Arena:link(from: number, to: number, both: boolean?)
		local links = self.nodes[from].Links
		if not table.find(links, to) then
			table.insert(links, to)
		end
		if both or (both == nil and self.twoWay) then
			local back = self.nodes[to].Links
			if not table.find(back, from) then
				table.insert(back, from)
			end
		end
	end

	function Arena:register(part: BasePart, position: Vector3, props: { [string]: any }?, from: any): number
		self.count += 1
		local id = self.count
		part:SetAttribute("Node", id)
		for key, value in props or {} do
			part:SetAttribute(key, value)
		end
		self.nodes[id] = { Part = part, Position = position, Links = {} }
		local sources = if from == nil then self.last else from
		if type(sources) == "number" then
			sources = { sources }
		end
		for _, source in sources or {} do
			self:link(source, id)
		end
		self.last = { id }
		return id
	end

	-- Neuer Knoten. from: nil = an den letzten anschließen, false = frei, sonst Nummer(n).
	function Arena:node(position: Vector3, props: { [string]: any }?, from: any): number
		if from == nil and self.ground then
			self:leaveGround(position)
		end
		return self:register(
			marker("Node" .. (self.count + 1), CFrame.new(position), self.nav),
			position,
			props,
			from
		)
	end

	-- Ein vorhandenes Teil ist selbst der Knoten (Kacheln von Letzter Stern): top = Standhöhe
	-- über der Mitte des Teils
	function Arena:nodeOn(part: BasePart, top: number, props: { [string]: any }?, from: any): number
		part:SetAttribute("Top", top)
		return self:register(part, part.Position + Vector3.new(0, top, 0), props, from)
	end

	function Arena:set(id: number, key: string, value: any)
		self.nodes[id].Part:SetAttribute(key, value)
	end

	function Arena:lastPosition(): Vector3?
		local last = self.last
		if not last or #last == 0 then
			return nil
		end
		local sum = Vector3.zero
		for _, id in last do
			sum += self.nodes[id].Position
		end
		return sum / #last
	end

	-- Insel betreten: Knoten am Rand zur Seite, von der man kommt
	function Arena:enterGround(center: Vector3, half: number, props: { [string]: any }?): number
		self:leaveGround(center)
		self.surfaces += 1
		local previous = self:lastPosition()
		local spot = center
		if previous and flat(previous - center).Magnitude > 1 then
			spot = center + flat(previous - center).Unit * math.max(0, half - RIM)
		end
		local attributes = table.clone(props or {})
		attributes.Surface = self.surfaces
		local entry = self:node(spot, attributes)
		self.ground = { Center = center, Half = half, Surface = self.surfaces, Entry = entry }
		return entry
	end

	-- Insel verlassen: Knoten am Rand in Richtung toward (nur wenn er nicht am Eintritt läge)
	function Arena:leaveGround(toward: Vector3)
		local ground = self.ground
		if not ground then
			return
		end
		self.ground = nil
		local away = flat(toward - ground.Center)
		if away.Magnitude < 1 then
			return
		end
		local spot = ground.Center + away.Unit * math.max(0, ground.Half - RIM)
		if (spot - self.nodes[ground.Entry].Position).Magnitude < 3 then
			return
		end
		self:node(spot, { Surface = ground.Surface }, ground.Entry)
	end

	---------------------------------------------------------------------------
	-- Startplätze, Zuschauerplätze der Spieler, Podest
	---------------------------------------------------------------------------

	-- Startplatz: floor = Punkt auf dem Boden, facing = Blickrichtung
	function Arena:spawn(slot: number, floor: Vector3, facing: Vector3, team: number?)
		local spot = floor + Vector3.new(0, STAND_HEIGHT, 0)
		local part =
			marker("Spawn" .. slot, CFrame.lookAt(spot, spot + flat(facing)), self.b.folders.Gameplay)
		part:SetAttribute("ArenaSpawn", slot)
		if team then
			part.Name = `Spawn{team}_{slot}`
			part:SetAttribute("Team", team)
		end
	end

	-- Platz, an dem eine Figur nach ihrem Lauf steht und zuschaut
	function Arena:stand(floor: Vector3, facing: Vector3)
		self.stands += 1
		local spot = floor + Vector3.new(0, STAND_HEIGHT, 0)
		local part =
			marker("Stand" .. self.stands, CFrame.lookAt(spot, spot + flat(facing)), self.b.folders.Gameplay)
		part:SetAttribute("ArenaStand", self.stands)
	end

	-- Siegerpodest: floor = Bodenmitte, facing = wohin die Sieger schauen
	function Arena:podium(floor: Vector3, facing: Vector3)
		local look = flat(facing).Unit
		-- (Vorderseite der Modelle ist +Z)
		local frame = CFrame.lookAt(floor, floor - look)
		self.b:asset("ArenaPodium", frame, self.b.folders.Ground)
		for _, block in { { 0, 3, 5 }, { -5.2, 2, 5 }, { 5.2, 1, 5 } } do
			self.b:collider(
				Enum.PartType.Block,
				Vector3.new(block[3], block[2], 4.8),
				frame * CFrame.new(block[1], block[2] / 2, 0)
			)
		end
		local part = marker("Podium", frame, self.b.folders.Gameplay)
		part:SetAttribute("ArenaPodium", true)
		self.b:light(floor + Vector3.new(0, 9, 0) - look * 3, Color3.fromRGB(255, 232, 170), 26, 1.3)
		-- Pokal der Sternenarena 2.0 hinter dem Podest (falls importiert)
		if self.b.templates.Ar2Trophy then
			self.b:asset("Ar2Trophy", frame * CFrame.new(0, 0, -5.5), self.b.folders.Deco)
		end
	end

	---------------------------------------------------------------------------
	-- Tribünen, Zuschauer, Schmuck
	---------------------------------------------------------------------------

	-- Tribüne ("ArenaStandS" | "ArenaStandL"): floor = Mitte der Grundfläche, toward = dorthin
	-- schauen die Ränge. fill = Anteil besetzter Plätze.
	function Arena:grandstand(name: string, floor: Vector3, toward: Vector3, fill: number?)
		local shape = STANDS[name]
		local look = flat(toward - floor).Unit
		local frame = CFrame.lookAt(floor, floor - look)
		local stand = self.b:asset(name, frame, self.b.folders.Deco)
		local random = self.random
		local fans = self.b.folders.Fans or folder("Fans", self.model)
		self.b.folders.Fans = fans
		for _, tier in shape.Tiers do
			local x = -shape.HalfWidth + random:NextNumber(0.4, 1.6)
			while x < shape.HalfWidth - 0.6 do
				if random:NextNumber() < (fill or 0.75) then
					local kind = ({ "StarFanA", "StarFanB", "StarFanC" })[random:NextInteger(1, 3)]
					local fan = self.b:asset(
						kind,
						frame
							* CFrame.new(x, tier[1], tier[2] + random:NextNumber(-0.35, 0.35))
							* rot(random:NextNumber(-18, 18)),
						fans,
						random:NextNumber(0.9, 1.15)
					)
					local body = FAN_BODIES[random:NextInteger(1, #FAN_BODIES)]
					local flag = FAN_FLAGS[random:NextInteger(1, #FAN_FLAGS)]
					for _, part in fan:GetDescendants() do
						if part:IsA("BasePart") then
							part.CastShadow = false
							part.CanCollide = false
							part.CanQuery = false
							part.CanTouch = false
							if part.Name == "AcFanBody" then
								part.Color = body
							elseif part.Name == "AcFanFlag" then
								part.Color = flag
							end
						end
					end
					-- der Client lässt sie hüpfen und jubeln (ArenaController)
					CollectionService:AddTag(fan, "SF_ArenaFan")
					fan:SetAttribute("Phase", random:NextNumber())
					self.fans += 1
				end
				x += random:NextNumber(2.2, 3.1)
			end
		end
		return stand
	end

	-- Scheinwerfer auf eigenem Felsen: leuchtet auf target, der Lichtkegel schwenkt im Spiel
	function Arena:spotlight(floor: Vector3, target: Vector3, color: Color3)
		local look = flat(target - floor).Unit
		local frame = CFrame.lookAt(floor, floor - look)
		local model = self.b:asset("ArenaSpotlight", frame, self.b.folders.Deco)
		local head = floor + Vector3.new(0, 8.2, 0) + look * 0.8
		local length = (target - head).Magnitude
		local beam = Instance.new("Part")
		beam.Name = "Beam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(length, 2.6, 2.6)
		-- (Zylinder liegen entlang X)
		beam.CFrame = CFrame.lookAt(head, target)
			* CFrame.new(0, 0, -length / 2)
			* CFrame.Angles(0, math.rad(90), 0)
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Material = Enum.Material.Neon
		beam.Color = color
		beam.Transparency = 0.95
		beam.Parent = model
		CollectionService:AddTag(beam, "SF_ArenaBeam")
		beam:SetAttribute("Origin", head)
		beam:SetAttribute("Target", target)
		beam:SetAttribute("Phase", self.random:NextNumber())
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "AcSpotGlow" then
				part.Color = color
				local light = Instance.new("SpotLight")
				light.Face = Enum.NormalId.Front
				light.Color = color
				light.Range = 60
				light.Angle = 40
				light.Brightness = 2
				light.Shadows = false
				light.Parent = part
			end
		end
	end

	-- Bannermast in der Farbe der Map (oder eines Teams)
	function Arena:banner(floor: Vector3, toward: Vector3, color: Color3)
		local look = flat(toward - floor)
		local frame = if look.Magnitude > 0.1
			then CFrame.lookAt(floor, floor - look.Unit)
			else CFrame.new(floor)
		local model = self.b:asset("ArenaBannerPole", frame, self.b.folders.Deco)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "AcBanner" then
				part.Color = color
			end
		end
		return model
	end

	-- Wimpelkette zwischen zwei Punkten (16 lang; kürzere Strecken stauchen sie)
	function Arena:pennants(from: Vector3, to: Vector3, color: Color3?)
		local span = to - from
		local mid = (from + to) / 2
		local model = self.b:asset(
			"ArenaPennants",
			CFrame.lookAt(mid, mid + Vector3.new(-span.Z, 0, span.X)),
			self.b.folders.Deco
		)
		Kit.stretch(model, Vector3.new(span.Magnitude / 16, 1, 1))
		if color then
			local index = 0
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") and part.Name == "AcPennant" then
					index += 1
					part.Color = color
				end
			end
		end
	end

	-- Teile eines Modells nach Token umfärben
	function Arena.tint(model: Instance, colors: { [string]: Color3 })
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and colors[part.Name] then
				part.Color = colors[part.Name]
			end
		end
	end

	---------------------------------------------------------------------------
	-- Sternbilder: Schuss-Stationen
	---------------------------------------------------------------------------

	-- Sternpunkt auf Sockel; floor = Fuß des Sockels
	function Arena:starPoint(floor: Vector3, id: string)
		self.b:starPoint(floor + Vector3.new(0, 4.5, 0), id)
	end

	-- Drei Sternpunkte: offen gezeichnet (hinten – Spitze – hinten) ein Pfeil, der von der
	-- Spitze in Richtung direction fliegt; geschlossen ein Schild über der Station.
	-- Rückgabe: die Punkte in Schussreihenfolge ("a,b,c") für das Knoten-Attribut Arrow.
	function Arena:station(
		prefix: string,
		tip: Vector3,
		direction: Vector3,
		depth: number?,
		width: number?
	): string
		local forward = flat(direction).Unit
		local side = Vector3.new(-forward.Z, 0, forward.X)
		local back = tip - forward * (depth or 7)
		local ids = { prefix .. "a", prefix .. "t", prefix .. "c" }
		self:starPoint(back + side * (width or 4), ids[1])
		self:starPoint(tip, ids[2])
		self:starPoint(back - side * (width or 4), ids[3])
		return table.concat(ids, ",")
	end

	-- Station mit zwei Schussrichtungen: p0 hinten, t1 und t2 vorn. Pfeil 1 (p0 – t1 – t2)
	-- fliegt von t1 aus von der Mitte zwischen p0 und t2 weg, Pfeil 2 entsprechend von t2.
	function Arena:stationDual(prefix: string, p0: Vector3, t1: Vector3, t2: Vector3): (string, string)
		local ids = { prefix .. "p", prefix .. "l", prefix .. "r" }
		self:starPoint(p0, ids[1])
		self:starPoint(t1, ids[2])
		self:starPoint(t2, ids[3])
		return `{ids[1]},{ids[2]},{ids[3]}`, `{ids[1]},{ids[3]},{ids[2]}`
	end

	---------------------------------------------------------------------------
	-- Sternenarena 2.0: Startplätze, Wegenetz auf offenen Flächen, Kamerafahrt
	---------------------------------------------------------------------------

	-- Acht (count) Startplätze im Kreis um center, alle schauen zur Mitte (jeder für sich).
	-- team: optional für Team-Modi (dann Plätze 1..count dieses Teams). phase dreht den Kreis.
	function Arena:spawnRing(center: Vector3, radius: number, count: number?, team: number?, phase: number?)
		local n = count or 8
		for slot = 1, n do
			local angle = (slot - 1) / n * math.pi * 2 + (phase or 0)
			local floor = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
			self:spawn(slot, floor, center - floor, team)
		end
	end

	-- Startplätze eines Teams in einer Reihe: center = Mitte der Reihe (Boden), toward =
	-- Blickrichtung (zum Gegner), spacing = Abstand (Standard 4.6), count = 4
	function Arena:teamSpawns(
		team: number,
		center: Vector3,
		toward: Vector3,
		spacing: number?,
		count: number?
	)
		local look = flat(toward).Unit
		local side = Vector3.new(-look.Z, 0, look.X)
		local n = count or 4
		for slot = 1, n do
			self:spawn(slot, center + side * ((slot - (n + 1) / 2) * (spacing or 4.6)), look, team)
		end
	end

	-- Wegenetz als Raster auf einer festen, ebenen Fläche (Spielfeld, Insel): alle Knoten
	-- bekommen dieselbe Surface (Bots laufen dazwischen) und sind mit ihren Nachbarn (auch
	-- schräg) in beide Richtungen verbunden. center = Bodenmitte, size = Ausdehnung (X, Z),
	-- spacing = Rasterabstand, keep(position) -> boolean lässt Löcher (z. B. ein Tor) aus,
	-- props = zusätzliche Attribute an jedem Knoten, rotY dreht das Raster.
	-- Rückgabe: Liste der Knoten-Nummern und die Surface-Nummer.
	function Arena:navGrid(
		center: Vector3,
		size: Vector2,
		spacing: number,
		keep: ((position: Vector3) -> boolean)?,
		props: { [string]: any }?,
		rotY: number?
	): ({ number }, number)
		self:leaveGround(center)
		self.surfaces += 1
		local surface = self.surfaces
		local frame = CFrame.new(center) * rot(rotY)
		local nx = math.max(1, math.floor(size.X / spacing + 0.5))
		local nz = math.max(1, math.floor(size.Y / spacing + 0.5))
		local grid: { [number]: { [number]: number } } = {}
		local ids = {}
		for ix = 0, nx do
			grid[ix] = {}
			for iz = 0, nz do
				local offset = Vector3.new((ix - nx / 2) * (size.X / nx), 0, (iz - nz / 2) * (size.Y / nz))
				local position = frame:PointToWorldSpace(offset)
				if not keep or keep(position) then
					local attributes = table.clone(props or {})
					attributes.Surface = surface
					local id = self:node(position, attributes, false)
					grid[ix][iz] = id
					table.insert(ids, id)
				end
			end
		end
		for ix = 0, nx do
			for iz = 0, nz do
				local id = grid[ix][iz]
				if id then
					for _, d in { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } } do
						local column = grid[ix + d[1]]
						local other = column and column[iz + d[2]]
						if other then
							self:link(id, other, true)
						end
					end
				end
			end
		end
		self.last = nil
		return ids, surface
	end

	-- Zwei Knoten-Gruppen verbinden (z. B. Inseln über einen Sprung): verbindet jeweils die
	-- nächstgelegenen Paare unter reach (Standard REACH), höchstens limit Verbindungen (Standard 3)
	function Arena:bridgeNodes(a: { number }, b: { number }, limit: number?, reach: number?)
		local candidates = {}
		for _, x in a do
			for _, y in b do
				local distance = flat(self.nodes[x].Position - self.nodes[y].Position).Magnitude
				if distance <= (reach or REACH) then
					table.insert(candidates, { x, y, distance })
				end
			end
		end
		table.sort(candidates, function(p, q)
			return p[3] < q[3]
		end)
		local used = {}
		local made = 0
		for _, pair in candidates do
			if made >= (limit or 3) then
				break
			end
			if not used[pair[1]] and not used[pair[2]] then
				used[pair[1]], used[pair[2]] = true, true
				self:link(pair[1], pair[2], true)
				made += 1
			end
		end
		return made
	end

	-- Kamerafahrt der Vorstellung: Wegpunkte in Reihenfolge (order 1, 2, ...). eye = Kamera,
	-- target = Blickpunkt. Der Client fliegt in Config.Arena.Match.Flight Sekunden weich durch
	-- alle Punkte (Catmull-Rom); ohne Wegpunkte kreist er über der Map.
	function Arena:camera(order: number, eye: Vector3, target: Vector3)
		local part = marker("Camera" .. order, CFrame.lookAt(eye, target), self.b.folders.Gameplay)
		part:SetAttribute("ArenaCamera", order)
		part:SetAttribute("Target", target)
	end

	-- Blickpunkt für den Versus-Screen und das Standbild am Ende (Mitte des Geschehens)
	function Arena:focus(position: Vector3)
		local part = marker("Focus", CFrame.new(position), self.b.folders.Gameplay)
		part:SetAttribute("ArenaFocus", true)
	end

	-- Insel abseits des Spielfelds: hier stehen Ausgeschiedene und am Ende das Podest
	-- (asset = große Insel eines Sets, toward = Mitte des Spielfelds)
	function Arena:viewIsle(asset: string, center: Vector3, toward: Vector3)
		local look = flat(toward - center).Unit
		local side = Vector3.new(-look.Z, 0, look.X)
		Kit.platform(self.b, asset, center, { Float = true })
		self:podium(center - look * 8, look)
		for index = 1, 8 do
			local column, row = (index - 1) % 4, (index - 1) // 4
			self:stand(center + look * (9 + row * 4.5) + side * ((column - 1.5) * 5.2), look)
		end
		-- unsichtbare Brüstung zum Spielfeld: wer ausgeschieden ist, springt nicht zurück
		for _, turn in { -42, 0, 42 } do
			local wall = CFrame.lookAt(center, center + look) * rot(turn) * CFrame.new(0, 8, -19.5)
			self.b:collider(Enum.PartType.Block, Vector3.new(16, 16, 1), wall)
		end
		-- Geländer aus Wimpeln zur Spielfeld-Seite
		self:pennants(
			center + look * 17 - side * 8 + Vector3.new(0, 3.2, 0),
			center + look * 17 + side * 8 + Vector3.new(0, 3.2, 0)
		)
	end

	---------------------------------------------------------------------------
	-- Abschluss
	---------------------------------------------------------------------------

	function Arena:finish(note: string?): string
		local problems = {}
		local longest = 0
		for id, node in self.nodes do
			node.Part:SetAttribute("Links", table.concat(node.Links, ","))
			for _, other in node.Links do
				local target = self.nodes[other]
				local sameSurface = node.Part:GetAttribute("Surface") ~= nil
					and node.Part:GetAttribute("Surface") == target.Part:GetAttribute("Surface")
				local moving = node.Part:GetAttribute("Platform") == "Mover"
					or target.Part:GetAttribute("Platform") == "Mover"
				if not sameSurface and not moving then
					local distance = flat(target.Position - node.Position).Magnitude
					longest = math.max(longest, distance)
					if distance > REACH then
						table.insert(problems, `Sprung {id}->{other} ist {math.floor(distance)} weit`)
					end
				end
			end
		end
		-- alles vom ersten Knoten aus erreichbar?
		if self.count > 0 then
			local seen = { [1] = true }
			local queue = { 1 }
			local head = 1
			while head <= #queue do
				local id = queue[head]
				head += 1
				for _, other in self.nodes[id].Links do
					if not seen[other] then
						seen[other] = true
						table.insert(queue, other)
					end
				end
			end
			if #queue < self.count then
				table.insert(problems, `{self.count - #queue} Knoten sind vom Start aus nicht erreichbar`)
			end
		end

		self.b:buildSea()
		local maps = ServerStorage:FindFirstChild("ArenaMaps")
		if not maps then
			maps = folder("ArenaMaps", ServerStorage)
		end
		local old = maps:FindFirstChild(self.name)
		if old then
			old:Destroy()
		end
		self.model.Parent = maps

		local parts = 0
		for _, item in self.model:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
			end
		end
		local counts = {}
		for kind, n in self.b.counts do
			table.insert(counts, `{kind}={n}`)
		end
		table.sort(counts)
		return string.format(
			"%s: %d Teile, %d Knoten (weitester Sprung %.1f), %d Zuschauer, %s%s%s",
			self.name,
			parts,
			self.count,
			longest,
			self.fans,
			table.concat(counts, " "),
			if note then " | " .. note else "",
			if #problems > 0 then " | PROBLEME: " .. table.concat(problems, "; ") else ""
		)
	end

	return Arena
end
