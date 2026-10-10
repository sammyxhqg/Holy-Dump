--!strict
-- Kurze Hinweise oben am Bildschirm (Locale-Schlüssel). Die UI-Ebene
-- (UI/Screens/ToastLayer) hört auf das Signal. name füllt den Platzhalter {name}
-- im Text (z. B. "{name} ist der Party beigetreten").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared").Util.Signal)

local ToastController = {}

ToastController.Shown = Signal.new() :: Signal.Signal<string, string?>

function ToastController.show(key: string, name: string?)
	ToastController.Shown:Fire(key, name)
end

return ToastController
