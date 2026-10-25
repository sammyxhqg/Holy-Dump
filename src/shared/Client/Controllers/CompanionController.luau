--!strict
-- Pip als Begleiter: schwebt neben dem Spieler her, schaut in Laufrichtung,
-- reagiert auf Ereignisse (freut sich, erschrickt, ist traurig) und kann kurze
-- Hinweise in einer Sprechblase geben. Beim Sternbild-Zeichnen fliegt Pip
-- an den Zeichen-Punkt – die Linien gehen sichtbar von ihm aus.
--
-- Rein lokal (jeder sieht seinen eigenen Pip). Ort-spezifische Controller
-- melden Ereignisse über react/say/setDrawTarget.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(script.Parent.AudioController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local Gamepad = require(script.Parent.Parent.Gamepad)
local Locale = require(Shared.Locale)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Theme = require(Shared.Theme)

export type Mood = "Happy" | "Scared" | "Sad" | "Angry"
-- "Always": immer dabei (Level). "AfterIntro": erst nach der Intro-Cutscene (Lobby).
export type Mode = "Always" | "AfterIntro"

-- In diesen Phasen ist Pip zu sehen (nicht im Titelbild oder Ladebildschirm)
local VISIBLE_PHASES = { Lobby = true, Map = true, Playing = true, Results = true }
local HINT_WIDTH = 290
local HINT_TEXT_SIZE = 17

local FOLLOW_OFFSET = Vector3.new(2.6, 2.4, 1.2) -- rechts, oben, hinter dem Spieler
local FOLLOW_SHARPNESS = 4.5
local DRAW_SHARPNESS = 16
local TELEPORT_DISTANCE = 60 -- weiter weg: sofort hinspringen (Respawn, Teleport)
local HINT_CHARS_PER_SECOND = 34

local CompanionController = {}

local player = Players.LocalPlayer
local pip: Actor.Actor? = nil
local enabled = false
local hidden = false -- z. B. während einer Cutscene (dort spielt ein eigener Pip)
local drawTarget: Vector3? = nil
local moodUntil = 0
local baseMood: Mood = "Happy"
local bubble: BillboardGui? = nil
local bubbleLabel: TextLabel? = nil
local hintSerial = 0
-- Laterne in dunklen Leveln: { Reichweite, Helligkeit } oder nil (normales Leuchten)
local lantern: { number }? = nil
local LANTERN_DEFAULT = { 16, 1.6 }
-- Sternwesen mit "Lantern" lassen das Licht weiter reichen (Anteil, 0.2 = +20 %)
local lanternBoost = 0

local function applyLantern(actor: Actor.Actor)
	local root = actor.model.PrimaryPart
	local light = root and root:FindFirstChildOfClass("PointLight")
	if light then
		local values = lantern or LANTERN_DEFAULT
		light.Range = math.min(60, values[1] * (1 + lanternBoost))
		light.Brightness = values[2]
	end
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function ensurePip(): Actor.Actor?
	if pip and not pip.destroyed then
		return pip
	end
	local root = rootPart()
	if not root then
		return nil
	end
	local actor = Actor.new("Pip", root.Position + Vector3.new(0, 4, 0))
	if not actor then
		return nil
	end
	actor:setScale(0.7)
	actor:setEffect("Sparkle", true)
	applyLantern(actor)
	pip = actor
	-- (die Blase des alten Pip hing sonst verwaist im PlayerGui)
	if bubble then
		bubble:Destroy()
	end
	bubble, bubbleLabel = nil, nil
	return actor
end

local function ensureBubble(actor: Actor.Actor): TextLabel?
	if bubbleLabel and bubble and bubble.Parent then
		return bubbleLabel
	end
	local root = actor.model.PrimaryPart
	if not root then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "SF_PipHint"
	gui.Size = UDim2.fromOffset(HINT_WIDTH, 64)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.MaxDistance = 120
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Adornee = root
	gui.Parent = player:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Theme.Colors.Cream
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Brass
	stroke.Thickness = 2.5
	stroke.Parent = frame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -20, 1, -10)
	label.Position = UDim2.fromOffset(10, 5)
	label.FontFace = Theme.Fonts.BodyBold
	label.TextSize = HINT_TEXT_SIZE
	label.TextWrapped = true
	label.TextColor3 = Theme.Colors.TextDark
	label.Text = ""
	label.Parent = frame

	bubble, bubbleLabel = gui, label
	return label
end

-- Pip zeigt kurz eine Stimmung (danach wieder die Grundstimmung)
function CompanionController.react(mood: Mood, duration: number?)
	local actor = pip
	if not actor or hidden then
		return
	end
	moodUntil = os.clock() + (duration or 1.6)
	actor:setExpression(mood)
	if mood == "Happy" then
		actor:play("Spin", 0.6)
		actor:burst(8)
		actor:pose("Cheer")
	elseif mood == "Scared" then
		actor:play("Shake", 0.7)
	elseif mood == "Sad" then
		actor:play("Nod", 0.9)
	elseif mood == "Angry" then
		actor:play("Bounce", 0.6)
	end
end

