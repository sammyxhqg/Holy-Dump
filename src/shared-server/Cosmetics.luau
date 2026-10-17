--!strict
-- Gewählte Kosmetik eines Spielers als Attribute (für alle Clients sichtbar): Titel, Namensfarbe,
-- Aura, Saison-Abzeichen, Sternbild-Farbe, Sternwesen-Look. Die Auswahl steht im Spielstand
-- (Arena.Selected), freigeschaltet wird sie über Saison-Belohnungen (Config.Seasons).
-- Lobby: ArenaGateService ruft publish nach jeder Änderung; in den anderen Places genügt start().

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Seasons = require(Shared.Config.Seasons)

local DataService = require(script.Parent.Data.DataService)
local Schema = require(script.Parent.Data.Schema)

local Cosmetics = {}

function Cosmetics.publish(player: Player, data: Schema.PlayerData)
	local selected = data.Arena.Selected
	local attributes = Config.Attributes
	player:SetAttribute(attributes.Title, if selected.Title ~= "" then selected.Title else nil)
	local color = Seasons.CosmeticById[selected.NameColor]
	player:SetAttribute(attributes.NameColor, color and color.Color)
	player:SetAttribute(attributes.Aura, if selected.Aura ~= "" then selected.Aura else nil)
	local badge = Seasons.CosmeticById[selected.Badge]
	player:SetAttribute("SF_Badge", if badge then `{badge.Rank}:{badge.Season}` else nil)
	local starColor = Seasons.CosmeticById[selected.StarColor]
	player:SetAttribute("SF_StarColor", starColor and starColor.Color)
	player:SetAttribute("SF_Skin", if selected.Skin ~= "" then selected.Skin else nil)
	-- (seit Phase 8; ältere Spielstände bekommen die Plätze erst mit ArenaCore.repair)
	local trail = selected.Trail
	player:SetAttribute("SF_Trail", if type(trail) == "string" and trail ~= "" then trail else nil)
	local outfit = selected.PipOutfit
	player:SetAttribute("SF_PipOutfit", if type(outfit) == "string" and outfit ~= "" then outfit else nil)
end

function Cosmetics.start()
	DataService.ProfileLoaded:Connect(function(player: Player, data: Schema.PlayerData)
		Cosmetics.publish(player, data)
	end)
	for _, player in game:GetService("Players"):GetPlayers() do
		local data = DataService.get(player)
		if data then
			Cosmetics.publish(player, data)
		end
	end
end

return Cosmetics
