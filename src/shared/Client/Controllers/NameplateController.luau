--!strict
-- Namensschild über dem Kopf, nur in der Sternwarte (Lobby) – statt der Roblox-Namen:
--   * oben groß der Anzeigename in der gewählten Namensfarbe (Shop, Saison; sonst Creme) –
--     VIPs können ihn selbst färben, auch im Verlauf (Gameplay.NameStyleCore, Attribut
--     SF_NameStyle; überdeckt die Namensfarbe) –, darüber klein der getragene Titel
--   * darunter das Abzeichen: die runde Medaille und rechts daneben sein Name – einfarbig,
--     bei seltenen Abzeichen im Farbverlauf (Erfolg, Saison-Abzeichen oder Arena-Rang;
--     BadgeCore, Aussehen: BadgeLook)
--   * kein Kasten: alles schwebt frei mit dunkler Kontur über der Figur
--   * davor ein kleines Zeichen, wenn ein anderer Teil des Spiels es wünscht (decorate):
--     Sternfarbe der Party (Lobby, Level), Teamfarbe (Arena)
-- Die Werte kommen als Attribute vom Server (Shared.Cosmetics). Arena-Bots (Tag SF_ArenaBot)
-- bekommen dasselbe Schild mit ihrem Namen – sie sollen aussehen wie alle anderen.
--
-- Größe: nah volle Größe, mit der Entfernung kleiner, ab MAX_DISTANCE weg (Party-Mitglieder
-- und Mitspieler sieht man weiter). Ausgeblendet in Cutscenes, wenn die Figur selbst
-- unsichtbar ist (Ich-Perspektive, Wiederholung, Opening) und das eigene Schild auf Wunsch
-- (Einstellung OwnNameplate). Die saubere Ansicht (InterfaceHider) blendet die Schilder als
-- Namensschilder in der Welt von selbst aus – hier wird dann nichts eingeschaltet.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaConfig = require(Shared.Config.Arena)
local BadgeCore = require(Shared.Gameplay.BadgeCore)
local Locale = require(Shared.Locale)
local NameStyleCore = require(Shared.Gameplay.NameStyleCore)
local Places = require(Shared.Config.Places)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local BadgeLook = require(Shared.Client.BadgeLook)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local InterfaceHider = require(Shared.Client.InterfaceHider)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)

-- Zeichen vor dem Namen. Far: auch aus großer Entfernung zeigen (Party, Mitspieler).
export type Marker = { Glyph: string, Color: Color3, Far: boolean? }
-- Spieler oder Arena-Bot (Modell mit Humanoid)
export type Subject = Player | Model

type Plate = {
	gui: BillboardGui,
	scale: UIScale,
	head: BasePart?,
	signature: string,
	far: boolean,
}

local BOT_TAG = "SF_ArenaBot"
local SETTING = "OwnNameplate"
-- Abstand (Studs) für volle Größe und kleinste Größe; ab MAX_DISTANCE unsichtbar
local NEAR, FAR, MIN_SCALE = 20, 100, 0.5
local MAX_DISTANCE, FAR_DISTANCE = 120, 250
-- Unterkante des Schilds über der Kopfmitte
local OFFSET = Vector3.new(0, 1.75, 0)
-- Grundmaße (bei voller Größe): Breite, Höhe des Inhalts, Abzeichen, Schriftgrößen
local WIDTH, HEIGHT, BADGE = 400, 112, 38
local NAME_SIZE, TITLE_SIZE, BADGE_TEXT = 30, 15, 19
-- so oft werden Inhalt und Figur geprüft (Attribute, neue Figur, Streaming)
local CHECK_INTERVAL = 0.25

local NameplateController = {}

local localPlayer = Players.LocalPlayer
local plates: { [Subject]: Plate } = {}
local decorators: { [string]: (subject: Subject) -> Marker? } = {}
local folder: Folder? = nil
local elapsed = math.huge

