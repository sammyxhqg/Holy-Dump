--!strict
-- Kurze Hinweise oben am Bildschirm (Locale-Schlüssel). Die UI-Ebene
-- (UI/Screens/ToastLayer) hört auf das Signal. name füllt den Platzhalter {name}
-- im Text (z. B. "{name} ist der Party beigetreten").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("Shared").Util.Signal)

local ToastController = {}

ToastController.Shown = Signal.new() :: Signal.Signal<string, string?>

-- Hinweise, bevor die Oberfläche hört (z. B. Willkommens-Belohnung direkt beim Beitritt):
-- werden gesammelt und nachgereicht, sobald die UI-Ebene lauscht
local MAX_PENDING = 4
local pending: { { Key: string, Name: string? } } = {}
local listening = false

function ToastController.show(key: string, name: string?)
	if not listening then
		if #pending < MAX_PENDING then
			table.insert(pending, { Key = key, Name = name })
		end
		return
	end
	ToastController.Shown:Fire(key, name)
end

-- Die UI-Ebene lauscht: callback bekommt alle künftigen und die gesammelten Hinweise
function ToastController.listen(callback: (key: string, name: string?) -> ()): () -> ()
	local connection = ToastController.Shown:Connect(callback)
	listening = true
	local queued = pending
	pending = {}
	for _, entry in queued do
		callback(entry.Key, entry.Name)
	end
	return function()
		connection:Disconnect()
		listening = false
	end
end

return ToastController
