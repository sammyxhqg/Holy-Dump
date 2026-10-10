--!strict
-- Bewegung in der Lobby (Sternwarte und Weltkarte): dieselbe Steuerung und
-- dieselben Animationen wie im Level, aber nur Gehen, Sprinten und Springen –
-- kein Doppelsprung, kein Weitsprung, kein Stampfen.
-- Gesperrt ist die Figur im Titelbild, während Abblenden und Reisen und
-- solange eine Cutscene läuft.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local InputController = require(Shared.Client.Controllers.InputController)
local MovementController = require(Shared.Client.Controllers.MovementController)

local LobbyMovementController = {}

local function refresh()
	local state = AppStore:get()
	local enabled = (state.phase == "Lobby" or state.phase == "Map")
		and not state.fade
		and state.travel == nil
		and CutsceneStore:get().active == nil
	InputController.setEnabled(enabled)
	MovementController.setEnabled(enabled)
end

function LobbyMovementController.start()
	-- Die Roblox-Standardsteuerung (auch Touch-Stick und Sprungknopf) ist im
	-- Place abgeschaltet (StarterPlayer.Dev...MovementMode = Scriptable, siehe
	-- lobby.project.json); gesteuert wird über Input-/MovementController und
	-- die eigenen Touch-Knöpfe.
	MovementController.setAbilities({ DoubleJump = false, LongJump = false, GroundPound = false })
	-- Stampfen gibt es hier nicht: seine Tasten bleiben frei (X = "Betreten"
	-- bzw. "Start" auf dem Controller – sonst schluckte die Aktions-Taste den Druck)
	InputController.setPassthrough("Action", true)

	AppStore.Changed:Connect(refresh)
	CutsceneStore.Changed:Connect(function(state, previous)
		if state.active ~= previous.active then
			refresh()
		end
	end)
	refresh()
end

return LobbyMovementController
