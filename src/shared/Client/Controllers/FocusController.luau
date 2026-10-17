--!strict
-- Controller-Fokus: sorgt dafür, dass man mit Gamepad (Konsole) jedes Menü erreicht und
-- trotzdem frei laufen kann.
--   * In Menüs (Titelbild, offenes Menü, Ergebnis) ist immer etwas ausgewählt – auch
--     wenn man den Controller erst jetzt in die Hand nimmt.
--   * Beim Laufen (Sternwarte, Weltkarte, Level) ist nichts ausgewählt: Stick und A
--     gehören der Figur. In Sternwarte und Weltkarte holt die Menü-Taste (View /
--     Touchpad) die Auswahl ins HUD, B gibt sie wieder ab. Karten, die eine Antwort
--     brauchen (Einladung, Bereit-Abfrage), holen sich die Auswahl selbst.
--   * Solange etwas ausgewählt ist, ruhen die Spieleingaben (InputController.block) –
--     sonst liefe die Figur beim Blättern durchs Menü davon.
--   * Cutscenes, Reisen und Abblenden: Auswahl weg (A blättert dort im Dialog).
-- Buttons mit AutoSelect melden sich über offer() an.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local InputController = require(script.Parent.InputController)
local Store = require(Shared.Util.Store)

export type FocusState = {
	focused: boolean, -- beim Laufen: die Auswahl liegt gerade im HUD
	canFocus: boolean, -- die Menü-Taste würde die Auswahl ins HUD holen
}

type Context = "Menu" | "Play" | "None"

local HUD_ACTION = "SF_HudFocus"
local BACK_ACTION = "SF_HudFocusBack"
local CHECK_INTERVAL = 0.2

local FocusController = {}

FocusController.Store = Store.new({ focused = false, canFocus = false } :: FocusState)

local playerGui: PlayerGui? = nil
local offers: { GuiObject } = {} -- Buttons mit AutoSelect, jüngster zuletzt
local lastContext: Context = "None"
local hudBound = false
local backBound = false
local elapsed = 0

local function context(): Context
	local state = AppStore:get()
	if CutsceneStore:get().active ~= nil or state.travel ~= nil or state.fade then
		return "None"
	end
	if state.modal ~= nil or state.phase == "Title" or state.phase == "Results" then
		return "Menu"
	end
	if state.phase == "Lobby" or state.phase == "Map" or state.phase == "Playing" then
		return "Play"
	end
	return "None"
end

-- Ist das Element wirklich zu sehen (alle Eltern sichtbar, ScreenGui an)?
local function usable(object: GuiObject): boolean
	local gui = playerGui
	if not gui or not object:IsDescendantOf(gui) or not object.Selectable then
		return false
	end
	local current: Instance? = object
	while current and current ~= gui do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current:IsA("LayerCollector") and not current.Enabled then
			return false
		end
		current = current.Parent
	end
	return true
end

local function selectIn(root: Instance?): boolean
	if root and root:IsA("LayerCollector") and not root.Enabled then
		return false
	end
	if root then
		GuiService:Select(root)
	end
	return GuiService.SelectedObject ~= nil
end

-- Etwas Sinnvolles auswählen: den jüngsten angemeldeten Button, sonst das erste Menü-Element
local function pickDefault()
	for index = #offers, 1, -1 do
		local candidate = offers[index]
		if candidate.Parent == nil then
			table.remove(offers, index)
		elseif usable(candidate) then
			GuiService.SelectedObject = candidate
			return
		end
	end
	local gui = playerGui
	if gui then
		selectIn(gui:FindFirstChild("SF_Menus"))
	end
end

local function bind(
	name: string,
	wanted: boolean,
	bound: boolean,
	keyCode: Enum.KeyCode,
	handler: () -> ()
): boolean
	if wanted and not bound then
		ContextActionService:BindActionAtPriority(name, function(_, state)
			if state == Enum.UserInputState.Begin then
				handler()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, keyCode)
	elseif not wanted and bound then
		ContextActionService:UnbindAction(name)
	end
	return wanted
end

local function toggleHud()
	if GuiService.SelectedObject then
		GuiService.SelectedObject = nil
		return
	end
	local gui = playerGui
	if gui and not selectIn(gui:FindFirstChild("SF_Hud")) then
		selectIn(gui:FindFirstChild("SF_Menus"))
	end
end

local function refresh()
	local state = AppStore:get()
	local gamepad = state.input == "Gamepad"
	local current = context()

	local selected = GuiService.SelectedObject
	if selected and (not gamepad or current == "None" or not usable(selected)) then
		GuiService.SelectedObject = nil
		selected = nil
	end
	-- Menü geschlossen: zurück zur Figur, nicht ins HUD
	if lastContext == "Menu" and current == "Play" and selected then
		GuiService.SelectedObject = nil
		selected = nil
	end
	lastContext = current

	if gamepad and current == "Menu" and not selected then
		pickDefault()
		selected = GuiService.SelectedObject
	end

	-- solange etwas ausgewählt ist, ruhen die Spieleingaben
	InputController.block("Focus", selected ~= nil)

	local walking = current == "Play" and (state.phase == "Lobby" or state.phase == "Map")
	local focused = current == "Play" and selected ~= nil
	hudBound = bind(HUD_ACTION, gamepad and walking, hudBound, Enum.KeyCode.ButtonSelect, toggleHud)
	backBound = bind(BACK_ACTION, gamepad and focused, backBound, Enum.KeyCode.ButtonB, function()
		GuiService.SelectedObject = nil
	end)

	local store = FocusController.Store:get()
	local canFocus = gamepad and walking
	if store.focused ~= focused or store.canFocus ~= canFocus then
		FocusController.Store:set({ focused = focused, canFocus = canFocus })
	end
end

-- Ein Button mit AutoSelect ist erschienen: merken und – mit Controller – gleich auswählen
function FocusController.offer(object: GuiObject)
	local index = table.find(offers, object)
	if index then
		table.remove(offers, index)
	end
	table.insert(offers, object)
	if AppStore:get().input == "Gamepad" and context() ~= "None" then
		-- in langen Listen (VirtualGrid) taucht die erste Zelle beim Zurückscrollen wieder
		-- auf – sie darf dann nicht die Auswahl aus derselben Liste an sich reißen
		local list = object:FindFirstAncestorWhichIsA("ScrollingFrame")
		local selected = GuiService.SelectedObject
		if list and selected and selected ~= object and selected:IsDescendantOf(list) then
			return
		end
		GuiService.SelectedObject = object
	end
end

function FocusController.withdraw(object: GuiObject)
	local index = table.find(offers, object)
	if index then
		table.remove(offers, index)
	end
end

function FocusController.start()
	playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	-- Roblox würde mit der Menü-Taste selbst irgendein Element auswählen bzw. die Auswahl
	-- aufheben – das kommt unserer Belegung (HUD-Auswahl, Pause im Level) in die Quere
	GuiService.AutoSelectGuiEnabled = false
	AppStore.Changed:Connect(refresh)
	CutsceneStore.Changed:Connect(refresh)
	GuiService:GetPropertyChangedSignal("SelectedObject"):Connect(refresh)
	-- Elemente verschwinden auch ohne Ereignis (Karte fährt aus dem Bild): nachsehen
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= CHECK_INTERVAL then
			elapsed = 0
			refresh()
		end
	end)
	refresh()
end

return FocusController
