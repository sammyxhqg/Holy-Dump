--!strict
-- Ausgerüstete Sternwesen fliegen neben ihren Spielern her – für alle sichtbar, in
-- Sternwarte, Weltkarte und Level. Welche Wesen ein Spieler trägt, steht in seinem
-- Attribut (Config.Creatures.EquippedAttribute, setzt der Server); die Modelle liegen in
-- ReplicatedStorage.Creatures. Alles hier ist Anzeige und läuft lokal.
--   * folgen mit leichter Verzögerung, wippen, neigen sich in die Flugrichtung
--   * ab Episch ein eigener Trick (Salto, Kreisel, Schleife ...), Legendäre tragen eine
--     Aura und rufen beim Erscheinen; Supernova-Varianten leuchten und funkeln
--   * höhere Stufe (Sternschmiede) = etwas größer und heller
--   * die eigenen Wesen freuen sich (react("Happy")) und erschrecken (react("Scared"))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CreatureLook = require(Shared.Client.CreatureLook)
local AudioController = require(script.Parent.AudioController)
local Config = require(Shared.Config.Creatures)
local CreatureCore = require(Shared.Gameplay.CreatureCore)
local Seasons = require(Shared.Config.Seasons)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)

export type Mood = "Happy" | "Scared"

type Follower = {
	model: Model,
	kind: string,
	level: number,
	nova: boolean,
	def: Config.CreatureDef,
	position: Vector3,
	yaw: number,
	phase: number, -- eigener Takt fürs Wippen
	trickAt: number, -- nächster Trick (os.clock)
	trickStart: number,
	moodUntil: number,
	mood: Mood?,
	moodStart: number,
}

-- stagger: verteilt das seltenere Nachrücken ferner Begleiter auf verschiedene Bilder
type Entry = { player: Player, signature: string, followers: { Follower }, stagger: number }

-- Plätze relativ zur Figur (rechts, oben, hinten); Pip fliegt rechts vorn
local SLOTS = {
	Vector3.new(-2.7, 2.1, 1.6),
	Vector3.new(-1.1, 3.5, 3.4),
	Vector3.new(1.6, 3.3, 3.6),
	-- vierter Platz (Game Pass "Vierter Begleiter"): mittig über den anderen
	Vector3.new(0.2, 5.0, 4.6),
}
local FOLLOW_SHARPNESS = { 4.2, 3.4, 2.8, 2.4 } -- weiter hinten = träger
local BASE_SCALE = 0.78
local TELEPORT_DISTANCE = 70
local CULL_DISTANCE = 320
-- Die Begleiter der ANDEREN je Grafikstufe (in der Lobby sind das bis zu vier pro Spieler):
-- jenseits von Cull ruhen sie – auf schwächeren Stufen sind sie dort gar nicht zu sehen –,
-- jenseits von Slow rücken sie nur jedes Stride-te Bild nach. "Hoch" bleibt, wie es war;
-- die eigenen Begleiter sind immer voll dabei.
local DETAIL: { [string]: { Cull: number, Hide: boolean, Slow: number, Stride: number } } = {
	Low = { Cull = 130, Hide = true, Slow = 45, Stride = 3 },
	Medium = { Cull = 220, Hide = true, Slow = 80, Stride = 2 },
	High = { Cull = CULL_DISTANCE, Hide = false, Slow = math.huge, Stride = 1 },
}
local VISIBLE_PHASES = { Lobby = true, Map = true, Playing = true, Results = true }
local TRICK_TIME = 1.1

local FollowerController = {}

local localPlayer = Players.LocalPlayer
local entries: { [Player]: Entry } = {}
local container: Folder? = nil
local frameCount = 0

local function folder(): Folder
	local existing = container
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_Followers"
	created.Parent = workspace
	container = created
	return created
end

local function build(
	kind: string,
	level: number,
	nova: boolean,
	slot: number,
	origin: Vector3,
	skinId: string?
): Follower?
	local def = Config.ById[kind]
	local library = ReplicatedStorage:FindFirstChild("Creatures")
	local template = library and library:FindFirstChild(kind)
	if not def or not template or not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	model:ScaleTo(BASE_SCALE * (def.Scale or 1) * (1 + (level - 1) * 0.05))
	-- Stufe und Supernova: heller und funkelnd
	CreatureLook.dress(model, kind, level, nova)
	-- Saison-Belohnung: besonderer Look für dieses Sternwesen
	local skin = skinId and Seasons.CosmeticById[skinId]
	if skin and skin.Kind == "Skin" and skin.Creature == kind then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Color = if part.Material == Enum.Material.Neon
					then skin.Color or part.Color
					else part.Color:Lerp(skin.Tint or part.Color, 0.7)
			end
		end
	end
	model:PivotTo(CFrame.new(origin))
	model.Parent = folder()
	return {
		model = model,
		kind = kind,
		level = level,
		nova = nova,
		def = def,
		position = origin,
		yaw = 0,
		phase = slot * 1.7 + math.random() * 2,
		trickAt = os.clock() + 4 + math.random() * 6,
		trickStart = -math.huge,
		moodUntil = 0,
		mood = nil,
		moodStart = 0,
	}
