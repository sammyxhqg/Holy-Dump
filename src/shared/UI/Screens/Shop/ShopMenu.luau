--!strict
-- Shop: ein Schaufenster in Emaille und Messing mit vier Reitern.
--   Angebote    wechselnde Kosmetik für Sternenstaub (täglich / wöchentlich, echte Restzeit)
--   Sternenpass großes Banner mit dem Stand der Saison und dem Weg zum Pass-Menü
--   Pässe       Game Passes mit klarem Nutzen (der erste als Banner)
--   Pakete      Developer Products (Sternenstaub, Kapseln, Pass-Stufen)
-- Während der Kürbisnacht (Halloween) kommt der Reiter "Kürbisnacht" dazu: der Event-Shop für
-- Kürbislichter (HalloweenTab) – außerhalb des Events gibt es ihn nicht.
-- Überall dasselbe Muster: links wählen (Karten mit Tiefe), rechts groß ansehen (3D-Vorschau,
-- wo es ein Modell gibt) – und erst dort steht der Kauf-Knopf. Bei Kapsel-Paketen stehen direkt
-- über dem Knopf alle Chancen (Pflicht bei bezahltem Zufall). Kein Countdown außer der echten
-- Restzeit der Angebote, keine Hinweise, die drängen. Was der Besitzer noch nicht im Creator
-- Dashboard angelegt hat (Id = 0) oder was Roblox diesem Spieler nicht anbieten lässt, fehlt.
-- Oben die Reiter als Messing-Schiene mit gleitender Gold-Marke (Controller: LB/RB wechseln),
-- der Inhalt gleitet beim Wechsel aus der passenden Richtung herein. Nach einem Kauf zeigt der
-- Shop eine kleine Feier (ShopCelebration). "Bewegung reduzieren": nichts gleitet, nichts dreht.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local AudioController = require(Shared.Client.Controllers.AudioController)
local Gamepad = require(Shared.Client.Gamepad)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local Pressable = require(Shared.UI.Components.Pressable)
local StardustCounter = require(Shared.UI.Components.StardustCounter)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local EventController = require(Shared.Client.Controllers.EventController)
local HalloweenController = require(Shared.Client.Controllers.HalloweenController)
local PassController = require(Shared.Client.Controllers.PassController)
local ShopController = require(Shared.Client.Controllers.ShopController)

local HalloweenTab = require(script.Parent.HalloweenTab)
local OffersTab = require(script.Parent.OffersTab)
local PacksTab = require(script.Parent.PacksTab)
local PassesTab = require(script.Parent.PassesTab)
local PassTab = require(script.Parent.PassTab)
local Parts = require(script.Parent.ShopParts)
local ShopCelebration = require(script.Parent.ShopCelebration)

local e = React.createElement

local WIDTH = 1120
local HEIGHT = 640
local TABS = { "Offers", "Pass", "Passes", "Packs" }
-- ... und während der Kürbisnacht (Halloween) dazu der Event-Shop für Kürbislichter
local TABS_HALLOWEEN = { "Offers", "Halloween", "Pass", "Passes", "Packs" }
local TAB_ICONS: { [string]: string } = {
	Offers = "Gift",
	Halloween = "Pumpkin",
	Pass = "Pass",
	Passes = "Crown",
	Packs = "DustM",
}
local RAIL = 50 -- Höhe der Reiter-Schiene
local TAB_ROW = RAIL + 10
local WALLET = 200 -- Platz rechts für den Sternenstaub
-- (eine Feier, die erst nach so vielen Sekunden ankommt, ist von einem früheren Kauf)
local CELEBRATE_WITHIN = 2

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

---------------------------------------------------------------------------
-- Reiter
---------------------------------------------------------------------------

local function TabButton(props: {
	Id: string,
	Active: boolean,
	Width: number,
	Narrow: boolean,
	LayoutOrder: number,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local press = Pressable.usePressable({ OnActivated = props.OnActivated })
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, props.Width, 1, 0),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ZIndex = 3,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	local iconSize = if props.Narrow then 24 else 30
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Ring = press.selected and e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.Colors.Cream,
			Thickness = 3,
		}),
		Scale = e("UIScale", { Scale = press.scale }),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Icon = e(Icon, {
			Name = TAB_ICONS[props.Id] or "Shop",
			Size = UDim2.fromOffset(iconSize, iconSize),
			LayoutOrder = 1,
			ZIndex = 3,
		}),
		Text = e(Label, {
			Text = t("shop.tab." .. props.Id),
			Font = if props.Active then Theme.Fonts.Display else Theme.Fonts.BodyBold,
			TextSize = if props.Narrow then Theme.TextSize.Tiny + 1 else Theme.TextSize.Small,
			TextColor3 = if props.Active
				then Theme.Colors.TextDark
				elseif press.hovered then Theme.Colors.StarPale
				else Theme.Colors.Cream,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			ZIndex = 3,
		}),
	})
