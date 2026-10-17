--!strict
-- Saubere Ansicht für Aufnahmen (Trailer, Screenshots): blendet die gesamte UI aus, ohne die
-- Kamera zu übernehmen – man spielt ganz normal weiter, nur ohne HUD, Menüs, Namensschilder,
-- Chat und Topbar (Shared.Client.InterfaceHider). Auch der Mauszeiger verschwindet.
--
-- Nur für Admins und Entwickler (Attribute "SF_Admin" / "SF_Dev"). Ein- und ausschalten:
-- Admin-Panel (Knopf "UI ausblenden") oder Umschalt + H (zurück geht es nur mit der Tastatur:
-- Select und die übrigen Gamepad-Tasten gehören dem Spiel). Die Freecam (Umschalt + F) bleibt
-- davon unabhängig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InterfaceHider = require(Shared.Client.InterfaceHider)
local Store = require(Shared.Util.Store)

export type CleanViewState = { active: boolean }

local TOGGLE_KEY = Enum.KeyCode.H

local CleanViewController = {}

CleanViewController.Store = Store.new({ active = false } :: CleanViewState)

local player = Players.LocalPlayer
local active = false

local function permitted(): boolean
	return player:GetAttribute("SF_Admin") == true or player:GetAttribute("SF_Dev") == true
end

local function shiftDown(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

function CleanViewController.isActive(): boolean
	return active
end

function CleanViewController.setActive(value: boolean)
	if value == active or (value and not permitted()) then
		return
	end
	active = value
	InterfaceHider.request("CleanView", value)
	UserInputService.MouseIconEnabled = not value
	CleanViewController.Store:set({ active = value })
end

function CleanViewController.toggle()
	CleanViewController.setActive(not active)
end

function CleanViewController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if
			input.KeyCode == TOGGLE_KEY
			and shiftDown()
			and (active or not processed)
			and UserInputService:GetFocusedTextBox() == nil
		then
			CleanViewController.toggle()
		end
	end)
	-- Rechte weg (z. B. vom Server entzogen): Ansicht zurück
	local function check()
		if active and not permitted() then
			CleanViewController.setActive(false)
		end
	end
	player:GetAttributeChangedSignal("SF_Admin"):Connect(check)
	player:GetAttributeChangedSignal("SF_Dev"):Connect(check)
end

return CleanViewController
