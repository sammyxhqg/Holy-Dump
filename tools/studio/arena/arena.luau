-- Starfall – Baukasten für Arena-Maps (Studio, Edit-Mode, per Studio-MCP).
-- Setzt auf dem Level-Baukasten (levels/kit.luau) und dem Streckenbau (levels/track.luau) auf
-- und ergänzt, was nur die Arena braucht: Startplätze, Wegenetz der Bots, Kontrollringe,
-- Zielbogen, Podest, Tribünen mit Zuschauern, Schuss-Stationen. Was eine Map dem Spiel
-- liefern muss, steht in README.md (dieser Ordner).
--
--   local Arena = require(<dieses Modul>)(Kit, Track)
--   local a = Arena.new("Race_Sol", { SeaColor = ..., SeaBase = ... })
--   ... bauen (a.b ist der Level-Baukasten) ...
--   return a:finish()                 -- legt die Map in ServerStorage.ArenaMaps ab
--
-- Wegenetz: jeder Knoten ist ein Punkt, an dem eine Figur steht. a:node hängt den neuen
-- Knoten an den zuletzt gesetzten (eine Kette); Plattformen, die über den Baukasten gesetzt
-- werden (platform, mover, blinker, faller, rotor, bouncer), bekommen ihren Knoten von selbst.
-- Bodenstücke (Inseln) haben einen Knoten am Eintritt und einen am Austritt; dazwischen
-- laufen die Bots (gleiches Attribut Surface), sonst springen sie.

