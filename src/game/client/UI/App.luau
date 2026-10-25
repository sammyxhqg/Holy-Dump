--!strict
-- Gameplay-UI-Wurzel. Ebenen:
--   Controls (vollflächig)  – Touch-Stick und -Buttons (nur bei Touch-Eingabe)
--   Hud      (CoreUI-Safe)  – Zeit, Sternenstaub, Kometenscherben, Pause, Lumis Botschaft
--   Menus    (Device-Safe)  – Pause, Einstellungen, Ergebnis
--   BadgeUnlock (CoreUI-Safe) – neues Abzeichen, kleine Karte oben rechts (alle Places)
--   Overlay  (vollflächig)  – Abblenden bei Tod / Respawn
--   Cutscene (vollflächig)  – Balken, Dialog und Abblende einer Cutscene
--   Loading  (vollflächig)  – Ladebildschirm beim Reisen (wird Teleport-GUI)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local ArenaPlace = require(Shared.Util.ArenaPlace)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local BadgeUnlock = require(Shared.UI.Screens.BadgeUnlock)
local CollectionBanners = require(ReplicatedStorage.Shared.UI.Screens.Collection.CollectionBanners)
local CutsceneOverlay = require(Shared.UI.Screens.CutsceneOverlay)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local ScaledScreen = require(Shared.UI.Components.ScaledScreen)
local LoadingLayer = require(Shared.UI.Screens.LoadingLayer)
local AdminPanel = require(Shared.UI.Screens.AdminPanel)
local DevMessageBanner = require(Shared.UI.Screens.DevMessageBanner)
local EventBanner = require(Shared.UI.Components.EventBanner)
local SettingsMenu = require(Shared.UI.Screens.SettingsMenu)
local GuardianBar = require(script.Parent.Screens.GuardianBar)
local ToastLayer = require(Shared.UI.Screens.ToastLayer)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local LevelController = require(script.Parent.Parent.Controllers.LevelController)
local BossBar = require(script.Parent.Screens.BossBar)
local CoopHUD = require(script.Parent.Screens.CoopHUD)
local DragonCard = require(script.Parent.Screens.DragonCard)
local DragonController = require(script.Parent.Parent.Controllers.DragonController)
local LanternRing = require(script.Parent.Screens.LanternRing)
local LevelHUD = require(script.Parent.Screens.LevelHUD)
local MessagePopup = require(script.Parent.Screens.MessagePopup)
local PauseMenu = require(script.Parent.Screens.PauseMenu)
local ResultScreen = require(script.Parent.Screens.ResultScreen)
local TutorialCard = require(script.Parent.Screens.TutorialCard)
local TouchControls = require(Shared.UI.Screens.TouchControls)

local e = React.createElement

-- Arena-Place: eigene Oberfläche über der Level-Oberfläche (src/arena/client/UI/ArenaApp)
local arenaFolder = if ArenaPlace.active() then script.Parent.Parent.Parent:FindFirstChild("Arena") else nil
local ArenaApp: any = if arenaFolder
	then (require :: any)(arenaFolder:WaitForChild("UI"):WaitForChild("ArenaApp"))
	else nil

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
			Touch = playing and touch and e(TouchControls, { Dragon = dragon }),
		}),

		SF_Hud = e(ScaledScreen, {
			Name = "SF_Hud",
			DisplayOrder = 1,
			Insets = Enum.ScreenInsets.CoreUISafeInsets,
			Enabled = playing,
		}, {
			Hud = playing and e(LevelHUD, { Bare = ArenaApp ~= nil }),
			Boss = playing and e(BossBar),
			Guardian = playing and e(GuardianBar),
			Tutorial = playing and e(TutorialCard),
			Coop = playing and e(CoopHUD),
			Dragon = playing and e(DragonCard),
			-- Laternental: wie lange die eigene Laterne noch leuchtet
			Lantern = playing and e(LanternRing),
			Message = e(MessagePopup),
			Arena = ArenaApp and e(ArenaApp.Hud),
			-- Live-Events: schmale Anzeige unter der Zeit (im Arena-Match nicht)
			Event = playing and not ArenaApp and e(EventBanner, {
				Slim = true,
				Position = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M + 64),
			}),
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
				-- (die Einstellungen liegen hier über der Pause: weiterspielen schließt beides)
				OnDismiss = LevelController.resume,
			}),
			Result = phase == "Results" and not ArenaApp and e(ResultScreen),
			Arena = ArenaApp and e(ArenaApp.Menus),
			-- Admin-Werkzeug (aus den Einstellungen): schließen führt zurück in die Pause
			Admin = e(AdminPanel, { Visible = modal == "Admin", OnClose = closeSettings }),
			Toast = e(ToastLayer),
			DevMessage = e(DevMessageBanner.Banner),
			-- Sammlung: befreites Sternwesen, Ansagen für alle
			Gained = e(CollectionBanners.GainedCard),
			Announce = e(CollectionBanners.AnnounceBanner),
		}),

		-- neues Abzeichen: kleine Karte oben rechts (eigene Ebene über den Menüs)
		SF_BadgeUnlock = e(BadgeUnlock),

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
