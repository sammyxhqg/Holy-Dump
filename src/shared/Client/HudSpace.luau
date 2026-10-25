--!strict
-- Wie weit die HUD-Knöpfe oben rechts nach unten reichen – damit Hinweise in dieser Ecke
-- (Screens.BadgeUnlock) darunter liegen statt auf Sternenstaub, Menü-Leiste oder Pause.
-- Jede HUD-Ecke meldet sich unter einem eigenen Namen ("LobbyRow", "LobbyMore", "Level" ...)
-- mit ihrer Unterkante in Bildschirm-Pixeln (AbsolutePosition + AbsoluteSize, UI/Hooks
-- useHudSpace); nil meldet sie wieder ab. bottom() ist die tiefste gemeldete Kante.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require(ReplicatedStorage:WaitForChild("Shared").Util.Store)

local HudSpace = {}

-- Name -> Unterkante (Bildschirm-Pixel)
HudSpace.Store = Store.new({} :: { [string]: number })

function HudSpace.report(owner: string, bottom: number?)
	HudSpace.Store:set({ [owner] = if bottom then bottom else Store.None })
end

-- Tiefste gemeldete Unterkante (nil: nichts gemeldet)
function HudSpace.bottom(state: { [string]: number }?): number?
	local deepest: number? = nil
	for _, bottom in state or HudSpace.Store:get() do
		if not deepest or bottom > deepest then
			deepest = bottom
		end
	end
	return deepest
end

return HudSpace
