--!strict
-- Inszenierung des Scheiterns (wie in klassischen Jump'n'Runs): Die Kamera bleibt
-- stehen und schaut der Figur nach, die Musik wird leise, ein kurzes Motiv erklingt.
--   Abgrund:  die Figur fällt weiter in die Tiefe, die Kamera sieht von oben zu.
--             Die Kamera bleibt schon stehen, sobald der Sturz verloren ist (tief
--             unter dem letzten Boden und nichts mehr darunter) – nicht erst, wenn
--             der Server den Tod meldet. Fängt sich die Figur doch noch, folgt sie wieder.
--   sonst:    die Figur wird hochgeschleudert und fällt schlaff zu Boden
-- In beiden Fällen ist die Figur ein Ragdoll (Shared.Gameplay.Ragdoll): die Gelenke
-- sind los, Arme und Beine schlenkern und stoßen an – sie fällt nicht steif um.
-- Der Server wartet so lange mit dem Wiedereinstieg (LevelService, Delay im
-- "Died"-Ereignis); kurz davor blendet der LevelController ab.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local DragonFlight = require(Shared.Config.DragonFlight)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local HollowMechanics = require(Shared.Config.HollowMechanics)
local LevelTags = require(Shared.Config.LevelTags)
local Ragdoll = require(Shared.Gameplay.Ragdoll)
local MovementController = require(Shared.Client.Controllers.MovementController)

local CameraController = require(script.Parent.CameraController)
local LevelController = require(script.Parent.LevelController)

local HOP_SPEED = 34 -- Studs/s nach oben, wenn die Figur getroffen wird
local HOP_BACK = 9 -- und so schnell nach hinten
local SPIN = 6 -- Drall (rad/s), damit sie sich überschlägt
local LOOK_SHARPNESS = 7
local DOOM_DROP = 13 -- so tief unter dem letzten festen Boden gilt ein Sturz als verloren
local DOOM_SPEED = -14 -- und so schnell muss es dabei abwärts gehen

local DeathController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local dying = false
local fixed = Vector3.zero -- hier bleibt die Kamera stehen
local limp: Model? = nil -- Figur, die gerade Ragdoll ist
local collisions: { [BasePart]: boolean } = {} -- CanCollide vor dem Ragdoll
local steppedConnection: RBXScriptConnection? = nil
local falling = false -- Kamera steht schon, der Tod ist noch nicht gemeldet
local bubbled = false -- Koop: die Figur schwebt in der Sternblase (Server bewegt sie)
local lastGroundY = math.huge
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function voidHeight(): number
	local level = workspace:FindFirstChild("Level")
	local void = level and level:GetAttribute("VoidHeight")
	return if type(void) == "number" then void else LevelTags.DefaultVoidHeight
end

-- Ist der Sturz nicht mehr zu retten? (tief unter dem letzten Boden, schnell abwärts,
-- und bis zum Abgrund kommt nichts mehr, worauf man landen könnte)
local function doomed(root: BasePart): boolean
	-- als Sternbild-Drache sinkt man absichtlich tief über die Wolken
	local character = player.Character
	if character and character:GetAttribute(DragonFlight.Attributes.Flying) ~= nil then
		return false
	end
	-- auf dem Besen (Laternental) geht es die Schiene auch steil hinab
	if character and character:GetAttribute(HollowMechanics.Broom.Attribute) ~= nil then
		return false
	end
	local position = root.Position
	if root.AssemblyLinearVelocity.Y > DOOM_SPEED or position.Y > lastGroundY - DOOM_DROP then
		return false
	end
	local depth = position.Y - voidHeight()
	if depth <= 0 then
		return true
	end
	rayParams.FilterDescendantsInstances = { player.Character :: Instance }
	return workspace:Raycast(position, Vector3.new(0, -depth - 6, 0), rayParams) == nil
end