-- Kurzer Hinweis in einer Sprechblase über Pip (Locale-Schlüssel)
function CompanionController.say(key: string, duration: number?)
	-- ohne Begleiter (z. B. Arena oder vor dem Treffen in der Intro) kein Pip aus dem Nichts,
	-- der reglos in der Luft hinge
	if not enabled or hidden then
		return
	end
	local actor = ensurePip()
	if not actor then
		return
	end
	local label = ensureBubble(actor)
	if not label or not bubble then
		return
	end
	local text = Gamepad.format(Locale.get(AppStore:get().language, key))
	hintSerial += 1
	local serial = hintSerial
	-- Höhe der Blase an den Text anpassen
	local bounds = TextService:GetTextSize(
		text,
		HINT_TEXT_SIZE,
		Enum.Font.BuilderSansBold,
		Vector2.new(HINT_WIDTH - 20, 1000)
	)
	bubble.Size = UDim2.fromOffset(HINT_WIDTH, bounds.Y + 26)
	bubble.Enabled = true
	label.Text = text
	label.MaxVisibleGraphemes = 0
	task.spawn(function()
		local shown = 0
		local total = utf8.len(text) or #text
		while shown < total and serial == hintSerial do
			shown = math.min(total, shown + 1)
			label.MaxVisibleGraphemes = shown
			if shown % 3 == 1 then
				AudioController.play("VoicePip", 0.92 + math.random() * 0.2)
			end
			task.wait(1 / HINT_CHARS_PER_SECOND)
		end
		task.wait(duration or 3.5)
		if serial == hintSerial and bubble then
			bubble.Enabled = false
		end
	end)
end

-- Beim Sternbild-Zeichnen: Pip fliegt zum Zeichen-Punkt (nil = wieder folgen)
function CompanionController.setDrawTarget(position: Vector3?)
	drawTarget = position
end

-- Bonus der ausgerüsteten Sternwesen auf die Reichweite von Pips Licht
function CompanionController.setLanternBoost(boost: number)
	lanternBoost = math.max(0, boost)
	if pip and not pip.destroyed then
		applyLantern(pip)
	end
end

-- Pips Licht verstärken (dunkle Level) oder mit nil wieder normal leuchten lassen
function CompanionController.setLantern(range: number?, brightness: number?)
	lantern = if range and brightness then { range, brightness } else nil
	if pip and not pip.destroyed then
		applyLantern(pip)
	end
end

function CompanionController.getPosition(): Vector3?
	return if pip and not hidden then pip.position else nil
end

-- Ausblenden, solange z. B. eine Cutscene läuft
function CompanionController.setHidden(value: boolean)
	hidden = value
	if pip then
		pip:setVisible(enabled and not hidden)
	end
	if value and bubble then
		bubble.Enabled = false
	end
end

function CompanionController.setEnabled(value: boolean)
	enabled = value
	if pip then
		pip:setVisible(enabled and not hidden)
	end
	if not value and bubble then
		bubble.Enabled = false
	end
end

function CompanionController.isEnabled(): boolean
	return enabled
end

local function update(dt: number)
	if not enabled then
		return
	end
	local root = rootPart()
	if not root then
		return
	end
	local actor = ensurePip()
	if not actor then
		return
	end
	actor:setVisible(not hidden)

	local target: Vector3
	local sharpness = FOLLOW_SHARPNESS
	if drawTarget then
		target = drawTarget
		sharpness = DRAW_SHARPNESS
	else
		local cf = root.CFrame
		target = cf.Position
			+ cf.RightVector * FOLLOW_OFFSET.X
			+ Vector3.new(0, FOLLOW_OFFSET.Y, 0)
			- cf.LookVector * FOLLOW_OFFSET.Z
	end

	if (target - actor.position).Magnitude > TELEPORT_DISTANCE then
		actor.position = target
	else
		actor.position = actor.position:Lerp(target, 1 - math.exp(-sharpness * dt))
	end

	-- Blick: beim Zeichnen zum Punkt, sonst in Laufrichtung des Spielers
	if drawTarget then
		actor:lookAt(drawTarget + (drawTarget - root.Position))
	else
		local look = root.CFrame.LookVector
		local desired = math.atan2(-look.X, -look.Z)
		local delta = (desired - actor.yaw + math.pi) % (2 * math.pi) - math.pi
		actor.yaw += delta * (1 - math.exp(-6 * dt))
	end

	if moodUntil > 0 and os.clock() > moodUntil then
		moodUntil = 0
		actor:setExpression(baseMood)
	end
end

function CompanionController.start(mode: Mode?)
	if not Actor.exists("Pip") then
		-- Place ohne Figuren (noch nicht gebaut): Begleiter bleibt aus
		return
	end

	-- Sichtbar nur im Spiel selbst; in der Lobby erst, wenn man Pip kennt
	local function refresh()
		local seen = ProgressStore:get().snapshot.Cutscenes
		local known = mode ~= "AfterIntro" or seen.Intro == true or seen.Opening == true
		CompanionController.setEnabled(known and VISIBLE_PHASES[AppStore:get().phase] == true)
	end
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase then
			refresh()
		end
	end)
	ProgressStore.Changed:Connect(refresh)
	refresh()

	-- In Cutscenes spielt ein eigener Pip mit
	CutscenePlayer.Started:Connect(function()
		CompanionController.setHidden(true)
	end)
	CutscenePlayer.Finished:Connect(function()
		if pip then
			-- beim Aufblenden gleich wieder am Spieler sein
			pip.position += Vector3.new(0, 1000, 0)
		end
		CompanionController.setHidden(false)
	end)

	player.CharacterAdded:Connect(function()
		-- neue Figur: Pip springt beim nächsten Update hin
		if pip then
			pip.position += Vector3.new(0, 1000, 0)
		end
	end)
	RunService:BindToRenderStep("SF_Companion", Enum.RenderPriority.Camera.Value - 2, update)
end

return CompanionController