end

-- Messing-Schiene mit den Reitern; die Gold-Marke gleitet zum gewählten
local function TabRail(props: {
	Tabs: { string },
	Current: string,
	Width: number,
	Calm: boolean,
	Pad: boolean,
	OnSelect: (id: string) -> (),
})
	local index = table.find(props.Tabs, props.Current) or 1
	local hint = if props.Pad then 34 else 0
	local inner = props.Width - 8 - hint * 2
	local tabWidth = math.floor(inner / #props.Tabs)
	local slide = useMotion.useAnimatedValue(index, Theme.Motion.Slide)
	local accent = if props.Current == "Halloween" then Theme.Colors.Coral else Theme.Colors.Star

	local tabs: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for order, id in props.Tabs do
		tabs[id] = e(TabButton, {
			Id = id,
			Active = id == props.Current,
			Width = tabWidth,
			Narrow = tabWidth < 150,
			LayoutOrder = order,
			OnActivated = function()
				props.OnSelect(id)
			end,
		})
	end

	local function padHint(keyCode: Enum.KeyCode, side: number): any
		local image = Gamepad.image(keyCode)
		if not props.Pad or image == "" then
			return nil
		end
		return e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.new(if side < 0 then 0 else 1, side * -6, 0.5, 0),
			AnchorPoint = Vector2.new(if side < 0 then 0 else 1, 0.5),
			ZIndex = 3,
		})
	end

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(props.Width, RAIL),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.Colors.Brass,
			Thickness = 2,
			Transparency = 0.45,
		}),
		Previous = padHint(Enum.KeyCode.ButtonL1, -1),
		Next = padHint(Enum.KeyCode.ButtonR1, 1),
		-- Gold-Marke unter dem gewählten Reiter
		Marker = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.new(0, tabWidth, 1, -8),
			Position = if props.Calm
				then UDim2.new(0, 4 + hint + (index - 1) * tabWidth, 0.5, 0)
				else slide:map(function(value: number)
					return UDim2.new(0, 4 + hint + (value - 1) * tabWidth, 0.5, 0)
				end),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gold = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, accent:Lerp(Color3.new(1, 1, 1), 0.55)),
					ColorSequenceKeypoint.new(0.5, accent),
					ColorSequenceKeypoint.new(1, Theme.shadowOf(accent)),
				}),
			}),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = Theme.Colors.BrassLight,
				Thickness = 1.5,
				Transparency = 0.2,
			}),
			Glow = Parts.Glow({
				Color = accent,
				Size = UDim2.new(1, 40, 1, 40),
				Transparency = 0.6,
				ZIndex = 1,
			}),
		}),
		Tabs = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0, tabWidth * #props.Tabs, 1, -8),
			Position = UDim2.new(0, 4 + hint, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 3,
		}, tabs),
	})
end

-- Inhalt eines Reiters: gleitet beim Wechsel aus der Richtung des neuen Reiters herein
-- (Calm: steht sofort). Bewusst ohne eigene CanvasGroup – das Panel ist schon eine, eine
-- zweite würde mit jeder drehenden Vorschau jedes Bild noch einmal gezeichnet.
local function TabBody(props: { Direction: number, Calm: boolean, children: any? })
	local enter = Parts.useEntrance(props.Calm, Theme.Motion.Smooth)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = enter:map(function(value: number)
			return UDim2.fromOffset((1 - value) * 48 * props.Direction, 0)
		end),
	}, props.children)
end

---------------------------------------------------------------------------

