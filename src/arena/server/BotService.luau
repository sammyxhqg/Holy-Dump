--!strict
-- Bots der Arena: füllen Matches auf, solange zu wenige Spieler online sind.
--
-- Ein Bot ist eine Figur ohne Spieler dahinter. Der Server bewegt sie über das Wegenetz
-- der Map (Nav): von Knoten zu Knoten laufen oder springen, auf beweglichen Plattformen
-- mitfahren, auf blinkende warten. Wohin er will, entscheidet der Modus (think); hier steht
-- nur, wie er sich bewegt – und wie glaubwürdig: Tempo, Reaktionszeit, Fehltritte und
-- Zielgenauigkeit kommen aus seiner Stärke (Config.Arena.Bots.Levels).
--
-- Bots gehorchen denselben Regeln wie Spieler: der Sternenschuss stößt sie weg (push), wer
-- danebentritt, fällt (fell), und ihre eigenen Schüsse laufen über ConstellationService.botCast.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Colors = require(Shared.Theme.Colors)
local Movement = require(Shared.Config.Movement)

local Nav = require(script.Parent.Nav)

export type Move = {
	From: Vector3,
	Node: Nav.Node?, -- Ziel-Knoten (nil: freier Flug nach einem Stoß)
	Target: Vector3, -- Zielpunkt bei freiem Flug
	T: number,
	Duration: number,
	Arc: number,
	Fail: boolean, -- Fehltritt: der Sprung reicht nicht
}

export type Bot = {
	Id: number,
	Name: string,
	Model: Model,
	Root: BasePart,
	Level: Config.BotLevel,
	Speed: number,
	Position: Vector3, -- Füße
	Facing: Vector3,
	Node: number, -- Knoten, auf dem er steht (0 = keiner)
	Move: Move?,
	State: string, -- "Idle" | "Move" | "Stun" | "Fall" | "Gone" | "Frozen"
	Until: number, -- Ende von Betäubung oder Wartezeit (os.clock)
	Think: number, -- frühestens dann entscheidet er neu
	Random: Random,
	Spread: Vector3, -- steht um so viel neben dem Knoten (damit nicht alle auf einem Punkt stehen)
	Tracks: { [string]: AnimationTrack },
	Playing: string?,
	Data: { [string]: any }, -- Notizen des Modus (Fortschritt, getragener Stern ...)
}

export type Brain = {
	-- nächster Knoten, zu dem der Bot will (nil = stehen bleiben)
	think: (bot: Bot) -> number?,
	arrived: (bot: Bot, node: Nav.Node) -> (),
	-- ins Leere gefallen: Knoten für den Wiedereinstieg und Wartezeit – oder nil = ausgeschieden
	fell: (bot: Bot) -> (number?, number?),
	-- freiwillig: der Modus bewegt den Bot selbst (Flug, Gleiten ...). true = erledigt – dann
	-- setzt BotService nur noch die Figur auf bot.Position/bot.Facing (Wegenetz, Stoß und Fall
	-- entfallen für diesen Bild-Schritt). now = Serverzeit.
	drive: ((bot: Bot, dt: number, now: number) -> boolean)?,
}

local BOT_TAG = "SF_ArenaBot"
local ROOT_HEIGHT = 3 -- Mitte der Figur über den Füßen
local MOVER_REACH = 18 -- auf fahrende Plattformen (und von ihnen herunter) erst, wenn sie nah sind
local FLOAT_TIME = 0.8 -- so lange hängt ein voller Sprung in der Luft
local MOVER_PATIENCE = 6 -- länger wartet kein Bot auf eine Plattform (dann wagt er den Sprung)
local MOVER_STEP = 6 -- ... und etwa auf gleicher Höhe
local VOID_DROP = 60

local ANIMATIONS = {
	Idle = "rbxassetid://507766388",
	Run = "rbxassetid://913376220",
	Jump = "rbxassetid://507765000",
	Fall = "rbxassetid://507767968",
}

