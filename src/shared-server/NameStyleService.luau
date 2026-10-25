--!strict
-- VIP-Namensstil auf dem Server (Lobby und Level – das Menü liegt in den Einstellungen):
-- nimmt den Wunsch des Clients an (Remote NameStyle), prüft ihn (nur VIPs, Gameplay.NameStyleCore)
-- und schreibt ihn in den Spielstand (NameStyle.Colors). Sichtbar wird er über das Attribut
-- SF_NameStyle (Shared.Cosmetics.publish). Fällt der Pass weg (oder kommt er dazu), wird neu
-- veröffentlicht – der gespeicherte Stil bleibt, er wirkt nur ohne VIP nicht.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NameStyleCore = require(Shared.Gameplay.NameStyleCore)
local Net = require(Shared.Net)

local Cosmetics = require(script.Parent.Cosmetics)
local DataService = require(script.Parent.Data.DataService)
local ShopService = require(script.Parent.ShopService)

local NameStyleService = {}

local started = false

local function same(a: { number }, b: { number }): boolean
	if #a ~= #b then
		return false
	end
	for index, value in a do
		if b[index] ~= value then
			return false
		end
	end
	return true
end

local function onRequest(player: Player, payload: unknown)
	local data = DataService.get(player)
	if not data or not NameStyleCore.isVip(data) then
		return
	end
	local colors = NameStyleCore.sanitize(payload)
	if not colors or same(colors, NameStyleCore.stored(data)) then
		return
	end
	DataService.update(player, function(current)
		current.NameStyle = { Colors = colors }
	end)
	Cosmetics.publish(player, data)
end

function NameStyleService.start()
	if started then
		return
	end
	started = true
	Net.on(Net.Events.NameStyle, onRequest)
	-- VIP gekauft oder zurückgegeben: Stil zeigen bzw. wieder ausblenden
	ShopService.PassChanged:Connect(function(player: Player)
		local data = DataService.get(player)
		if data then
			Cosmetics.publish(player, data)
		end
	end)
end

return NameStyleService
