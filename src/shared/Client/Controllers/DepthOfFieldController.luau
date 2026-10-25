--!strict
-- Tiefenschärfe: die Spielfigur und ihre Umgebung bleiben scharf, die Ferne wird
-- weich – das gibt dem Bild Tiefe (wie eine Miniatur-Landschaft). Die Schärfe folgt
-- dem, worauf es gerade ankommt:
--   Spiel      Abstand Kamera -> Spielfigur, großzügiger scharfer Bereich
--   Cutscene   Abstand Kamera -> Blickpunkt (Camera.Focus, vom CutscenePlayer gesetzt),
--              engerer Bereich und etwas Unschärfe im Vordergrund (Kino-Look)
--   Menü       alles hinter dem Menü verschwimmt
--   Regie      eine Szene mit eigenem Regisseur gibt die Schärfe selbst vor (setOverride:
--              Fokus-Zieh-Effekte, enge Schärfe für Nahaufnahmen)
-- Der Effekt selbst liegt in Lighting ("DepthOfField"); ob er an ist, entscheidet die
-- Grafikstufe (GraphicsController).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)

type Look = { focus: number, radius: number, far: number, near: number }

local SHARPNESS = 5 -- wie schnell die Schärfe nachzieht
local SUBJECT_RANGE = 140 -- weiter weg gilt die Figur nicht mehr als Motiv

local GAME_FAR = 0.27
local IDLE: Look = { focus = 60, radius = 85, far = 0.32, near = 0 }
local MENU: Look = { focus = 0, radius = 0, far = 0.8, near = 0 }

local DepthOfFieldController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local effect: DepthOfFieldEffect? = nil
local current: Look = { focus = IDLE.focus, radius = IDLE.radius, far = 0, near = 0 }
-- Regie: liefert Fokus-Abstand, scharfer Bereich, Unschärfe fern/nah und Nachzieh-Tempo
type Override = () -> (number, number, number, number, number?)
local override: Override? = nil

-- Schärfe von außen vorgeben (nil = wieder automatisch)
function DepthOfFieldController.setOverride(fn: Override?)
	override = fn
end

local function ensureEffect(): DepthOfFieldEffect
	local existing = effect
	if existing and existing.Parent then
		return existing
	end
	local found = Lighting:FindFirstChild("DepthOfField")
	if found and found:IsA("DepthOfFieldEffect") then
		effect = found
		return found
	end
	local created = Instance.new("DepthOfFieldEffect")
	created.Name = "DepthOfField"
	created.Parent = Lighting
	effect = created
	return created
end

-- (eine wiederverwendete Tabelle: wanted() läuft jeden Frame und step() liest sie sofort aus)
local scratch: Look = { focus = 0, radius = 0, far = 0, near = 0 }

local function look(focus: number, radius: number, far: number, near: number): Look
	scratch.focus = focus
	scratch.radius = radius
	scratch.far = far
	scratch.near = near
	return scratch
end

local function wanted(): Look
	local app = AppStore:get()
	if app.modal ~= nil then
		return MENU
	end
	local origin = camera.CFrame.Position
	if CutsceneStore:get().active then
		local distance = (camera.Focus.Position - origin).Magnitude
		if distance > 4 and distance < 400 then
			return look(distance, math.max(18, distance * 0.8), 0.55, 0.15)
		end
		return IDLE
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local distance = (root.Position - origin).Magnitude
		if distance < SUBJECT_RANGE then
			return look(distance, 80 + distance, GAME_FAR, 0)
		end
	end
	return IDLE
end

local function step(dt: number)
	local target = ensureEffect()
	if not target.Enabled then
		return
	end
	local goal: Look
	local sharpness = SHARPNESS
	local direct = override
	if direct and AppStore:get().modal == nil then
		local focus, radius, far, near, speed = direct()
		goal = look(focus, radius, far, near)
		sharpness = speed or SHARPNESS
	else
		goal = wanted()
	end
	local alpha = 1 - math.exp(-sharpness * dt)
	current.focus += (goal.focus - current.focus) * alpha
	current.radius += (goal.radius - current.radius) * alpha
	current.far += (goal.far - current.far) * alpha
	current.near += (goal.near - current.near) * alpha
	target.FocusDistance = current.focus
	target.InFocusRadius = current.radius
	target.FarIntensity = current.far
	target.NearIntensity = current.near
end

function DepthOfFieldController.start()
	ensureEffect()
	-- nach allen Kameras (Spiel, Cutscene): die Schärfe richtet sich nach dem fertigen Bild
	RunService:BindToRenderStep("SF_DepthOfField", Enum.RenderPriority.Camera.Value + 40, step)
end

return DepthOfFieldController