local COLORS = {
	Color3.fromRGB(255, 196, 120),
	Color3.fromRGB(120, 220, 255),
	Color3.fromRGB(255, 150, 200),
	Color3.fromRGB(170, 240, 180),
	Color3.fromRGB(200, 170, 255),
	Color3.fromRGB(255, 230, 130),
	Color3.fromRGB(255, 160, 130),
	Color3.fromRGB(150, 200, 255),
}

local BotService = {}

local bots: { Bot } = {}
local folder: Folder? = nil

local function botFolder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "ArenaBots"
	created.Parent = workspace
	folder = created
	return created
end

-- Schlichte Ersatzfigur, falls Roblox gerade keine Figur liefert
local function fallbackModel(color: Color3): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.Parent = model
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(2.2, 4.6, 1.4)
	body.Color = color
	body.Material = Enum.Material.SmoothPlastic
	body.CFrame = root.CFrame * CFrame.new(0, -0.7, 0)
	body.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1 = root, body
	weld.Parent = body
	model.PrimaryPart = root
	return model
end

-- jersey: Teamfarbe (Team-Modi) – Rumpf und Beine tragen sie, damit man auf dem Feld und auf
-- dem Podest sofort sieht, wer zu welchem Team gehört
local function buildModel(name: string, color: Color3, jersey: Color3?): Model
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = color
	description.TorsoColor = jersey or color:Lerp(Color3.new(1, 1, 1), 0.35)
	description.LeftArmColor = color
	description.RightArmColor = color
	local legs = if jersey
		then jersey:Lerp(Color3.new(0, 0, 0), 0.35)
		else color:Lerp(Color3.new(0, 0, 0), 0.25)
	description.LeftLegColor = legs
	description.RightLegColor = legs
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		model = fallbackModel(color)
	end
	local built = model :: Model
	built.Name = name
	for _, item in built:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = item.Name ~= "HumanoidRootPart"
			item.Anchored = item.Name == "HumanoidRootPart"
			item.Massless = true
		elseif item:IsA("Script") or item:IsA("LocalScript") then
			item:Destroy()
		end
	end
	local humanoid = built:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = name
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.NameDisplayDistance = 90
		humanoid.EvaluateStateMachine = false
		humanoid.BreakJointsOnDeath = false
	end
	CollectionService:AddTag(built, BOT_TAG)
	return built
end

local function loadTracks(model: Model): { [string]: AnimationTrack }
	local tracks = {}
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if humanoid and not animator then
		local created = Instance.new("Animator")
		created.Parent = humanoid
		animator = created
	end
	if animator then
		for key, id in ANIMATIONS do
			local animation = Instance.new("Animation")
			animation.AnimationId = id
			local ok, track = pcall(function()
				return (animator :: Animator):LoadAnimation(animation)
			end)
			if ok and track then
				track.Looped = key ~= "Jump"
				tracks[key] = track
			end
		end
	end
	return tracks
end

local function play(bot: Bot, key: string)
	if bot.Playing == key then
		return
	end
	local old = bot.Playing and bot.Tracks[bot.Playing]
	if old then
		old:Stop(0.15)
	end
	bot.Playing = key
	local track = bot.Tracks[key]
	if track then
		track:Play(0.15)
	end
end

local function apply(bot: Bot)
	local facing = Vector3.new(bot.Facing.X, 0, bot.Facing.Z)
	if facing.Magnitude < 0.01 then
		facing = Vector3.new(0, 0, -1)
	end
	local origin = bot.Position + Vector3.new(0, ROOT_HEIGHT, 0)
	local target = CFrame.lookAt(origin, origin + facing)
	-- (ein stehender Bot wird nicht jedes Bild neu gesetzt und an alle Clients geschickt)
	if bot.Model:GetPivot() ~= target then
		bot.Model:PivotTo(target)
	end
end

