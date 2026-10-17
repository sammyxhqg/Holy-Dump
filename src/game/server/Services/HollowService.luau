--!strict
-- Laternental (Welt 10): der gemeinsame Teil der Mechaniken auf dem Server.
--   * Spukglocken: die Phase je Glocken-Gruppe steht als Attribut am Level-Model
--     (SF_Bell_<Gruppe> = Phase, SF_BellAt_<Gruppe> = Server-Zeit, ab der sie gilt). Wer
--     die Glocke berührt, meldet es; der Server prüft Entfernung und Abklingzeit, schaltet um
--     und gibt den Blöcken Config.HollowMechanics.Bell.Blink Sekunden zum Blinken.
--   * Rollkürbisse: wer einen zerschmettert, bekommt Sternenstaub (Bahn und Takt sind über
--     die Server-Zeit bekannt – der Server prüft, ob dort gerade ein Kürbis rollt), und alle
--     Clients blenden ihn aus.
--   * Laterne und Besen der Mitspieler: der Server spiegelt sie als Attribute an der Figur,
--     damit alle sie sehen (Leuchtdauer bzw. Id der Schiene). Gerechnet wird beim Client.
-- Zurückgesetzt wird beim Laden, bei jedem neuen Lauf und – allein – nach jedem
-- Wiedereinstieg (die Glocken stehen dann wieder so wie beim Bau des Levels).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HollowCore = require(Shared.Gameplay.HollowCore)
local HollowMechanics = require(Shared.Config.HollowMechanics)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)

local LevelService = require(script.Parent.LevelService)

local Bell = HollowMechanics.Bell
local Roller = HollowMechanics.Roller

local HollowService = {}

local level: Model? = nil
local groups: { [string]: string } = {} -- Gruppe -> Phase beim Bau (Standard)
local rungAt: { [string]: number } = {} -- Gruppe -> letzte Umschaltung (Server-Zeit)
local smashed: { [string]: boolean } = {} -- "<Rutsche>:<Nr.>" in diesem Lauf
local rollerIds: { [Instance]: string } = {}
local rollerPaths: { [Instance]: HollowCore.Path } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function inLevel(instance: unknown): boolean
	local current = level
	return typeof(instance) == "Instance"
		and current ~= nil
		and (instance :: Instance):IsDescendantOf(current)
end

local function near(player: Player, position: Vector3, tolerance: number): boolean
	local root = rootOf(player)
	return root ~= nil and (root.Position - position).Magnitude <= tolerance
end

local function positionOf(instance: Instance): Vector3
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return Vector3.zero
end

---------------------------------------------------------------------------
-- Spukglocken
---------------------------------------------------------------------------

-- Phase einer Gruppe setzen (blink = die Blöcke blinken vorher, sonst sofort)
function HollowService.setBell(group: string, phase: string, blink: boolean?)
	local current = level
	if not current then
		return
	end
	local at = if blink then now() + Bell.Blink else 0
	current:SetAttribute(Bell.PhaseAttribute .. group, phase)
	current:SetAttribute(Bell.AtAttribute .. group, at)
	rungAt[group] = now()
end

function HollowService.getBell(group: string): string
	local current = level
	if not current then
		return Bell.Default
	end
	return (HollowCore.bellPhase(current, group, now()))
end

local function resetBells()
	for group, phase in groups do
		HollowService.setBell(group, phase, false)
		rungAt[group] = nil
	end
end

local function ring(player: Player, bell: unknown)
	if not inLevel(bell) or not CollectionService:HasTag(bell :: Instance, LevelTags.SpookBell) then
		return
	end
	local instance = bell :: Instance
	if not near(player, positionOf(instance), Bell.ServerTolerance) or LevelService.isBubbled(player) then
		return
	end
	local current = level :: Model
	local group = HollowCore.group(instance)
	local time = now()
	if time - (rungAt[group] or -math.huge) < Bell.Cooldown then
		return
	end
	-- vom Zustand aus, der gleich gilt (läutet jemand während des Blinkens, bleibt es dabei)
	local target = HollowCore.bellTarget(current, group)
	HollowService.setBell(group, HollowCore.otherPhase(target), true)
	-- wer geläutet hat, sehen alle (Klang und Welle an der Glocke)
	instance:SetAttribute("RungAt", time)
end

---------------------------------------------------------------------------
-- Rollkürbisse
---------------------------------------------------------------------------

local function rollerPath(roller: Instance): HollowCore.Path
	local path = rollerPaths[roller]
	if not path then
		path = HollowCore.path(HollowCore.readPoints(roller))
		rollerPaths[roller] = path
	end
	return path
end

