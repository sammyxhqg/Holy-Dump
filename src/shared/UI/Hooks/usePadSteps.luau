--!strict
-- Schritte nach links/rechts mit dem Controller, solange ein Element ausgewählt ist:
-- Steuerkreuz (ein Schritt pro Druck) und linker Stick (ein Schritt, beim Halten
-- wiederholt). Für Schieberegler und Auswahlfelder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)

local THRESHOLD = 0.6
local FIRST_REPEAT = 0.4
local REPEAT = 0.14

local function usePadSteps(active: boolean, onStep: (direction: number) -> ())
	local callback = React.useRef(onStep)
	callback.current = onStep

	React.useEffect(function()
		if not active then
			return
		end
		local began = UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.DPadRight then
				callback.current(1)
			elseif input.KeyCode == Enum.KeyCode.DPadLeft then
				callback.current(-1)
			end
		end)
		local held = 0 -- Richtung, in die der Stick gerade gedrückt ist
		local nextAt = 0
		local stepped = RunService.RenderStepped:Connect(function()
			local x = 0
			for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
				if state.KeyCode == Enum.KeyCode.Thumbstick1 then
					x = state.Position.X
				end
			end
			local direction = if x > THRESHOLD then 1 elseif x < -THRESHOLD then -1 else 0
			local now = os.clock()
			if direction ~= held then
				held = direction
				if direction ~= 0 then
					callback.current(direction)
					nextAt = now + FIRST_REPEAT
				end
			elseif direction ~= 0 and now >= nextAt then
				callback.current(direction)
				nextAt = now + REPEAT
			end
		end)
		return function()
			began:Disconnect()
			stepped:Disconnect()
		end
	end, { active })
end

return usePadSteps
