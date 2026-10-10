--!strict
-- Ablauf Title -> Übergang -> Lobby und das Ein-/Ausblenden der Roblox-CoreGui.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TeleportService = game:GetService("TeleportService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArrivalScreen = require(Shared.Client.ArrivalScreen)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Store = require(Shared.Util.Store)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local MapController = require(script.Parent.MapController)

local SPAWN_TIMEOUT = 10

local GameFlowController = {}

local function setCore(name: string, value: any)
	-- SetCore kann kurz nach dem Start noch nicht bereit sein
	for _ = 1, 10 do
		if pcall(StarterGui.SetCore, StarterGui, name, value) then
			return
		end
		task.wait(0.25)
	end
end

local function applyCoreGui(phase: string)
	local inLobby = phase == "Lobby" or phase == "Map"
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, inLobby)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, inLobby)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)

	local chatWindow = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	local chatInput = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if chatWindow then
		chatWindow.Enabled = inLobby
	end
	if chatInput then
		chatInput.Enabled = inLobby
	end
	task.spawn(setCore, "ResetButtonCallback", inLobby)
end

-- Startet den Übergang (vom Play-Button aufgerufen).
function GameFlowController.beginTransition()
	if AppStore:get().phase ~= "Title" then
		return
	end
	-- Spawn sofort anfragen, damit der Avatar bereitsteht, wenn der Übergang
	-- den Bildschirm verdeckt (kein Warten im weißen Bild)
	if not Players.LocalPlayer.Character then
		Net.event(Net.Events.RequestSpawn):FireServer()
	end
	AppStore:set({ phase = "Transition", modal = Store.None })
end

-- Wird aufgerufen, sobald der Übergang den Bildschirm verdeckt.
-- Spawnt den Avatar und wechselt danach in die Lobby.
function GameFlowController.enterLobby(): boolean
	local player = Players.LocalPlayer
	if not player.Character then
		Net.event(Net.Events.RequestSpawn):FireServer()
		local deadline = os.clock() + SPAWN_TIMEOUT
		while not player.Character and os.clock() < deadline do
			task.wait(0.1)
		end
	end
	local character = player.Character
	if not character then
		warn("[GameFlow] Charakter ist nicht rechtzeitig gespawnt")
		AppStore:set({ phase = "Title" })
		return false
	end
	character:WaitForChild("HumanoidRootPart", 5)
	if MapController.isOnMapByServer() then
		MapController.arriveOnMap()
	else
		AppStore:set({ phase = "Lobby" })
	end
	return true
end

-- Rückkehr aus einem Level (oder Studio-Test): Title überspringen und direkt
-- auf der Weltkarte starten – der Server spawnt die Figur am Level-Punkt
local function returningFromLevel(): boolean
	if RunService:IsStudio() and Places.StudioStartOnMap then
		return true
	end
	local ok, data = pcall(TeleportService.GetLocalPlayerTeleportData, TeleportService)
	return ok and type(data) == "table" and type(data.ReturnFrom) == "string"
end

function GameFlowController.start()
	applyCoreGui(AppStore:get().phase)
	if returningFromLevel() then
		-- Der mitgebrachte Ladebildschirm verdeckt alles, bis der Avatar steht
		task.spawn(function()
			GameFlowController.enterLobby()
			ArrivalScreen.markReady()
		end)
	else
		-- Title Screen ist sofort sichtbar
		ArrivalScreen.markReady()
	end
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase then
			applyCoreGui(state.phase)
		end
	end)
end

return GameFlowController
