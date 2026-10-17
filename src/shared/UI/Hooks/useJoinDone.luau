--!strict
-- true, sobald der Beitritts-Ladebildschirm (ReplicatedFirst) ausblendet – vorher false.
-- Für Bildschirme, deren Einblend-Animation sonst unsichtbar hinter ihm abliefe (Title).
-- Sicherheitsnetz: nach SAFETY Sekunden gilt der Beitritt in jedem Fall als fertig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ArrivalScreen = require(ReplicatedStorage.Shared.Client.ArrivalScreen)

local SAFETY = 120

local function useJoinDone(): boolean
	local player = Players.LocalPlayer
	local done, setDone = React.useState(not ArrivalScreen.isJoining())
	React.useEffect(function()
		if done then
			return
		end
		local function check()
			if not ArrivalScreen.isJoining() then
				setDone(true)
			end
		end
		local connection = player:GetAttributeChangedSignal(ArrivalScreen.JoiningAttribute):Connect(check)
		local safety = task.delay(SAFETY, setDone, true)
		check()
		return function()
			connection:Disconnect()
			task.cancel(safety)
		end
	end, { done })
	return done
end

return useJoinDone
