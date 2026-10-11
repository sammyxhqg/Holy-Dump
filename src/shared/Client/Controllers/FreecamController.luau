--!strict
-- Freie Kamera für Entwickler (Config.Freecam nennt Steuerung und Werte). Nur wer vom
-- Server als Entwickler markiert ist (Attribut "SF_Dev"), kann sie einschalten – mit
-- Umschalt + F oder über Einstellungen > Entwickler.
--
-- Solange sie an ist:
--   * die Kamera gehört ihr: sie setzt das Bild nach allen anderen Kameras des Spiels
--     (Level, Weltkarte, Roblox-Standard), die einfach weiterlaufen und danach wieder
--     übernehmen
--   * die gesamte UI ist ausgeblendet: eigene Ebenen (AppStore.uiHidden, ScaledScreen),
--     alles Übrige im PlayerGui, Namensschilder und Sprechblasen in der Welt sowie die
--     Roblox-Oberfläche (Topbar, Chat, Spielerliste). Der Mauszeiger ist weg, die Maus
--     schaut sich um.
--   * die Figur bleibt stehen, und keine Taste erreicht das Spiel (Menü-Kürzel, Pause ...)
-- Cutscenes, Reisen und Phasenwechsel schalten sie von selbst ab.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local Config = require(Shared.Config.Freecam)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local InputController = require(script.Parent.InputController)
local MovementController = require(script.Parent.MovementController)
local Store = require(Shared.Util.Store)

export type FreecamState = { active: boolean }

type Hidden = { wanted: boolean, connection: RBXScriptConnection }

local ACTION = "SF_Freecam"
local STEP = "SF_Freecam"
-- Welt, deren eigene Leuchtschilder (Lichtscheine um Sammelobjekte ...) zum Bild gehören
local WORLD_ROOTS = { Lobby = true, WorldMap = true, Level = true }
local PRESET_KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}
local PITCH_LIMIT = math.rad(89)

local FreecamController = {}

FreecamController.Store = Store.new({ active = false } :: FreecamState)

local player = Players.LocalPlayer
local active = false

-- Lage und Einstellungen (bleiben für die Sitzung erhalten)
local position = Vector3.zero
local velocity = Vector3.zero
local yaw, pitch = 0, 0
local yawGoal, pitchGoal = 0, 0
local fov, fovGoal = Config.Fov, Config.Fov
local speed = Config.Speed
local smooth = false

-- Zustand vor dem Einschalten
local previousFov = 70
local previousType = Enum.CameraType.Custom
local previousCore: { [Enum.CoreGuiType]: boolean } = {}
local hidden: { [LayerCollector]: Hidden } = {}
local connections: { RBXScriptConnection } = {}

local function isDeveloper(): boolean
	return player:GetAttribute("SF_Dev") == true
end

local function allowed(): boolean
	local state = AppStore:get()
	return (state.phase == "Lobby" or state.phase == "Map" or state.phase == "Playing")
		and state.modal == nil
		and state.travel == nil
		and not state.fade
		and CutsceneStore:get().active == nil
end

local function damp(current: number, target: number, sharpness: number, dt: number): number
	return current + (target - current) * (1 - math.exp(-sharpness * dt))
end

---------------------------------------------------------------------------
-- UI ausblenden
---------------------------------------------------------------------------

-- Gehört dieses Schild zur UI? Im PlayerGui alles; in der Welt nur Schilder mit Text
-- (Namensschilder, Sprechblasen, Hinweise) – Lichtscheine und Effekte bleiben im Bild.
local function isInterface(gui: LayerCollector): boolean
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui and gui:IsDescendantOf(playerGui) then
		-- die eigenen Ebenen blendet ScaledScreen selbst aus (AppStore.uiHidden)
		return not (gui:IsA("ScreenGui") and string.sub(gui.Name, 1, 3) == "SF_")
	end
	if not gui:IsA("BillboardGui") then
		return false
	end
	local current = gui.Parent
	while current and current ~= workspace do
		if current.Parent == workspace and WORLD_ROOTS[current.Name] then
			return false
		end
		current = current.Parent
	end
	return gui:FindFirstChildWhichIsA("TextLabel", true) ~= nil
end

