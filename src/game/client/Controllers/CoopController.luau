--!strict
-- Koop in der Welt (nur Anzeige, entscheiden tut der Server):
--   * Namensschild über jedem Mitspieler in seiner Sternfarbe
--   * Sternblase um jede Figur, die gerade gescheitert ist (Attribut SF_Bubble) –
--     leuchtet in der Farbe des Spielers, pulsiert und funkelt
--   * Mitspieler-Liste für das HUD (Store): wer ist dabei, wer schwebt in der Blase
-- Die Sternfarbe kommt aus dem Platz in der Party (Spieler-Attribut SF_PartySlot).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Coop = require(Shared.Config.Coop)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Locale = require(Shared.Locale)
local Net = require(Shared.Net)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local AppStore = require(Shared.Client.Stores.AppStore)
local Party = require(Shared.Config.Party)
local Store = require(Shared.Util.Store)
local Theme = require(Shared.Theme)

export type Mate = {
	UserId: number,
	Name: string,
	Slot: number,
	Bubbled: boolean,
	Self: boolean,
}

export type CoopState = {
	mates: { Mate }, -- alle Spieler dieses Servers, nach Platz sortiert
}

type Visual = {
	character: Model,
	tag: BillboardGui?,
	bubble: Part?,
	bubbled: boolean,
	hidden: boolean,
}

local CoopController = {}

CoopController.Store = Store.new({ mates = {} } :: CoopState)

local localPlayer = Players.LocalPlayer
local visuals: { [Player]: Visual } = {}
local folder: Folder? = nil

