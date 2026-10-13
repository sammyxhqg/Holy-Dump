--!strict
-- UI-Wurzel. Vier ScreenGui-Ebenen:
--   Backdrop (vollflächig)  – Vignette/Sterne hinter dem Title Screen
--   Hud      (CoreUI-Safe)  – Lobby-HUD, weicht der Roblox-Topbar aus
--   Menus    (Device-Safe)  – Title Screen und alle Menüs
--   Overlay  (vollflächig)  – Play-Übergang
--   Cutscene (vollflächig)  – Balken, Dialog und Abblende einer Cutscene
--   Loading  (vollflächig)  – Ladebildschirm beim Reisen (wird Teleport-GUI)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local HudMenus = require(ReplicatedStorage.Shared.Config.HudMenus)
local Store = require(ReplicatedStorage.Shared.Util.Store)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local CapsuleMenu = require(ReplicatedStorage.Shared.UI.Screens.Collection.CapsuleMenu)
local CapsuleOpening = require(ReplicatedStorage.Shared.UI.Screens.Collection.CapsuleOpening)
local CatalogMenu = require(ReplicatedStorage.Shared.UI.Screens.Collection.CatalogMenu)
local CollectionBanners = require(ReplicatedStorage.Shared.UI.Screens.Collection.CollectionBanners)
local CreditsMenu = require(script.Parent.Screens.CreditsMenu)
local CutsceneOverlay = require(ReplicatedStorage.Shared.UI.Screens.CutsceneOverlay)
local CutsceneStore = require(ReplicatedStorage.Shared.Client.Stores.CutsceneStore)
local FadeOverlay = require(ReplicatedStorage.Shared.UI.Screens.FadeOverlay)
local ForgeMenu = require(ReplicatedStorage.Shared.UI.Screens.Collection.ForgeMenu)
local InventoryMenu = require(ReplicatedStorage.Shared.UI.Screens.Collection.InventoryMenu)
local LoadingLayer = require(ReplicatedStorage.Shared.UI.Screens.LoadingLayer)
local LobbyHUD = require(script.Parent.Screens.Lobby.LobbyHUD)
local MapHUD = require(script.Parent.Screens.Map.MapHUD)
local MapLabels = require(script.Parent.Screens.Map.MapLabels)
local InviteMenu = require(script.Parent.Screens.Party.InviteMenu)
local MemoriesMenu = require(ReplicatedStorage.Shared.UI.Screens.MemoriesMenu)
local PartyCards = require(script.Parent.Screens.Party.PartyCards)
local PartyPanel = require(script.Parent.Screens.Party.PartyPanel)
local Theme = require(ReplicatedStorage.Shared.Theme)
local PlaceholderMenu = require(script.Parent.Screens.PlaceholderMenu)
local RiftMenu = require(script.Parent.Screens.Rift.RiftMenu)
local IslandHUD = require(script.Parent.Screens.Island.IslandHUD)
local PedestalMenu = require(script.Parent.Screens.Island.PedestalMenu)
local VisitMenu = require(script.Parent.Screens.Island.VisitMenu)
local ArenaMenu = require(script.Parent.Screens.Arena.ArenaMenu)
local QueueBanner = require(script.Parent.Screens.Arena.QueueBanner)
local ScaledScreen = require(ReplicatedStorage.Shared.UI.Components.ScaledScreen)
local DevMessageBanner = require(ReplicatedStorage.Shared.UI.Screens.DevMessageBanner)
local SettingsMenu = require(ReplicatedStorage.Shared.UI.Screens.SettingsMenu)
local TitleBackdrop = require(script.Parent.Screens.Title.TitleBackdrop)
local TitleScreen = require(script.Parent.Screens.Title.TitleScreen)
local ToastLayer = require(ReplicatedStorage.Shared.UI.Screens.ToastLayer)
local TouchControls = require(ReplicatedStorage.Shared.UI.Screens.TouchControls)
local TradeMenu = require(script.Parent.Screens.Trade.TradeMenu)
local TradeRequestCard = require(script.Parent.Screens.Trade.TradeRequestCard)
local TransitionOverlay = require(script.Parent.Screens.TransitionOverlay)
local UpdateScreen = require(script.Parent.Screens.UpdateScreen)
local WorldLabels = require(script.Parent.Screens.Lobby.WorldLabels)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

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
	local touch = useApp.useAppState(function(state)
		return state.input == "Touch"
	end)

	-- Während einer Cutscene verschwinden HUD und Welt-Beschriftungen
	local cutscene = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.active ~= nil
	end)

	local inTitle = phase == "Title" or phase == "Transition"
	local walking = (phase == "Lobby" or phase == "Map") and not cutscene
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

		-- Touch: Stick, Springen und Sprinten (wie im Level, ohne Aktions-Knopf)
		SF_Controls = e(ScaledScreen, {
			Name = "SF_Controls",
			DisplayOrder = 0,
			Insets = Enum.ScreenInsets.None,
			Enabled = walking and touch and modal == nil,
		}, {
			Touch = walking and touch and e(TouchControls, { Action = false }),
		}),

		SF_Hud = e(ScaledScreen, {
			Name = "SF_Hud",
			DisplayOrder = 1,
			Insets = Enum.ScreenInsets.CoreUISafeInsets,
			Enabled = (phase == "Lobby" or phase == "Map") and not cutscene,
		}, {
			Hud = phase == "Lobby" and e(LobbyHUD),
			-- Himmelsinsel: eigene Leiste, solange man auf einer Insel steht
			Island = phase == "Lobby" and e(IslandHUD),
			Map = phase == "Map" and e(MapHUD),
			-- Party-Leiste links (auf der Karte unter dem Weltnamen)
			Party = walking and e(PartyPanel, {
				Top = if phase == "Map" then Theme.Spacing.M + 70 else Theme.Spacing.M,
			}),
			-- Tauschanfrage (im Trading-Menü steht sie in der Liste)
			TradeRequest = walking and modal == nil and e(TradeRequestCard),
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
				OnDismiss = closeModal,
			}),
			Credits = e(CreditsMenu, {
				Visible = modal == "Credits",
				OnClose = closeModal,
			}),
			Memories = e(MemoriesMenu, {
				Visible = modal == "Memories",
				OnClose = closeModal,
			}),
			Party = e(InviteMenu, {
				Visible = modal == "Party",
				OnClose = closeModal,
			}),
			PartyCards = walking and e(PartyCards),
			-- Sammlung (Phase 5): Inventar, Katalog, Kapsel-Maschine, Sternschmiede, Trading-Platz
			Inventory = e(InventoryMenu, { Visible = modal == "Creatures", OnClose = closeModal }),
			Catalog = e(CatalogMenu, { Visible = modal == "Catalog", OnClose = closeModal }),
			Capsules = e(CapsuleMenu.Menu, { Visible = modal == "Capsules", OnClose = closeModal }),
			Forge = e(ForgeMenu, { Visible = modal == "Forge", OnClose = closeModal }),
			Trade = e(TradeMenu, { Visible = modal == "Trade", OnClose = closeModal }),
			-- Himmelsrisse (Phase 6): Stufenwahl, Tages-Riss, Bestenliste
			Rift = e(RiftMenu, { Visible = modal == "Rift", OnClose = closeModal }),
			IslePedestal = e(PedestalMenu, { Visible = modal == "IslePedestal", OnClose = closeModal }),
			IsleVisit = e(VisitMenu, { Visible = modal == "IsleVisit", OnClose = closeModal }),
			-- Arena (Phase 7): Modi, Rang und Saison, Ranglisten, Zeitjagd, private Runden
			Arena = e(ArenaMenu, { Visible = modal == "Arena", OnClose = closeModal }),
			ArenaQueue = walking and e(QueueBanner),
			Opening = e(CapsuleOpening),
			Gained = e(CollectionBanners.GainedCard),
			Announce = e(CollectionBanners.AnnounceBanner),
			Toast = e(ToastLayer),
			DevMessage = e(DevMessageBanner.Banner),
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
			Fade = e(FadeOverlay),
		}),

		-- Hinweis "Update – die Server starten neu" (über allem außer dem Ladebildschirm)
		SF_Update = e(ScaledScreen, {
			Name = "SF_Update",
			DisplayOrder = 90,
			Insets = Enum.ScreenInsets.None,
		}, {
			Screen = e(UpdateScreen),
		}),

		SF_Loading = e(LoadingLayer),

		SF_Cutscene = e(ScaledScreen, {
			Name = "SF_Cutscene",
			DisplayOrder = 50,
			Insets = Enum.ScreenInsets.None,
		}, {
			Overlay = e(CutsceneOverlay),
		}),

		WorldLabels = not cutscene and e(WorldLabels),
		MapLabels = not cutscene and e(MapLabels),
	})
end

return App