end

local function clear(entry: Entry)
	for _, follower in entry.followers do
		follower.model:Destroy()
	end
	table.clear(entry.followers)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Attribut gelesen: stimmt die Besetzung noch?
local function refresh(entry: Entry)
	local text = entry.player:GetAttribute(Config.EquippedAttribute)
	local equipped = if type(text) == "string" then text else ""
	local skin = entry.player:GetAttribute("SF_Skin")
	local skinId = if type(skin) == "string" then skin else nil
	local signature = equipped .. "|" .. (skinId or "")
	if signature == entry.signature then
		return
	end
	entry.signature = signature
	clear(entry)
	local root = rootOf(entry.player)
	local origin = if root then root.Position else Vector3.zero
	for slot, item in CreatureCore.parseEquipped(equipped) do
		if slot > #SLOTS then
			break
		end
		local follower = build(item.Kind, item.Level, item.Nova, slot, origin + SLOTS[slot], skinId)
		if follower then
			table.insert(entry.followers, follower)
			if follower.def.Voice and root then
				AudioController.playAt(follower.def.Voice, origin, 1, 60)
			end
		end
	end
end

local function watch(player: Player)
	local entry: Entry = { player = player, signature = "", followers = {}, stagger = math.random(0, 5) }
	entries[player] = entry
	player:GetAttributeChangedSignal(Config.EquippedAttribute):Connect(function()
		refresh(entry)
	end)
	player:GetAttributeChangedSignal("SF_Skin"):Connect(function()
		refresh(entry)
	end)
	refresh(entry)
end

-- Die eigenen Sternwesen reagieren (Freude beim Sammeln, Schreck bei Gegnern)
function FollowerController.react(mood: Mood, seconds: number?)
	local entry = entries[localPlayer]
	if not entry then
		return
	end
	local now = os.clock()
	for index, follower in entry.followers do
		follower.mood = mood
		follower.moodStart = now + (index - 1) * 0.08
		follower.moodUntil = follower.moodStart + (seconds or 1)
	end
end

-- Zusatzbewegung eines Tricks (t = 0..1): Versatz und Drehung
local function trickPose(kind: string, t: number): (Vector3, CFrame)
	local ease = t * t * (3 - 2 * t)
	if kind == "Flip" then
		return Vector3.new(0, math.sin(t * math.pi) * 1.2, 0), CFrame.Angles(-ease * math.pi * 2, 0, 0)
	elseif kind == "Spin" then
		return Vector3.zero, CFrame.Angles(0, ease * math.pi * 4, 0)
	elseif kind == "Loop" then
		local a = ease * math.pi * 2
		return Vector3.new(math.sin(a) * 1.6, (1 - math.cos(a)) * 1.1, 0),
			CFrame.Angles(0, 0, -math.sin(a) * 0.5)
	elseif kind == "Bounce" then
		return Vector3.new(0, math.abs(math.sin(t * math.pi * 2)) * 1.3, 0), CFrame.identity
	elseif kind == "Dash" then
		return Vector3.new(0, 0, -math.sin(t * math.pi) * 4),
			CFrame.Angles(math.sin(t * math.pi) * -0.5, 0, 0)
	end
	return Vector3.zero, CFrame.identity
end

