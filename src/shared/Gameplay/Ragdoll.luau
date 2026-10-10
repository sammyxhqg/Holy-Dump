--!strict
-- Ragdoll: lässt die Gelenke einer Figur los, sodass sie schlaff fällt statt steif.
-- Die Figuren haben neben jedem Animationsgelenk (AnimationConstraint) schon ein
-- Kugelgelenk (BallSocketConstraint) – ohne das Animationsgelenk hält nur noch dieses.
-- Ältere Figuren mit Motor6D bekommen ihre Kugelgelenke hier (nur auf dem Server,
-- damit sie nicht doppelt entstehen).
-- Das Wurzelgelenk bleibt: der HumanoidRootPart hängt weiter am Körper.
-- Server (LevelService) und Client (DeathController) schalten beide – der Server,
-- damit es alle sehen, der Client, damit es bei der eigenen Figur sofort passiert.

local RunService = game:GetService("RunService")

local Ragdoll = {}

local ROOT_JOINT = "Root"
local SOCKET = "SF_RagdollSocket"

local function addSocket(motor: Motor6D): boolean
	local part0, part1 = motor.Part0, motor.Part1
	local name = motor.Name .. "RigAttachment"
	local a0 = part0 and part0:FindFirstChild(name)
	local a1 = part1 and part1:FindFirstChild(name)
	if not (a0 and a1 and a0:IsA("Attachment") and a1:IsA("Attachment")) then
		return false
	end
	local socket = Instance.new("BallSocketConstraint")
	socket.Name = SOCKET
	socket.Attachment0 = a0
	socket.Attachment1 = a1
	socket.LimitsEnabled = true
	socket.UpperAngle = 65
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -40
	socket.TwistUpperAngle = 40
	socket.Parent = motor.Parent
	return true
end

function Ragdoll.set(character: Model, limp: boolean)
	local server = RunService:IsServer()
	for _, joint in character:GetDescendants() do
		if joint.Name == ROOT_JOINT then
			continue
		end
		if joint:IsA("AnimationConstraint") then
			joint.Enabled = not limp
		elseif
			joint:IsA("Motor6D")
			and joint.Name ~= "Neck"
			and joint.Part0
			and joint.Part0.Parent == character
		then
			-- nur Körpergelenke, kein Zubehör; der Hals bleibt (ohne ihn stirbt der Humanoid)
			local parent = joint.Parent
			local socket = parent and parent:FindFirstChild(SOCKET)
			if limp then
				if socket or (server and addSocket(joint)) then
					joint.Enabled = false
				end
			else
				joint.Enabled = true
				if socket and server then
					socket:Destroy()
				end
			end
		end
	end
	character:SetAttribute("Ragdoll", if limp then true else nil)
end

function Ragdoll.isLimp(character: Model): boolean
	return character:GetAttribute("Ragdoll") == true
end

return Ragdoll
