--!strict
-- Meldet die Unterkante eines HUD-Elements oben rechts an Client.HudSpace. Liefert einen
-- ref-Callback: ref = useHudSpace("LobbyRow"). Beim Unmount meldet er sich wieder ab.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local HudSpace = require(ReplicatedStorage.Shared.Client.HudSpace)

local function useHudSpace(owner: string): (instance: GuiObject?) -> ()
	local connections = React.useRef(nil :: { RBXScriptConnection }?)
	return React.useCallback(function(instance: GuiObject?)
		local previous = connections.current
		if previous then
			for _, connection in previous do
				connection:Disconnect()
			end
			connections.current = nil
		end
		if not instance then
			HudSpace.report(owner, nil)
			return
		end
		local function update()
			HudSpace.report(owner, instance.AbsolutePosition.Y + instance.AbsoluteSize.Y)
		end
		connections.current = {
			instance:GetPropertyChangedSignal("AbsolutePosition"):Connect(update),
			instance:GetPropertyChangedSignal("AbsoluteSize"):Connect(update),
		}
		update()
	end, { owner })
end

return useHudSpace
