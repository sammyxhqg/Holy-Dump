--!strict
-- Sichtbare Kosmetik der neuen Arten (alle Places, rein Anzeige):
--   * Spur ("Trail"): zieht hinter der Figur jedes Spielers her – Attribut SF_Trail am Spieler
--     (setzt der Server, ServerScriptService.Shared.Cosmetics). Machart und Farben aus
--     Config.Cosmetics: "Ribbon" (Band), "Stars" (Sternchen), "Sparks" (Funken).
--   * Pips Aufmachung ("PipOutfit"): Attribut SF_PipOutfit des eigenen Spielers; gebaut wird
--     sie in Shared.Client.PipOutfit. Jeder sieht nur seinen eigenen Pip.
--   * VIP-Zeichen im Chat (Attribut SF_Vip, Game Pass).
-- Nichts davon wirkt aufs Spiel. Spuren sind sparsam gebaut: ein Trail bzw. ein Emitter je
-- Figur, Partikel hängen an der Grafikstufe (Tag SF_Particle), auf "Niedrig" sind sie kürzer.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local PipOutfit = require(Shared.Client.PipOutfit)
local Seasons = require(Shared.Config.Seasons)
local Shop = require(Shared.Config.Shop)
local Theme = require(Shared.Theme)

local TRAIL_ATTRIBUTE = "SF_Trail"
local OUTFIT_ATTRIBUTE = "SF_PipOutfit"
local HOLDER = "SF_TrailFx"
local ACTORS = "SF_Actors" -- Ordner, in dem Shared.Client.Actor seine Figuren ablegt
-- Partikel-Spuren streuen nur, solange sich die Figur bewegt (Studs pro Sekunde)
local MOVING_SPEED = 3
-- Wo die Spur an der Figur ansetzt (relativ zum HumanoidRootPart): etwas tiefer, knapp dahinter
local CENTER = -0.4
local BEHIND = 0.4
local CHECK_INTERVAL = 0.2
-- Auf schwächeren Grafikstufen ziehen nur die Figuren nahe der Kamera eine Spur, und nur so
-- viele gleichzeitig (die nächsten zuerst; die eigene immer). "Hoch" zeigt alle.
local TRAIL_LIMITS: { [string]: { Range: number, Count: number } } = {
	Low = { Range = 90, Count = 4 },
	Medium = { Range = 180, Count = 10 },
}

type TrailFx = {
	holder: Attachment, -- oberes Ende des Bands; an ihm hängen Trail und Partikel
	foot: Attachment, -- unteres Ende
	root: BasePart,
	character: Model,
	emitter: ParticleEmitter?,
	ribbon: Trail?,
}

local CosmeticController = {}

local localPlayer = Players.LocalPlayer
local trails: { [Player]: TrailFx } = {}
local elapsed = 0
local distances: { number } = {} -- wiederverwendete Liste für stepTrails

---------------------------------------------------------------------------
-- Spuren
---------------------------------------------------------------------------

local function clearTrail(player: Player)
	local fx = trails[player]
	if fx then
		fx.holder:Destroy()
		fx.foot:Destroy()
		trails[player] = nil
	end
end

local function attachment(parent: Instance, name: string, position: Vector3): Attachment
	local point = Instance.new("Attachment")
	point.Name = name
	point.Position = position
	point.Parent = parent
	return point
end

-- Band zwischen den beiden Punkten; width = halbe Breite in Studs
local function ribbon(fx: TrailFx, color: Color3, color2: Color3, width: number, lifetime: number): Trail
	fx.holder.Position = Vector3.new(0, CENTER + width, BEHIND)
	fx.foot.Position = Vector3.new(0, CENTER - width, BEHIND)
	local holder = fx.holder
	local trail = Instance.new("Trail")
	trail.Attachment0 = fx.holder
	trail.Attachment1 = fx.foot
	trail.Color = ColorSequence.new(color, color2)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0.15)
	trail.Lifetime = lifetime
	trail.MinLength = 0.15
	trail.LightEmission = 0.5
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = holder
	return trail
end

local function buildTrail(player: Player)
	clearTrail(player)
	local cosmetic = Seasons.CosmeticById[tostring(player:GetAttribute(TRAIL_ATTRIBUTE) or "")]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not cosmetic or cosmetic.Kind ~= "Trail" or not character or not root or not root:IsA("BasePart") then
		return
	end
	local color = cosmetic.Color or Theme.Colors.Star
	local color2 = cosmetic.Color2 or color
	local low = AppStore:get().quality == "Low"

	-- alles hängt an zwei Punkten in der Figur: verschwindet mit ihr
	local holder = attachment(root, HOLDER, Vector3.zero)
	local fx: TrailFx = {
		holder = holder,
		foot = attachment(root, HOLDER .. "Foot", Vector3.zero),
		root = root,
		character = character,
	}
	local style = cosmetic.Style or "Ribbon"
	if style == "Ribbon" then
		fx.ribbon = ribbon(fx, color, color2, 0.85, if low then 0.35 else 0.7)
	else
		-- Sternchen oder Funken, dazu ein schmales Band als Schweif
		fx.ribbon = ribbon(fx, color2, color, 0.22, if low then 0.25 else 0.45)
		local images = AssetIds.Images :: any
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Dust"
		emitter.Color = ColorSequence.new(color, color2)
		emitter.LightEmission = 0.8
		emitter.LightInfluence = 0
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.7, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Enabled = false
		if style == "Sparks" then
			emitter.Texture = images.fx_sparkle or ""
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(1, 0),
			})
			emitter.Lifetime = NumberRange.new(0.35, 0.7)
			emitter.Speed = NumberRange.new(2, 5)
			emitter.Drag = 3
			emitter.Rate = 18
		else
			emitter.Texture = images.fx_star or ""
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.25, 0.7),
				NumberSequenceKeypoint.new(1, 0),
			})
			emitter.Lifetime = NumberRange.new(0.6, 1.1)
			emitter.Speed = NumberRange.new(0.4, 1.4)
			emitter.RotSpeed = NumberRange.new(-120, 120)
			emitter.Rotation = NumberRange.new(0, 360)
			emitter.Rate = 11
		end
		emitter.Parent = holder
		-- (GraphicsController passt die Rate an die Grafikstufe an)
		CollectionService:AddTag(emitter, "SF_Particle")
		fx.emitter = emitter
	end
	trails[player] = fx
