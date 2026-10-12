--!strict
-- Lobby-HUD: Sternenstaub + Menü-Buttons oben rechts (frei von Thumbstick
-- und Sprung-Button auf dem Handy), Bereichs-Hinweis unten mittig.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local HudMenus = require(ReplicatedStorage.Shared.Config.HudMenus)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Store = require(ReplicatedStorage.Shared.Util.Store)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local AreaCard = require(script.Parent.AreaCard)
local IslandController = require(script.Parent.Parent.Parent.Parent.Controllers.IslandController)
local IconButton = require(ReplicatedStorage.Shared.UI.Components.IconButton)
local PadHint = require(ReplicatedStorage.Shared.UI.Components.PadHint)
local StardustCounter = require(ReplicatedStorage.Shared.UI.Components.StardustCounter)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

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
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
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
			for _, menu in HudMenus do
				if menu.KeyCode and inputObject.KeyCode == menu.KeyCode then
					toggleMenu(menu.Id)
				end
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	local buttons = {}
	for index, menu in HudMenus do
		buttons[menu.Id] = e(IconButton, {
			Icon = menu.Icon,
			Label = t(menu.LabelKey),
			Accent = (Theme.Colors :: any)[menu.Accent],
			KeyHint = if input == "Keyboard" and menu.KeyCode then menu.KeyCode.Name else nil,
			LayoutOrder = index,
			Sound = "Open",
			OnActivated = function()
				toggleMenu(menu.Id)
			end,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		TopRight = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(640, 220),
			Position = shown:map(function(value: number)
				return UDim2.new(1, -Theme.Spacing.M + (1 - value) * 680, 0, Theme.Spacing.M)
			end),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, Theme.Spacing.M),
			}),
			Stardust = e(StardustCounter, { LayoutOrder = 1 }),
			Menus = e("Frame", {
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, Theme.Size.IconButton + 30),
				LayoutOrder = 2,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Right,
					Padding = UDim.new(0, Theme.Spacing.M),
				}),
				Buttons = e(React.Fragment, nil, buttons),
			}),
			-- Controller: welche Taste die Auswahl ins HUD holt
			Pad = input == "Gamepad" and e(PadHint, { LayoutOrder = 3 }),
		}),
		Area = e(AreaCard),
	})
end

return LobbyHUD