-- Figur schlaff machen: Gelenke los, Humanoid hält sie nicht mehr aufrecht, Arme und
-- Beine stoßen an (der Humanoid schaltet das sonst jeden Frame wieder ab)
local function goLimp(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or limp then
		return
	end
	limp = character
	table.clear(collisions)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			collisions[part] = part.CanCollide
		end
	end
	Ragdoll.set(character, true)
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	steppedConnection = RunService.Stepped:Connect(function()
		for part in collisions do
			part.CanCollide = part.Name ~= "HumanoidRootPart"
		end
	end)
end

local function standUp()
	local character = limp
	limp = nil
	if steppedConnection then
		steppedConnection:Disconnect()
		steppedConnection = nil
	end
	for part, value in collisions do
		if part.Parent then
			part.CanCollide = value
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
	end
	table.clear(collisions)
	if character and character.Parent then
		Ragdoll.set(character, false)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Physics then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
end

-- Steuerung zurückgeben – nicht, solange das Pause-Menü (oder ein anderes Fenster) offen ist
-- (dort gibt "Weiter" sie frei) und nicht auf dem Ergebnis-Screen
local function release()
	local app = AppStore:get()
	if app.modal == nil and app.phase == "Playing" then
		MovementController.setEnabled(true)
	end
end

local function finish()
	lastGroundY = math.huge
	if bubbled then
		-- aus der Blase befreit (oder Neustart): wieder selbst steuern
		bubbled = false
		release()
	end
	if falling and not dying then
		falling = false
		CameraController.setEnabled(true)
	end
	if not dying then
		return
	end
	dying = false
	falling = false
	standUp()
	release()
	CameraController.setEnabled(true)
	AudioController.duckMusic(1, 0.6)
end

local function begin(reason: string?)
	local root = rootPart()
	if dying or not root then
		return
	end
	dying = true
	if not falling then
		fixed = camera.CFrame.Position
	end
	MovementController.setEnabled(false)
	CameraController.setEnabled(false)
	AudioController.duckMusic(0.2, 0.25)
	AudioController.play("Death")
	HapticsController.pulse(0.9, 0.35)
	local character = player.Character
	if character then
		goLimp(character)
	end
	if reason ~= "Void" then
		-- getroffen: hoch und nach hinten geschleudert, mit Drall
		local look = root.CFrame.LookVector
		local back = -Vector3.new(look.X, 0, look.Z)
		root.AssemblyLinearVelocity = back * HOP_BACK + Vector3.new(0, HOP_SPEED, 0)
		root.AssemblyAngularVelocity = root.CFrame.RightVector * -SPIN + Vector3.new(0, SPIN * 0.4, 0)
	else
		-- im Sturz: nur ein wenig Drall, die Figur trudelt
		root.AssemblyAngularVelocity = root.CFrame.RightVector * (SPIN * 0.5)
	end
end

local function update(dt: number)
	local root = rootPart()
	if not root then
		return
	end
	if not dying then
		if MovementController.isGrounded() then
			lastGroundY = root.Position.Y
		end
		if falling then
			-- doch noch gefangen (Aufwind, Pflanze, Boden)? Dann folgt die Kamera wieder.
			if MovementController.isGrounded() or root.AssemblyLinearVelocity.Y > 4 then
				falling = false
				CameraController.setEnabled(true)
				return
			end
		elseif doomed(root) then
			falling = true
			fixed = camera.CFrame.Position
			CameraController.setEnabled(false)
		else
			return
		end
	end
	-- Kamera steht, der Blick folgt der Figur
	local wanted = CFrame.lookAt(fixed, root.Position)
	camera.CFrame = camera.CFrame:Lerp(wanted, 1 - math.exp(-LOOK_SHARPNESS * dt))
end

-- Koop: nach dem Sturz geht es in die Sternblase. Die Figur steht wieder gerade,
-- die Kamera folgt ihr, steuern kann man erst nach der Befreiung.
local function enterBubble()
	dying = false
	falling = false
	standUp()
	bubbled = true
	MovementController.setEnabled(false)
	CameraController.setEnabled(true)
	CameraController.snap()
	AudioController.duckMusic(1, 0.6)
end

function DeathController.start()
	LevelController.Event:Connect(function(kind, payload)
		if kind == "Died" then
			begin(payload.Reason)
		elseif kind == "Bubble" then
			enterBubble()
		elseif kind == "Respawn" or kind == "Start" or kind == "Result" then
			finish()
		end
	end)
	RunService:BindToRenderStep("SF_Death", Enum.RenderPriority.Camera.Value + 2, update)
end

return DeathController