local function hide(instance: Instance)
	if not active or not instance:IsA("LayerCollector") or hidden[instance] or not isInterface(instance) then
		return
	end
	local entry: Hidden
	entry = {
		wanted = instance.Enabled,
		-- jemand schaltet es währenddessen ein: merken, aber aus lassen
		connection = instance:GetPropertyChangedSignal("Enabled"):Connect(function()
			if active and instance.Enabled then
				entry.wanted = true
				instance.Enabled = false
			end
		end),
	}
	hidden[instance] = entry
	instance.Enabled = false
end

local function hideInterface()
	AppStore:set({ uiHidden = true })
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	for _, root in { playerGui :: Instance?, workspace } do
		if root then
			for _, instance in root:GetDescendants() do
				hide(instance)
			end
			table.insert(
				connections,
				root.DescendantAdded:Connect(function(instance)
					if instance:IsA("LayerCollector") then
						-- erst im nächsten Schritt: dann hängt auch sein Inhalt daran
						task.defer(hide, instance)
					end
				end)
			)
		end
	end
	-- Roblox-Oberfläche: Zustand merken und alles aus
	table.clear(previousCore)
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, kind)
			if ok then
				previousCore[kind] = enabled
			end
		end
	end
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
	pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", false)
end

local function showInterface()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for gui, entry in hidden do
		entry.connection:Disconnect()
		if gui.Parent then
			gui.Enabled = entry.wanted
		end
	end
	table.clear(hidden)
	pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", true)
	for kind, enabled in previousCore do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, enabled)
	end
	AppStore:set({ uiHidden = false })
end

---------------------------------------------------------------------------
-- Kamera
---------------------------------------------------------------------------

local function rotation(): CFrame
	return CFrame.fromOrientation(pitch, yaw, 0)
end

local function report()
	print(
		string.format(
			"[Freecam] Tempo %.0f Studs/s, Blickwinkel %.0f°, weiche Fahrt %s",
			speed,
			fovGoal,
			if smooth then "an" else "aus"
		)
	)
end

local function setSpeed(value: number)
	speed = math.clamp(value, Config.MinSpeed, Config.MaxSpeed)
	report()
end

local function setFov(value: number)
	fovGoal = math.clamp(value, Config.MinFov, Config.MaxFov)
	report()
end

-- Die eigene Figur an die Stelle der Kamera holen (ihre Physik gehört dem Client)
local function bringCharacter()
	local character = player.Character
	if not character or not character:FindFirstChild("HumanoidRootPart") then
		return
	end
	MovementController.teleport(CFrame.new(position) * CFrame.Angles(0, yaw, 0))
	print("[Freecam] Figur hierher geholt")
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- andere Kameras stellen Maus und Art jeden Frame zurück: hier zuletzt
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false

	-- umsehen (bei engem Blickwinkel feiner)
	local delta = UserInputService:GetMouseDelta()
	local sensitivity = math.rad(Config.LookSensitivity) * (fov / 70)
	yawGoal -= delta.X * sensitivity
	pitchGoal = math.clamp(pitchGoal - delta.Y * sensitivity, -PITCH_LIMIT, PITCH_LIMIT)

	local function down(key: Enum.KeyCode): boolean
		return UserInputService:IsKeyDown(key)
	end
	local sharpness = if smooth then Config.SmoothSharpness else Config.Sharpness
	yaw = damp(yaw, yawGoal, sharpness.Look, dt)
	pitch = damp(pitch, pitchGoal, sharpness.Look, dt)

	-- Blickwinkel
	local zoom = (if down(Enum.KeyCode.Up) then -1 else 0) + (if down(Enum.KeyCode.Down) then 1 else 0)
	if zoom ~= 0 then
		fovGoal = math.clamp(fovGoal + zoom * Config.FovRate * dt, Config.MinFov, Config.MaxFov)
	end
	fov = damp(fov, fovGoal, if smooth then 3 else 12, dt)

	-- fliegen
	local x = (if down(Enum.KeyCode.D) then 1 else 0) - (if down(Enum.KeyCode.A) then 1 else 0)
	local z = (if down(Enum.KeyCode.W) then 1 else 0) - (if down(Enum.KeyCode.S) then 1 else 0)
	local y = (if down(Enum.KeyCode.E) or down(Enum.KeyCode.Space) then 1 else 0)
		- (if down(Enum.KeyCode.Q) then 1 else 0)
	local facing = rotation()
	local wish = facing:VectorToWorldSpace(Vector3.new(x, 0, -z)) + Vector3.new(0, y, 0)
	if wish.Magnitude > 1 then
		wish = wish.Unit
	end
	local pace = speed
	if down(Enum.KeyCode.LeftShift) or down(Enum.KeyCode.RightShift) then
		pace *= Config.Fast
	end
	if down(Enum.KeyCode.LeftControl) or down(Enum.KeyCode.RightControl) then
		pace *= Config.Slow
	end
	velocity = velocity:Lerp(wish * pace, 1 - math.exp(-sharpness.Move * dt))
	position += velocity * dt

	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = fov
	camera.CFrame = CFrame.new(position) * facing
	camera.Focus = CFrame.new(position)
