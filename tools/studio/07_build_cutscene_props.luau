-- Starfall – Requisiten für Cutscenes bereitstellen (Studio, Edit-Mode, beide Places).
-- Cutscenes laufen auf dem Client und können nicht auf ServerStorage zugreifen.
-- Dieses Skript kopiert die unten genannten Vorlagen aus
-- ServerStorage.StarfallAssets nach ReplicatedStorage.CutsceneProps (verankert,
-- ohne Kollision). Kulissen nutzen sie über Kind = "Prop" (Config.Cutscenes).
--
-- Nutzung:  return require(<dieses Modul>:Clone())()
-- Neue Requisite: Namen in PROPS eintragen und das Skript erneut ausführen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local PROPS = {
	-- Glühwiesen (mehrere Szenen)
	"MeadowIsletM",
	"MeadowIsletL",
	"GlowFlowerA",
	"GlowFlowerB",
	"GiantBloom",
	"GlowGrass",
	"CometShard",
	-- Schatten am Himmel (Waldrand)
	"GiantTrunk",
	"GlowShroomL",
	"LanternFlower",
	-- Umbra erscheint (Schlucht)
	"CanyonPillarL",
	"CrystalSpire",
	"DryBush",
	-- Die Wiesen verdunkeln sich
	"NoxBanner",
	-- Schattenturm und Arena
	"TowerBlockL",
	"TowerWall",
	"VioletTorch",
	"HangingCage",
	"ArenaFloor",
	-- Schwarze Sterne (Geheim-Szene)
	"CloudPlatformL",
	"StarCrystalTree",
	"FallenStar",
	-- Laternental (Kürbisnacht, Config.CutscenesHollow). Im Gameplay-Place die Riss-Teile
	-- (Pumpkin…) und die Hollow-Assets, im Lobby-Place die Deko der Sternwarte (Hw…) und das
	-- Kürbistor – was in einem Place fehlt, wird nur genannt.
	"PumpkinIsletS",
	"PumpkinIsletM",
	"PumpkinIsletL",
	"PumpkinFence",
	"PumpkinLamp",
	"PumpkinTree",
	"PumpkinArch",
	"PumpkinBouncer",
	"PumpkinBackdrop",
	"HollowMapCastle",
	"HollowLanternPost",
	"HollowGate",
	"HwPumpkinL",
	"HwPumpkinM",
	"HwPumpkinStack",
	"HwLanternPost",
	"HwBanner",
}

-- Vorlage (Model) mit diesem Namen suchen. Mesh-Teile heißen wie ihr Token und damit manchmal
-- genauso wie ein Asset (z. B. "Pebble", "Crystal") – darum zählen hier nur Modelle.
local function findModel(root: Instance, name: string): Model?
	for _, item in root:GetDescendants() do
		if item.Name == name and item:IsA("Model") then
			return item
		end
	end
	return nil
end

return function(): string
	local library = ServerStorage:WaitForChild("StarfallAssets")
	local folder = ReplicatedStorage:FindFirstChild("CutsceneProps")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CutsceneProps"
		folder.Parent = ReplicatedStorage
	end
	local built, missing = {}, {}
	for _, name in PROPS do
		local template = findModel(library, name)
		if not template then
			table.insert(missing, name)
			continue
		end
		local old = folder:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		local copy = template:Clone()
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
		copy.Parent = folder
		table.insert(built, name)
	end
	return string.format(
		"Requisiten: %d bereitgestellt%s",
		#built,
		if #missing > 0 then "; fehlen in StarfallAssets: " .. table.concat(missing, ", ") else ""
	)
end
