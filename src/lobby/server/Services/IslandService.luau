--!strict
-- Himmelsinseln im Lobby-Place. Jeder Spieler hat eine eigene Insel; gebaut wird sie erst,
-- wenn jemand sie betritt, auf einem freien Platz weit abseits der Sternwarte
-- (IslandCore.plotPosition), und wieder abgebaut, wenn niemand mehr dort ist.
--   * Besuchen: die eigene Insel, die eines Spielers im selben Server oder die eines
--     Freundes, der gerade nicht online ist (nur lesend aus dem gespeicherten Stand,
--     DataService.peek – sein Profil wird dabei nicht gesperrt)
--   * auf der eigenen Insel: Sternwesen auf Sockel stellen, Sternenstaub einsammeln (der
--     Ertrag läuft mit der Serverzeit, auch offline), Deko kaufen und aufstellen,
--     verschieben, entfernen, die Insel ausbauen
--   * Likes: jede Insel einmal pro Tag; die beliebtesten stehen im Leaderboard
-- Alle Regeln stehen in Gameplay.IslandCore; der Client schickt nur Wünsche
-- (IslandAction). Besucher können nichts verändern.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local UserService = game:GetService("UserService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Island)
local Creatures = require(Shared.Config.Creatures)
local Deco = require(Shared.Config.IslandDeco)
local IslandCore = require(Shared.Gameplay.IslandCore)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local RiftCore = require(Shared.Gameplay.RiftCore)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local AuditLog = require(SharedServer.AuditLog)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local Progress = require(SharedServer.Progress)

local PlayerService = require(script.Parent.PlayerService)

type Plot = {
	index: number,
	owner: number,
	ownerName: string,
	origin: CFrame, -- Mitte der Rasenfläche
	model: Model,
	public: IslandCore.Public,
	visitors: { [Player]: boolean },
	emptySince: number?,
	guest: boolean, -- Insel eines Freundes, der nicht online ist (Momentaufnahme)
}

local LIKES_STORE = "SF_IslandLikes"
local EMPTY_SECONDS = 20 -- so lange bleibt eine leere Insel noch stehen
local BOARD_SECONDS = 60
local VOID_BELOW = 60
local CREATURE_HEIGHT = 3.4 -- Sternwesen schweben so hoch über dem Rasen (Sockel + Luft)
local JAR_SECONDS = 20 -- so oft wird der Füllstand im Sternenstaub-Glas nachgezogen
local PEEK_SECONDS = 6 -- so lange darf das Lesen einer fremden Insel höchstens dauern
local GUEST_FILL = 0.55 -- Insel eines abwesenden Freundes: das Glas ist einfach gut gefüllt
local EMPTY_GLOW = Color3.fromRGB(70, 80, 120) -- Leuchtring eines leeren Sockels
local NOVA_GLOW = Color3.fromRGB(255, 214, 110)

local IslandService = {}

local plots: { [number]: Plot } = {} -- UserId des Besitzers -> Insel
local used: { [number]: boolean } = {} -- belegte Platz-Nummern
local location: { [Player]: number } = {} -- Spieler -> Besitzer der Insel, auf der er steht
local lastVisit: { [Player]: number } = {}
local preparing: { [Player]: boolean } = {} -- eine Besuchsanfrage wird gerade geprüft
local invited: { [Player]: number } = {} -- geprüfter Besuch, den der Client noch antreten muss
local lastLike: { [Player]: number } = {}
local lastBoard: { [Player]: number } = {}
local names: { [number]: string } = {}
local templates: { [string]: Model | false } = {}

local mock = RunService:IsStudio() and Places.StudioMockData
local mockLikes: { [string]: number } = {}
local boardCache: { at: number, list: { { UserId: number, Name: string, Likes: number } } }? = nil

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.IslandState):FireClient(player, payload)
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

-- Ein Besuch kommt nicht zustande: der Client wartet auf genau diese Antwort (Visit = wessen Insel)
local function refuse(player: Player, ownerId: number, key: string)
	send(player, { Type = "Error", Key = key, Visit = ownerId })
end

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and math.abs(value) < 1e6
end

---------------------------------------------------------------------------
-- Vorlagen und Aufbau
---------------------------------------------------------------------------

local function template(name: string): Model?
	local cached = templates[name]
	if cached ~= nil then
		return if cached then cached else nil
	end
	local found: Model? = nil
	-- Deko liegt für den Client bereit (Vorschau, Bau-Schatten), der Rest in der Bibliothek
	local deco = ReplicatedStorage:FindFirstChild("IslandDeco")
	local direct = deco and deco:FindFirstChild(name)
	if direct and direct:IsA("Model") then
		found = direct
	else
		local library = ServerStorage:FindFirstChild("StarfallAssets")
		if library then
			for _, item in library:GetDescendants() do
				if item.Name == name and item:IsA("Model") then
					found = item
					break
				end
			end
		end
	end
	templates[name] = found or false
	return found
end

