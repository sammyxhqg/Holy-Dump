--!strict
-- Namensschilder der Party in der Lobby: über jedem Mitglied der eigenen Party steht
-- sein Name in seiner Sternfarbe, beim Leiter mit Krone. So findet man sich auf der
-- Sternwarte und der Weltkarte wieder. (Im Level übernimmt das der CoopController.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Party = require(Shared.Config.Party)
local PartyStore = require(Shared.Client.Stores.PartyStore)
local Theme = require(Shared.Theme)

local PartyTagController = {}

local localPlayer = Players.LocalPlayer
local tags: { [Player]: BillboardGui } = {}

local function clear(player: Player)
	local tag = tags[player]
	if tag then
		tag:Destroy()
		tags[player] = nil
	end
end

local function build(player: Player, slot: number, leader: boolean)
	clear(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local color = Party.colorOf(slot)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SF_PartyTag"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(200, 34)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 220
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.Fonts.Display
	label.TextSize = 19
	label.Text = (if leader then "★ " else "✦ ") .. player.DisplayName
	label.TextColor3 = color.Pale
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Parent = label
	gui.Parent = head
	tags[player] = gui
end

-- force = false: nur fehlende Schilder nachbauen (z. B. Figur erst jetzt hereingestreamt)
local function refresh(force: boolean?)
	local party = PartyStore:get().party
	local wanted: { [Player]: boolean } = {}
	if party then
		for _, member in party.Members do
			local player = Players:GetPlayerByUserId(member.UserId)
			if player and player ~= localPlayer and member.Online then
				wanted[player] = true
				local tag = tags[player]
				local character = player.Character
				local intact = tag ~= nil
					and tag.Parent ~= nil
					and character ~= nil
					and tag:IsDescendantOf(character)
				if force ~= false or not intact then
					build(player, member.Slot, party.Leader == member.UserId)
				end
			end
		end
	end
	for player in tags do
		if not wanted[player] then
			clear(player)
		end
	end
end

function PartyTagController.start()
	PartyStore.Changed:Connect(function()
		refresh(true)
	end)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			task.delay(0.5, refresh, true)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(clear)
	refresh(true)
	-- Streaming: weit entfernte Mitglieder (und ihr Kopf samt Schild) kommen und gehen
	task.spawn(function()
		while true do
			task.wait(2)
			refresh(false)
		end
	end)
end

return PartyTagController