-- Figur eines Bots anlegen (kann kurz dauern: Roblox baut die Figur)
function BotService.create(
	id: number,
	name: string,
	level: Config.BotLevel,
	cframe: CFrame,
	team: number?
): Bot
	local random = Random.new(id * 7919 + 13)
	local jersey = if team == 1 then Colors.Coral elseif team == 2 then Colors.Cyan else nil
	local model = buildModel(name, COLORS[(math.abs(id) - 1) % #COLORS + 1], jersey)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model:SetAttribute("BotId", id)
	model.Parent = botFolder()
	local bot: Bot = {
		Id = id,
		Name = name,
		Model = model,
		Root = root,
		Level = level,
		Speed = Movement.SprintSpeed * level.Speed * random:NextNumber(0.96, 1.02),
		Position = cframe.Position,
		Facing = cframe.LookVector,
		Node = 0,
		Move = nil,
		State = "Frozen",
		Until = 0,
		Think = 0,
		Random = random,
		Spread = Vector3.new(random:NextNumber(-1.3, 1.3), 0, random:NextNumber(-1.3, 1.3)),
		Tracks = loadTracks(model),
		Playing = nil,
		Data = {},
	}
	apply(bot)
	play(bot, "Idle")
	table.insert(bots, bot)
	return bot
end

function BotService.list(): { Bot }
	return bots
end

function BotService.byModel(model: Instance): Bot?
	for _, bot in bots do
		if bot.Model == model then
			return bot
		end
	end
	return nil
end

function BotService.clear()
	for _, bot in bots do
		bot.Model:Destroy()
	end
	table.clear(bots)
end

-- Vor dem Start stehen Bots still; danach spielen sie
function BotService.setFrozen(frozen: boolean)
	for _, bot in bots do
		if frozen then
			bot.State = "Frozen"
			bot.Move = nil
		elseif bot.State == "Frozen" then
			bot.State = "Idle"
			-- nicht alle im selben Augenblick: jeder reagiert etwas anders
			bot.Think = os.clock() + bot.Random:NextNumber(0.05, 0.1 + bot.Level.Reaction * 0.5)
		end
	end
end

-- Figur ein- oder ausblenden, ohne sie aus dem Spiel zu nehmen (z. B. Geist, Wiedereinstieg)
function BotService.setVisible(bot: Bot, visible: boolean)
	bot.Model.Parent = if visible then botFolder() else nil
end

-- Figur an einen Ort stellen (Start, Wiedereinstieg, Podest)
function BotService.place(bot: Bot, cframe: CFrame, node: number?)
	bot.Position = cframe.Position
	bot.Facing = cframe.LookVector
	bot.Node = node or 0
	bot.Move = nil
	if bot.State ~= "Frozen" then
		bot.State = "Idle"
	end
	bot.Model.Parent = botFolder()
	apply(bot)
	play(bot, "Idle")
end

-- Aus dem Spiel nehmen (ausgeschieden): die Figur verschwindet
function BotService.remove(bot: Bot)
	bot.State = "Gone"
	bot.Move = nil
	bot.Model.Parent = nil
end

-- Der Sternenschuss hat den Bot getroffen: er wird weggestoßen und landet – oder fällt
-- speed = Stoß in Studs/s (Standard Config.Push.Speed), lift = nach oben, stun = Starre danach
function BotService.push(bot: Bot, direction: Vector3, speed: number?, lift: number?, stun: number?)
	if bot.State == "Gone" or bot.State == "Fall" or bot.State == "Frozen" then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	local distance = (speed or Config.Push.Speed) * 0.22
	bot.Move = {
		From = bot.Position,
		Node = nil,
		Target = bot.Position + flat.Unit * distance,
		T = 0,
		Duration = 0.55,
		Arc = 3.5 * (lift or Config.Push.Lift) / Config.Push.Lift,
		Fail = false,
	}
	bot.Node = 0
	bot.State = "Stun"
	bot.Until = os.clock() + 0.55 + (stun or Config.Push.Stun)
	play(bot, "Fall")
end

-- Steht unter diesem Punkt etwas, worauf man landen kann?
local function groundBelow(position: Vector3, level: Instance?): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { botFolder() }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -9, 0), params)
	if hit and (not level or hit.Instance:IsDescendantOf(level)) then
		return hit.Position
	end
	return nil