-- Platzhalter, solange ein Modell noch nicht importiert ist (nur zum Testen sichtbar)
local function placeholder(name: string, size: Vector3, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = name
	local part = Instance.new("Part")
	part.Name = "Placeholder"
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = CFrame.new(0, size.Y / 2, 0)
	part.Parent = model
	model.WorldPivot = CFrame.new()
	return model
end

local function place(name: string, cframe: CFrame, parent: Instance, fallback: Vector3, color: Color3): Model
	local source = template(name)
	local model = if source then source:Clone() else placeholder(name, fallback, color)
	model:PivotTo(cframe)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end
	model.Parent = parent
	return model
end

local function collider(
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cframe: CFrame,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Transparency = 1
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- Liegender Zylinder mit der Oberkante bei top
local function disc(name: string, top: Vector3, radius: number, height: number, parent: Instance): Part
	return collider(
		name,
		Enum.PartType.Cylinder,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(top - Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		parent
	)
end

-- Unsichtbarer Kasten in den Koordinaten eines Modells (x rechts, y hoch, z nach vorn)
local function box(name: string, base: CFrame, centre: Vector3, size: Vector3, parent: Instance): Part
	return collider(name, Enum.PartType.Block, size, base * CFrame.new(centre), parent)
end

-- Teil eines Modells nach seinem Token (so heißen die Mesh-Teile aus Blender)
local function tokenPart(model: Instance, token: string): BasePart?
	local found = model:FindFirstChild(token, true)
	return if found and found:IsA("BasePart") then found else nil
end

-- Punkt auf der Insel (Insel-Koordinaten x, z) in der Welt, Blick zur Mitte
local function spot(plot: Plot, x: number, z: number, rotation: number?): CFrame
	local position = plot.origin * Vector3.new(x, 0, z)
	if rotation then
		return CFrame.new(position) * plot.origin.Rotation * CFrame.Angles(0, math.rad(rotation), 0)
	end
	local centre = plot.origin.Position
	if (position - centre).Magnitude < 0.5 then
		return CFrame.new(position) * plot.origin.Rotation
	end
	return CFrame.lookAt(position, Vector3.new(centre.X, position.Y, centre.Z))
end

local function dockCFrame(plot: Plot): CFrame
	local x, z = IslandCore.polar(0, Config.SpawnDistance)
	return spot(plot, x, z) + Vector3.new(0, 3.6, 0)
end

local function folder(name: string, parent: Instance): Folder
	local item = Instance.new("Folder")
	item.Name = name
	item.Parent = parent
	return item
end

local function buildPedestal(plot: Plot, slot: number)
	local pedestals = plot.model:FindFirstChild("Pedestals") :: Folder
	local old = pedestals:FindFirstChild("Pedestal" .. slot)
	if old then
		old:Destroy()
	end
	local x, z = IslandCore.pedestalPosition(slot)
	local holder = Instance.new("Model")
	holder.Name = "Pedestal" .. slot
	holder.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local base = place(
		"IslePedestal",
		spot(plot, x, z),
		holder,
		Vector3.new(3.6, 1.5, 3.6),
		Color3.fromRGB(150, 150, 190)
	)
	base.Name = "Base"
	disc("Collider", spot(plot, x, z).Position + Vector3.new(0, 1.5, 0), 1.8, 1.5, holder)
	-- Leuchtring: Farbe der Seltenheit, Gold für eine Supernova, matt solange der Sockel leer ist
	local ring = tokenPart(base, "IsPedestalGlow")
	local shownHere = plot.public.Pedestals[tostring(slot)]
	local shownDef = shownHere and Creatures.ById[shownHere.Kind]
	if ring then
		ring.Color = if not shownDef
			then EMPTY_GLOW
			elseif shownHere.Nova then NOVA_GLOW
			else Creatures.Rarities[shownDef.Rarity].Color
		ring.Material = if shownDef then Enum.Material.Neon else Enum.Material.SmoothPlastic
		if shownDef then
			local light = Instance.new("PointLight")
			light.Color = ring.Color
			light.Range = 9
			light.Brightness = 0.7
			light.Shadows = false
			light.Parent = ring
			CollectionService:AddTag(light, "SF_DecorLight")
		end
	end
	holder:SetAttribute("Slot", slot)
	holder:SetAttribute("Home", spot(plot, x, z).Position + Vector3.new(0, CREATURE_HEIGHT, 0))
	CollectionService:AddTag(holder, "SF_IslePedestal")

	local shown = plot.public.Pedestals[tostring(slot)]
	if shown then
		local creatures = ReplicatedStorage:FindFirstChild("Creatures")
		local source = creatures and creatures:FindFirstChild(shown.Kind)
		if source and source:IsA("Model") then
			local creature = source:Clone()
			creature.Name = "Creature"
			for _, part in creature:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
				end
			end
			creature:PivotTo(spot(plot, x, z) + Vector3.new(0, CREATURE_HEIGHT, 0))
			creature:SetAttribute("Kind", shown.Kind)
			creature:SetAttribute("Level", shown.Level)
			creature:SetAttribute("Nova", shown.Nova)
			creature.Parent = holder
		end
		holder:SetAttribute("Kind", shown.Kind)
		holder:SetAttribute("Level", shown.Level)
		holder:SetAttribute("Nova", shown.Nova)
	end
	holder.Parent = pedestals
end

local function buildDeco(plot: Plot, id: string)
	local decoFolder = plot.model:FindFirstChild("Deco") :: Folder
	local old = decoFolder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local placed = plot.public.Deco[id]
	local def = placed and Deco.ById[placed.K]
	if not placed or not def then
		return
	end
	local cframe = spot(plot, placed.X, placed.Z, placed.R)
	local model = place(
		-- (besondere Deko nutzt das Modell eines anderen Objekts)
		def.Model or placed.K,
		cframe,
		decoFolder,
		Vector3.new(def.Radius * 1.4, if def.Flat then 0.2 else 2.5, def.Radius * 1.4),
		Color3.fromRGB(200, 170, 120)
	)
	model.Name = id
	model:SetAttribute("Kind", placed.K)
	if def.Tint then
		-- ... in eigener Farbe: die leuchtenden Teile werden umgefärbt
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
				part.Color = def.Tint
			end
		end
	end
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(model, "SF_IsleDeco")
	if def.Light then
		local light = Instance.new("PointLight")
		light.Color = def.Light
		light.Range = 16
		light.Brightness = 1.1
		light.Shadows = false
		CollectionService:AddTag(light, "SF_DecorLight")
		-- am liebsten sitzt das Licht im leuchtenden Teil (Lampenkopf, Flamme)
		local anchor: BasePart? = nil
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
				anchor = part
				break
			end
		end
		anchor = anchor or model:FindFirstChildWhichIsA("BasePart", true)
		if anchor then
			light.Parent = anchor
		end
	end
	-- Kollision: Zäune als Kasten, Tore und Bögen nur an den Pfosten, Größeres als Säule;
	-- Kleines und Flaches steht nicht im Weg
	if def.Open or def.Flat then
		return
	end
	if def.Box then
		box("Collider", cframe, Vector3.new(0, def.Box.Y / 2, 0), def.Box, model)
	elseif def.Posts then
		for _, side in { -1, 1 } do
			local foot = (cframe * CFrame.new(def.Posts * side, 0, 0)).Position
			disc("Collider", foot + Vector3.new(0, 4, 0), 0.45, 4, model)
		end
	elseif def.Radius >= 1.4 then
		local _, size = model:GetBoundingBox()
		local height = math.clamp(size.Y, 1.5, 6)
		disc("Collider", cframe.Position + Vector3.new(0, height, 0), def.Radius * 0.5, height, model)
	end
end

-- Füllstand im Sternenstaub-Glas (0..1): der leuchtende Inhalt wächst von unten
local function setJar(plot: Plot, fraction: number)
	local jar = plot.model and plot.model:FindFirstChild("Jar")
	local fill = jar and tokenPart(jar, "IsJarFill")
	if not jar or not fill then
		return
	end
	local full = fill:GetAttribute("FullSize") :: Vector3?
	local bottom = fill:GetAttribute("Bottom") :: Vector3?
	if not full or not bottom then
		full = fill.Size
		bottom = fill.Position - Vector3.new(0, fill.Size.Y / 2, 0)
		fill:SetAttribute("FullSize", full)
		fill:SetAttribute("Bottom", bottom)
	end
	local amount = math.clamp(fraction, 0, 1)
	local height = (full :: Vector3).Y * math.max(amount, 0.03)
	fill.Size = Vector3.new((full :: Vector3).X, height, (full :: Vector3).Z)
	fill.Position = (bottom :: Vector3) + Vector3.new(0, height / 2, 0)
	fill.Transparency = if amount <= 0 then 1 else 0
	local light = fill:FindFirstChildOfClass("PointLight")
	if light then
		light.Brightness = 0.3 + amount * 1.1
	end
	jar:SetAttribute("Fill", amount)
end

local function jarFraction(plot: Plot): number
	if plot.guest then
		return GUEST_FILL
	end
	local player = Players:GetPlayerByUserId(plot.owner)
	local data = player and DataService.get(player)
	if not data then
		return GUEST_FILL
	end
	local capacity = IslandCore.capacity(data :: any)
	return if capacity > 0 then IslandCore.pending(data :: any, os.time()) / capacity else 0
end

-- Ausbau-Bereiche: wo man stehen kann und was im Weg ist (Modell-Koordinaten, vorn = +Z)
local function areaColliders(name: string, base: CFrame, parent: Instance)
	local V = Vector3.new
	if name == "Lookout" then
		box("Deck", base, V(0, 0.8, -0.8), V(10, 1.6, 6.4), parent)
		box("Step", base, V(0, 0.27, 3.6), V(4.3, 0.53, 0.8), parent)
		box("Step", base, V(0, 0.53, 2.8), V(4.3, 1.07, 0.8), parent)
		box("Rail", base, V(0, 3, -3.9), V(10, 2.8, 0.3), parent)
		box("Rail", base, V(-4.95, 3, -0.8), V(0.3, 2.8, 6.4), parent)
		box("Rail", base, V(4.95, 3, -0.8), V(0.3, 2.8, 6.4), parent)
		box("Rail", base, V(-3.6, 3, 2.35), V(2.9, 2.8, 0.3), parent)
		box("Rail", base, V(3.6, 3, 2.35), V(2.9, 2.8, 0.3), parent)
	elseif name == "Garden" then
		box("Planter", base, V(-4.9, 0.47, -0.75), V(4, 0.95, 8.3), parent)
		box("Planter", base, V(4.9, 0.75, -2.25), V(4, 1.5, 5.3), parent)
		box("Planter", base, V(4.9, 0.4, 2.5), V(4, 0.8, 4.2), parent)
		for _, post in { V(-2.1, 3.1, 1.2), V(2.1, 3.1, 1.2), V(-2.1, 3.1, -2.8), V(2.1, 3.1, -2.8) } do
			box("Post", base, post, V(0.5, 6.2, 0.5), parent)
		end
	elseif name == "Pond" then
		box("Jetty", base, V(0, 0.36, 4.8), V(2.1, 0.72, 5.5), parent)
	end
end

local function build(plot: Plot)
	local level = Config.Levels[math.clamp(plot.public.Level, 1, Config.MaxLevel)]
	local model = Instance.new("Model")
	model.Name = "Island_" .. plot.owner
	model:SetAttribute("Owner", plot.owner)
	model:SetAttribute("Level", plot.public.Level)
	model:SetAttribute("Origin", plot.origin)
	CollectionService:AddTag(model, "SF_Island")
	plot.model = model

	local origin = plot.origin
	local lawn = level.Radius + 3
	place(
		"IsleBase" .. math.clamp(plot.public.Level, 1, Config.MaxLevel),
		origin,
		model,
		Vector3.new(lawn * 2, 1, lawn * 2),
		Color3.fromRGB(70, 150, 110)
	).Name =
		"Base"
	disc("Ground", origin.Position, lawn, 8, model)
	place("IsleStarTree", origin, model, Vector3.new(3, 14, 3), Color3.fromRGB(120, 90, 70)).Name = "Tree"
	disc("TreeCollider", origin.Position + Vector3.new(0, 10, 0), 2, 10, model)

	local dx, dz = IslandCore.polar(0, Config.SpawnDistance)
	place("IsleDock", spot(plot, dx, dz), model, Vector3.new(7, 0.3, 7), Color3.fromRGB(180, 170, 210)).Name =
		"Dock"
	disc("DockCollider", spot(plot, dx, dz).Position + Vector3.new(0, 0.3, 0), 3.6, 0.3, model)

	local jx, jz = IslandCore.polar(Config.Jar.Angle, Config.Jar.Distance)
	local jar =
		place("IsleJar", spot(plot, jx, jz), model, Vector3.new(3, 4, 3), Color3.fromRGB(255, 210, 110))
	jar.Name = "Jar"
	CollectionService:AddTag(jar, "SF_IsleJar")
	disc("JarCollider", spot(plot, jx, jz).Position + Vector3.new(0, 4.2, 0), 1.6, 4.2, model)
	local fill = tokenPart(jar, "IsJarFill")
	if fill then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 214, 120)
		light.Range = 12
		light.Shadows = false
		light.Parent = fill
		CollectionService:AddTag(light, "SF_DecorLight")
	end

	for name, area in IslandCore.areas(plot.public.Level) do
		local ax, az = IslandCore.polar(area.Angle, area.Distance)
		-- die Vorderseite der Modelle (+Z) zeigt zur Inselmitte
		local base = spot(plot, ax, az) * CFrame.Angles(0, math.pi, 0)
		place(
			area.Model,
			base,
			model,
			Vector3.new(area.Radius * 1.6, 2, area.Radius * 1.6),
			Color3.fromRGB(150, 180, 150)
		).Name = "Area_"
			.. name
		areaColliders(name, base, model)
	end

	folder("Pedestals", model)
	folder("Deco", model)
	for slot = 1, level.Pedestals do
		buildPedestal(plot, slot)
	end
	for id in plot.public.Deco do
		buildDeco(plot, id)
	end
	model.Parent = workspace
	setJar(plot, jarFraction(plot))
end

local function rebuild(plot: Plot)
	local old = plot.model
	build(plot)
	if old then
		old:Destroy()
	end
end

local function freeIndex(): number
	local index = 1
	while used[index] do
		index += 1
	end
	return index
end

local function createPlot(owner: number, ownerName: string, public: IslandCore.Public, guest: boolean): Plot
	local index = freeIndex()
	used[index] = true
	local x, y, z = IslandCore.plotPosition(index)
	local plot: Plot = {
		index = index,
		owner = owner,
		ownerName = ownerName,
		origin = CFrame.new(x, y, z),
		model = nil :: any,
		public = public,
		visitors = {},
		emptySince = nil,
		guest = guest,
	}
	build(plot)
	plots[owner] = plot
	return plot
end

local function destroyPlot(plot: Plot)
	plots[plot.owner] = nil
	used[plot.index] = nil
	plot.model:Destroy()
end

---------------------------------------------------------------------------
-- Stand an den Client
---------------------------------------------------------------------------

-- Der eigene Stand (nur für den Besitzer)
local function sendState(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local owner = data :: any
	local island = data.Island
	local liked = {}
	if island.Liked.Day == RiftCore.day(os.time()) then
		for id in island.Liked.Ids do
			table.insert(liked, id)
		end
	end
	send(player, {
		Type = "State",
		Level = island.Level,
		Deco = island.Deco,
		Pedestals = island.Pedestals,
		Pending = IslandCore.pending(owner, os.time()),
		Rate = IslandCore.rate(owner),
		Capacity = IslandCore.capacity(owner),
		At = workspace:GetServerTimeNow(),
		Likes = island.Likes,
		Liked = liked,
		-- Phase 8: freigeschaltete besondere Deko, Deko-Grenze samt Game Pass
		Unlocked = data.Live.Deco,
		DecoLimit = IslandCore.decoLimit(owner),
	})
end

-- Die Insel, auf der der Spieler steht
local function sendIsland(player: Player, plot: Plot)
	send(player, {
		Type = "Island",
		Owner = plot.owner,
		OwnerName = plot.ownerName,
		Level = plot.public.Level,
		Likes = plot.public.Likes,
		Guest = plot.guest,
		Origin = plot.origin,
	})
end

local function tellVisitors(plot: Plot, payload: { [string]: any })
	for visitor in plot.visitors do
		send(visitor, payload)
	end
end

---------------------------------------------------------------------------
-- Likes (für alle Server: OrderedDataStore, Schlüssel = UserId)
---------------------------------------------------------------------------

local function likesStore(): OrderedDataStore
	return DataStoreService:GetOrderedDataStore(LIKES_STORE)
end

local function addLike(ownerId: number): boolean
	if mock then
		mockLikes[tostring(ownerId)] = (mockLikes[tostring(ownerId)] or 0) + 1
		return true
	end
	local ok, err = pcall(function()
		likesStore():IncrementAsync(tostring(ownerId), 1)
	end)
	if not ok then
		warn(`[IslandService] Like nicht gespeichert ({ownerId}): {err}`)
	end
	return ok
end

local function readLikes(ownerId: number): number?
	if mock then
		return mockLikes[tostring(ownerId)] or 0
	end
	local ok, value = pcall(function()
		return likesStore():GetAsync(tostring(ownerId))
	end)
	if ok then
		return if type(value) == "number" then value else 0
	end
	return nil
end

local function resolveName(userId: number): string
	local known = names[userId]
	if known then
		return known
	end
	local online = Players:GetPlayerByUserId(userId)
	if online then
		names[userId] = online.DisplayName
		return online.DisplayName
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync({ userId })
	end)
	if ok and type(infos) == "table" and infos[1] then
		local info = infos[1]
		local name = if info.DisplayName ~= "" then info.DisplayName else info.Username
		names[userId] = name
		return name
	end
	return "?" -- (nicht merken: eine kurze Störung soll den Namen nicht für immer verdecken)
end

-- Namen vieler Spieler auf einmal holen (eine Anfrage statt einer pro Eintrag)
local function prefetchNames(userIds: { number })
	local missing = {}
	for _, userId in userIds do
		if not names[userId] and not Players:GetPlayerByUserId(userId) and userId > 0 then
			table.insert(missing, userId)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok and type(infos) == "table" then
		for _, info in infos do
			names[info.Id] = if info.DisplayName ~= "" then info.DisplayName else info.Username
		end
	end
end

local function topIslands(): { { UserId: number, Name: string, Likes: number } }
	local cached = boardCache
	if cached and os.clock() - cached.at < BOARD_SECONDS then
		return cached.list
	end
	local list = {}
	if mock then
		for key, value in mockLikes do
			table.insert(list, { UserId = tonumber(key) or 0, Name = "", Likes = value })
		end
		table.sort(list, function(a, b)
			return a.Likes > b.Likes
		end)
	else
		local ok, err = pcall(function()
			local pages = likesStore():GetSortedAsync(false, Config.BoardSize)
			for _, item in pages:GetCurrentPage() do
				table.insert(list, { UserId = tonumber(item.key) or 0, Name = "", Likes = item.value })
			end
		end)
		if not ok then
			warn(`[IslandService] Leaderboard nicht lesbar: {err}`)
			return if cached then cached.list else {}
		end
	end
	local ids = {}
	for _, entry in list do
		table.insert(ids, entry.UserId)
	end
	prefetchNames(ids)
	for _, entry in list do
		entry.Name = resolveName(entry.UserId)
	end
	boardCache = { at = os.clock(), list = list }
	return list
end

local function updateWorldBoards()
	local list = topIslands()
	for _, board in CollectionService:GetTagged("SF_IsleBoard") do
		for rank = 1, 5 do
			local line = board:FindFirstChild("Line" .. rank, true)
			if line and line:IsA("TextLabel") then
				local entry = list[rank]
				line.Text = if entry
					then string.format("%d.  %s   %d", rank, entry.Name, entry.Likes)
					else string.format("%d.  –", rank)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Kommen und Gehen
---------------------------------------------------------------------------

local function movePlayer(player: Player, cframe: CFrame)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	pcall(player.RequestStreamAroundAsync, player, cframe.Position, 6)
	if player.Character ~= character then
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(cframe)
end

local function leaveCurrent(player: Player)
	local owner = location[player]
	if not owner then
		return
	end
	location[player] = nil
	player:SetAttribute(Config.Attribute, nil)
	local plot = plots[owner]
	if plot then
		plot.visitors[player] = nil
		if next(plot.visitors) == nil then
			plot.emptySince = os.clock()
		end
	end
end

local function isFriend(player: Player, userId: number): boolean
	local ok, result = pcall(function()
		return player:IsFriendsWith(userId)
	end)
	return ok and result == true
end

local function guestCount(): number
	local n = 0
	for _, plot in plots do
		if plot.guest then
			n += 1
		end
	end
	return n
end

-- Gespeicherte Insel eines Spielers lesen, der nicht online ist. (fertig?, Daten): hängt der
-- Datenspeicher, gibt es nach ein paar Sekunden trotzdem eine Antwort.
local function peekIsland(userId: number): (boolean, any)
	local done, saved = false, nil
	task.spawn(function()
		saved = DataService.peek(userId)
		done = true
	end)
	local deadline = os.clock() + PEEK_SECONDS
	while not done and os.clock() < deadline do
		task.wait(0.1)
	end
	return done, saved
end

-- Die Insel steht schon (als Momentaufnahme oder von einem früheren Besuch dieses Spielers):
-- mit dem frisch geladenen Spielstand neu aufbauen und den Besuchern Bescheid geben
local function promotePlot(plot: Plot, owner: Player, ownerData: any)
	plot.guest = false
	plot.ownerName = owner.DisplayName
	plot.public = IslandCore.public(ownerData)
	plot.public.Likes = ownerData.Island.Likes
	rebuild(plot)
	for visitor in plot.visitors do
		sendIsland(visitor, plot)
	end
end

-- Sucht die Insel für einen Besuch und baut sie auf, falls sie noch nicht steht.
-- Rückgabe: die Insel oder (nil, Grund als Text-Schlüssel).
local function findPlot(player: Player, ownerId: number): (Plot?, string?)
	local plot = plots[ownerId]
	local owner = Players:GetPlayerByUserId(ownerId)
	local ownerData = owner and DataService.get(owner)
	if plot then
		-- Momentaufnahme eines abwesenden Freundes, der inzwischen hier ist: ab jetzt die echte
		-- Insel (sonst könnte der Besitzer auf seiner eigenen Insel nichts verändern)
		if plot.guest and owner and ownerData then
			promotePlot(plot, owner, ownerData)
		end
		return plot, nil
	end
	if owner and ownerData then
		return createPlot(ownerId, owner.DisplayName, IslandCore.public(ownerData :: any), false), nil
	elseif owner then
		return nil, "island.error.loading"
	end
	-- Freund, der gerade nicht online ist: nur lesen
	if not isFriend(player, ownerId) then
		return nil, "island.error.friend"
	end
	if guestCount() >= Config.GuestPlots then
		return nil, "island.error.busy"
	end
	local done, saved = peekIsland(ownerId)
	if not done then
		return nil, "island.error.loading"
	end
	-- nie gespielt, oder seit es die Himmelsinsel gibt nicht mehr: keine Insel
	if type(saved) ~= "table" or type(saved.Island) ~= "table" or type(saved.Creatures) ~= "table" then
		return nil, "island.error.missing"
	end
	local ok, public = pcall(IslandCore.public, saved :: any)
	if not ok then
		warn(`[IslandService] Insel von {ownerId} nicht lesbar: {public}`)
		return nil, "island.error.missing"
	end
	public.Likes = readLikes(ownerId) or public.Likes
	-- inzwischen kann ein anderer Besucher sie schon aufgebaut haben
	return plots[ownerId] or createPlot(ownerId, resolveName(ownerId), public, true), nil
end

-- Schritt 1 eines Besuchs: prüfen und aufbauen. Der Client bekommt immer eine Antwort –
-- "Ready" (dann blendet er ab und schickt "Enter") oder einen Fehler; so bleibt das Bild nie
-- dunkel, wenn es die Insel nicht gibt.
local function prepare(player: Player, ownerId: number)
	if preparing[player] or not player.Character then
		return refuse(player, ownerId, "island.error.wait")
	end
	if os.clock() - (lastVisit[player] or -math.huge) < Config.VisitCooldown then
		return refuse(player, ownerId, "island.error.wait")
	end
	preparing[player] = true
	local ok, plot, reason = pcall(findPlot, player, ownerId)
	preparing[player] = nil
	if player.Parent ~= Players then
		return
	end
	if not ok then
		warn(`[IslandService] Besuch bei {ownerId} gescheitert: {plot}`)
		return refuse(player, ownerId, "island.error.loading")
	end
	if not plot then
		return refuse(player, ownerId, reason or "island.error.loading")
	end
	-- kommt der Besucher doch nicht, räumt der Hausmeister die leere Insel wieder ab
	if next(plot.visitors) == nil and not plot.emptySince then
		plot.emptySince = os.clock()
	end
	invited[player] = ownerId
	send(player, { Type = "Ready", Owner = ownerId })
end

-- Schritt 2: der Client hat abgeblendet, jetzt wird die Figur versetzt
local function visit(player: Player, ownerId: number)
	if invited[player] ~= ownerId then
		return refuse(player, ownerId, "island.error.loading")
	end
	invited[player] = nil
	local plot = plots[ownerId]
	if not plot or not player.Character then
		return refuse(player, ownerId, "island.error.loading")
	end
	lastVisit[player] = os.clock()
	leaveCurrent(player)
	plot.visitors[player] = true
	plot.emptySince = nil
	location[player] = ownerId
	player:SetAttribute(Config.Attribute, ownerId)
	movePlayer(player, dockCFrame(plot))
	sendIsland(player, plot)
	if ownerId == player.UserId then
		sendState(player)
	else
		Progress.report(player, "IslandVisit")
	end
end

local function leave(player: Player)
	if not location[player] then
		return
	end
	leaveCurrent(player)
	local spawn = PlayerService.lobbySpawn()
	if spawn then
		movePlayer(player, spawn)
	end
	send(player, { Type = "Left" })
end

---------------------------------------------------------------------------
-- Aktionen auf der eigenen Insel
---------------------------------------------------------------------------

-- Liefert Insel und Spielstand, wenn der Spieler gerade auf seiner eigenen Insel steht
local function ownPlot(player: Player): (Plot?, any)
	local plot = plots[player.UserId]
	local data = DataService.get(player)
	if not plot or not data or location[player] ~= player.UserId or plot.guest then
		return nil, nil
	end
	return plot, data
end

local function reasonKey(reason: string?): string
	local key = string.lower(reason or "invalid")
	-- (unbekannte Deko gibt es nur bei manipulierten Anfragen: kein eigener Text)
	if key == "unknown" then
		key = "invalid"
	end
	return "island.error." .. key
end

local Actions: { [string]: (player: Player, a: unknown, b: unknown, c: unknown, d: unknown) -> () } = {}

function Actions.Visit(player, a)
	if type(a) == "number" and a == math.floor(a) and a > 0 then
		prepare(player, a)
	end
end

function Actions.Enter(player, a)
	if type(a) == "number" and a == math.floor(a) and a > 0 then
		visit(player, a)
	end
end

function Actions.Leave(player)
	leave(player)
end

function Actions.Sync(player)
	sendState(player)
end

function Actions.Collect(player)
	local plot, data = ownPlot(player)
	if not plot then
		return
	end
	local amount = 0
	DataService.update(player, function(current: any)
		amount = IslandCore.collect(current, os.time())
	end)
	if amount > 0 then
		AuditLog.write(player.UserId, "IslandCollect", { Stardust = amount })
		Analytics.economy(player, "Source", "Stardust", amount, data.Stardust, "Island")
		Progress.report(player, "IslandCollect", amount)
		send(player, { Type = "Collected", Amount = amount, Stardust = data.Stardust })
		setJar(plot, 0)
	end
	sendState(player)
end

function Actions.Pedestal(player, a, b)
	local plot, data = ownPlot(player)
	if not plot or type(a) ~= "number" then
		return
	end
	local uuid: string? = if type(b) == "string" then b else nil
	if uuid and not CreatureService.isReady(player) then
		return
	end
	-- in einem laufenden Tausch lässt sich nichts ausstellen
	if uuid and CreatureService.isBusy(uuid) then
		return fail(player, "creature.error.busy")
	end
	local ok, reason = false, nil :: string?
	DataService.update(player, function(current: any)
		ok, reason = IslandCore.setPedestal(current, a, uuid, os.time())
	end)
	if not ok then
		return fail(player, reasonKey(reason))
	end
	plot.public = IslandCore.public(data)
	plot.public.Likes = data.Island.Likes
	for slot = 1, IslandCore.levelDef(data.Island).Pedestals do
		buildPedestal(plot, slot)
	end
	-- das Inventar zeigt, was ausgestellt ist
	CreatureService.sync(player)
	sendState(player)
end

function Actions.Place(player, a, b, c, d)
	local plot, data = ownPlot(player)
	if not plot or type(a) ~= "string" or not finite(b) or not finite(c) or not finite(d) then
		return
	end
	local id: string?, reason: string? = nil, nil
	local before = data.Stardust
	DataService.update(player, function(current: any)
		id, reason = IslandCore.place(current, a, b :: number, c :: number, d :: number)
	end)
	if not id then
		return fail(player, reasonKey(reason))
	end
	AuditLog.write(player.UserId, "IslandBuy", { Deco = a, Price = Deco.ById[a].Price })
	Analytics.economy(player, "Sink", "Stardust", before - data.Stardust, data.Stardust, "IslandDeco", a)
	plot.public.Deco = data.Island.Deco
	buildDeco(plot, id)
	send(player, { Type = "Placed", Id = id })
	sendState(player)
end

function Actions.Move(player, a, b, c, d)
	local plot, data = ownPlot(player)
	if not plot or type(a) ~= "string" or not finite(b) or not finite(c) or not finite(d) then
		return
	end
	local ok, reason = false, nil :: string?
	DataService.update(player, function(current: any)
		ok, reason = IslandCore.move(current, a, b :: number, c :: number, d :: number)
	end)
	if not ok then
		return fail(player, reasonKey(reason))
	end
	plot.public.Deco = data.Island.Deco
	buildDeco(plot, a)
	sendState(player)
end

function Actions.Remove(player, a)
	local plot, data = ownPlot(player)
	if not plot or type(a) ~= "string" then
		return
	end
	local refund: number? = nil
	DataService.update(player, function(current: any)
		refund = IslandCore.remove(current, a)
	end)
	if refund == nil then
		return
	end
	Analytics.economy(player, "Source", "Stardust", refund, data.Stardust, "IslandDeco")
	plot.public.Deco = data.Island.Deco
	local old = (plot.model:FindFirstChild("Deco") :: Folder):FindFirstChild(a)
	if old then
		old:Destroy()
	end
	send(player, { Type = "Removed", Id = a, Refund = refund })
	sendState(player)
end

function Actions.Upgrade(player)
	local plot, data = ownPlot(player)
	if not plot then
		return
	end
	local ok, reason = false, nil :: string?
	local before = data.Stardust
	DataService.update(player, function(current: any)
		ok, reason = IslandCore.upgrade(current)
	end)
	if not ok then
		return fail(player, reasonKey(reason))
	end
	AuditLog.write(player.UserId, "IslandUpgrade", { Level = data.Island.Level })
	Analytics.economy(
		player,
		"Sink",
		"Stardust",
		before - data.Stardust,
		data.Stardust,
		"IslandUpgrade",
		"Level" .. tostring(data.Island.Level)
	)
	plot.public = IslandCore.public(data)
	rebuild(plot)
	tellVisitors(plot, { Type = "Upgraded", Owner = plot.owner, Level = data.Island.Level })
	sendState(player)
end

-- Die Insel liken, auf der man gerade steht (einmal pro Tag und Insel)
function Actions.Like(player)
	local ownerId = location[player]
	local plot = ownerId and plots[ownerId]
	local data = DataService.get(player)
	if not plot or not data or not ownerId then
		return
	end
	local now = os.clock()
	if now - (lastLike[player] or -math.huge) < 1.5 then
		return
	end
	lastLike[player] = now
	local day = RiftCore.day(os.time())
	local ok, reason = IslandCore.canLike(data.Island, ownerId, player.UserId, day)
	if not ok then
		return fail(player, reasonKey("like" .. (reason or "")))
	end
	-- erst vermerken (kein doppelter Like bei schnellem Tippen), dann zählen
	DataService.update(player, function(current: any)
		IslandCore.markLiked(current.Island, ownerId, day)
	end)
	if not addLike(ownerId) then
		return fail(player, "island.error.likefailed")
	end
	Progress.report(player, "IslandLike")
	plot.public.Likes += 1
	local owner = Players:GetPlayerByUserId(ownerId)
	if owner then
		DataService.update(owner, function(current: any)
			current.Island.Likes += 1
		end)
		send(owner, { Type = "Liked", By = player.DisplayName, Likes = plot.public.Likes })
		sendState(owner)
	end
	tellVisitors(plot, { Type = "Likes", Owner = ownerId, Likes = plot.public.Likes })
	sendState(player)
end

function Actions.Board(player)
	local now = os.clock()
	if now - (lastBoard[player] or -math.huge) < 2 then
		return
	end
	lastBoard[player] = now
	local list = topIslands()
	if player.Parent == Players then
		send(player, { Type = "Board", Entries = list })
	end
end

local function onAction(player: Player, action: unknown, a: unknown, b: unknown, c: unknown, d: unknown)
	local handler = type(action) == "string" and Actions[action]
	if handler then
		handler(player, a, b, c, d)
	end
end

---------------------------------------------------------------------------
-- Laden, Aufräumen
---------------------------------------------------------------------------

local function onLoaded(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	-- Sockel, deren Sternwesen es nicht mehr gibt, räumen; erhaltene Likes nachtragen
	DataService.update(player, function(current: any)
		IslandCore.cleanPedestals(current, os.time())
	end)
	local likes = readLikes(player.UserId)
	if likes and player.Parent == Players then
		DataService.update(player, function(current: any)
			current.Island.Likes = likes
		end)
	end
	-- steht seine Insel hier noch (Momentaufnahme oder Stand vom letzten Besuch)? Neu aufbauen
	local plot = plots[player.UserId]
	if plot and player.Parent == Players and DataService.get(player) then
		promotePlot(plot, player, DataService.get(player))
	end
	sendState(player)
end

local function onRemoving(player: Player)
	leaveCurrent(player)
	lastVisit[player] = nil
	preparing[player] = nil
	invited[player] = nil
	lastLike[player] = nil
	lastBoard[player] = nil
end

local function housekeeping()
	local elapsed = 0
	local lastJar = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		-- wer von einer Insel fällt, steht wieder am Ankunftsplatz
		for player, owner in location do
			local plot = plots[owner]
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if plot and character and root and root.Position.Y < plot.origin.Position.Y - VOID_BELOW then
				root.AssemblyLinearVelocity = Vector3.zero
				character:PivotTo(dockCFrame(plot))
			end
		end
		local now = os.clock()
		for _, plot in plots do
			if plot.emptySince and now - plot.emptySince > EMPTY_SECONDS and next(plot.visitors) == nil then
				destroyPlot(plot)
			end
		end
		if now - lastJar > JAR_SECONDS then
			lastJar = now
			for _, plot in plots do
				if not plot.guest and next(plot.visitors) ~= nil then
					setJar(plot, jarFraction(plot))
				end
			end
		end
	end)
end

function IslandService.start()
	Net.on(Net.Events.IslandAction, onAction)

	-- wer auf einer Insel neu erscheint (nach einem Sturz ins Leere), steht dort am Ankunftsplatz
	PlayerService.addSpawnResolver(function(player)
		local owner = location[player]
		local plot = owner and plots[owner]
		return if plot then dockCFrame(plot) else nil
	end)

	DataService.ProfileLoaded:Connect(function(player)
		task.spawn(onLoaded, player)
	end)
	DataService.ProfileReset:Connect(function(player)
		local plot = plots[player.UserId]
		local data = DataService.get(player)
		if plot and data then
			plot.public = IslandCore.public(data :: any)
			rebuild(plot)
		end
		sendState(player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			task.spawn(onLoaded, player)
		end
	end
	Players.PlayerRemoving:Connect(onRemoving)

	-- Ausgestellte Sternwesen stecken fest: nicht tauschbar, nicht verschmelzbar
	-- (die Regel selbst steht in CreatureCore.canGive; hier nur für laufende Tausch-Angebote)
	housekeeping()
	task.spawn(function()
		while true do
			pcall(updateWorldBoards)
			task.wait(BOARD_SECONDS * 2)
		end
	end)
end

return IslandService