local function smash(player: Player, roller: unknown, index: unknown)
	if not inLevel(roller) or not CollectionService:HasTag(roller :: Instance, LevelTags.PumpkinRoller) then
		return
	end
	if type(index) ~= "number" or index ~= math.floor(index) then
		return
	end
	local instance = roller :: Instance
	local id = rollerIds[instance]
	-- (eine Sternblase zerschmettert nichts)
	if not id or LevelService.isBubbled(player) then
		return
	end
	local key = id .. ":" .. index
	if smashed[key] then
		return
	end
	-- rollt dieser Kürbis gerade, und ist der Spieler bei ihm?
	local interval = instance:GetAttribute("Interval")
	local speed = instance:GetAttribute("Speed")
	local phase = instance:GetAttribute("Phase")
	local i = if type(interval) == "number" then interval else Roller.Interval
	local s = if type(speed) == "number" then speed else Roller.Speed
	local p = if type(phase) == "number" then phase else 0
	local path = rollerPath(instance)
	local distance = HollowCore.rollerDistance(now(), index, i, p, s)
	if distance < -s or distance > path.length + s * 2 then
		return
	end
	local position = HollowCore.at(path, distance)
	if not near(player, position, 18) then
		return
	end
	smashed[key] = true
	if Roller.Stardust > 0 then
		LevelService.award(player, Roller.Stardust)
	end
	Net.event(Net.Events.HollowState):FireAllClients({ Type = "Smash", Roller = instance, Index = index })
end

---------------------------------------------------------------------------
-- Laterne und Besen (nur Anzeige für die anderen)
---------------------------------------------------------------------------

local function setCharacter(player: Player, name: string, value: any)
	local character = player.Character
	if character then
		character:SetAttribute(name, value)
	end
end

local function lantern(player: Player, post: unknown)
	if not inLevel(post) or not CollectionService:HasTag(post :: Instance, LevelTags.LanternPost) then
		return
	end
	local instance = post :: Instance
	if not near(player, positionOf(instance), 18) then
		return
	end
	local duration = instance:GetAttribute("Duration")
	local seconds = if type(duration) == "number" then duration else HollowMechanics.Lantern.Duration
	setCharacter(player, HollowMechanics.Lantern.Attribute, now() + seconds)
end

local function broom(player: Player, start: unknown)
	if not inLevel(start) or not CollectionService:HasTag(start :: Instance, LevelTags.BroomStart) then
		return
	end
	local instance = start :: Instance
	local rail = instance:GetAttribute("Rail")
	if type(rail) ~= "string" or not near(player, positionOf(instance), 20) then
		return
	end
	setCharacter(player, HollowMechanics.Broom.Attribute, rail)
end

local function clearPlayer(player: Player)
	setCharacter(player, HollowMechanics.Broom.Attribute, nil)
	setCharacter(player, HollowMechanics.Lantern.Attribute, nil)
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function onLevelLoaded(model: Model)
	level = model
	table.clear(groups)
	table.clear(rungAt)
	table.clear(smashed)
	table.clear(rollerIds)
	table.clear(rollerPaths)
	local count = 0
	for _, instance in model:GetDescendants() do
		if
			CollectionService:HasTag(instance, LevelTags.SpookBell)
			or CollectionService:HasTag(instance, LevelTags.BellBlock)
		then
			local group = HollowCore.group(instance)
			if not groups[group] then
				-- Startphase der Gruppe: Attribut Start an einer Glocke, sonst der Standard
				groups[group] = Bell.Default
			end
			local start = instance:GetAttribute("Start")
			if type(start) == "string" and table.find(Bell.Phases, start) then
				groups[group] = start
			end
		elseif CollectionService:HasTag(instance, LevelTags.PumpkinRoller) then
			count += 1
			rollerIds[instance] = tostring(count)
		end
	end
	resetBells()
end

function HollowService.start()
	LevelService.LevelLoaded:Connect(onLevelLoaded)
	LevelService.RunStarted:Connect(function(player)
		table.clear(smashed)
		resetBells()
		clearPlayer(player)
	end)
	LevelService.Died:Connect(function(player)
		setCharacter(player, HollowMechanics.Broom.Attribute, nil)
	end)
	LevelService.PlayerRespawned:Connect(function(player)
		clearPlayer(player)
		-- allein: zurück am Checkpoint stehen die Glocken wieder wie gebaut (im Koop nicht –
		-- die anderen spielen weiter; die Level haben an jedem Abschnitt eine Glocke)
		if not LevelService.isCoop() then
			resetBells()
		end
	end)
	Net.on(Net.Events.HollowAction, function(player, action, a, b)
		if not level then
			return
		end
		if action == "Bell" then
			ring(player, a)
		elseif action == "Smash" then
			smash(player, a, b)
		elseif action == "Lantern" then
			lantern(player, a)
		elseif action == "Broom" then
			broom(player, a)
		elseif action == "BroomEnd" then
			setCharacter(player, HollowMechanics.Broom.Attribute, nil)
		end
	end)
end

return HollowService