local function ShopMenu(props: Props)
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	local calm = Parts.useCalm()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local state: ShopController.State = useStore(ShopController.Store, function(value: ShopController.State)
		return value
	end)
	local chosenTab, setTab = React.useState("Offers")
	local direction, setDirection = React.useState(1)
	local party, setParty = React.useState(nil :: ShopController.Celebration?)
	-- Reiter "Kürbisnacht": nur solange das Event läuft (endet es bei offenem Shop, geht es
	-- zurück zu den Angeboten)
	local halloween = useStore(EventController.Store, HalloweenController.activeIn)
	local tabs = if halloween then TABS_HALLOWEEN else TABS
	local tab = if chosenTab == "Halloween" and not halloween then "Offers" else chosenTab

	-- (für die Controller-Tasten: immer der neueste Stand, ohne neu zu binden)
	local latest = React.useRef({ tabs = tabs, tab = tab })
	latest.current = { tabs = tabs, tab = tab }

	local function selectTab(id: string)
		local list = latest.current.tabs
		local from = table.find(list, latest.current.tab) or 1
		local to = table.find(list, id) or 1
		if to ~= from then
			setDirection(if to > from then 1 else -1)
			setTab(id)
		end
	end

	React.useEffect(function()
		if props.Visible then
			ShopController.open(true)
			PassController.sync()
		else
			setParty(nil)
		end
	end, { props.Visible })

	-- Controller: LB / RB wechseln den Reiter
	React.useEffect(function()
		if not props.Visible then
			return
		end
		ContextActionService:BindActionAtPriority("SF_ShopTabs", function(_, inputState, object)
			if inputState ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Sink
			end
			local list = latest.current.tabs
			local index = table.find(list, latest.current.tab) or 1
			local step = if object.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1
			local nextIndex = math.clamp(index + step, 1, #list)
			if nextIndex ~= index then
				AudioController.play("Click")
				selectTab(list[nextIndex])
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
		return function()
			ContextActionService:UnbindAction("SF_ShopTabs")
		end
	end, { props.Visible })

	-- Feier nach einem Kauf (nur, was gerade eben angekommen ist)
	local celebration = state.celebration
	React.useEffect(function()
		if celebration and props.Visible and os.clock() - celebration.At < CELEBRATE_WITHIN then
			setParty(celebration)
		end
	end, { celebration and celebration.Serial or 0 })

	-- Größe des Inhalts unter den Reitern (auf flachen Bildschirmen wird das Panel niedriger)
	local inner = math.min(HEIGHT, canvas.Y - Theme.Spacing.L * 2) - 126
	local contentHeight = inner - TAB_ROW
	local innerWidth = math.min(WIDTH, canvas.X - Theme.Spacing.L * 2) - Theme.Spacing.L * 2
	local railWidth = math.min(innerWidth - WALLET - Theme.Spacing.M, 150 * #tabs + 8)

	local content: any
	if not state.loaded then
		content = e(Parts.Empty, { Text = t("shop.loading") })
	elseif tab == "Offers" then
		content = e(OffersTab, { State = state, Width = innerWidth, Height = contentHeight })
	elseif tab == "Halloween" then
		content = e(HalloweenTab, { State = state, Width = innerWidth, Height = contentHeight })
	elseif tab == "Pass" then
		content = e(PassTab, { Width = innerWidth, Height = contentHeight })
	elseif tab == "Passes" then
		content = e(PassesTab, { State = state, Width = innerWidth, Height = contentHeight })
	else
		content = e(PacksTab, { State = state, Width = innerWidth, Height = contentHeight })
	end

	-- eigener Schlüssel je Reiter (und je Feier): beim Wechsel baut React den Inhalt frisch auf
	local body: { [string]: any } = {
		[tab] = e(TabBody, { Direction = direction, Calm = calm }, { Content = content }),
	}
	if party then
		body["Party" .. party.Serial] = e(ShopCelebration, {
			Celebration = party,
			Height = contentHeight,
			OnDone = function()
				setParty(nil)
			end,
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("shop.title"),
		Accent = if tab == "Halloween" then Theme.Colors.Coral else Theme.Colors.Star,
		Width = WIDTH,
		Height = HEIGHT,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Tabs = e(TabRail, {
			Tabs = tabs,
			Current = tab,
			Width = railWidth,
			Calm = calm,
			Pad = input == "Gamepad",
			OnSelect = selectTab,
		}),
		Wallet = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WALLET, RAIL),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
			}),
			Counter = e(StardustCounter, {}),
		}),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -TAB_ROW),
			Position = UDim2.fromOffset(0, TAB_ROW),
		}, body),
	})
end

return ShopMenu
