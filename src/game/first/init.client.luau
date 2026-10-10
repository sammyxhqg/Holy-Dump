--!strict
-- Ankunft per Teleport: den mitgebrachten Ladebildschirm sofort anzeigen
-- (statt des Roblox-Standards) und ausblenden, sobald der Place bereit ist.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local gui = TeleportService:GetArrivingTeleportGui()
if not gui then
	return
end
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArrivalScreen = require(Shared:WaitForChild("Client"):WaitForChild("ArrivalScreen")) :: any
ArrivalScreen.adopt(gui)