end

local function startMove(bot: Bot, node: Nav.Node, from: Nav.Node?, now: number, float: number?)
	local target = Nav.position(node, now) + bot.Spread
	local delta = target - bot.Position
	local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
	-- auf derselben festen Fläche wird gelaufen, sonst entscheidet die Entfernung
	local walk = from ~= nil and from.Surface ~= 0 and from.Surface == node.Surface
	local hop = not walk and (flat > 7 or math.abs(delta.Y) > 1.6 or node.Platform ~= nil)
	local duration = math.max(0.22, flat / bot.Speed)
	local arc = 0
	if hop then
		arc = math.clamp(flat * 0.2 + math.max(0, delta.Y) * 0.55, 2.2, 15)
		duration = math.max(duration, 0.4 + math.max(0, delta.Y) / 34)
	end
	-- weiter, schwebender Sprung (von einer Blinkplatte, die gleich weg ist, auf die nächste)
	if float then
		hop = true
		duration = math.max(duration, float)
		arc = math.max(arc, 4.5)
	end
	-- Fehltritte: je schwächer der Bot, desto öfter reicht ein Sprung nicht
	-- (ein Bot macht rund zwei Sprünge pro Sekunde: Mistakes zählt Fehltritte pro Minute)
	local fail = hop and bot.Random:NextNumber() < bot.Level.Mistakes / 110
	bot.Move = {
		From = bot.Position,
		Node = node,
		Target = target,
		T = 0,
		Duration = duration,
		Arc = arc,
		Fail = fail,
	}
	bot.State = "Move"
	bot.Node = 0
	play(bot, if hop then "Jump" else "Run")
end

