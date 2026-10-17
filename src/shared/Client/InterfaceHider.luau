--!strict
-- Blendet die gesamte UI aus – für Aufnahmen (Trailer, Screenshots). Mehrere Besitzer können
-- sie gleichzeitig verlangen (Freecam, saubere Ansicht aus dem Admin-Panel); sichtbar wird sie
-- erst wieder, wenn keiner mehr sie versteckt.
--
--   InterfaceHider.request(owner, hidden)   "Freecam" | "CleanView" ...
--   InterfaceHider.isHidden()
--
-- Versteckt werden: eigene Ebenen (AppStore.uiHidden, ScaledScreen), alles Übrige im
-- PlayerGui, Namensschilder und Sprechblasen in der Welt sowie die Roblox-Oberfläche (Topbar,
-- Chat, Spielerliste). Was währenddessen dazukommt, bleibt ebenfalls aus.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)

type Hidden = { wanted: boolean, connection: RBXScriptConnection }

-- Welt, deren eigene Leuchtschilder (Lichtscheine um Sammelobjekte ...) zum Bild gehören
local WORLD_ROOTS = { Lobby = true, WorldMap = true, WorldMapHollow = true, Level = true }

local InterfaceHider = {}

local player = Players.LocalPlayer
local owners: { [string]: boolean } = {}
local active = false
local previousCore: { [Enum.CoreGuiType]: boolean } = {}
local hidden: { [LayerCollector]: Hidden } = {}
local connections: { RBXScriptConnection } = {}

-- Gehört dieses Schild zur UI? Im PlayerGui alles; in der Welt nur Schilder mit Text
-- (Namensschilder, Sprechblasen, Hinweise) – Lichtscheine und Effekte bleiben im Bild.
local function isInterface(gui: LayerCollector): boolean
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui and gui:IsDescendantOf(playerGui) then
		-- die eigenen Ebenen blendet ScaledScreen selbst aus (AppStore.uiHidden)
		return not (gui:IsA("ScreenGui") and string.sub(gui.Name, 1, 3) == "SF_")
	end
	if not gui:IsA("BillboardGui") then
		return false
	end
	local current = gui.Parent
	while current and current ~= workspace do
		if current.Parent == workspace and WORLD_ROOTS[current.Name] then
			return false
		end
		current = current.Parent
	end
	return gui:FindFirstChildWhichIsA("TextLabel", true) ~= nil
end

local function hide(instance: Instance)
	if not active or not instance:IsA("LayerCollector") or hidden[instance] or not isInterface(instance) then
		return
	end
	local entry: Hidden
	entry = {
		wanted = instance.Enabled,
		-- jemand schaltet es währenddessen ein: merken, aber aus lassen
		connection = instance:GetPropertyChangedSignal("Enabled"):Connect(function()
			if active and instance.Enabled then
				entry.wanted = true
				instance.Enabled = false
			end
		end),
	}
	hidden[instance] = entry
	instance.Enabled = false
end

local function hideInterface()
	AppStore:set({ uiHidden = true })
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	for _, root in { playerGui :: Instance?, workspace } do
		if root then
			for _, instance in root:GetDescendants() do
				hide(instance)
			end
			table.insert(
				connections,
				root.DescendantAdded:Connect(function(instance)
					if instance:IsA("LayerCollector") then
						-- erst im nächsten Schritt: dann hängt auch sein Inhalt daran
						task.defer(hide, instance)
					end
				end)
			)
		end
	end
	-- Roblox-Oberfläche: Zustand merken und alles aus
	table.clear(previousCore)
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, kind)
			if ok then
				previousCore[kind] = enabled
			end
		end
	end
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
	pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", false)
end

local function showInterface()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for gui, entry in hidden do
		entry.connection:Disconnect()
		if gui.Parent then
			gui.Enabled = entry.wanted
		end
	end
	table.clear(hidden)
	pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", true)
	for kind, enabled in previousCore do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, enabled)
	end
	AppStore:set({ uiHidden = false })
end

function InterfaceHider.request(owner: string, value: boolean)
	owners[owner] = if value then true else nil
	local wanted = next(owners) ~= nil
	if wanted == active then
		return
	end
	active = wanted
	if wanted then
		hideInterface()
	else
		showInterface()
	end
end

function InterfaceHider.isHidden(): boolean
	return active
end

return InterfaceHider