return function(Kit, Track)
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

	-- options: VoidHeight, SeaColor, SeaBase, Tint (Token -> Farbe), TwoWay (Verbindungen
	-- gelten in beide Richtungen – alles außer Rennstrecken)
	function Arena.new(name: string, options: { [string]: any }?)
		local o = options or {}
		local self = setmetatable({}, Arena)
		self.name = name
		self.b = Kit.new(name, {
			VoidHeight = o.VoidHeight or -45,
			Tint = o.Tint,
			Ground = { Sea = "Clouds", SeaColor = o.SeaColor, SeaBase = o.SeaBase },
		})
		self.model = self.b.model
		self.nav = folder("Nav", self.model)
		self.b.folders.Nav = self.nav
		self.twoWay = o.TwoWay == true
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
	-- Rennstrecken (track.luau)
	---------------------------------------------------------------------------

	-- Streckenbau mit den Teilen eines Sets. set: Prefix ("Sol"), Third (dritter Tritt),
	-- Lamp + LampColor, Tall (hohe Deko am Inselrand), Arch (Bannerbogen), Accent (Bannerfarbe)
	function Arena:track(set: { [string]: any }, origin: Vector3, heading: number?)
		local a = self
		local p = set.Prefix
		local theme = {
			Ground = function(kit, size, center, rotY)
				Kit.platform(kit, `{p}Islet{size}`, center, { RotY = rotY, Float = true })
				a:enterGround(center, HALF[size])
			end,
			Half = HALF,
			Steps = { p .. "StepDisc", p .. set.Third, p .. "StepBlock" },
			StepOptions = { Float = true },
			Mover = p .. "Mover",
			Faller = p .. "Faller",
			Blinker = p .. "Blinker",
			Rotor = p .. "Rotor",
			Bouncer = function(kit, spot, height)
				kit:bouncer(p .. "Bouncer", spot + Vector3.new(0, 3.2, 0), height, { Float = true })
			end,
			Gap = set.Gap or 7,
			Dress = function(kit, center, half, size, track)
				local index = #track.grounds
				local f, r = track:f(), track:r()
				if size ~= "S" then
					for _, side in { -1, 1 } do
						kit:lamp(
							set.Lamp,
							center + r * side * (half - 2.2) - f * (half * 0.15),
							track.heading + 90 * side,
							set.LampColor,
							22,
							1.1
						)
					end
				end
				if size == "L" or (size == "M" and index % 2 == 0) then
					local side = if index % 4 < 2 then -1 else 1
					kit:deco(set.Tall, center + r * side * (half - 2.6) + f * (half * 0.45), index * 70)
				end
			end,
		}
		self.parts = set
		self.t = Track.new(self.b, theme, origin, heading or 0)
		return self.t
	end

	-- Start: große Insel mit Starttor und acht Startplätzen in zwei Reihen
	function Arena:startLine()
		local t = self.t
		local center = t:start("L")
		local f, r = t:f(), t:r()
		local frame = CFrame.new(center + f * 9) * rot(t.heading)
		self.b:asset("ArenaStartGate", frame, self.b.folders.Ground)
		for _, side in { -1, 1 } do
			self.b:collider(
				Enum.PartType.Block,
				Vector3.new(2.3, 11, 2.3),
				frame * CFrame.new(side * 10.3, 5.5, 0)
			)
		end
		for slot = 1, 8 do
			local row, column = (slot - 1) // 4, (slot - 1) % 4
			self:spawn(slot, center + f * (3 - row * 6) + r * ((column - 1.5) * 4.4), f)
		end
		self:set(self.ground.Entry, "StartNode", true)
		self.startInfo = { Center = center, F = f, R = r }
		return center
	end

	-- Kontrollring auf einer Insel: man läuft hindurch, der Auslöser reicht über die ganze Breite
	function Arena:checkpoint(size: string?, options: { [string]: any }?)
		local t = self.t
		local center = t:ground(size or "M", options)
		t.order += 1
		t.time += 0.5
		local half = t.last.half
		local frame = CFrame.new(center) * rot(t.heading)
		local trigger = marker(
			"Checkpoint" .. t.order,
			frame * CFrame.new(0, 6, 0),
			self.b.folders.Gameplay,
			Vector3.new(half * 2 + 2, 12, 5)
		)
		trigger.CanTouch = true
		local ring = self.b:asset("ArenaCheckRing", frame * CFrame.new(0, 4.7, 0), trigger)
		for _, part in ring:GetDescendants() do
			-- das Lichtband leuchtet für jeden Spieler auf, sobald er durch ist (wie die Laterne)
			if part:IsA("MeshPart") and part.Name == "AcRingGlow" then
				part.Name = "Glow"
				part.Color = Color3.fromRGB(120, 104, 70)
				local light = Instance.new("PointLight")
				light.Color = Color3.fromRGB(255, 214, 130)
				light.Brightness = 0.6
				light.Range = 14
				light.Enabled = false
				light.Parent = part
			end
		end
		CollectionService:AddTag(trigger, "SF_Checkpoint")
		trigger:SetAttribute("Order", t.order)
		self:set(self.ground.Entry, "Checkpoint", t.order)
		self.b:count("Checkpoint")
		return center
	end

	-- Ziel: große Insel mit Zielbogen, dahinter Podest und die Plätze der Angekommenen
	function Arena:finishLine()
		local t = self.t
		local center = t:ground("L")
		local f, r = t:f(), t:r()
		local frame = CFrame.new(center - f * 8) * rot(t.heading)
		self.b:asset("ArenaFinishArch", frame, self.b.folders.Ground)
		for _, side in { -1, 1 } do
			self.b:collider(
				Enum.PartType.Block,
				Vector3.new(2.2, 11, 2.2),
				frame * CFrame.new(side * 10.3, 5.5, 0)
			)
		end
		local trigger =
			marker("Goal", frame * CFrame.new(0, 6, 0), self.b.folders.Gameplay, Vector3.new(19, 12, 4))
		trigger.CanTouch = true
		CollectionService:AddTag(trigger, "SF_Goal")
		local ground = self.ground
		self.ground = nil
		self:node(center - f * 8, { Goal = true, Surface = ground.Surface }, ground.Entry)
		self:podium(center + f * 9, -f)
		for index = 1, 8 do
			local side = if index % 2 == 1 then -1 else 1
			local row = (index - 1) // 2
			self:stand(center + r * side * (10.5 + (row % 2) * 3.6) + f * (-1 + (row // 2) * 4.5), -f)
		end
		self.finishInfo = { Center = center, F = f, R = r }
		return center
	end

	-- Kleine Zuschauerinsel neben der Strecke: Insel des Sets, Bannerbogen, ein paar Fans
	function Arena:fanIsle(center: Vector3, toward: Vector3)
		local set = self.parts
		local look = flat(toward - center).Unit
		local frame = CFrame.lookAt(center, center - look)
		self.b:asset(set.Prefix .. "IsletS", frame, self.b.folders.Deco)
		self.b:asset(set.Arch, frame * CFrame.new(0, 0, -3), self.b.folders.Deco)
		local fans = self.b.folders.Fans or folder("Fans", self.model)
		self.b.folders.Fans = fans
		for index = 1, 3 do
			local kind = ({ "StarFanA", "StarFanB", "StarFanC" })[index]
			local fan = self.b:asset(
				kind,
				frame * CFrame.new((index - 2) * 2.6, 0, 2.2) * rot(self.random:NextNumber(-20, 20)),
				fans,
				1.15
			)
			Arena.tint(fan, {
				AcFanBody = FAN_BODIES[self.random:NextInteger(1, #FAN_BODIES)],
				AcFanFlag = FAN_FLAGS[self.random:NextInteger(1, #FAN_FLAGS)],
			})
			for _, part in fan:GetDescendants() do
				if part:IsA("BasePart") then
					part.CastShadow = false
					part.CanCollide = false
					part.CanQuery = false
				end
			end
			CollectionService:AddTag(fan, "SF_ArenaFan")
			fan:SetAttribute("Phase", self.random:NextNumber())
			self.fans += 1
		end
		self.b:lamp(set.Lamp, center + frame.RightVector * 5.4, 0, set.LampColor, 20, 1)
	end

	-- Schmuck einer Rennstrecke: Tribünen an Start und Ziel, Zuschauerinseln entlang der
	-- Strecke, Scheinwerfer und Pokal am Ziel, die große Kulisse des Sets in der Ferne
	function Arena:dressRace()
		local set = self.parts
		local t = self.t
		local start, goal = self.startInfo, self.finishInfo
		-- Start
		self:grandstand("ArenaStandL", start.Center - start.R * 33 + start.F * 3, start.Center)
		self:grandstand("ArenaStandS", start.Center + start.R * 30 + start.F * 3, start.Center)
		for _, side in { -1, 1 } do
			self:banner(start.Center - start.F * 11 + start.R * side * 14, start.Center, set.Accent)
		end
		-- Ziel
		self:grandstand("ArenaStandL", goal.Center + goal.R * 33 + goal.F * 2, goal.Center)
		self:grandstand("ArenaStandS", goal.Center - goal.R * 30 + goal.F * 2, goal.Center)
		self.b:asset(
			"ArenaTrophy",
			CFrame.lookAt(goal.Center + goal.F * 15.5, goal.Center),
			self.b.folders.Deco
		)
		for _, side in { -1, 1 } do
			self:spotlight(
				goal.Center + goal.F * 30 + goal.R * side * 16 + Vector3.new(0, 4, 0),
				goal.Center + goal.F * 9 + Vector3.new(0, 4, 0),
				set.LampColor
			)
			self:banner(goal.Center + goal.F * 13 + goal.R * side * 11, goal.Center, set.Accent)
		end
		-- entlang der Strecke
		t:backdrop(120, 30, function(spot, index, side)
			if (index + (if side > 0 then 1 else 0)) % 2 == 0 then
				-- die Fans schauen zum nächsten Punkt der Strecke
				local nearest, best = t.path[1], math.huge
				for _, point in t.path do
					local distance = flat(point - spot).Magnitude
					if distance < best then
						nearest, best = point, distance
					end
				end
				self:fanIsle(Vector3.new(spot.X, nearest.Y + 2, spot.Z), nearest)
			end
		end)
		-- Kulisse: links und rechts der Streckenmitte, weit draußen
		local first, last = t.path[1], t.path[#t.path]
		local middle = (first + last) / 2
		local along = flat(last - first).Unit
		local across = Vector3.new(-along.Z, 0, along.X)
		for index, side in { -1, 1 } do
			local spot = middle + across * side * 190 + along * (index - 1.5) * 160 + Vector3.new(0, 50, 0)
			self.b:asset(
				set.Backdrop,
				CFrame.lookAt(spot, Vector3.new(middle.X, spot.Y, middle.Z)) * rot(180),
				self.b.folders.Deco,
				3
			)
		end
	end

	-- Zwei Spuren nebeneinander: left und right bauen je eine Folge (bekommen die Strecke),
	-- danach laufen beide wieder zusammen. Die erste Spur ist der Hauptweg der Bots.
	-- Ist eine Spur kürzer, bekommt sie am Ende noch Trittscheiben, bis beide gleichauf sind.
	function Arena:lanes(spread: number, left: (any) -> (), right: (any) -> ())
		local t = self.t
		local f, r = t:f(), t:r()
		local origin, heading = t.pos, t.heading
		self:leaveGround(origin + f * 10)
		local fork = self.last
		local length, time, path = t.length, t.time, #t.path
		local lanes = {}
		for index, build in { left, right } do
			t.pos = origin + r * (if index == 1 then -spread else spread)
			t.heading = heading
			t.length, t.time = length, time
			self.last = fork
			build(t)
			lanes[index] = { Pos = t.pos, Last = self.last, Length = t.length - length, Time = t.time - time }
		end
		local function reach(lane): number
			return (lane.Pos - origin):Dot(f)
		end
		-- kürzere Spur auffüllen
		local short, long = lanes[1], lanes[2]
		if reach(short) > reach(long) then
			short, long = long, short
		end
		while reach(long) - reach(short) > 4 do
			local lag = reach(long) - reach(short)
			t.pos, t.heading = short.Pos, heading
			self.last = short.Last
			t:steps(
				1,
				{ Names = { self.parts.Prefix .. "StepDisc" }, Zig = 0, Gap = math.clamp(lag - 6, 3, 7) }
			)
			short.Pos, short.Last = t.pos, self.last
		end
		-- (die Kulisse orientiert sich an der Mittellinie)
		for index = #t.path, path + 1, -1 do
			table.remove(t.path, index)
		end
		local far = math.max(reach(lanes[1]), reach(lanes[2]))
		t.pos = origin + f * far + Vector3.new(0, (lanes[1].Pos.Y + lanes[2].Pos.Y) / 2 - origin.Y, 0)
		t.heading = heading
		t.length = length + math.max(lanes[1].Length, lanes[2].Length)
		t.time = time + math.max(lanes[1].Time, lanes[2].Time)
		table.insert(t.path, (origin + t.pos) / 2)
		table.insert(t.path, t.pos)
		t.last = nil
		self.last = { lanes[1].Last[1], lanes[2].Last[1] }
	end

	-- Abkürzung für Mutige: zwei Sternpunkte (Sternenbrücke) von der Insel vor dem Umweg zur
	-- Insel danach. from / to = die beiden Inseln ({ center, half } aus track.grounds).
	function Arena:shortcut(id: string, from: { [string]: any }, to: { [string]: any })
		local span = flat(to.center - from.center)
		local direction = span.Unit
		local a = from.center + direction * (from.half - 2.4)
		local c = to.center - direction * (to.half - 2.4)
		local length = (c - a).Magnitude
		assert(length <= 52, `{self.name}: Abkürzung {id} ist {math.floor(length)} lang (höchstens 52)`)
		self:starPoint(a, id .. "a")
		self:starPoint(c, id .. "c")
		self.b:count("Shortcut")
	end

	---------------------------------------------------------------------------
	-- Letzter Stern: Kacheln
	---------------------------------------------------------------------------

	-- Verschwindende Plattform: das Kollisionsteil trägt das Modell als Kinder (der Modus
	-- blendet beides zusammen aus) und ist zugleich der Knoten der Bots.
	-- shape: Name in Kit.PLATFORMS (Maße) – oder "Hex" für die Waben (drei gekreuzte Quader).
	-- ring = wie weit außen (außen verschwindet zuerst), core = die Mitte (geht als Letztes).
	function Arena:tile(
		asset: string,
		shape: string,
		position: Vector3,
		rotY: number?,
		ring: number,
		core: boolean?
	)
		local frame = CFrame.new(position) * rot(rotY)
		local collider: Part
		local top: number
		if shape == "Hex" then
			-- Wabe: Ecken auf der X-Achse, Umkreis 5.7, Inkreis 4.936, 1 dick
			local size = Vector3.new(5.7, 1, 9.87)
			collider = self.b:collider(
				Enum.PartType.Block,
				size,
				frame * CFrame.new(0, -0.5, 0),
				self.b.folders.Gameplay
			)
			for _, turn in { 60, -60 } do
				local wing = self.b:collider(
					Enum.PartType.Block,
					size,
					frame * rot(turn) * CFrame.new(0, -0.5, 0),
					collider
				)
				wing:SetAttribute("TileSolid", true)
			end
			top = 0.5
		else
			collider = self.b:platformCollider(shape, frame, 1, self.b.folders.Gameplay)
			top = (Kit.PLATFORMS[shape].Thickness or 3) / 2
		end
		collider.Name = "Tile"
		self.b:asset(asset, frame, collider)
		CollectionService:AddTag(collider, "SF_ArenaTile")
		collider:SetAttribute("Ring", ring)
		if core then
			collider:SetAttribute("Core", true)
		end
		self.b:count("Tile")
		return self:nodeOn(collider, top, nil, false), collider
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
	-- Sternraub: Basen, Sterne
	---------------------------------------------------------------------------

	-- Fassungen im Sternbild-Rahmen (HeistFrame), im Rahmen gemessen
	local FRAME_SOCKETS = {
		Vector3.new(-3.7, 3.3, 0),
		Vector3.new(-1.9, 6.0, 0),
		Vector3.new(0, 3.9, 0),
		Vector3.new(1.9, 6.15, 0),
		Vector3.new(3.7, 3.5, 0),
	}

	-- Basis eines Teams: Insel, Sternbild-Rahmen, Startplätze, Deckung, Wahrzeichen.
	-- center = Mitte der Insel, toward = Richtung Spielfeldmitte, color = Teamfarbe.
	-- set: Base, TeamToken, Wall, Landmark, LandmarkToken, Isle (Namen der Bauteile).
	-- Rückgabe: Knoten { Home, Center, Gate } – alle auf derselben Fläche (Surface).
	function Arena:heistBase(
		team: number,
		center: Vector3,
		toward: Vector3,
		set: { [string]: string },
		color: Color3
	)
		local b = self.b
		local look = flat(toward).Unit
		local side = Vector3.new(-look.Z, 0, look.X)
		local facing = CFrame.lookAt(center, center - look) -- Vorderseite (+Z) zur Mitte
		local base = b:asset(set.Base, facing, b.folders.Ground)
		Arena.tint(base, { [set.TeamToken] = color })
		b:platformCollider(set.Base, CFrame.new(center), 1)

		-- Rahmen hinten: hier werden die Sterne eingesetzt
		local frame = facing + (-look * 13)
		local model = b:asset("HeistFrame", frame, b.folders.Gameplay)
		Arena.tint(model, { HsFrameTeam = color })
		for _, x in { -5.2, 5.2 } do
			b:collider(Enum.PartType.Block, Vector3.new(1.4, 9, 1.6), frame * CFrame.new(x, 4.5, 0))
		end
		local holder = marker("Frame" .. team, frame, b.folders.Gameplay)
		holder:SetAttribute("HeistFrame", team)
		for index, socket in FRAME_SOCKETS do
			holder:SetAttribute("Socket" .. index, frame:PointToWorldSpace(socket))
		end
		b:light(center - look * 11 + Vector3.new(0, 7, 0), color, 24, 1.2)

		-- Startplätze in einer Reihe vor dem Rahmen
		for slot = 1, 4 do
			self:spawn(slot, center - look * 4 + side * ((slot - 2.5) * 4.6), look, team)
		end

		-- Deckung links und rechts des Ausgangs
		for _, sign in { -1, 1 } do
			local wall = CFrame.lookAt(center + look * 12.5 + side * sign * 8.6, center + side * sign * 8.6)
			b:asset(set.Wall, wall, b.folders.Ground)
			b:collider(Enum.PartType.Block, Vector3.new(8, 4.2, 1.2), wall * CFrame.new(0, 2.1, 0))
			self:banner(center - look * 11 + side * sign * 12, center, color)
		end

		-- Wahrzeichen auf eigener Insel hinter der Basis
		local spot = center - look * 33 + side * 15 + Vector3.new(0, 4, 0)
		b:asset(set.Isle, CFrame.new(spot), b.folders.Deco)
		local landmark = b:asset(set.Landmark, CFrame.lookAt(spot, spot - look), b.folders.Deco)
		Arena.tint(landmark, { [set.LandmarkToken] = color })

		-- Knoten: vor dem Rahmen, Mitte, Ausgang
		self.surfaces += 1
		local surface = self.surfaces
		local home = self:node(center - look * 8, { Surface = surface, Base = team }, false)
		local middle = self:node(center, { Surface = surface }, home)
		local gate = self:node(center + look * 16, { Surface = surface }, middle)
		return { Home = home, Center = middle, Gate = gate, Surface = surface }
	end

	-- Ruheplatz eines Sterns: Sockel, darüber schwebt der Stern
	function Arena:heistSpot(index: number, floor: Vector3)
		self.b:asset("HeistPedestal", CFrame.new(floor), self.b.folders.Gameplay)
		local s, cf =
			Vector3.new(1.6, 3.2, 3.2),
			CFrame.new(floor + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
		self.b:collider(Enum.PartType.Cylinder, s, cf)
		-- (der Modus lässt den Stern 3 über diesem Punkt schweben)
		local part =
			marker("Spot" .. index, CFrame.new(floor + Vector3.new(0, 1.6, 0)), self.b.folders.Gameplay)
		part:SetAttribute("HeistSpot", index)
	end

	-- Vorlage des Sterns, den die Spieler tragen (der Modus nimmt sie beim Start aus der Map)
	function Arena:heistStar()
		local star = self.b:asset("HeistStar", CFrame.new(0, -30, 0), self.model)
		star.Name = "HeistStarTemplate"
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
