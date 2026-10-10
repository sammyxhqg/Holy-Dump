--!strict
-- Vereinheitlichte Eingaben für Tastatur, Controller und Touch.
-- Aktionen: "Jump", "Sprint" (halten), "Action" (Stampfen/Weitsprung) und
-- "Link" (halten: mit Freunden zu einem Sternbild verbinden, nur im Koop).
-- Touch-Buttons der UI rufen InputController.set(...) auf, der Touch-Stick
-- InputController.setTouchMove(...). Bewegung: WASD/Pfeile, linker Stick, Touch-Stick.
-- Die Roblox-Standardsteuerung ist im Gameplay-Place abgeschaltet (Scriptable).

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage:WaitForChild("Shared").Util.Signal)

export type ActionName = "Jump" | "Sprint" | "Action" | "Link"

local BINDINGS: { [ActionName]: { Enum.KeyCode } } = {
	Jump = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA },
	Sprint = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL3 },
	Action = {
		Enum.KeyCode.LeftControl,
		Enum.KeyCode.C,
		Enum.KeyCode.Q,
		Enum.KeyCode.ButtonX,
		Enum.KeyCode.ButtonL2,
	},
	Link = { Enum.KeyCode.F, Enum.KeyCode.ButtonL1 },
}

local InputController = {}

InputController.Pressed = Signal.new() :: Signal.Signal<ActionName>
InputController.Released = Signal.new() :: Signal.Signal<ActionName>

local held: { [string]: boolean } = {}
local touchHeld: { [string]: boolean } = {}
local enabled = true
local touchMove = Vector2.zero -- vom Touch-Stick, x rechts, y vorwärts

local STICK_DEADZONE = 0.18

local KEYS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.W] = Vector2.new(0, 1),
	[Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0),
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

-- Ist eine der Tasten/Buttons der Aktion wirklich unten? (Absicherung, falls
-- ein "losgelassen"-Ereignis verloren geht, z. B. bei Fokuswechsel)
local function physicallyDown(action: ActionName): boolean
	if touchHeld[action] then
		return true
	end
	for _, key in BINDINGS[action] do
		if
			UserInputService:IsKeyDown(key)
			or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, key)
		then
			return true
		end
	end
	return false
end

function InputController.isHeld(action: ActionName): boolean
	if held[action] and not physicallyDown(action) then
		InputController.set(action, false)
	end
	return held[action] == true
end

-- Für Touch-Buttons: setzt den Zustand einer Aktion direkt.
function InputController.setTouch(action: ActionName, down: boolean)
	touchHeld[action] = down or nil
	InputController.set(action, down)
end

function InputController.set(action: ActionName, down: boolean)
	if not enabled or held[action] == down then
		return
	end
	held[action] = down
	if down then
		InputController.Pressed:Fire(action)
	else
		InputController.Released:Fire(action)
	end
end

-- Eingaben pausieren (Pause-Menü, Ergebnis-Screen)
function InputController.setEnabled(value: boolean)
	enabled = value
	if not value then
		for action in held do
			InputController.set(action :: ActionName, false)
		end
		table.clear(held)
	end
end

function InputController.setTouchMove(value: Vector2)
	touchMove = value
end

-- Roh-Eingabe: x = rechts, y = vorwärts (Länge 0..1)
local function rawMove(): Vector2
	local move = Vector2.zero
	if not UserInputService:GetFocusedTextBox() then
		for key, direction in KEYS do
			if UserInputService:IsKeyDown(key) then
				move += direction
			end
		end
	end
	for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if state.KeyCode == Enum.KeyCode.Thumbstick1 and state.Position.Magnitude > STICK_DEADZONE then
			move += Vector2.new(state.Position.X, state.Position.Y)
		end
	end
	move += touchMove
	return if move.Magnitude > 1 then move.Unit else move
end

-- Rohe Stick-/Tasten-Eingabe (x = rechts, y = vorwärts), z. B. zum Lenken des Drachen
function InputController.getRawMove(): Vector2
	return if enabled then rawMove() else Vector2.zero
end

-- Bewegungsrichtung relativ zur Kamera als flacher Weltvektor (Länge 0..1)
function InputController.getMoveVector(): Vector3
	if not enabled then
		return Vector3.zero
	end
	local raw = rawMove()
	if raw.Magnitude < 0.05 then
		return Vector3.zero
	end
	local look = workspace.CurrentCamera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	forward = if forward.Magnitude > 1e-3 then forward.Unit else Vector3.new(0, 0, -1)
	local right = forward:Cross(Vector3.yAxis)
	return right * raw.X + forward * raw.Y
end

function InputController.start()
	for action, keys in BINDINGS do
		-- Hohe Priorität + Sink: nichts anderes bekommt diese Tasten
		ContextActionService:BindActionAtPriority("SF_" .. action, function(_, state)
			if state == Enum.UserInputState.Begin then
				InputController.set(action, true)
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				InputController.set(action, false)
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, table.unpack(keys))
	end
end

return InputController