local function step(dt: number)
	local now = os.clock()
	local state = AppStore:get()
	local cutscene = CutsceneStore:get().active ~= nil
	local shown = VISIBLE_PHASES[state.phase] == true or cutscene
	-- in einer Cutscene steht oft eine Kopie der Spielfigur auf der Bühne: die eigenen
	-- Begleiter bleiben bei ihr (die der anderen sind solange nicht zu sehen)
	local stage = if cutscene then workspace:FindFirstChild("SF_Cutscene") else nil
	local standIn = stage and stage:FindFirstChild("StandIn")
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local detail = DETAIL[state.quality] or DETAIL.High
	frameCount += 1

	for player, entry in entries do
		if #entry.followers == 0 then
			continue
		end
		local root = rootOf(player)
		local character = player.Character
		if cutscene then
			local copy = if player == localPlayer and standIn and standIn:IsA("Model") then standIn else nil
			local copyRoot = copy and copy:FindFirstChild("HumanoidRootPart")
			if copyRoot and copyRoot:IsA("BasePart") then
				root = copyRoot
			elseif player ~= localPlayer then
				root = nil
			end
		end
		-- unsichtbare Figur (z. B. als Sternbild-Drache) = keine Begleiter
		-- (in einer Cutscene kann root von der Kopie kommen, während die Figur selbst fehlt)
		local visible = shown
			and root ~= nil
			and (character == nil or character:GetAttribute("SF_Dragon") == nil)
		local parent = if visible then folder() else nil
		if not visible or not root then
			for _, follower in entry.followers do
				follower.model.Parent = parent
			end
			continue
		end
		local own = player == localPlayer
		local distance = (root.Position - eye).Magnitude
		local far = distance > (if own then CULL_DISTANCE else detail.Cull)
		if far and detail.Hide and not own then
			-- schwächere Grafikstufen: fremde Begleiter in der Ferne gar nicht zeigen
			for _, follower in entry.followers do
				follower.model.Parent = nil
			end
			continue
		end
		-- ... und in mittlerer Entfernung seltener nachrücken (mit entsprechend größerem Schritt)
		local stride = if not own and distance > detail.Slow then detail.Stride else 1
		if stride > 1 and (frameCount + entry.stagger) % stride ~= 0 then
			continue
		end
		local stepTime = dt * stride
		local base = root.CFrame
		local flat = Vector3.new(base.LookVector.X, 0, base.LookVector.Z)
		local frame = if flat.Magnitude > 0.01
			then CFrame.lookAt(root.Position, root.Position + flat)
			else CFrame.new(root.Position)
		local _, wantedYaw = frame:ToOrientation()

		for slot, follower in entry.followers do
			follower.model.Parent = parent
			if far then
				continue
			end
			local goal = frame:PointToWorldSpace(SLOTS[slot])
			if (goal - follower.position).Magnitude > TELEPORT_DISTANCE then
				follower.position = goal
			end
			local previous = follower.position
			follower.position = previous:Lerp(goal, 1 - math.exp(-FOLLOW_SHARPNESS[slot] * stepTime))
			local velocity = (follower.position - previous) / math.max(stepTime, 1 / 240)

			local delta = (wantedYaw - follower.yaw + math.pi) % (2 * math.pi) - math.pi
			follower.yaw += delta * (1 - math.exp(-5 * stepTime))

			-- wippen und in die Flugrichtung neigen
			local bob = math.sin(now * 2.6 + follower.phase) * 0.22
			local local3 = CFrame.Angles(0, follower.yaw, 0):VectorToObjectSpace(velocity)
			local lean = CFrame.Angles(
				math.clamp(local3.Z * 0.02, -0.4, 0.4),
				0,
				math.clamp(-local3.X * 0.03, -0.4, 0.4)
			)
			local offset = Vector3.new(0, bob, 0)
			local extra = CFrame.Angles(0, 0, math.sin(now * 1.7 + follower.phase) * 0.08)

			-- Trick (ab Episch), nur wenn gerade nichts anderes läuft
			local trick = follower.def.Trick
			if trick and now >= follower.trickAt and now >= follower.moodUntil then
				follower.trickStart = now
				follower.trickAt = now + 7 + math.random() * 8
			end
			local trickT = (now - follower.trickStart) / TRICK_TIME
			if trick and trickT >= 0 and trickT < 1 then
				local move, turn = trickPose(trick, trickT)
				offset += CFrame.Angles(0, follower.yaw, 0):VectorToWorldSpace(move)
				extra *= turn
			end

			-- Stimmung der eigenen Wesen
			local mood = follower.mood
			if mood and now >= follower.moodStart and now < follower.moodUntil then
				local t = (now - follower.moodStart) / (follower.moodUntil - follower.moodStart)
				if mood == "Happy" then
					offset += Vector3.new(0, math.abs(math.sin(t * math.pi * 3)) * 1.1 * (1 - t), 0)
					extra *= CFrame.Angles(0, t * math.pi * 4, 0)
				else
					-- zittern und sich hinter die Figur ducken
					offset += Vector3.new(math.sin(now * 55) * 0.12, -0.5, 0)
					offset += (root.Position + Vector3.new(0, 2, 0) - follower.position) * 0.35
				end
			elseif mood and now >= follower.moodUntil then
				follower.mood = nil
			end

			follower.model:PivotTo(
				CFrame.new(follower.position + offset) * CFrame.Angles(0, follower.yaw, 0) * lean * extra
			)
		end
	end
end

function FollowerController.start()
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		local entry = entries[player]
		if entry then
			clear(entry)
			entries[player] = nil
		end
	end)
	-- nach der Figur, vor der Kamera
	RunService:BindToRenderStep("SF_Followers", Enum.RenderPriority.Camera.Value - 6, step)
end

return FollowerController