end

-- Partikel nur in Bewegung; unsichtbare Figuren (Sternbild-Drache) ziehen keine Spur
local function stepTrails(dt: number)
	elapsed += dt
	if elapsed < CHECK_INTERVAL then
		return
	end
	elapsed = 0
	-- schwächere Stufen: Reichweite und Höchstzahl (reach = Abstand der letzten, die noch zählt)
	local limit = TRAIL_LIMITS[AppStore:get().quality]
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local reach = math.huge
	if limit then
		reach = limit.Range
		table.clear(distances)
		for player, fx in trails do
			if player ~= localPlayer and fx.holder.Parent then
				local distance = (fx.root.Position - eye).Magnitude
				if distance <= reach then
					table.insert(distances, distance)
				end
			end
		end
		if #distances > limit.Count then
			table.sort(distances)
			reach = distances[limit.Count]
		end
	end
	for player, fx in trails do
		if not fx.holder.Parent then
			trails[player] = nil
			continue
		end
		local shown = fx.character:GetAttribute("SF_Dragon") == nil
		if shown and limit and player ~= localPlayer then
			shown = (fx.root.Position - eye).Magnitude <= reach
		end
		if fx.ribbon then
			fx.ribbon.Enabled = shown
		end
		if fx.emitter then
			fx.emitter.Enabled = shown and fx.root.AssemblyLinearVelocity.Magnitude > MOVING_SPEED
		end
	end
end

local function watchPlayer(player: Player)
	player:GetAttributeChangedSignal(TRAIL_ATTRIBUTE):Connect(function()
		buildTrail(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		if player.Character == character then
			buildTrail(player)
		end
	end)
	buildTrail(player)
end

---------------------------------------------------------------------------
-- Pips Aufmachung
---------------------------------------------------------------------------

local function dressPip(model: Instance)
	if not model:IsA("Model") or model.Name ~= "Pip" then
		return
	end
	local cosmetic = Seasons.CosmeticById[tostring(localPlayer:GetAttribute(OUTFIT_ATTRIBUTE) or "")]
	PipOutfit.dress(model, if cosmetic and cosmetic.Kind == "PipOutfit" then cosmetic else nil)
end

local function watchActors(folder: Instance)
	local function dressSoon(model: Instance)
		-- einen Moment warten: Actor skaliert und stellt die Figur erst nach dem Einhängen auf
		task.defer(function()
			if model.Parent == folder then
				dressPip(model)
			end
		end)
	end
	folder.ChildAdded:Connect(dressSoon)
	for _, model in folder:GetChildren() do
		dressSoon(model)
	end
end

local function dressAll()
	local folder = workspace:FindFirstChild(ACTORS)
	if folder then
		for _, model in folder:GetChildren() do
			dressPip(model)
		end
	end
end

---------------------------------------------------------------------------
-- VIP-Zeichen im Chat
---------------------------------------------------------------------------

local function onIncomingMessage(message: TextChatMessage): TextChatMessageProperties?
	local source = message.TextSource
	local sender = source and Players:GetPlayerByUserId(source.UserId)
	if not sender or sender:GetAttribute(Shop.VipAttribute) ~= true then
		return nil
	end
	local properties = Instance.new("TextChatMessageProperties")
	properties.PrefixText = `<font color="#{Theme.Colors.Star:ToHex()}">[VIP]</font> {message.PrefixText}`
	return properties
end

function CosmeticController.start()
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(clearTrail)
	RunService.Heartbeat:Connect(stepTrails)
	-- andere Grafikstufe: Spuren neu bauen (Länge hängt daran)
	AppStore.Changed:Connect(function(state, previous)
		if state.quality ~= previous.quality then
			for _, player in Players:GetPlayers() do
				buildTrail(player)
			end
		end
	end)

	-- Pip: jede Figur namens "Pip" im Actor-Ordner (Begleiter und der Pip der Cutscenes)
	local folder = workspace:FindFirstChild(ACTORS)
	if folder then
		watchActors(folder)
	end
	workspace.ChildAdded:Connect(function(child)
		if child.Name == ACTORS then
			watchActors(child)
		end
	end)
	localPlayer:GetAttributeChangedSignal(OUTFIT_ATTRIBUTE):Connect(dressAll)

	-- (es kann nur einen OnIncomingMessage geben – bisher nutzt ihn niemand sonst)
	local ok, err = pcall(function()
		TextChatService.OnIncomingMessage = onIncomingMessage
	end)
	if not ok then
		warn("[CosmeticController] Chat-Zeichen nicht verfügbar: " .. tostring(err))
	end
end

return CosmeticController
