--!strict
-- Himmelsinsel auf dem Client (Lobby):
--   * Reise zur eigenen oder einer fremden Insel und zurück (mit Abblende; der Server
--     versetzt die Figur, IslandService)
--   * hält den Stand bereit: die eigene Insel (Ertrag, Sockel, Deko) und die, auf der man
--     gerade steht
--   * Bau-Modus: das gewählte Objekt schwebt ein Stück vor der Figur und rastet ins Raster –
--     man läuft damit an die Stelle, dreht es und stellt es ab. Dieselbe Bedienung auf Handy,
--     PC und Controller (drei große Knöpfe: Drehen, Abstellen, Abbrechen). Ob die Stelle
--     erlaubt ist, rechnet der Client mit denselben Regeln wie der Server (IslandCore) vor –
--     entschieden wird auf dem Server.
--   * merkt, was in der Nähe ist (Sockel, Sternenstaub-Glas, aufgestellte Deko)
--   * lässt die ausgestellten Sternwesen um ihre Sockel schweben und miteinander spielen

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Island)
local Deco = require(Shared.Config.IslandDeco)
local IslandCore = require(Shared.Gameplay.IslandCore)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CreatureLook = require(Shared.Client.CreatureLook)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local ToastController = require(Shared.Client.Controllers.ToastController)

export type Own = {
	Level: number,
	Deco: { [string]: IslandCore.Placed },
	Pedestals: { [string]: string },
	Pending: number,
	Rate: number,
	Capacity: number,
	At: number,
	Likes: number,
	Liked: { string },
	Unlocked: { [string]: boolean }, -- freigeschaltete besondere Deko (Sternenpass, Shop)
	DecoLimit: number?, -- Deko-Grenze samt Game Pass (nil: die der Insel-Stufe)
}

export type Viewing = {
	Owner: number,
	OwnerName: string,
	Level: number,
	Likes: number,
	Guest: boolean,
	Origin: CFrame,
}

-- Objekt, das gerade getragen wird: ein neues (Kind) oder ein aufgestelltes (Id)
export type Carry = { Kind: string, Id: string?, Rotation: number, Valid: boolean }

export type State = {
	own: Own?,
	viewing: Viewing?,
	building: boolean,
	carry: Carry?,
	nearPedestal: number?,
	nearJar: boolean,
	nearDeco: string?,
	board: { { UserId: number, Name: string, Likes: number } }?,
	checking: number?, -- der Server prüft gerade den Besuch bei diesem Spieler
	missing: { [string]: boolean }, -- Spieler (UserId), die noch keine Insel haben
}

local FADE_TIME = 0.45
local SWITCH_TIMEOUT = 8
local CHECK_TIMEOUT = 9 -- so lange wartet der Client auf die Antwort zu einer Besuchsanfrage
local CARRY_DISTANCE = 6 -- so weit vor der Figur schwebt das getragene Objekt
local NEAR_PEDESTAL = 6
local NEAR_JAR = 7
local NEAR_DECO = 5

local IslandController = {}

IslandController.Store = Store.new({
	building = false,
	nearJar = false,
	missing = {},
} :: any)

-- (Menge) Sternenstaub eingesammelt – für die Animation
IslandController.Collected = Signal.new() :: Signal.Signal<number>

local player = Players.LocalPlayer
local switching = false
-- Antwort des Servers auf die laufende Besuchsanfrage: "Ready" oder "Error"
local answer: string? = nil
local ghost: Model? = nil
local ghostKind: string? = nil

local function send(action: string, ...: any)
	Net.event(Net.Events.IslandAction):FireServer(action, ...)
end

local function state(): State
	return IslandController.Store:get()
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function IslandController.onOwnIsland(): boolean
	local viewing = state().viewing
	return viewing ~= nil and viewing.Owner == player.UserId and not viewing.Guest
end

-- Was gerade zum Abholen bereitliegt (läuft zwischen zwei Meldungen des Servers weiter)
function IslandController.pending(): number
	local own = state().own
	if not own then
		return 0
	end
	local hours = math.max(0, workspace:GetServerTimeNow() - own.At) / 3600
	return math.min(own.Pending + own.Rate * hours, math.max(own.Capacity, own.Pending))
