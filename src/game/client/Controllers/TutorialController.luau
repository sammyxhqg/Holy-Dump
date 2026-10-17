--!strict
-- Anleitung für Sternbilder beim ersten Mal. Steht die Figur zum ersten Mal vor
-- Sternen, mit denen eine bestimmte Form gezeichnet werden soll (Attribut "Teach" am
-- ersten Stern, gesetzt vom Level-Baukasten), dann
--   * erscheint unten eine Karte: wie man zeichnet (je nach Eingabegerät) und
--     was diese Form tut (UI/Screens/TutorialCard)
--   * fährt in der Welt ein Lichtpunkt die Sterne in der richtigen Reihenfolge ab
-- Sobald die Form einmal gelungen ist, gilt sie als gelernt (im Spielstand vermerkt
-- unter Cutscenes["Learn.<Form>"]) und die Anleitung erscheint nicht mehr.
-- Der Bosskampf zeigt über setHint eigene Hinweise (immer, nicht nur beim ersten Mal).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local Constellations = require(Shared.Config.Constellations)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local StarPoints = require(Shared.Gameplay.StarPoints)
local Store = require(Shared.Util.Store)

export type Hint = {
	shape: string?, -- Bridge | Shield | Arrow | Rope
	ids: { string }?, -- Sternpunkte in Zeichenreihenfolge
	textKey: string?, -- eigener Text statt "tutorial.<Form>"
}

local TEACH_RANGE = 38
local SEGMENT_TIME = 0.85
local PAUSE = 0.5

local TutorialController = {}

TutorialController.Store = Store.new({ shape = nil, ids = nil, textKey = nil } :: Hint)

local player = Players.LocalPlayer
local learnedNow: { [string]: boolean } = {}
local bossHint: Hint? = nil
local shownKey = ""
local pathStart = 0
local cursor: BasePart? = nil
-- zuletzt aufgelöste Sternpositionen des gezeigten Hinweises (siehe updateCursor)
local pathIds: { string }? = nil
local pathList: { Vector3 }? = nil
local pathAt = 0

local function learned(shape: string): boolean
	return learnedNow[shape] == true or ProgressStore:get().snapshot.Cutscenes["Learn." .. shape] == true
end

local function ensureCursor(): BasePart
	local existing = cursor
	if existing and existing.Parent then
		return existing
	end
	local part = Instance.new("Part")
	part.Name = "SF_TutorialCursor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 1.1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 255, 255)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(4.2, 4.2)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = AssetIds.Images.fx_glow or ""
	image.ImageColor3 = Constellations.Colors.Line
	image.Parent = gui
	gui.Parent = part
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.35, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.35, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.7
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Color = ColorSequence.new(Constellations.Colors.Line)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = part
	part.Parent = workspace
	cursor = part
	return part
end

local function hideCursor()
	local part = cursor
	if part then
		part:Destroy()
		cursor = nil
	end
end

local function positions(ids: { string }): { Vector3 }?
	local list = {}
	for _, id in ids do
		local point = StarPoints.resolve("level:" .. id)
		if not point then
			return nil
		end
		table.insert(list, point.Position)
	end
	return list
end

-- Sterne in der Nähe, die eine noch nicht gelernte Form zeigen
local function worldHint(): Hint?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local level = workspace:FindFirstChild("Level")
	if not root or not level then
		return nil
	end
	local best: Hint? = nil
	local bestDistance = TEACH_RANGE
	for _, star in CollectionService:GetTagged(LevelTags.StarPoint) do
		local shape = star:GetAttribute("Teach")
		if
			type(shape) == "string"
			and star:IsA("BasePart")
			and star:IsDescendantOf(level)
			and not learned(shape)
		then
			local distance = (star.Position - root.Position).Magnitude
			local ids = star:GetAttribute("TeachIds")
			if distance < bestDistance and type(ids) == "string" then
				bestDistance = distance
				best = { shape = shape, ids = string.split(ids, ",") }
			end
		end
	end
	return best
end

local function apply(hint: Hint?)
	local key = if hint
			and hint.shape
			and hint.ids
		then hint.shape .. ":" .. table.concat(hint.ids, ",") .. (hint.textKey or "")
		else ""
	if key == shownKey then
		return
	end
	shownKey = key
	pathStart = os.clock()
	hideCursor()
	TutorialController.Store:set({
		shape = if hint and hint.shape then hint.shape else Store.None,
		ids = if hint and hint.ids then hint.ids else Store.None,
		textKey = if hint and hint.textKey then hint.textKey else Store.None,
	})
end

-- Hinweis des Bosskampfs (nil = keiner). Hat Vorrang vor den Leveln.
function TutorialController.setHint(shape: string?, ids: { string }?, textKey: string?)
	bossHint = if shape and ids then { shape = shape, ids = ids, textKey = textKey } else nil
end

local function updateCursor()
	local state = TutorialController.Store:get()
	local ids = state.ids
	if not ids then
		return
	end
	-- die Sterne nur einige Male pro Sekunde neu auflösen: jedes Auflösen geht alle
	-- Sternpunkte des Levels durch (und der Zeiger läuft jeden Frame)
	local clock = os.clock()
	if ids ~= pathIds or clock - pathAt >= 0.25 then
		pathIds = ids
		pathAt = clock
		pathList = positions(ids)
	end
	local list = pathList
	if not list or #list < 2 then
		hideCursor()
		return
	end
	local segments = #list - 1
	local cycle = segments * SEGMENT_TIME + PAUSE
	local t = (os.clock() - pathStart) % cycle
	local part = ensureCursor()
	if t >= segments * SEGMENT_TIME then
		part.Position = list[#list]
		return
	end
	local index = math.floor(t / SEGMENT_TIME) + 1
	local alpha = (t - (index - 1) * SEGMENT_TIME) / SEGMENT_TIME
	-- weich anfahren und abbremsen
	alpha = alpha * alpha * (3 - 2 * alpha)
	local position = list[index]:Lerp(list[index + 1], alpha)
	part.Position = position
	if index == 1 and alpha < 0.05 then
		-- Neustart der Runde: nicht quer durchs Bild zurückziehen (die Spur leeren, statt den
		-- ganzen Zeiger samt Bild und Spur jedes Mal neu zu bauen)
		local trail = part:FindFirstChildOfClass("Trail")
		if trail then
			trail:Clear()
		end
	end
end

function TutorialController.start()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.25 then
			elapsed = 0
			apply(bossHint or worldHint())
		end
	end)
	RunService.RenderStepped:Connect(updateCursor)

	Net.event(Net.Events.ConstellationCast).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" or payload.Caster ~= player.UserId then
			return
		end
		local shape = payload.Shape
		if type(shape) == "string" and Constellations.ById[shape] and not learned(shape) then
			learnedNow[shape] = true
			Net.event(Net.Events.CutsceneSeen):FireServer("Learn." .. shape)
		end
	end)
end

return TutorialController
