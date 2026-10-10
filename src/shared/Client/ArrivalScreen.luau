--!strict
-- Übernimmt im Ziel-Place den mitgebrachten Ladebildschirm (Teleport-GUI) und
-- blendet ihn aus, sobald der Place bereit ist (Attribut "SF_Ready" am
-- LocalPlayer, gesetzt vom Level- bzw. Lobby-Ablauf). Wird von den
-- ReplicatedFirst-Skripten beider Places aufgerufen.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local READY_ATTRIBUTE = "SF_Ready"
local TIMEOUT = 45
local FADE_TIME = 0.6

local ArrivalScreen = {}

ArrivalScreen.ReadyAttribute = READY_ATTRIBUTE

function ArrivalScreen.adopt(gui: ScreenGui?)
	if not gui then
		return
	end
	local player = Players.LocalPlayer
	gui.DisplayOrder = 100
	gui.Parent = player:WaitForChild("PlayerGui")
	ReplicatedFirst:RemoveDefaultLoadingScreen()

	local deadline = os.clock() + TIMEOUT
	while not player:GetAttribute(READY_ATTRIBUTE) and os.clock() < deadline do
		task.wait(0.1)
	end

	-- Wurzel ist eine CanvasGroup (siehe UI/Screens/LoadingScreen)
	local root = gui:FindFirstChildWhichIsA("CanvasGroup", true)
	if root then
		-- wie beim Einblenden: der Himmel weitet sich, während er verblasst
		local info = TweenInfo.new(FADE_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		local zoom = root:FindFirstChild("Zoom")
		if zoom and zoom:IsA("UIScale") then
			TweenService:Create(zoom, info, { Scale = 1.08 }):Play()
		end
		local tween = TweenService:Create(root, info, { GroupTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
	end
	gui:Destroy()
end

-- Vom Spielablauf aufrufen, sobald der Spieler etwas sehen soll
function ArrivalScreen.markReady()
	Players.LocalPlayer:SetAttribute(READY_ATTRIBUTE, true)
end

return ArrivalScreen
