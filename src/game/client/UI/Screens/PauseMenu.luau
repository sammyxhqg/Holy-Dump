--!strict
-- Pause-Menü: Weiter, Neustart, Einstellungen, zurück zur Lobby.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local Button = require(Shared.UI.Components.Button)
local Modal = require(Shared.UI.Components.Modal)
local PartyController = require(Shared.Client.Controllers.PartyController)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)

local e = React.createElement

local BUTTON = UDim2.fromOffset(320, 64)

local function PauseMenu(props: { Visible: boolean })
	local t = useApp.useLocale()
	-- Koop: Neustart und gemeinsame Rückkehr entscheidet der Leiter
	local coop = useStore(LevelController.Store, function(state)
		return state.coop
	end)
	local leading = not coop or PartyController.isLeader()
	-- Arena-Match: kein Neustart, "zur Lobby" heißt das Match verlassen
	local level = workspace:FindFirstChild("Level")
	local arena = level ~= nil and level:GetAttribute("Arena") == true

	return e(Modal, {
		Visible = props.Visible,
		Title = t("pause.title"),
		Width = 460,
		Height = 430,
		OnClose = LevelController.resume,
	}, {
		Continue = e(Button, {
			Text = t("pause.continue"),
			Icon = "Next",
			Variant = "Primary",
			Size = BUTTON,
			LayoutOrder = 1,
			AutoSelect = props.Visible,
			OnActivated = LevelController.resume,
		}),
		Restart = leading and not arena and e(Button, {
			Text = if coop then t("coop.pause.restartAll") else t("pause.restart"),
			Icon = "Restart",
			Variant = "Secondary",
			Size = BUTTON,
			LayoutOrder = 2,
			OnActivated = function()
				LevelController.resume()
				LevelController.restart()
			end,
		}),
		Settings = e(Button, {
			Text = t("pause.settings"),
			Icon = "Gear",
			Variant = "Secondary",
			Size = BUTTON,
			LayoutOrder = 3,
			Sound = "Open",
			OnActivated = function()
				AppStore:set({ modal = "Settings" })
			end,
		}),
		Lobby = e(Button, {
			Text = if arena
				then t("arena.pause.leave")
				elseif not coop then t("pause.lobby")
				elseif leading then t("coop.pause.lobbyAll")
				else t("coop.pause.lobbyAlone"),
			Icon = "Home",
			Variant = "Secondary",
			Size = BUTTON,
			LayoutOrder = 4,
			OnActivated = function()
				-- erst fortsetzen: schlägt die Reise fehl, läuft das Level normal weiter
				LevelController.resume()
				LevelController.toLobby()
			end,
		}),
		Spacer = e(
			"Frame",
			{ BackgroundTransparency = 1, Size = UDim2.fromOffset(1, Theme.Spacing.S), LayoutOrder = 5 }
		),
	})
end

return PauseMenu