local function container(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_Coop"
	created.Parent = workspace
	folder = created
	return created
end

-- Sternfarbe eines Spielers
function CoopController.colorOf(player: Player): Party.StarColor
	return Party.colorOfPlayer(player)
end

local function makeTag(player: Player, character: Model): BillboardGui?
	local head = character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return nil
	end
	local color = Party.colorOfPlayer(player)
	local gui = Instance.new("BillboardGui")
	gui.Name = "SF_NameTag"
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(190, 34)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.MaxDistance = 260
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.Fonts.Display
	label.TextSize = 19
	label.Text = "✦ " .. player.DisplayName
	label.TextColor3 = color.Pale
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Parent = label
	gui.Parent = container()
	return gui
end

local function makeBubble(player: Player): Part
	local color = Party.colorOfPlayer(player)
	local radius = Coop.Bubble.Radius
	local part = Instance.new("Part")
	part.Name = "SF_Bubble"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * radius * 2
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = color.Color
	part.Transparency = 0.25
	-- weiches Leuchten innen
	local light = Instance.new("PointLight")
	light.Color = color.Pale
	light.Brightness = 0.9
	light.Range = 12
	light.Parent = part
	CollectionService:AddTag(light, "SF_DecorLight") -- auf "Niedrig" aus
	-- Funkeln
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = AssetIds.Images.fx_sparkle or AssetIds.Images.fx_star or ""
	sparkles.Color = ColorSequence.new(color.Pale)
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Lifetime = NumberRange.new(0.7, 1.3)
	sparkles.Speed = NumberRange.new(0.5, 2)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Rate = 14
	sparkles.Shape = Enum.ParticleEmitterShape.Sphere
	sparkles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	sparkles.Parent = part
	-- (GraphicsController passt die Rate an die Grafikstufe an)
	CollectionService:AddTag(sparkles, "SF_Particle")
	-- Hinweis für die anderen: "berühr mich"
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(46, 46)
	gui.StudsOffset = Vector3.new(0, radius + 1.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(1, 1)
	icon.Image = AssetIds.Images.fx_star or ""
	icon.ImageColor3 = color.Pale
	icon.Parent = gui
	gui.Parent = part
	part.Parent = container()
	return part
end

local function clearVisual(player: Player)
	local visual = visuals[player]
	if not visual then
		return
	end
	visuals[player] = nil
	if visual.tag then
		visual.tag:Destroy()
	end
	if visual.bubble then
		visual.bubble:Destroy()
	end
end

local function publish()
	local mates: { Mate } = {}
	for _, player in Players:GetPlayers() do
		local slot = player:GetAttribute(Party.Attributes.Slot)
		local character = player.Character
		table.insert(mates, {
			UserId = player.UserId,
			Name = player.DisplayName,
			Slot = if type(slot) == "number" then slot else 1,
			Bubbled = character ~= nil and character:GetAttribute(Coop.Attributes.Bubble) == true,
			Self = player == localPlayer,
		})
	end
	table.sort(mates, function(a, b)
		return a.Slot < b.Slot
	end)
	local previous = CoopController.Store:get().mates
	local same = #previous == #mates
	if same then
		for index, mate in mates do
			local old = previous[index]
			if old.UserId ~= mate.UserId or old.Slot ~= mate.Slot or old.Bubbled ~= mate.Bubbled then
				same = false
				break
			end
		end
	end
	if not same then
		CoopController.Store:set({ mates = mates })
	end
end

local elapsed = 0

local function step(dt: number)
	local clock = os.clock()
	local inCutscene = CutsceneStore:get().active ~= nil
	local players = Players:GetPlayers()
	local together = #players > 1
	for _, player in players do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local visual = visuals[player]
		if not character or not root then
			clearVisual(player)
			continue
		end
		if not visual or visual.character ~= character then
			clearVisual(player)
			visual = { character = character, tag = nil, bubble = nil, bubbled = false, hidden = false }
			visuals[player] = visual
		end
		-- Namensschild nur für die anderen, und nur wenn man nicht allein ist
		local wantTag = player ~= localPlayer and together and not inCutscene
		if wantTag and not visual.tag then
			visual.tag = makeTag(player, character)
		elseif not wantTag and visual.tag then
			visual.tag:Destroy()
			visual.tag = nil
		end
		-- in einer Cutscene stehen Kopien der Mitspieler auf der Bühne: die echten
		-- Figuren währenddessen nicht doppelt zeigen
		local hide = player ~= localPlayer and inCutscene
		if hide ~= visual.hidden then
			visual.hidden = hide
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") or part:IsA("Decal") then
					part.LocalTransparencyModifier = if hide then 1 else 0
				end
			end
		end
		local bubbled = character:GetAttribute(Coop.Attributes.Bubble) == true
		if bubbled and not visual.bubble then
			visual.bubble = makeBubble(player)
			AudioController.playAt("BubbleIn", root.Position, 1, 90)
		elseif not bubbled and visual.bubble then
			-- geplatzt: befreit
			AudioController.playAt("BubblePop", root.Position, 1, 90)
			visual.bubble:Destroy()
			visual.bubble = nil
		end
		local bubble = visual.bubble
		if bubble then
			local pulse = 1 + math.sin(clock * 3.2) * 0.04
			bubble.Size = Vector3.one * Coop.Bubble.Radius * 2 * pulse
			bubble.CFrame = CFrame.new(root.Position + Vector3.new(0, math.sin(clock * 1.7) * 0.25, 0))
		end
	end
	for player in visuals do
		if not player.Parent then
			clearVisual(player)
		end
	end
	elapsed += dt
	if elapsed >= 0.25 then
		elapsed = 0
		publish()
	end
end

-- Cutscenes im Koop: Mitspieler stehen mit auf der Bühne; wer die Szene kennt,
-- stimmt übers Überspringen ab; wer sie zum ersten Mal sieht, überspringt für sich
local function setupCutscenes()
	local firstTime: { [string]: boolean } = {}
	CutscenePlayer.Started:Connect(function(id)
		firstTime[id] = ProgressStore:get().snapshot.Cutscenes[id] ~= true
		CutsceneStore:set({ vote = Store.None })
	end)
	CutscenePlayer.Finished:Connect(function(id)
		CutsceneStore:set({ vote = Store.None })
		-- dem Server melden: ich schaue nicht mehr zu (auch übersprungen) – sonst wartet
		-- die Abstimmung der anderen auf mich (SceneService)
		Net.event(Net.Events.CutsceneVote):FireServer(id, "Done")
	end)
	CutscenePlayer.setSkipGate(function(id)
		if #Players:GetPlayers() < 2 or firstTime[id] then
			return true
		end
		Net.event(Net.Events.CutsceneVote):FireServer(id)
		return false
	end)
	CutscenePlayer.setCompanions(function()
		local list = {}
		for _, player in Players:GetPlayers() do
			if player ~= localPlayer and player.Character then
				table.insert(list, player.Character)
			end
		end
		return list
	end)
	Net.event(Net.Events.CutsceneSync).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" or type(payload.Id) ~= "string" then
			return
		end
		if payload.Type == "Skip" then
			CutscenePlayer.forceSkip(payload.Id)
		elseif payload.Type == "Votes" and CutsceneStore:get().active == payload.Id then
			local language = AppStore:get().language
			local text = if payload.Blocked
				then Locale.get(language, "cutscene.vote.blocked")
				else string.format(
					Locale.get(language, "cutscene.vote.count"),
					payload.Count or 0,
					payload.Needed or 0
				)
			CutsceneStore:set({ vote = text })
		end
	end)
end

function CoopController.start()
	setupCutscenes()
	RunService:BindToRenderStep("SF_Coop", Enum.RenderPriority.Camera.Value + 25, step)
	Players.PlayerRemoving:Connect(function(player)
		clearVisual(player)
		task.defer(publish)
	end)
	-- Farbe geändert (Platz in der Party steht erst kurz nach dem Beitritt fest):
	-- Schild und Blase neu bauen
	local function watch(player: Player)
		player:GetAttributeChangedSignal(Party.Attributes.Slot):Connect(function()
			clearVisual(player)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return CoopController
