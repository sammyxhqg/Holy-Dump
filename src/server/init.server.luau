--!strict
-- Server-Einstieg: Remotes anlegen, dann alle Services starten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
Net.setupServer()

local Services = script.Services
local order = {
	require(Services.PlayerService),
}

for _, service in order do
	service.start()
end
