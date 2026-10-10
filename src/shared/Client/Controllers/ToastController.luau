--!strict
-- Kurze Hinweise oben am Bildschirm (Locale-Schlüssel). Die UI-Ebene
-- (UI/Screens/ToastLayer) hört auf das Signal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared").Util.Signal)

local ToastController = {}

ToastController.Shown = Signal.new() :: Signal.Signal<string>

function ToastController.show(key: string)
	ToastController.Shown:Fire(key)
end

return ToastController