end

---------------------------------------------------------------------------
-- Reisen
---------------------------------------------------------------------------

-- Zu einer Insel (target = Besitzer) oder zurück in die Lobby (nil). Bei einem Besuch fragt
-- der Client erst den Server: gibt es die Insel nicht (der Freund hat nie gespielt, sie lädt
-- noch ...), kommt ein Hinweis und das Bild bleibt hell. Abgeblendet wird erst, wenn die Insel
-- bereitsteht – und in jedem Fall wieder aufgeblendet.
local function travel(target: number?)
	if switching or AppStore:get().travel or CutsceneStore:get().active then
		return
	end
	if AppStore:get().phase ~= "Lobby" then
		return
	end
	switching = true
	local ok, problem = pcall(function()
		if target then
			answer = nil
			IslandController.Store:set({ checking = target })
			send("Visit", target)
			local deadline = os.clock() + CHECK_TIMEOUT
			while answer == nil and os.clock() < deadline do
				task.wait(0.05)
			end
			IslandController.Store:set({ checking = Store.None })
			if answer ~= "Ready" then
				if answer == nil then
					ToastController.show("island.error.loading")
				end
				return
			end
		end
		IslandController.stopBuilding()
		AudioController.play("Whoosh")
		AppStore:set({ fade = true, modal = Store.None, nearbyArea = Store.None })
		task.wait(FADE_TIME)
		if target then
			answer = nil
			send("Enter", target)
		else
			send("Leave")
		end
		local deadline = os.clock() + SWITCH_TIMEOUT
		while
			player:GetAttribute(Config.Attribute) ~= target
			and answer ~= "Error"
			and os.clock() < deadline
		do
			task.wait(0.05)
		end
		-- kurz warten, bis die neue Umgebung gestreamt ist
		task.wait(0.4)
		if target == nil then
			IslandController.Store:set({ viewing = Store.None })
		end
	end)
	IslandController.Store:set({ checking = Store.None })
	AppStore:set({ fade = false })
	switching = false
	if not ok then
		warn(`[IslandController] Reise abgebrochen: {problem}`)
	end
end

function IslandController.visit(ownerId: number)
	task.spawn(travel, ownerId)
end

function IslandController.visitOwn()
	IslandController.visit(player.UserId)
end

function IslandController.leave()
	task.spawn(travel, nil)
end

---------------------------------------------------------------------------
-- Aktionen
---------------------------------------------------------------------------

function IslandController.collect()
	if IslandController.onOwnIsland() and IslandController.pending() >= Config.CollectMin then
		send("Collect")
	end
end

function IslandController.setPedestal(slot: number, uuid: string?)
	send("Pedestal", slot, uuid)
end

function IslandController.upgrade()
	send("Upgrade")
end

function IslandController.like()
	send("Like")
end

function IslandController.requestBoard()
	send("Board")
end

---------------------------------------------------------------------------
-- Bauen
---------------------------------------------------------------------------

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
		ghostKind = nil
	end
end