-- Ein Schritt für alle Bots. graph = Wegenetz der Map, level = Map (für den Boden-Test)
function BotService.step(dt: number, graph: Nav.Graph, level: Instance?, voidHeight: number, brain: Brain)
	local now = workspace:GetServerTimeNow()
	local clock = os.clock()
	for _, bot in bots do
		if bot.State == "Gone" or bot.State == "Frozen" then
			continue
		end
		local drive = brain.drive
		if drive and drive(bot, dt, now) then
			apply(bot)
			continue
		end

		local move = bot.Move
		if move then
			move.T = math.min(1, move.T + dt / move.Duration)
			local target = if move.Node then Nav.position(move.Node, now) + bot.Spread else move.Target
			local alpha = move.T
			-- Fehltritt: auf halbem Weg verliert der Sprung an Schwung
			local reach = if move.Fail then math.min(alpha, 0.62 + (alpha - 0.62) * 0.15) else alpha
			local position = move.From:Lerp(target, reach)
			local height = math.sin(alpha * math.pi) * move.Arc
			if move.Fail and alpha > 0.62 then
				height -= (alpha - 0.62) * 30
			end
			local facing = Vector3.new(target.X - move.From.X, 0, target.Z - move.From.Z)
			if facing.Magnitude > 0.1 then
				bot.Facing = bot.Facing:Lerp(facing.Unit, math.min(1, dt * 12))
			end
			bot.Position = position + Vector3.new(0, height, 0)
			if move.T >= 1 then
				bot.Move = nil
				if move.Fail then
					bot.State = "Fall"
					play(bot, "Fall")
				elseif move.Node then
					local node = move.Node
					if Nav.solid(node, now) then
						bot.Node = node.Id
						bot.State = "Idle"
						bot.Think = clock + bot.Random:NextNumber(0, bot.Level.Reaction * 0.35)
						brain.arrived(bot, node)
					else
						-- die Plattform ist weg: er fällt
						bot.State = "Fall"
						play(bot, "Fall")
					end
				else
					-- nach einem Stoß: landen, wenn da Boden ist
					local ground = groundBelow(bot.Position, level)
					if ground then
						bot.Position = ground
						local near = Nav.nearest(graph, ground, function(candidate)
							return Nav.solid(candidate, now)
								and (Nav.position(candidate, now) - ground).Magnitude < 9
						end)
						bot.Node = if near then near.Id else 0
					else
						bot.State = "Fall"
						play(bot, "Fall")
					end
				end
			end
		elseif bot.State == "Fall" then
			bot.Position += Vector3.new(0, -Movement.MaxFallSpeed * 0.7 * dt, 0)
			if bot.Position.Y < voidHeight - 4 or bot.Position.Y < -VOID_DROP * 20 then
				local nodeId, wait = brain.fell(bot)
				local node = nodeId and graph.Nodes[nodeId]
				if node then
					bot.Position = Nav.position(node, now) + bot.Spread
					bot.Node = node.Id
					bot.State = "Stun"
					bot.Until = clock + (wait or 1.5)
					play(bot, "Idle")
				elseif bot.State == "Fall" then
					-- ausgeschieden (hat der Modus ihn nicht selbst woandershin gestellt: Geist)
					BotService.remove(bot)
					continue
				end
			end
		elseif bot.State == "Stun" then
			if clock >= bot.Until then
				bot.State = "Idle"
				bot.Think = clock + bot.Level.Reaction
				play(bot, "Idle")
			end
		else
			-- steht: auf beweglichen Plattformen mitfahren, verschwundene verlassen
			local node = graph.Nodes[bot.Node]
			if node then
				if not Nav.solid(node, now) then
					bot.State = "Fall"
					bot.Node = 0
					play(bot, "Fall")
					apply(bot)
					continue
				end
				-- (auf festen Knoten bleibt er, wo er steht – z. B. auf seinem Startplatz)
				if node.Platform == "Mover" then
					bot.Position = Nav.position(node, now) + bot.Spread
				end
			end
			if clock >= bot.Think then
				local wanted = brain.think(bot)
				local nextNode = wanted and graph.Nodes[wanted]
				if nextNode and nextNode.Id ~= bot.Node then
					local target = Nav.position(nextNode, now) + bot.Spread
					local flat =
						Vector3.new(target.X - bot.Position.X, 0, target.Z - bot.Position.Z).Magnitude
					-- warten, bis die Plattform da ist und in Reichweite kommt
					-- (feste Knoten sind vom Bau her immer erreichbar, nur bewegliche kommen und gehen)
					local moving = nextNode.Platform == "Mover" or (node ~= nil and node.Platform == "Mover")
					local near = flat <= MOVER_REACH and math.abs(target.Y - bot.Position.Y) <= MOVER_STEP
					local waiting = bot.Data.WaitSince
					local patient = not waiting or clock - waiting < MOVER_PATIENCE
					-- blinkende Plattformen: sie muss bei der Landung da sein und noch kurz bleiben
					local travel = math.max(0.4, flat / bot.Speed)
					local open = Nav.solid(nextNode, now + travel)
						and (nextNode.Platform ~= "Blinker" or Nav.solid(nextNode, now + travel + 0.25))
					-- Blinkplatten-Kette: die eigene Platte ist gleich weg, die nächste erscheint
					-- erst – dann hilft nur der lange Sprung im letzten Moment
					local float: number? = nil
					if
						not open
						and node
						and nextNode.Platform == "Blinker"
						and Nav.remaining(node, now) < 0.2
					then
						if
							Nav.solid(nextNode, now + FLOAT_TIME)
							and Nav.solid(nextNode, now + FLOAT_TIME + 0.45)
						then
							open, float = true, FLOAT_TIME
						end
					end
					if open and (not moving or near or not patient) then
						bot.Data.WaitSince = nil
						startMove(bot, nextNode, node, now, float)
					else
						bot.Data.WaitSince = waiting or clock
						bot.Think = clock + 0.12
						play(bot, "Idle")
					end
				else
					bot.Think = clock + 0.2
					play(bot, "Idle")
				end
			end
		end
		apply(bot)
	end
end

return BotService
