--!strict
-- Party in der Lobby: vor dem Namen jedes Mitglieds der eigenen Party steht ein Stern in seiner
-- Sternfarbe, beim Leiter eine Krone-Stern – und das Namensschild sieht man auch von weit her.
-- So findet man sich auf der Sternwarte und der Weltkarte wieder. Das Schild selbst baut der
-- NameplateController. (Im Level übernimmt das der CoopController.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Party = require(Shared.Config.Party)
local PartyStore = require(Shared.Client.Stores.PartyStore)

local NameplateController = require(Shared.Client.Controllers.NameplateController)

local PartyTagController = {}

local localPlayer = Players.LocalPlayer
-- UserId -> Zeichen (nur die anderen Mitglieder, die online sind)
local markers: { [number]: NameplateController.Marker } = {}

local function refresh()
	table.clear(markers)
	local party = PartyStore:get().party
	if party then
		for _, member in party.Members do
			if member.UserId ~= localPlayer.UserId and member.Online then
				markers[member.UserId] = {
					Glyph = if party.Leader == member.UserId then "★" else "✦",
					Color = Party.colorOf(member.Slot).Pale,
					Far = true,
				}
			end
		end
	end
	-- (neu setzen: das Namensschild prüft sofort)
	NameplateController.decorate("Party", function(subject)
		return if subject:IsA("Player") then markers[subject.UserId] else nil
	end)
end

function PartyTagController.start()
	PartyStore.Changed:Connect(refresh)
	refresh()
end

return PartyTagController
