--!strict
-- Gameplay-UI-Wurzel. Ebenen:
--   Controls (vollflächig)  – Touch-Stick und -Buttons (nur bei Touch-Eingabe)
--   Hud      (CoreUI-Safe)  – Zeit, Sternenstaub, Kometenscherben, Pause, Lumis Botschaft
--   Menus    (Device-Safe)  – Pause, Einstellungen, Ergebnis
--   Overlay  (vollflächig)  – Abblenden bei Tod / Respawn
--   Cutscene (vollflächig)  – Balken, Dialog und Abblende einer Cutscene
--   Loading  (vollflächig)  – Ladebildschirm beim Reisen (wird Teleport-GUI)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local CutsceneOverlay = require(Shared.UI.Screens.CutsceneOverlay)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local ScaledScreen = require(Shared.UI.Components.ScaledScreen)
local LoadingLayer = require(Shared.UI.Screens.LoadingLayer)
local SettingsMenu = require(Shared.UI.Screens.SettingsMenu)
local ToastLayer = require(Shared.UI.Screens.ToastLayer)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local LevelController = require(script.Parent.Parent.Controllers.LevelController)
local BossBar = require(script.Parent.Screens.BossBar)
local CoopController = require(script.Parent.Parent.Controllers.CoopController)
local CoopConfig = require(Shared.Config.Coop)
local CoopHUD = require(script.Parent.Screens.CoopHUD)
local DragonCard = require(script.Parent.Screens.DragonCard)
local DragonController = require(script.Parent.Parent.Controllers.DragonController)
local FriendCard = require(script.Parent.Screens.FriendCard)
local LinkButton = require(script.Parent.Screens.LinkButton)
local LevelHUD = require(script.Parent.Screens.LevelHUD)
local MessagePopup = require(script.Parent.Screens.MessagePopup)
local PauseMenu = require(script.Parent.Screens.PauseMenu)
local ResultScreen = require(script.Parent.Screens.ResultScreen)
local TutorialCard = require(script.Parent.Screens.TutorialCard)
local TouchControls = require(Shared.UI.Screens.TouchControls)

local e = React.createElement

-- Einstellungen kommen aus dem Pause-Menü und kehren dorthin zurück
local function closeSettings()
	AppStore:set({ modal = "Pause" })
end

local function Fade()
	local fading = useStore(LevelController.Store, function(state)
		return state.fading
	end)
	local loading = useApp.useAppState(function(state)
		return state.phase == "Loading"
	end)
	local progress = useMotion.useAnimatedValue(if fading or loading then 1 else 0, Theme.Motion.Smooth)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = progress:map(function(value: number)
			return 1 - value
		end),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = progress:map(function(value: number)
			return value > 0.001
		end),
	})
end

local function App()
	local phase = useApp.useAppState(function(state)
		return state.phase
	end)
	local modal = useApp.useAppState(function(state)
		return state.modal
	end)
	local touch = useApp.useAppState(function(state)
		return state.input == "Touch"
	end)

	-- Während einer Cutscene verschwinden HUD und Touch-Steuerung
	local cutscene = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.active ~= nil
	end)

	local playing = phase == "Playing" and not cutscene
	-- gemeinsam unterwegs: Verbinden-Knopf und Freunde-Hinweise
	local coop = useStore(CoopController.Store, function(state: CoopController.CoopState)
		return #state.mates >= 2
	end)
	-- Sternbilder mit Freunden lassen sich in Config.Coop ganz abschalten
	local linking = coop and CoopConfig.Link.Enabled
	-- Flug als Sternbild-Drache (Speziallevel)
	local dragon = useStore(DragonController.Store, function(state: DragonController.DragonState)
		return state.flying
	end)

	return e(React.Fragment, nil, {
		SF_Controls = e(ScaledScreen, {
			Name = "SF_Controls",
			DisplayOrder = 0,
			Insets = Enum.ScreenInsets.None,
			Enabled = playing and touch and modal == nil,
		}, {
			Touch = playing and touch and e(TouchControls, { Link = linking, Dragon = dragon }),
		}),

		SF_Hud = e(ScaledScreen, {
			Name = "SF_Hud",
			DisplayOrder = 1,
			Insets = Enum.ScreenInsets.CoreUISafeInsets,
			Enabled = playing,
		}, {
			Hud = playing and e(LevelHUD),
			Boss = playing and e(BossBar),
			Tutorial = playing and e(TutorialCard),
			Coop = playing and e(CoopHUD),
			Friends = playing and linking and e(FriendCard),
			Dragon = playing and e(DragonCard),
			-- Tastatur/Controller: sichtbarer Verbinden-Knopf (Touch hat ihn bei den Knöpfen)
			Link = playing and linking and not touch and e(LinkButton),
			Message = e(MessagePopup),
		}),

		SF_Menus = e(ScaledScreen, {
			Name = "SF_Menus",
			DisplayOrder = 5,
			Insets = Enum.ScreenInsets.DeviceSafeInsets,
		}, {
			Pause = e(PauseMenu, { Visible = modal == "Pause" }),
			Settings = e(SettingsMenu, {
				Visible = modal == "Settings",
				OnClose = closeSettings,
			}),
			Result = phase == "Results" and e(ResultScreen),
			Toast = e(ToastLayer),
		}),

		SF_Overlay = e(ScaledScreen, {
			Name = "SF_Overlay",
			DisplayOrder = 10,
			Insets = Enum.ScreenInsets.None,
		}, {
			Fade = e(Fade),
		}),

		SF_Cutscene = e(ScaledScreen, {
			Name = "SF_Cutscene",
			DisplayOrder = 50,
			Insets = Enum.ScreenInsets.None,
		}, {
			Overlay = e(CutsceneOverlay),
		}),

		SF_Loading = e(LoadingLayer),
	})
end

return App
