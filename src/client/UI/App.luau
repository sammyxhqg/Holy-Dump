--!strict
-- UI-Wurzel. Vier ScreenGui-Ebenen:
--   Backdrop (vollflächig)  – Vignette/Sterne hinter dem Title Screen
--   Hud      (CoreUI-Safe)  – Lobby-HUD, weicht der Roblox-Topbar aus
--   Menus    (Device-Safe)  – Title Screen und alle Menüs
--   Overlay  (vollflächig)  – Play-Übergang

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local HudMenus = require(ReplicatedStorage.Shared.Config.HudMenus)
local Store = require(ReplicatedStorage.Shared.Util.Store)

local AppStore = require(script.Parent.Parent.Stores.AppStore)
local CreditsMenu = require(script.Parent.Screens.CreditsMenu)
local LobbyHUD = require(script.Parent.Screens.Lobby.LobbyHUD)
local PlaceholderMenu = require(script.Parent.Screens.PlaceholderMenu)
local ScaledScreen = require(script.Parent.Components.ScaledScreen)
local SettingsMenu = require(script.Parent.Screens.SettingsMenu)
local TitleBackdrop = require(script.Parent.Screens.Title.TitleBackdrop)
local TitleScreen = require(script.Parent.Screens.Title.TitleScreen)
local TransitionOverlay = require(script.Parent.Screens.TransitionOverlay)
local WorldLabels = require(script.Parent.Screens.Lobby.WorldLabels)
local useApp = require(script.Parent.Hooks.useApp)
local useMotion = require(script.Parent.Hooks.useMotion)

local e = React.createElement

local placeholderIds: { [string]: boolean } = {}
for _, menu in HudMenus do
	if menu.Screen == "Placeholder" then
		placeholderIds[menu.Id] = true
	end
end

local function closeModal()
	AppStore:set({ modal = Store.None })
end

local function App()
	local phase = useApp.useAppState(function(state)
		return state.phase
	end)
	local modal = useApp.useAppState(function(state)
		return state.modal
	end)

	local inTitle = phase ~= "Lobby"
	-- Title-Ebenen bleiben während des Übergangs, bis der Bildschirm verdeckt ist
	local renderTitle = useMotion.useDelayedUnmount(inTitle, 0.1)

	return e(React.Fragment, nil, {
		SF_Backdrop = e(ScaledScreen, {
			Name = "SF_Backdrop",
			DisplayOrder = 0,
			Insets = Enum.ScreenInsets.None,
		}, {
			Title = renderTitle and e(TitleBackdrop),
		}),

		SF_Hud = e(ScaledScreen, {
			Name = "SF_Hud",
			DisplayOrder = 1,
			Insets = Enum.ScreenInsets.CoreUISafeInsets,
			Enabled = phase == "Lobby",
		}, {
			Hud = phase == "Lobby" and e(LobbyHUD),
		}),

		SF_Menus = e(ScaledScreen, {
			Name = "SF_Menus",
			DisplayOrder = 5,
			Insets = Enum.ScreenInsets.DeviceSafeInsets,
		}, {
			Title = renderTitle and e(TitleScreen),
			Settings = e(SettingsMenu, {
				Visible = modal == "Settings",
				OnClose = closeModal,
			}),
			Credits = e(CreditsMenu, {
				Visible = modal == "Credits",
				OnClose = closeModal,
			}),
			Placeholder = e(PlaceholderMenu, {
				MenuId = if modal and placeholderIds[modal] then modal else nil,
				Visible = modal ~= nil and placeholderIds[modal] == true,
				OnClose = closeModal,
			}),
		}),

		SF_Overlay = e(ScaledScreen, {
			Name = "SF_Overlay",
			DisplayOrder = 10,
			Insets = Enum.ScreenInsets.None,
		}, {
			Transition = e(TransitionOverlay),
		}),

		WorldLabels = e(WorldLabels),
	})
end

return App
