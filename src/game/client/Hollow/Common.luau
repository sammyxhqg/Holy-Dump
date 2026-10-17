--!strict
-- Gemeinsame Hilfen der Laternental-Mechaniken auf dem Client (src/game/client/Hollow/*).
-- Der HollowController ruft jedes Modul mit demselben Bild der Lage auf (Frame): eigene
-- Figur, Füße, Laterne, Kamera. Frame wird einmal angelegt und jeden Frame nur neu befüllt –
-- in den heißen Schleifen entstehen keine Tabellen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HollowMechanics = require(Shared.Config.HollowMechanics)
local Net = require(Shared.Net)

export type Frame = {
	now: number, -- Server-Zeit
	clock: number, -- os.clock()
	dt: number,
	root: BasePart?, -- eigene Figur (nil = keine)
	position: Vector3, -- Wurzel der eigenen Figur
	feet: number, -- Höhe der Füße
	velocity: Vector3,
	alive: boolean, -- spielt gerade (kein Sturz, keine Blase, kein Ergebnis)
	lit: boolean, -- eigene Laterne leuchtet
	light: Vector3, -- dort ist ihr Licht (Pip trägt sie)
	camera: CFrame,
	pounding: boolean, -- Stampfattacke
	riding: boolean, -- auf dem Besen
	players: { Player }, -- alle Spieler (vom HollowController gepflegt)
	roots: { BasePart }, -- Wurzeln aller Figuren im Level (jeden Frame neu befüllt)
}

local Common = {}

local player = Players.LocalPlayer
local lastHurt = 0
local folder: Folder? = nil

Common.player = player

function Common.newFrame(): Frame
	return {
		now = 0,
		clock = 0,
		dt = 0,
		root = nil,
		position = Vector3.zero,
		feet = 0,
		velocity = Vector3.zero,
		alive = false,
		lit = false,
		light = Vector3.zero,
		camera = CFrame.identity,
		pounding = false,
		riding = false,
		players = {},
		roots = {},
	}
end

function Common.attr(instance: Instance, name: string, default: any): any
	local value = instance:GetAttribute(name)
	return if value == nil then default else value
end

function Common.level(): Model?
	return workspace:FindFirstChild("Level") :: Model?
end

function Common.inLevel(instance: Instance): boolean
	local level = Common.level()
	return level ~= nil and instance:IsDescendantOf(level)
end

-- Effekte des Clients (nicht im Level: der zählt seine Teile, siehe LevelReady)
function Common.folder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = HollowMechanics.FolderName
	created.Parent = workspace
	folder = created
	return created
end

-- Alle Teile eines Bausteins (das markierte Teil selbst und alles darunter)
function Common.parts(instance: Instance): { BasePart }
	local list = {}
	if instance:IsA("BasePart") then
		table.insert(list, instance)
	end
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(list, descendant)
		end
	end
	return list
end

-- Ursprüngliche Transparenz eines Teils (beim ersten Mal gemerkt)
function Common.base(part: BasePart): number
	local value = part:GetAttribute("HwBase")
	if type(value) ~= "number" then
		value = part.Transparency
		part:SetAttribute("HwBase", value)
	end
	return value :: number
end

-- größtes leuchtendes Teil (Flamme, Laternenlicht) oder das Teil mit diesem Namen
function Common.glowPart(instance: Instance, names: { string }?): BasePart?
	if names then
		for _, name in names do
			local found = instance:FindFirstChild(name, true)
			if found and found:IsA("BasePart") then
				return found
			end
		end
	end
	local best: BasePart? = nil
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Material == Enum.Material.Neon then
			if not best or descendant.Size.Magnitude > best.Size.Magnitude then
				best = descendant
			end
		end
	end
	return best
end

-- Steht die Figur (Wurzel bei position) auf der Oberseite dieses Quaders/Zylinders?
-- Rechnet im Raum des Teils, ohne Raycast (keine Filterliste je Aufruf).
function Common.standsOnBox(part: BasePart, position: Vector3, margin: number?): boolean
	local localPoint = part.CFrame:PointToObjectSpace(position)
	local half = part.Size * 0.5
	local m = margin or 0.6
	local above = localPoint.Y - half.Y
	return math.abs(localPoint.X) <= half.X + m
		and math.abs(localPoint.Z) <= half.Z + m
		and above > 0
		and above < 4.6
end

-- liegender Zylinder (lokale X-Achse zeigt nach oben, wie im Baukasten)
function Common.standsOnDisc(part: BasePart, position: Vector3, margin: number?): boolean
	local localPoint = part.CFrame:PointToObjectSpace(position)
	local radial = math.sqrt(localPoint.Y * localPoint.Y + localPoint.Z * localPoint.Z)
	local above = localPoint.X - part.Size.X * 0.5
	return radial <= part.Size.Y * 0.5 + (margin or 0.6) and above > 0 and above < 4.6
end

function Common.standsOn(part: BasePart, position: Vector3, margin: number?): boolean
	if part.Shape == Enum.PartType.Cylinder then
		return Common.standsOnDisc(part, position, margin)
	end
	return Common.standsOnBox(part, position, margin)
end

-- Abstand eines Punkts zur Oberfläche eines Quaders (0 = drin)
function Common.boxDistance(part: BasePart, point: Vector3): number
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size * 0.5
	local dx = math.max(math.abs(localPoint.X) - half.X, 0)
	local dy = math.max(math.abs(localPoint.Y) - half.Y, 0)
	local dz = math.max(math.abs(localPoint.Z) - half.Z, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Getroffen: wie bei den Hindernissen (Tod und Wiedereinstieg, im Koop die Sternblase)
function Common.hurt(reason: string?): boolean
	local clock = os.clock()
	if clock - lastHurt < HollowMechanics.HurtCooldown then
		return false
	end
	lastHurt = clock
	Net.event(Net.Events.Died):FireServer(reason or "Hazard")
	return true
end

function Common.send(action: string, a: any?, b: any?)
	Net.event(Net.Events.HollowAction):FireServer(action, a, b)
end

-- Unsichtbares, verankertes Teil für Effekte
function Common.ghost(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = Common.folder()
	return part
end

-- Teile einer Vorlage im Level sichtbar machen (der Baukasten speichert sie unsichtbar
-- mit Attribut ShownTransparency) und alles Kollidieren abschalten
function Common.showTemplate(model: Instance)
	for _, part in Common.parts(model) do
		local shown = part:GetAttribute("ShownTransparency")
		if type(shown) == "number" then
			part.Transparency = shown
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
end

return Common