end

---------------------------------------------------------------------------
-- An und aus
---------------------------------------------------------------------------

local function shiftDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

local function controlDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
end

-- Fängt alle Tasten und Mausknöpfe ab, solange die freie Kamera an ist
local function onInput(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local notches = input.Position.Z
		if controlDown() then
			setFov(fovGoal - notches * Config.FovStep)
		else
			setSpeed(speed * Config.SpeedStep ^ notches)
		end
	elseif state == Enum.UserInputState.Begin then
		local key = input.KeyCode
		local preset = PRESET_KEYS[key]
		if key == Config.ToggleKey and shiftDown() then
			FreecamController.setActive(false)
		elseif preset and Config.SpeedPresets[preset] then
			setSpeed(Config.SpeedPresets[preset])
		elseif key == Enum.KeyCode.C then
			smooth = not smooth
			report()
		elseif key == Enum.KeyCode.R then
			speed, fovGoal, smooth = Config.Speed, Config.Fov, false
			report()
		elseif key == Enum.KeyCode.T then
			bringCharacter()
		end
	end
	return Enum.ContextActionResult.Sink
end

function FreecamController.isActive(): boolean
	return active
end

function FreecamController.setActive(value: boolean)
	if value == active then
		return
	end
	local camera = workspace.CurrentCamera
	if value then
		if not isDeveloper() or not allowed() or not camera then
			return
		end
		active = true
		-- dort beginnen, wo die Kamera gerade steht
		position = camera.CFrame.Position
		velocity = Vector3.zero
		local startPitch, startYaw = camera.CFrame:ToOrientation()
		yaw, yawGoal = startYaw, startYaw
		pitch, pitchGoal = startPitch, startPitch
		previousFov = camera.FieldOfView
		previousType = camera.CameraType
		fov = previousFov
		hideInterface()
		InputController.block("Freecam", true)
		ContextActionService:BindActionAtPriority(
			ACTION,
			onInput,
			false,
			Enum.ContextActionPriority.High.Value + 1000,
			Enum.UserInputType.Keyboard,
			Enum.UserInputType.MouseWheel,
			Enum.UserInputType.MouseButton1,
			Enum.UserInputType.MouseButton2,
			Enum.UserInputType.MouseButton3
		)
		-- nach den Kameras des Spiels und der Cutscenes, vor Wolkenmeer und Tiefenschärfe
		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 25, step)
		print("[Freecam] an – Steuerung siehe Config.Freecam (Umschalt + F beendet)")
		report()
	else
		active = false
		RunService:UnbindFromRenderStep(STEP)
		ContextActionService:UnbindAction(ACTION)
		InputController.block("Freecam", false)
		showInterface()
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		if camera then
			camera.FieldOfView = previousFov
			-- (in der Sternwarte läuft die Roblox-Kamera: sie übernimmt nur als "Custom" wieder)
			camera.CameraType = previousType
		end
		print("[Freecam] aus")
	end
	FreecamController.Store:set({ active = active })
end

function FreecamController.toggle()
	FreecamController.setActive(not active)
end

function FreecamController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if
			not active
			and not processed
			and input.KeyCode == Config.ToggleKey
			and shiftDown()
			and UserInputService:GetFocusedTextBox() == nil
		then
			FreecamController.setActive(true)
		end
	end)
	-- Cutscene, Reise, Abblenden, Phasenwechsel: die freie Kamera gibt von selbst ab
	local function check()
		if active and not allowed() then
			FreecamController.setActive(false)
		end
	end
	AppStore.Changed:Connect(check)
	CutsceneStore.Changed:Connect(check)
end

return FreecamController
