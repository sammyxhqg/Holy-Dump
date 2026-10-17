--!strict
-- Zeitjagd auf dem Client: Geister.
--   * zeichnet den eigenen Lauf auf (Position, Blickrichtung, Zustand im festen Takt) und
--     schickt die Aufzeichnung bei neuer Bestzeit an den Server (TrialService prüft und speichert)
--   * spielt den Geist ab, gegen den man läuft: die eigene Bestzeit oder ein Spieler aus der
--     Rangliste – eine halbdurchsichtige Figur, die nichts berührt
-- Ob ein Level eine Zeitjagd ist, steht am Level (Attribut Trial); den Geist schickt der Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Format = require(Shared.Util.Format)
local GhostCodec = require(Shared.Gameplay.GhostCodec)
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local MovementController = require(Shared.Client.Controllers.MovementController)
local ToastController = require(Shared.Client.Controllers.ToastController)

local LevelController = require(script.Parent.LevelController)

export type TrialState = {
	active: boolean,
	ghostName: string?,
	ghostTime: number?,
}

local TrialController = {}

TrialController.Store = Store.new({ active = false } :: any)

local player = Players.LocalPlayer
local rate = Config.Trial.GhostRate
local frames: { GhostCodec.Frame } = {}
local opponent: GhostCodec.Ghost? = nil
local figure: Model? = nil
-- Die Zeit des Laufs läuft erst, wenn der Server nach dem Laden die Startzeit neu gesetzt hat
-- ("Resumed" auf "Begin"). Vorher stünde im Store noch der Zeitpunkt, zu dem der Lauf angelegt
-- wurde (vor dem Laden): die Aufzeichnung bekäme einen langen Stillstand vorn und wäre länger
-- als die gemessene Zeit (der Server lehnt sie dann ab), der Geist liefe vorneweg.
local timing = false

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function clearFigure()
	if figure then
		figure:Destroy()
		figure = nil
	end
end

-- Geisterfigur: Kopie der eigenen Figur, durchscheinend und ohne Wirkung auf die Welt
local function buildFigure(name: string, time: number): Model?
	local character = player.Character
	if not character then
		return nil
	end
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = false
	copy.Name = "SF_Ghost"
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
			item.Material = Enum.Material.ForceField
			item.Color = Color3.fromRGB(170, 225, 255)
			item.Transparency = if item.Name == "HumanoidRootPart" then 1 else 0.35
		elseif
			item:IsA("LuaSourceContainer")
			or item:IsA("Sound")
			or item:IsA("BillboardGui")
			or item:IsA("ParticleEmitter")
			or item:IsA("ForceField")
		then
			item:Destroy()
		elseif item:IsA("Decal") then
			item.Transparency = 0.6
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.EvaluateStateMachine = false
	end
	local root = copy:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local tag = Instance.new("BillboardGui")
		tag.Name = "Tag"
		tag.Size = UDim2.fromOffset(220, 40)
		tag.StudsOffset = Vector3.new(0, 4.2, 0)
		tag.AlwaysOnTop = false
		tag.MaxDistance = 160
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
		label.TextSize = 20
		label.TextColor3 = Color3.fromRGB(190, 235, 255)
		label.TextStrokeTransparency = 0.5
		label.Text = `{name}  {Format.time(time)}`
		label.Parent = tag
		tag.Parent = root
	end
	copy.Parent = workspace
	return copy
end

local function currentState(): number
	if MovementController.isPounding() then
		return GhostCodec.States.Pound
	elseif not MovementController.isGrounded() then
		return GhostCodec.States.Air
	elseif MovementController.getPlanarVelocity().Magnitude > 2 then
		return GhostCodec.States.Run
	end
	return GhostCodec.States.Idle
end

local function update()
	local trial = TrialController.Store:get()
	local level = LevelController.Store:get()
	if not trial.active or not timing or level.result or level.startTime <= 0 then
		return
	end
	local elapsed = workspace:GetServerTimeNow() - level.startTime
	if elapsed < 0 then
		return
	end

	-- eigene Aufzeichnung: ein Punkt pro Takt
	local root = rootPart()
	if root then
		local wanted = math.min(math.floor(elapsed * rate) + 1, Config.Trial.GhostMax * rate)
		while #frames < wanted do
			local look = root.CFrame.LookVector
			table.insert(frames, {
				Position = root.Position,
				Yaw = math.atan2(-look.X, -look.Z),
				State = currentState(),
			})
		end
	end

	-- Geist des Gegners
	local ghost = opponent
	local current = figure
	if ghost and current then
		local frame = GhostCodec.sample(ghost, elapsed)
		if frame then
			local lean = if frame.State == GhostCodec.States.Run then -0.16 else 0
			current:PivotTo(
				CFrame.new(frame.Position) * CFrame.Angles(0, frame.Yaw, 0) * CFrame.Angles(lean, 0, 0)
			)
		else
			-- der Geist ist im Ziel
			clearFigure()
		end
	end
end

local function onTrial(payload: { [string]: any })
	rate = if type(payload.Rate) == "number" then payload.Rate else Config.Trial.GhostRate
	opponent = nil
	clearFigure()
	local info = payload.Ghost
	if type(info) == "table" and typeof(info.Data) == "buffer" then
		opponent = GhostCodec.decode(info.Data, Config.Trial.GhostMax * rate + 20)
		if opponent then
			figure = buildFigure(tostring(info.Name or "?"), info.Time or 0)
		end
	end
	TrialController.Store:set({
		active = true,
		ghostName = if opponent and type(info.Name) == "string" then info.Name else Store.None,
		ghostTime = if opponent and type(info.Time) == "number" then info.Time else Store.None,
	})
end

function TrialController.start()
	Net.event(Net.Events.TrialState).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.Type == "Trial" then
			onTrial(payload)
		elseif payload.Type == "Saved" then
			ToastController.show("trial.ghost.saved")
		end
	end)
	LevelController.Event:Connect(function(kind, payload)
		if kind == "Resumed" then
			if not timing then
				-- jetzt beginnt der Lauf wirklich: von hier an aufzeichnen
				timing = true
				table.clear(frames)
			end
		elseif kind == "Start" then
			table.clear(frames)
			-- ("Begin" ist gerade erst unterwegs: "Resumed" kommt danach)
			timing = false
			local level = workspace:FindFirstChild("Level")
			if not level or level:GetAttribute("Trial") ~= true then
				opponent = nil
				clearFigure()
				TrialController.Store:set({ active = false, ghostName = Store.None, ghostTime = Store.None })
			end
		elseif kind == "Result" and payload.Trial == true then
			clearFigure()
			if payload.GhostWanted == true and #frames > 1 then
				local root = rootPart()
				if root then
					local look = root.CFrame.LookVector
					table.insert(frames, {
						Position = root.Position,
						Yaw = math.atan2(-look.X, -look.Z),
						State = GhostCodec.States.Idle,
					})
				end
				Net.event(Net.Events.TrialAction)
					:FireServer("Ghost", GhostCodec.encode({ Rate = rate, Frames = frames }))
			end
		end
	end)
	RunService.Heartbeat:Connect(update)
end

return TrialController