local function container(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_Nameplates"
	created.Parent = workspace
	folder = created
	return created
end

-- Zeichen vor dem Namen setzen (nil entfernt es). owner: wer es setzt ("Party", "Coop",
-- "Arena"); gibt es mehrere, gewinnt der alphabetisch erste mit einem Ergebnis.
function NameplateController.decorate(owner: string, decorator: ((subject: Subject) -> Marker?)?)
	decorators[owner] = decorator
	elapsed = math.huge -- gleich neu prüfen
end

local function markerOf(subject: Subject): Marker?
	local owners = {}
	for owner in decorators do
		table.insert(owners, owner)
	end
	table.sort(owners)
	for _, owner in owners do
		local ok, marker = pcall(decorators[owner], subject)
		if ok and marker then
			return marker
		end
	end
	return nil
end

local function characterOf(subject: Subject): Model?
	if subject:IsA("Player") then
		return subject.Character
	end
	return subject :: Model
end

local function escape(text: string): string
	return (
		string.gsub(text, "[&<>\"']", {
			["&"] = "&amp;",
			["<"] = "&lt;",
			[">"] = "&gt;",
			['"'] = "&quot;",
			["'"] = "&apos;",
		})
	)
end

type Content = {
	name: string,
	color: Color3,
	style: { Color3 }?, -- VIP-Namensstil (überdeckt color)
	styleKey: string,
	title: string?,
	badge: BadgeCore.Shown?,
	badgeKey: string,
	marker: Marker?,
}

local function contentOf(subject: Subject, character: Model): Content
	local language = AppStore:get().language
	if subject:IsA("Player") then
		local color = subject:GetAttribute(ArenaConfig.Attributes.NameColor)
		local titleId = subject:GetAttribute(ArenaConfig.Attributes.Title)
		local title: string? = nil
		if type(titleId) == "string" and titleId ~= "" then
			local cosmetic = Seasons.CosmeticById[titleId]
			title = Locale.get(language, if cosmetic then cosmetic.NameKey else "title.name." .. titleId)
		end
		local badgeValue = subject:GetAttribute(BadgeCore.Attribute)
		local styleValue = subject:GetAttribute(NameStyleCore.Attribute)
		local style = NameStyleCore.parse(styleValue)
		return {
			name = subject.DisplayName,
			color = if typeof(color) == "Color3" then color else Theme.Colors.Cream,
			style = style,
			styleKey = if style then styleValue :: string else "",
			title = title,
			badge = BadgeCore.parse(badgeValue),
			badgeKey = if type(badgeValue) == "string" then badgeValue else "",
			marker = markerOf(subject),
		}
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return {
		name = if humanoid and humanoid.DisplayName ~= "" then humanoid.DisplayName else character.Name,
		color = Theme.Colors.Cream,
		style = nil,
		styleKey = "",
		title = nil,
		badge = nil,
		badgeKey = "",
		marker = markerOf(subject),
	}
end

local function signatureOf(content: Content): string
	local marker = content.marker
	return table.concat({
		content.name,
		content.color:ToHex(),
		content.styleKey,
		content.title or "",
		content.badgeKey,
		if marker then marker.Glyph .. marker.Color:ToHex() .. tostring(marker.Far == true) else "",
	}, "|")
end

local function label(name: string, font: Font, size: number, color: Color3, order: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.fromOffset(0, size + 4)
	text.FontFace = font
	text.TextSize = size
	text.TextColor3 = color
	text.LayoutOrder = order
	-- (kein Kasten: eine kräftige dunkle Kontur hält den Text auf jedem Hintergrund lesbar)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = if size >= 20 then 2.5 else 2
	stroke.Parent = text
	return text
end

-- Farbe(n) auf einen Text: eine = einfarbig, mehrere = waagrechter Verlauf
local function paint(text: TextLabel, colors: { Color3 })
	if #colors <= 1 then
		text.TextColor3 = colors[1] or Theme.Colors.Cream
		return
	end
	text.TextColor3 = Color3.new(1, 1, 1)
	local keys = {}
	for index, color in colors do
		table.insert(keys, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(keys)
	gradient.Parent = text
end

-- Inhalt des Schilds neu bauen: Titel, Name, darunter Medaille + Abzeichen-Name
local function fill(plate: Plate, content: Content)
	local gui = plate.gui
	plate.scale.Parent = nil -- (bleibt erhalten, der alte Inhalt nicht)
	local old = gui:FindFirstChild("Content")
	if old then
		old:Destroy()
	end
	-- obere Hälfte des Schilds: so sitzt die Unterkante genau am Ankerpunkt (OFFSET)
	local root = Instance.new("Frame")
	root.Name = "Content"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromScale(1, 0.5)
	plate.scale.Parent = root
	local lines = Instance.new("UIListLayout")
	lines.FillDirection = Enum.FillDirection.Vertical
	lines.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lines.VerticalAlignment = Enum.VerticalAlignment.Bottom
	lines.SortOrder = Enum.SortOrder.LayoutOrder
	lines.Padding = UDim.new(0, -2)
	lines.Parent = root

	if content.title then
		local title = label("Title", Theme.Fonts.BodyBold, TITLE_SIZE, Theme.Colors.StarPale, 1)
		title.Text = content.title
		title.Parent = root
	end
	local name = label("Name", Theme.Fonts.Display, NAME_SIZE, content.color, 2)
	local marker = content.marker
	if marker then
		name.RichText = true
		name.Text = `<font color="#{marker.Color:ToHex()}">{marker.Glyph}</font> {escape(content.name)}`
	else
		name.Text = content.name
	end
	if content.style then
		paint(name, content.style)
	end
	name.Parent = root

	-- Abzeichen: runde Medaille, rechts daneben ihr Name
	local look = content.badge and BadgeLook.of(content.badge)
	if look then
		local row = Instance.new("Frame")
		row.Name = "Badge"
		row.BackgroundTransparency = 1
		row.AutomaticSize = Enum.AutomaticSize.X
		row.Size = UDim2.fromOffset(0, BADGE + 2)
		row.LayoutOrder = 3
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 5)
		layout.Parent = row
		local medal = BadgeLook.build(look, BADGE)
		medal.LayoutOrder = 1
		medal.Parent = row
		local badgeName = label("BadgeName", Theme.Fonts.Display, BADGE_TEXT, Theme.Colors.Cream, 2)
		local text = Locale.get(AppStore:get().language, look.NameKey)
		badgeName.Text = if look.NameSuffix and not string.find(text, look.NameSuffix, 1, true)
			then `{text} {look.NameSuffix}`
			else text
		paint(badgeName, look.Colors)
		badgeName.Parent = row
		row.Parent = root
	end

	root.Parent = gui
	plate.far = marker ~= nil and marker.Far == true
	gui.MaxDistance = if plate.far then FAR_DISTANCE else MAX_DISTANCE
end

local function clear(subject: Subject)
	local plate = plates[subject]
	if plate then
		plate.gui:Destroy()
		plates[subject] = nil
	end
end

local function create(): Plate
	local gui = Instance.new("BillboardGui")
	gui.Name = "SF_Nameplate"
	gui.Size = UDim2.fromOffset(WIDTH, HEIGHT * 2)
	gui.StudsOffsetWorldSpace = OFFSET
	gui.LightInfluence = 0
	gui.MaxDistance = MAX_DISTANCE
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	local scale = Instance.new("UIScale")
	return { gui = gui, scale = scale, head = nil, signature = "", far = false }
end

-- Inhalt und Figur eines Spielers / Bots prüfen (Attribute, neue Figur, Streaming)
local function check(subject: Subject)
	local character = characterOf(subject)
	local found = character and character:FindFirstChild("Head")
	if not character or not found or not found:IsA("BasePart") or not character:IsDescendantOf(workspace) then
		local plate = plates[subject]
		if plate and plate.head then
			plate.head = nil
			plate.gui.Adornee = nil
		end
		return
	end
	local head = found :: BasePart
	-- die Roblox-Namen bleiben aus (Opening und Wiederholung stellen sie gern zurück)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.DisplayDistanceType ~= Enum.HumanoidDisplayDistanceType.None then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	local plate = plates[subject]
	if not plate then
		plate = create()
		plates[subject] = plate
	end
	local content = contentOf(subject, character)
	local signature = signatureOf(content)
	if signature ~= plate.signature then
		plate.signature = signature
		fill(plate, content)
	end
	if plate.head ~= head then
		plate.head = head
		plate.gui.Adornee = head
	end
	if not plate.gui.Parent then
		plate.gui.Parent = container()
	end
end

local function checkAll()
	for _, player in Players:GetPlayers() do
		check(player)
	end
	for _, bot in CollectionService:GetTagged(BOT_TAG) do
		if bot:IsA("Model") and bot:IsDescendantOf(workspace) then
			check(bot)
		end
	end
	for subject in plates do
		local gone = if subject:IsA("Player")
			then subject.Parent == nil
			else not subject:IsDescendantOf(workspace) or not subject:HasTag(BOT_TAG)
		if gone then
			clear(subject)
		end
	end
end

-- jedes Bild: Größe nach Entfernung, sichtbar oder nicht
local function step(dt: number)
	elapsed += dt
	if elapsed >= CHECK_INTERVAL then
		elapsed = 0
		checkAll()
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local inCutscene = CutsceneStore:get().active ~= nil
	local showOwn = SettingsStore.get(SETTING) ~= false
	local hiderActive = InterfaceHider.isHidden()
	for subject, plate in plates do
		local head = plate.head
		local visible = head ~= nil
			and not inCutscene
			and (subject ~= localPlayer or showOwn)
			-- Figur lokal ausgeblendet (Ich-Perspektive, Wiederholung, Opening, Mitspieler in
			-- Cutscenes). (Transparency nicht: Avatare ohne Kopf haben einen unsichtbaren Kopf.)
			and head.LocalTransparencyModifier < 0.9
		-- (saubere Ansicht: der InterfaceHider hält die Schilder aus – nicht dagegen schalten)
		if not hiderActive and plate.gui.Enabled ~= visible then
			plate.gui.Enabled = visible
		end
		if visible and head then
			local distance = (head.Position - eye).Magnitude
			local t = math.clamp((distance - NEAR) / (FAR - NEAR), 0, 1)
			local scale = 1 - t * (1 - MIN_SCALE)
			if math.abs(plate.scale.Scale - scale) > 0.01 then
				plate.scale.Scale = scale
			end
		end
	end
end

function NameplateController.start()
	-- nur in der Sternwarte (Lobby): in Leveln und Arena bleiben die normalen Roblox-Namen
	-- (Zeichen von Koop und Team merkt sich decorate dort nur, gezeichnet wird nichts)
	if game.PlaceId ~= Places.Lobby then
		return
	end
	Players.PlayerRemoving:Connect(clear)
	CollectionService:GetInstanceRemovedSignal(BOT_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			clear(instance)
		end
	end)
	-- andere Sprache: Titel neu beschriften
	local language = AppStore:get().language
	AppStore.Changed:Connect(function(state)
		if state.language ~= language then
			language = state.language
			for _, plate in plates do
				plate.signature = ""
			end
			elapsed = math.huge
		end
	end)
	RunService:BindToRenderStep("SF_Nameplates", Enum.RenderPriority.Last.Value, step)
end

return NameplateController
