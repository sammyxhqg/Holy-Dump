--!strict
-- Figuren der Eröffnung: Pip, Lumi, Nox, Sternenkinder (Shared.Client.Actor) und die Kopie der
-- Spielfigur. Bewegung wird hier aus der Szenenzeit gerechnet, nie getweent:
--   hop      Sprung mit Antizipation (Ducken), Strecken beim Absprung, Stauchen bei der
--            Landung und Nachfedern (Squash & Stretch über Actor.setStretch)
--   turn     Drehung mit Ausholen und Überschwingen (die Figur dreht sich selbst nicht nach)
--   breathe  schwebendes Atmen im Stand
-- Während der Szene sind die anderen Spieler (und die eigene Figur, falls sie im Bild stünde)
-- ausgeblendet; am Ende kommt alles zurück, wie es war.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local ActorRigs = require(Shared.Config.ActorRigs)
local AnimationController = require(Shared.Client.Controllers.AnimationController)
local StandIns = require(Shared.Client.StandIns)

local Cast = {}

local player = Players.LocalPlayer

---------------------------------------------------------------------------
-- Figuren
---------------------------------------------------------------------------

function Cast.spawn(name: string, position: Vector3, scale: number?): Actor.Actor?
	StandIns.ensure(name)
	local ok, actor = pcall(Actor.new, name, position, 0)
	if not ok or not actor then
		return nil
	end
	if scale then
		actor:setScale(scale)
	end
	return actor
end

-- Haltung nur, wenn die Figur sie kennt (Ersatzfiguren haben nicht alle)
function Cast.pose(actor: Actor.Actor?, name: string?)
	if not actor or actor.destroyed then
		return
	end
	if name == nil then
		actor:pose(nil)
		return
	end
	local rig = ActorRigs[actor.name]
	if rig and rig.Poses[name] then
		actor:pose(name)
	end
end

function Cast.face(actor: Actor.Actor?, expression: string)
	if actor and not actor.destroyed then
		actor:setExpression(expression)
	end
end

-- Blickrichtung (Bogenmaß) zu einem Punkt (wie Actor.lookAt)
function Cast.yawTo(from: Vector3, to: Vector3): number
	local delta = to - from
	return math.atan2(-delta.X, -delta.Z)
end

local function angleDelta(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

-- Drehung von yaw0 nach yaw1 im Zeitfenster [start, start + time]: holt kurz in die
-- Gegenrichtung aus und schwingt über das Ziel hinaus (Back-Kurve)
function Cast.turn(t: number, start: number, time: number, yaw0: number, yaw1: number): number
	local alpha = math.clamp((t - start) / time, 0, 1)
	local delta = angleDelta(yaw0, yaw1)
	local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.InOut)
	return yaw0 + delta * eased
end

-- Pirouette: turns ganze Drehungen im Zeitfenster (holt aus, schwingt nach); außerhalb 0
function Cast.spin(t: number, start: number, time: number, turns: number): number
	if t < start or t > start + time then
		return 0
	end
	local alpha = (t - start) / time
	return turns
		* math.pi
		* 2
		* TweenService:GetValue(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.InOut)
end

-- Sprung zur Zeit t: liefert Höhe über der Grundlinie und Streckung (Squash & Stretch).
-- start = Beginn (Ducken), air = Flugzeit, height = Sprunghöhe
function Cast.hop(t: number, start: number, air: number, height: number): (number, number)
	local crouch = 0.14
	local land = 0.32
	local local_ = t - start
	if local_ < 0 or local_ > crouch + air + land then
		return 0, 1
	end
	if local_ < crouch then
		-- Antizipation: ducken (gestaucht)
		local a = local_ / crouch
		return -0.15 * math.sin(a * math.pi * 0.5), 1 - 0.22 * math.sin(a * math.pi * 0.5)
	end
	local_ -= crouch
	if local_ < air then
		local a = local_ / air
		local y = 4 * a * (1 - a) * height
		-- gestreckt beim Steigen und Fallen, rund am höchsten Punkt
		local stretch = 1 + 0.24 * math.abs(1 - 2 * a) ^ 1.5
		return y, stretch
	end
	local_ -= air
	-- Landung: gestaucht, federt über 1 hinaus und kommt zur Ruhe
	local a = local_ / land
	local squash = 1 - 0.3 * math.exp(-a * 5) * math.cos(a * math.pi * 2.2)
	return 0, squash
