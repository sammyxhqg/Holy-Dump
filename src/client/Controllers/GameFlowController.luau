--!strict
-- Ablauf Title -> Übergang -> Lobby und das Ein-/Ausblenden der Roblox-CoreGui.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AppStore = require(script.Parent.Parent.Stores.AppStore)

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
	local inLobby = phase == "Lobby"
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
	AppStore:set({ phase = "Lobby" })
	return true
end

function GameFlowController.start()
	applyCoreGui(AppStore:get().phase)
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase then
			applyCoreGui(state.phase)
		end
	end)
end

return GameFlowController
