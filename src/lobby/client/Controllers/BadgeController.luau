--!strict
-- Rangabzeichen über den Köpfen in der Lobby. Der Server legt Rang und angelegte Kosmetik als
-- Attribute an jeden Spieler (ArenaGateService); hier wird daraus ein kleines Schild über der
-- Figur: Emblem des Rangs in seiner Farbe (bzw. das angelegte Saison-Abzeichen), darunter der
-- Titel in der gewählten Namensfarbe. Eine angelegte Aura glitzert um die Figur.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Icons = require(Shared.Config.Icons)
local Locale = require(Shared.Locale)
local Ranks = require(Shared.Config.Ranks)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)

local BadgeController = {}

local ATTRIBUTES = {
	Config.Attributes.Rank,
	Config.Attributes.Title,
	Config.Attributes.NameColor,
	Config.Attributes.Aura,
	"SF_Badge",
}
local TEX_SPARKLE = "rbxassetid://99641343140020"

local badges: { [Player]: BillboardGui } = {}
local auras: { [Player]: ParticleEmitter } = {}

local function clear(player: Player)
	local badge = badges[player]
	if badge then
		badge:Destroy()
		badges[player] = nil
	end
	local aura = auras[player]
	if aura then
		aura:Destroy()
		auras[player] = nil
	end
end

local function titleText(id: string): string
	local language = AppStore:get().language
	local cosmetic = Seasons.CosmeticById[id]
	return Locale.get(language, if cosmetic then cosmetic.NameKey else "title.name." .. id)
end

local function build(player: Player)
	clear(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not character or not head or not head:IsA("BasePart") then
		return
	end
	-- angelegtes Saison-Abzeichen geht vor, sonst der aktuelle Rang ("<Rang>:<Stufe>")
	local shown = player:GetAttribute("SF_Badge") or player:GetAttribute(Config.Attributes.Rank)
	local rankId: string?, extra: string? = nil, nil
	if type(shown) == "string" then
		rankId, extra = string.match(shown, "^(%w+):(%d+)$")
	end
	local rank = rankId and Ranks.ById[rankId]
	local title = player:GetAttribute(Config.Attributes.Title)
	local nameColor = player:GetAttribute(Config.Attributes.NameColor)

	if rank or type(title) == "string" then
		local gui = Instance.new("BillboardGui")
		gui.Name = "SF_RankBadge"
		gui.Adornee = head
		gui.Size = UDim2.fromOffset(220, 62)
		gui.StudsOffset = Vector3.new(0, 3.7, 0)
		gui.MaxDistance = 140
		gui.LightInfluence = 0
		if rank then
			local icon = Instance.new("ImageLabel")
			icon.Name = "Emblem"
			icon.BackgroundTransparency = 1
			icon.AnchorPoint = Vector2.new(0.5, 0)
			icon.Position = UDim2.fromScale(0.5, 0)
			icon.Size = UDim2.fromOffset(34, 34)
			icon.Image = (Icons :: any)[rank.Icon] and (Icons :: any)[rank.Icon].Image or ""
			icon.ImageColor3 = rank.Color
			icon.Parent = gui
			-- Stufe als Punkte; beim Saison-Abzeichen steht stattdessen die Saison
			local seasonBadge = player:GetAttribute("SF_Badge") ~= nil
			local note = Instance.new("TextLabel")
			note.BackgroundTransparency = 1
			note.AnchorPoint = Vector2.new(0, 0)
			note.Position = UDim2.new(0.5, 20, 0, 6)
			note.Size = UDim2.fromOffset(60, 22)
			note.FontFace = Theme.Fonts.Display
			note.TextSize = 15
			note.TextXAlignment = Enum.TextXAlignment.Left
			note.TextColor3 = rank.Color
			local number = tonumber(extra) or 0
			note.Text = if seasonBadge
				then "S" .. number
				elseif rank.Divisions > 0 and number > 0 then string.rep("I", number)
				else ""
			local stroke = Instance.new("UIStroke")
			stroke.Color = Theme.Colors.Outline
			stroke.Thickness = 2
			stroke.Parent = note
			note.Parent = gui
		end
		if type(title) == "string" then
			local label = Instance.new("TextLabel")
			label.Name = "Title"
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromOffset(0, 36)
			label.Size = UDim2.new(1, 0, 0, 24)
			label.FontFace = Theme.Fonts.BodyBold
			label.TextSize = 17
			label.Text = titleText(title)
			label.TextColor3 = if typeof(nameColor) == "Color3" then nameColor else Theme.Colors.Cream
			local stroke = Instance.new("UIStroke")
			stroke.Color = Theme.Colors.Outline
			stroke.Thickness = 2
			stroke.Parent = label
			label.Parent = gui
		end
		gui.Parent = head
		badges[player] = gui
	end

	local aura = Seasons.CosmeticById[tostring(player:GetAttribute(Config.Attributes.Aura) or "")]
	local root = character:FindFirstChild("HumanoidRootPart")
	if aura and aura.Kind == "Aura" and root and root:IsA("BasePart") then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "SF_Aura"
		emitter.Texture = TEX_SPARKLE
		emitter.Color =
			ColorSequence.new(aura.Color or Theme.Colors.Star, aura.Color2 or aura.Color or Theme.Colors.Star)
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.55),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new(0.1, 1)
		emitter.Lifetime = NumberRange.new(0.9, 1.6)
		emitter.Rate = 9
		emitter.Speed = NumberRange.new(0.6, 1.8)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.RotSpeed = NumberRange.new(-90, 90)
		emitter.Shape = Enum.ParticleEmitterShape.Sphere
		emitter.Parent = root
		-- (GraphicsController passt die Rate an die Grafikstufe an)
		CollectionService:AddTag(emitter, "SF_Particle")
		auras[player] = emitter
	end
end

local function watch(player: Player)
	for _, attribute in ATTRIBUTES do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			build(player)
		end)
	end
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		build(player)
	end)
	build(player)
end

-- Fehlt ein Schild, das da sein müsste? (Streaming: eine weit entfernte Figur – Weltkarte,
-- Himmelsinsel – verschwindet samt Schild und kommt später ohne es wieder.) Dieselben
-- Bedingungen wie in build().
local function missing(player: Player): boolean
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not character or not head then
		return false
	end
	local shown = player:GetAttribute("SF_Badge") or player:GetAttribute(Config.Attributes.Rank)
	local rankId = if type(shown) == "string" then string.match(shown, "^(%w+):%d+$") else nil
	local wantsBadge = (rankId ~= nil and Ranks.ById[rankId] ~= nil)
		or type(player:GetAttribute(Config.Attributes.Title)) == "string"
	local badge = badges[player]
	if wantsBadge and not (badge and badge:IsDescendantOf(character)) then
		return true
	end
	local auraDef = Seasons.CosmeticById[tostring(player:GetAttribute(Config.Attributes.Aura) or "")]
	local wantsAura = auraDef ~= nil
		and auraDef.Kind == "Aura"
		and character:FindFirstChild("HumanoidRootPart") ~= nil
	local aura = auras[player]
	return wantsAura and not (aura and aura:IsDescendantOf(character))
end

function BadgeController.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(clear)
	task.spawn(function()
		while true do
			task.wait(2)
			for _, player in Players:GetPlayers() do
				if missing(player) then
					build(player)
				end
			end
		end
	end)
	-- andere Sprache: Titel neu beschriften
	local language = AppStore:get().language
	AppStore.Changed:Connect(function(state)
		if state.language ~= language then
			language = state.language
			for _, player in Players:GetPlayers() do
				if badges[player] then
					build(player)
				end
			end
		end
	end)
end

return BadgeController