end

-- Atmen im Schweben (Streckung um 1)
function Cast.breathe(t: number, phase: number, amount: number?): number
	return 1 + (amount or 0.025) * math.sin(t * 2.1 + phase)
end

---------------------------------------------------------------------------
-- Spielfigur
---------------------------------------------------------------------------

-- Eingefrorene Kopie der Spielfigur (atmet mit der Idle-Animation, kollidiert mit nichts).
-- Name "StandIn": die eigenen Begleiter (FollowerController) bleiben bei ihr.
function Cast.standIn(folder: Instance): (Model?, number)
	local character = player.Character
	if not character then
		return nil, 3
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Höhe der Wurzel über dem Boden (Beinlänge + halbe Wurzel)
	local height = if humanoid and root then humanoid.HipHeight + root.Size.Y / 2 else 3
	local archivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(function()
		return character:Clone()
	end)
	character.Archivable = archivable
	if not ok or not copy then
		return nil, height
	end
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = descendant.Name == "HumanoidRootPart"
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.LocalTransparencyModifier = 0
		elseif descendant:IsA("Decal") then
			-- (die echte Figur ist während der Szene ausgeblendet: das Gesicht der Kopie nicht)
			descendant.LocalTransparencyModifier = 0
		elseif descendant:IsA("LuaSourceContainer") or descendant:IsA("Sound") then
			descendant:Destroy()
		elseif descendant:IsA("Humanoid") then
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			descendant.EvaluateStateMachine = false
		end
	end
	copy.Name = "StandIn"
	copy.Parent = folder
	pcall(AnimationController.attach, copy, AnimationController.idleState)
	return copy, height
end

---------------------------------------------------------------------------
-- Andere Spieler ausblenden
---------------------------------------------------------------------------

type Hidden = {
	parts: { [Instance]: number }, -- BasePart/Decal -> alter LocalTransparencyModifier
	names: { [Humanoid]: Enum.HumanoidDisplayDistanceType },
	connections: { RBXScriptConnection },
}

local hidden: Hidden? = nil

local function hideCharacter(state: Hidden, character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			if state.parts[descendant] == nil then
				state.parts[descendant] = (descendant :: any).LocalTransparencyModifier
			end
			(descendant :: any).LocalTransparencyModifier = 1
		elseif descendant:IsA("Humanoid") then
			if state.names[descendant] == nil then
				state.names[descendant] = descendant.DisplayDistanceType
			end
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
	end
end

-- Alle Spielerfiguren (auch die eigene) unsichtbar machen, solange die Szene läuft
function Cast.hidePlayers()
	if hidden then
		return
	end
	local state: Hidden = { parts = {}, names = {}, connections = {} }
	hidden = state
	local function watch(other: Player)
		if other.Character then
			hideCharacter(state, other.Character)
		end
		table.insert(
			state.connections,
			other.CharacterAdded:Connect(function(character)
				task.wait(0.5)
				if hidden == state then
					hideCharacter(state, character)
				end
			end)
		)
	end
	for _, other in Players:GetPlayers() do
		watch(other)
	end
	table.insert(state.connections, Players.PlayerAdded:Connect(watch))
	-- (Kleidung, die erst später geladen wird: ab und zu nachziehen)
	table.insert(
		state.connections,
		game:GetService("RunService").Heartbeat:Connect(function()
			if math.random() < 0.02 then
				for _, other in Players:GetPlayers() do
					if other.Character then
						hideCharacter(state, other.Character)
					end
				end
			end
		end)
	)
end

function Cast.showPlayers()
	local state = hidden
	hidden = nil
	if not state then
		return
	end
	for _, connection in state.connections do
		connection:Disconnect()
	end
	for instance, value in state.parts do
		if instance.Parent then
			(instance :: any).LocalTransparencyModifier = value
		end
	end
	for humanoid, value in state.names do
		if humanoid.Parent then
			humanoid.DisplayDistanceType = value
		end
	end
end

return Cast
