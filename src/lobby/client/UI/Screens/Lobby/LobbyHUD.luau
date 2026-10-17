--!strict
-- Lobby-HUD: Sternenstaub + Menü-Buttons oben rechts (frei von Thumbstick
-- und Sprung-Button auf dem Handy), Bereichs-Hinweis unten mittig.
-- Die Menü-Leiste (HudMenuRow) zeigt nur, was der Spieler schon kennt, und passt sich der
-- Breite an: drei bis fünf Knöpfe, der Rest hinter "Mehr". Darüber liegt unten in der Mitte
-- die Karte für den Einstieg (GuideCard: Runde mit Pip, neue Funktionen).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local HudMenus = require(ReplicatedStorage.Shared.Config.HudMenus)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Store = require(ReplicatedStorage.Shared.Util.Store)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local AreaCard = require(script.Parent.AreaCard)
local IslandController = require(script.Parent.Parent.Parent.Parent.Controllers.IslandController)
local CurrencyCounter = require(ReplicatedStorage.Shared.UI.Components.CurrencyCounter)
local EventBanner = require(ReplicatedStorage.Shared.UI.Components.EventBanner)
local GuideCard = require(script.Parent.GuideCard)
local HudMenuRow = require(script.Parent.HudMenuRow)
local OnboardingController = require(script.Parent.Parent.Parent.Parent.Controllers.OnboardingController)
local PadHint = require(ReplicatedStorage.Shared.UI.Components.PadHint)
local StardustCounter = require(ReplicatedStorage.Shared.UI.Components.StardustCounter)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useViewport = require(ReplicatedStorage.Shared.UI.Hooks.useViewport)

local e = React.createElement

local function toggleMenu(id: string)
	-- "Meine Insel" ist kein Menü: hin zur eigenen Himmelsinsel (oder von dort zurück)
	if id == "Island" then
		if IslandController.onOwnIsland() then
			IslandController.leave()
		else
			IslandController.visitOwn()
		end
		return
	end
	local current = AppStore:get().modal
	AppStore:set({ modal = if current == id then Store.None else id })
end

local function LobbyHUD()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	-- Größe der HUD-Fläche in Referenz-Pixeln (ohne Topbar und Safe Area); bis sie gemessen
	-- ist, gilt die ganze Canvas
	local scale = useViewport.useUIScale()
	local canvas = useViewport.useCanvasSize()
	local measured, setMeasured = React.useState(nil :: Vector2?)
	local area = if measured and measured.X > 1 then measured / scale else canvas
	local phase = useApp.useAppState(function(state)
		return state.phase
	end)
	local mounted = useMotion.useMounted()
	local shown =
		useMotion.useAnimatedValue(if mounted and phase == "Lobby" then 1 else 0, Theme.Motion.Slide)

	-- PC-Shortcuts für die Menüs
	React.useEffect(function()
		local connection = UserInputService.InputBegan:Connect(function(inputObject, processed)
			if processed or AppStore:get().phase ~= "Lobby" then
				return
			end
			-- (nur was schon freigeschaltet ist – wie die Knöpfe selbst)
			local onboarding = OnboardingController.Store:get()
			for _, menu in HudMenus do
				if
					menu.KeyCode
					and inputObject.KeyCode == menu.KeyCode
					and OnboardingController.hudOpen(onboarding, menu.Id)
				then
					toggleMenu(menu.Id)
				end
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		[React.Change.AbsoluteSize] = function(frame: Frame)
			setMeasured(frame.AbsoluteSize)
		end,
	}, {
		TopRight = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(900, 290),
			Position = shown:map(function(value: number)
				return UDim2.new(1, -Theme.Spacing.M + (1 - value) * 940, 0, Theme.Spacing.M)
			end),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, Theme.Spacing.M),
			}),
			Stardust = e(StardustCounter, { LayoutOrder = 1 }),
			Menus = e(HudMenuRow, {
				Width = area.X,
				LayoutOrder = 2,
				OnToggle = toggleMenu,
			}),
			-- Controller: welche Taste die Auswahl ins HUD holt
			Pad = input == "Gamepad" and e(PadHint, { LayoutOrder = 3 }),
			-- Live-Events: was gerade läuft oder als Nächstes kommt
			Event = e(EventBanner, { LayoutOrder = 4 }),
			-- Halloween: Kürbislichter (nur solange das Event läuft)
			Lights = e(CurrencyCounter, { Currency = "Pumpkin", Event = "Halloween", LayoutOrder = 5 }),
		}),
		Area = e(AreaCard),
		-- Einstieg: Runde mit Pip und Vorstellung neuer Funktionen
		Guide = e(GuideCard, { Width = area.X, Height = area.Y }),
	})
end

return LobbyHUD
