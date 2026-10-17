--!strict
-- Gemeinsamer Ausgang der Live-Module (Kalender, Aufgaben, Erfolge, Codes, Freunde): Nachrichten
-- an den Client (LiveState) und das Zeichen "der Stand dieses Spielers hat sich geändert".
-- Der LiveService hört auf Changed und schickt dann den ganzen Stand neu – so muss kein
-- Modul den LiveService kennen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Signal = require(Shared.Util.Signal)

local Outbox = {}

-- (Spieler) Kalender, Aufgaben, Erfolge oder Soziales haben sich geändert
Outbox.Changed = Signal.new() :: Signal.Signal<Player>

local remote: RemoteEvent? = nil

function Outbox.send(player: Player, payload: { [string]: any })
	if player.Parent == nil then
		return
	end
	local event = remote or Net.event(Net.Events.LiveState)
	remote = event
	event:FireClient(player, payload)
end

-- Hinweis an den Spieler (Locale-Schlüssel, erscheint als Toast)
function Outbox.fail(player: Player, key: string)
	Outbox.send(player, { Type = "Error", Key = key })
end

function Outbox.changed(player: Player)
	Outbox.Changed:Fire(player)
end

-- Gleiche Belohnungen zusammenfassen (zwei Aufgaben mit Sternenstaub -> eine Summe)
function Outbox.merge(rewards: { RewardCore.Reward }): { RewardCore.Reward }
	local merged: { RewardCore.Reward } = {}
	local index: { [string]: RewardCore.Reward } = {}
	for _, reward in rewards do
		local key = reward.Kind .. ":" .. (reward.Id or "") .. ":" .. tostring(reward.Nova == true)
		local known = index[key]
		if known then
			known.Amount = RewardCore.amount(known) + RewardCore.amount(reward)
		else
			local copy: RewardCore.Reward = {
				Kind = reward.Kind,
				Id = reward.Id,
				Amount = RewardCore.amount(reward),
				Nova = reward.Nova,
			}
			index[key] = copy
			table.insert(merged, copy)
		end
	end
	return merged
end

return Outbox