-- Einsammeln: aus dem Glas und von jedem besetzten Sockel fliegen Sternenstaub-Funken im
-- Bogen zur Figur – je mehr Ertrag, desto mehr Funken, jeder mit einem etwas höheren Ton
local function collectBurst(amount: number)
	local viewing = state().viewing
	if not viewing or not rootPart() then
		AudioController.play("IsleCollect")
		return
	end
	local sources: { Vector3 } = {}
	local jx, jz = IslandCore.polar(Config.Jar.Angle, Config.Jar.Distance)
	table.insert(sources, viewing.Origin * Vector3.new(jx, 3, jz))
	for _, pedestal in CollectionService:GetTagged("SF_IslePedestal") do
		local home = pedestal:GetAttribute("Home")
		if
			pedestal:GetAttribute("Kind") ~= nil
			and typeof(home) == "Vector3"
			and (home - viewing.Origin.Position).Magnitude < 90
		then
			table.insert(sources, home)
		end
	end
	local count = math.clamp(8 + amount // 30, 8, 26)
	local random = Random.new()
	for index = 1, count do
		local from = sources[(index - 1) % #sources + 1]
		task.delay((index - 1) * 0.045, function()
			local mote = Instance.new("Part")
			mote.Name = "SF_DustMote"
			mote.Shape = Enum.PartType.Ball
			mote.Size = Vector3.one * random:NextNumber(0.45, 0.75)
			mote.Material = Enum.Material.Neon
			mote.Color = Color3.fromRGB(255, 220, 130)
				:Lerp(Color3.fromRGB(170, 230, 255), random:NextNumber(0, 0.5))
			mote.Anchored = true
			mote.CanCollide = false
			mote.CanQuery = false
			mote.CanTouch = false
			mote.CastShadow = false
			mote.Position = from
			mote.Parent = workspace
			local side =
				Vector3.new(random:NextNumber(-5, 5), random:NextNumber(5, 9), random:NextNumber(-5, 5))
			local started = os.clock()
			local duration = random:NextNumber(0.5, 0.7)
			local connection: RBXScriptConnection
			connection = RunService.RenderStepped:Connect(function()
				local root = rootPart()
				local alpha = math.min(1, (os.clock() - started) / duration)
				if not root then
					alpha = 1
				else
					-- Bogen: erst hoch und zur Seite, dann schnell zur Figur
					local eased = alpha * alpha
					local target = root.Position + Vector3.new(0, 0.6, 0)
					local control = from:Lerp(target, 0.4) + side
					mote.Position = from:Lerp(control, eased):Lerp(control:Lerp(target, eased), eased)
					mote.Size = Vector3.one * (0.7 - 0.4 * eased)
				end
				if alpha >= 1 then
					connection:Disconnect()
					mote:Destroy()
					if index % 2 == 1 then
						AudioController.play("IsleCollect", 0.8 + index / count * 0.7)
					end
				end
			end)
		end)
	end
end

local function makeGhost(kind: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("IslandDeco")
	local known = Deco.ById[kind]
	-- (besondere Deko nutzt das Modell eines anderen Objekts)
	local template = folder and folder:FindFirstChild((known and known.Model) or kind)
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
	else
		-- Modell noch nicht da: ein schlichter Platzhalter in der Größe der Grundfläche
		local def = Deco.ById[kind]
		model = Instance.new("Model")
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(1.5, def.Radius * 2, def.Radius * 2)
		part.CFrame = CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, math.rad(90))
		part.Parent = model
		model.WorldPivot = CFrame.new()
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Transparency = math.max(part.Transparency, 0.35)
		end
	end
	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Parent = model
	model.Name = "SF_BuildGhost"
	model.Parent = workspace
	return model
end

-- Wo das getragene Objekt gerade stünde: (x, z) in Insel-Koordinaten, gerastet
local function carrySpot(viewing: Viewing): (number?, number?)
	local root = rootPart()
	if not root then
		return nil, nil
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		return nil, nil
	end
	local world = root.Position + flat.Unit * CARRY_DISTANCE
	local localPoint = viewing.Origin:PointToObjectSpace(world)
	local x, z = IslandCore.snapPlacement(localPoint.X, localPoint.Z, 0)
	return x, z
end

function IslandController.startBuilding()
	if IslandController.onOwnIsland() then
		IslandController.Store:set({ building = true, carry = Store.None })
		AppStore:set({ modal = Store.None })
	end
end

function IslandController.stopBuilding()
	clearGhost()
	IslandController.Store:set({ building = false, carry = Store.None, nearDeco = Store.None })
end

-- Neues Objekt in die Hand nehmen (wird beim Abstellen gekauft)
function IslandController.carryNew(kind: string)
	if Deco.ById[kind] and IslandController.onOwnIsland() then
		IslandController.Store:set({ carry = { Kind = kind, Rotation = 0, Valid = false } })
	end
end

-- Aufgestelltes Objekt aufnehmen, um es zu verschieben
function IslandController.carryPlaced(id: string)
	local own = state().own
	local placed = own and own.Deco[id]
	if placed and IslandController.onOwnIsland() then
		IslandController.Store:set({
			carry = { Kind = placed.K, Id = id, Rotation = placed.R, Valid = false },
			nearDeco = Store.None,
		})
	end
end

function IslandController.rotateCarry()
	local carry = state().carry
	if carry then
		local nextCarry = table.clone(carry)
		nextCarry.Rotation = (carry.Rotation + Config.RotationStep * 3) % 360
		IslandController.Store:set({ carry = nextCarry })
		AudioController.play("Click")
	end
end

function IslandController.dropCarry()
	IslandController.Store:set({ carry = Store.None })
end

-- Abstellen: der Server prüft und bucht
function IslandController.placeCarry()
	local current = state()
	local carry, viewing = current.carry, current.viewing
	if not carry or not viewing then
		return
	end
	local x, z = carrySpot(viewing)
	if not x or not z or not carry.Valid then
		ToastController.show("island.error.blocked")
		return
	end
	if carry.Id then
		send("Move", carry.Id, x, z, carry.Rotation)
		IslandController.Store:set({ carry = Store.None })
	else
		send("Place", carry.Kind, x, z, carry.Rotation)
	end
	AudioController.play("IslePlace")
end

function IslandController.removeDeco(id: string)
	send("Remove", id)
	IslandController.Store:set({ nearDeco = Store.None })
end

-- Jeden Frame im Bau-Modus: getragenes Objekt mitführen und einfärben
local function updateGhost()
	local current = state()
	local carry, viewing, own = current.carry, current.viewing, current.own
	if not carry or not viewing or not own then
		clearGhost()
		return
	end
	if ghostKind ~= carry.Kind or not ghost then
		clearGhost()
		ghost = makeGhost(carry.Kind)
		ghostKind = carry.Kind
	end
	local model = ghost
	local x, z = carrySpot(viewing)
	if not model or not x or not z then
		return
	end
	local island: any = { Level = own.Level, Deco = own.Deco }
	local valid = IslandCore.canPlace(island, carry.Kind, x, z, carry.Id)
	local def = Deco.ById[carry.Kind]
	if valid and not carry.Id then
		valid = (player:GetAttribute("Stardust") or 0) >= def.Price
			-- (Deko-Grenze samt Game Pass, wie auf dem Server)
			and IslandCore.decoCount(island) < (own.DecoLimit or Config.Levels[own.Level].DecoLimit)
			and (def.Level or 1) <= own.Level
	end
	model:PivotTo(viewing.Origin * CFrame.new(x, 0.05, z) * CFrame.Angles(0, math.rad(carry.Rotation), 0))
	local highlight = model:FindFirstChildOfClass("Highlight")
	if highlight then
		local color = if valid then Color3.fromRGB(110, 255, 170) else Color3.fromRGB(255, 96, 110)
		highlight.FillColor = color
		highlight.OutlineColor = color
	end
	if valid ~= carry.Valid then
		local nextCarry = table.clone(carry)
		nextCarry.Valid = valid
		IslandController.Store:set({ carry = nextCarry })
	end
end

---------------------------------------------------------------------------
-- Was ist in der Nähe?
---------------------------------------------------------------------------

local function updateNearby()
	local current = state()
	local viewing = current.viewing
	local root = rootPart()
	if not viewing or not root or not IslandController.onOwnIsland() then
		if current.nearPedestal or current.nearJar or current.nearDeco then
			IslandController.Store:set({ nearPedestal = Store.None, nearJar = false, nearDeco = Store.None })
		end
		return
	end
	local here = viewing.Origin:PointToObjectSpace(root.Position)
	local flat = Vector3.new(here.X, 0, here.Z)

	-- Sockel und Glas nur außerhalb des Bau-Modus
	local pedestal: number? = nil
	local jar = false
	if not current.building then
		local best = NEAR_PEDESTAL
		for slot = 1, Config.Levels[viewing.Level].Pedestals do
			local x, z = IslandCore.pedestalPosition(slot)
			local distance = (flat - Vector3.new(x, 0, z)).Magnitude
			if distance < best then
				best, pedestal = distance, slot
			end
		end
		local jx, jz = IslandCore.polar(Config.Jar.Angle, Config.Jar.Distance)
		jar = pedestal == nil and (flat - Vector3.new(jx, 0, jz)).Magnitude < NEAR_JAR
	end

	-- im Bau-Modus (ohne etwas in der Hand): das nächste aufgestellte Objekt
	local deco: string? = nil
	local own = current.own
	if current.building and not current.carry and own then
		local best = NEAR_DECO
		for id, placed in own.Deco do
			local distance = (flat - Vector3.new(placed.X, 0, placed.Z)).Magnitude
			if distance < best then
				best, deco = distance, id
			end
		end
	end

	if pedestal ~= current.nearPedestal or jar ~= current.nearJar or deco ~= current.nearDeco then
		IslandController.Store:set({
			nearPedestal = if pedestal then pedestal else Store.None,
			nearJar = jar,
			nearDeco = if deco then deco else Store.None,
		})
	end
end

---------------------------------------------------------------------------
-- Ausgestellte Sternwesen: schweben um ihren Sockel, besuchen einander
---------------------------------------------------------------------------

type Dweller = {
	holder: Model,
	model: Model,
	home: Vector3,
	position: Vector3,
	phase: number,
	target: Vector3,
	nextMove: number,
	friend: Dweller?,
	friendUntil: number,
	yaw: number,
}

local dwellers: { [Instance]: Dweller } = {}

local function addDweller(holder: Instance)
	if not holder:IsA("Model") then
		return
	end
	local model = holder:FindFirstChild("Creature")
	local home = holder:GetAttribute("Home")
	if not model or not model:IsA("Model") or typeof(home) ~= "Vector3" then
		return
	end
	CreatureLook.dress(
		model,
		tostring(model:GetAttribute("Kind")),
		tonumber(model:GetAttribute("Level")) or 1,
		model:GetAttribute("Nova") == true
	)
	dwellers[holder] = {
		holder = holder,
		model = model,
		home = home,
		position = home,
		phase = math.random() * 6,
		target = home,
		nextMove = os.clock() + math.random() * 3,
		friend = nil,
		friendUntil = 0,
		yaw = math.random() * math.pi * 2,
	}
end

local function stepDwellers(dt: number)
	local now = os.clock()
	for holder, dweller in dwellers do
		if not holder.Parent or not dweller.model.Parent then
			dwellers[holder] = nil
			continue
		end
		-- neues Ziel: ein Stück um den Sockel herum – oder hinüber zu einem Nachbarn
		if now >= dweller.nextMove then
			dweller.nextMove = now + 2.5 + math.random() * 4
			dweller.friend = nil
			if math.random() < 0.3 then
				local nearest: Dweller? = nil
				local best = 26
				for _, other in dwellers do
					local distance = (other.home - dweller.home).Magnitude
					if other ~= dweller and distance < best and other.holder.Parent == holder.Parent then
						best, nearest = distance, other
					end
				end
				if nearest then
					dweller.friend = nearest
					dweller.friendUntil = now + 3.5
					dweller.nextMove = now + 4.5
				end
			end
			if not dweller.friend then
				local angle = math.random() * math.pi * 2
				local reach = 1 + math.random() * 3
				dweller.target = dweller.home
					+ Vector3.new(math.cos(angle) * reach, math.random() * 1.2, math.sin(angle) * reach)
			end
		end
		local friend = dweller.friend
		if friend and now < dweller.friendUntil then
			-- auf halbem Weg treffen und umeinander kreisen
			local middle = (dweller.home + friend.home) / 2
			local spin = now * 2.2 + (if dweller.phase > friend.phase then math.pi else 0)
			dweller.target = middle + Vector3.new(math.cos(spin) * 1.6, 0.6, math.sin(spin) * 1.6)
		elseif friend then
			dweller.friend = nil
			dweller.target = dweller.home
		end

		local alpha = 1 - math.exp(-dt * 1.8)
		local before = dweller.position
		dweller.position = before:Lerp(dweller.target, alpha)
		local move = dweller.position - before
		if Vector3.new(move.X, 0, move.Z).Magnitude > 0.004 then
			local wanted = math.atan2(-move.X, -move.Z)
			local delta = (wanted - dweller.yaw + math.pi) % (math.pi * 2) - math.pi
			dweller.yaw += delta * math.min(1, dt * 5)
		end
		local bob = math.sin(now * 1.7 + dweller.phase) * 0.28
		dweller.model:PivotTo(
			CFrame.new(dweller.position + Vector3.new(0, bob, 0))
				* CFrame.Angles(0, dweller.yaw, 0)
				* CFrame.Angles(math.sin(now * 1.1 + dweller.phase) * 0.12, 0, 0)
		)
	end
end

---------------------------------------------------------------------------
-- Meldungen des Servers
---------------------------------------------------------------------------

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		IslandController.Store:set({
			own = {
				Level = payload.Level or 1,
				Deco = payload.Deco or {},
				Pedestals = payload.Pedestals or {},
				Pending = payload.Pending or 0,
				Rate = payload.Rate or 0,
				Capacity = payload.Capacity or 0,
				At = payload.At or workspace:GetServerTimeNow(),
				Likes = payload.Likes or 0,
				Liked = payload.Liked or {},
				Unlocked = if type(payload.Unlocked) == "table" then payload.Unlocked else {},
				DecoLimit = if type(payload.DecoLimit) == "number" then payload.DecoLimit else nil,
			},
		})
	elseif kind == "Island" then
		IslandController.Store:set({
			viewing = {
				Owner = payload.Owner,
				OwnerName = payload.OwnerName or "?",
				Level = payload.Level or 1,
				Likes = payload.Likes or 0,
				Guest = payload.Guest == true,
				Origin = payload.Origin,
			},
		})
	elseif kind == "Left" then
		IslandController.Store:set({ viewing = Store.None })
	elseif kind == "Collected" then
		collectBurst(payload.Amount or 0)
		IslandController.Collected:Fire(payload.Amount or 0)
		ToastController.show("island.collected", tostring(payload.Amount or 0))
	elseif kind == "Likes" or kind == "Upgraded" then
		local viewing = state().viewing
		if viewing and viewing.Owner == payload.Owner then
			local nextViewing = table.clone(viewing)
			nextViewing.Likes = payload.Likes or viewing.Likes
			nextViewing.Level = payload.Level or viewing.Level
			IslandController.Store:set({ viewing = nextViewing })
		end
		if kind == "Upgraded" and payload.Owner == player.UserId then
			AudioController.play("IsleUpgrade")
			ToastController.show("island.upgraded", tostring(payload.Level))
		end
	elseif kind == "Liked" then
		ToastController.show("island.liked", tostring(payload.By))
	elseif kind == "Removed" then
		if (payload.Refund or 0) > 0 then
			ToastController.show("island.refund", tostring(payload.Refund))
		end
	elseif kind == "Board" then
		IslandController.Store:set({ board = payload.Entries or {} })
	elseif kind == "Ready" then
		if payload.Owner == state().checking then
			answer = "Ready"
		end
	elseif kind == "Error" and type(payload.Key) == "string" then
		if type(payload.Visit) == "number" then
			-- Antwort auf eine Besuchsanfrage: die Reise findet nicht statt
			answer = "Error"
			if payload.Key == "island.error.missing" then
				local missing = table.clone(state().missing)
				missing[tostring(payload.Visit)] = true
				IslandController.Store:set({ missing = missing })
			end
		end
		ToastController.show(payload.Key)
	end
end

function IslandController.start()
	Net.event(Net.Events.IslandState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)

	for _, holder in CollectionService:GetTagged("SF_IslePedestal") do
		task.spawn(addDweller, holder)
	end
	CollectionService:GetInstanceAddedSignal("SF_IslePedestal"):Connect(addDweller)
	CollectionService:GetInstanceRemovedSignal("SF_IslePedestal"):Connect(function(holder)
		dwellers[holder] = nil
	end)

	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		stepDwellers(dt)
		if state().building then
			updateGhost()
		elseif ghost then
			clearGhost()
		end
		elapsed += dt
		if elapsed >= 0.2 then
			elapsed = 0
			updateNearby()
		end
	end)

	-- Insel verlassen (auch vom Server aus, z. B. Zurücksetzen): Bau-Modus endet
	player:GetAttributeChangedSignal(Config.Attribute):Connect(function()
		if player:GetAttribute(Config.Attribute) == nil then
			IslandController.stopBuilding()
		end
	end)
end

return IslandController
