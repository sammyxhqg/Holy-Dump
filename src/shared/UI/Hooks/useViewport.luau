--!strict
-- Bildschirmgröße und daraus abgeleiteter UI-Skalierungsfaktor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local useViewport = {}

function useViewport.useViewportSize(): Vector2
	local camera = workspace.CurrentCamera
	local size, setSize = React.useState(camera.ViewportSize)

	React.useEffect(function()
		local current = workspace.CurrentCamera
		setSize(current.ViewportSize)
		local connection = current:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			setSize(current.ViewportSize)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	return size
end

-- Skaliert relativ zur Referenzhöhe; begrenzt, damit Touch-Flächen groß bleiben.
function useViewport.scaleFor(size: Vector2): number
	local byHeight = size.Y / Theme.Scale.ReferenceHeight
	local byWidth = size.X / (Theme.Scale.ReferenceHeight * 16 / 9)
	return math.clamp(math.min(byHeight, byWidth * 1.15), Theme.Scale.Min, Theme.Scale.Max)
end

function useViewport.useUIScale(): number
	return useViewport.scaleFor(useViewport.useViewportSize())
end

-- Virtuelle Canvas-Größe nach Skalierung (für Breitenbegrenzung von Panels).
function useViewport.useCanvasSize(): Vector2
	local size = useViewport.useViewportSize()
	return size / useViewport.scaleFor(size)
end

return useViewport
