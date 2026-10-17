--!strict
-- Anker der Lobby-Events (Nox-Raid, Server-Momente): die Inselmitte auf Höhe der Wiese.
-- Gesucht wird ein Teil mit dem Tag aus Config.Raid.Anchor, sonst die begehbare Wiese
-- (workspace.Lobby.Base.WalkableFloor: Mitte und Oberkante). Fehlt beides, gilt der
-- Fallback aus dem Config – nichts stürzt ab, nur weil ein Teil umbenannt wurde.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config.Raid)

local Plaza = {}

local cached: Vector3? = nil
local warned = false

function Plaza.origin(): Vector3
	if cached then
		return cached
	end
	local anchor = Config.Anchor
	for _, tagged in CollectionService:GetTagged(anchor.Tag) do
		if tagged:IsA("BasePart") and tagged:IsDescendantOf(workspace) then
			cached = tagged.Position
			return tagged.Position
		end
	end
	local node: Instance? = workspace
	for _, name in anchor.Path do
		node = if node then node:FindFirstChild(name) else nil
	end
	if node and node:IsA("BasePart") then
		-- die Wiese ist ein liegender Zylinder: seine Achse (X) zeigt nach oben
		local half = if node:IsA("Part") and node.Shape == Enum.PartType.Cylinder
			then node.Size.X / 2
			else node.Size.Y / 2
		local top = Vector3.new(node.Position.X, node.Position.Y + half, node.Position.Z)
		cached = top
		return top
	end
	if not warned then
		warned = true
		warn("[Plaza] Anker der Lobby nicht gefunden – nehme den Fallback aus Config.Raid.Anchor")
	end
	return anchor.Fallback
end

return Plaza
