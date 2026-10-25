--!strict
-- Menü-Leiste oben rechts im Lobby-HUD. Statt aller Knöpfe nebeneinander:
--   * nur was der Spieler schon kennt (OnboardingController, Config.Unlocks)
--   * die wichtigsten als Hauptreihe (so viele, wie die Breite hergibt – HudLayout), der
--     Rest hinter "Mehr" in einer zweiten, kleineren Reihe, die darunter aufklappt
--   * ein roter Punkt mit Anzahl, wo etwas abzuholen ist (Logbuch, Sternenpass) – steckt
--     der Knopf hinter "Mehr", trägt "Mehr" den Punkt
--   * der Knopf, auf den Pip in der Runde gerade zeigt, pulsiert und bleibt in der Hauptreihe
-- Die Reihenfolge kommt aus Config.HudMenus (vorn = am häufigsten gebraucht).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local HudMenus = require(Shared.Config.HudMenus)
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local HudLayout = require(script.Parent.HudLayout)
local Icon = require(Shared.UI.Components.Icon)
local IconButton = require(Shared.UI.Components.IconButton)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local OnboardingController = require(script.Parent.Parent.Parent.Parent.Controllers.OnboardingController)
local PassController = require(Shared.Client.Controllers.PassController)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useHudSpace = require(Shared.UI.Hooks.useHudSpace)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

local BUTTON = HudLayout.Button
local ROW_HEIGHT = BUTTON + 30
local MORE_HEIGHT = HudLayout.MoreButton + 28 + HudLayout.MorePadding * 2
-- "Mehr" klappt von selbst wieder zu, wenn nichts gewählt wird
local MORE_TIMEOUT = 12
-- eigenes Symbol für "Mehr", falls es eins gibt; sonst der Pfeil nach unten
local MORE_ICON = if (Icons :: any).More then "More" else "Down"

export type Props = {
	Width: number, -- Breite der HUD-Canvas in Referenz-Pixeln
	LayoutOrder: number?,
	OnToggle: (id: string) -> (),
}

-- Roter Punkt mit Anzahl: hier wartet etwas aufs Abholen
local function Dot(props: { Count: number, Left: boolean })
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Danger,
		Size = UDim2.fromOffset(24, 24),
		-- mit Tastatur sitzt rechts oben schon der Tasten-Hinweis
		Position = if props.Left then UDim2.fromOffset(-4, -4) else UDim2.new(1, 4, 0, -4),
		AnchorPoint = Vector2.new(if props.Left then 0 else 1, 0),
		ZIndex = 5,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.NightDeep, Thickness = 2 }),
		Text = e(Label, {
			Text = if props.Count > 9 then "9+" else tostring(props.Count),
			Font = Theme.Fonts.Heavy,
			TextSize = 14,
			TextColor3 = Theme.Colors.StarWhite,
			ZIndex = 5,
		}),
	})
end

-- "Hier!": pulsierender Ring um den Knopf und ein hüpfender Pfeil darunter
local function Pulse(props: { Size: number })
	local clock = useMotion.useClock()
	return e(React.Fragment, nil, {
		Ring = e("Frame", {
			BackgroundTransparency = 1,
			Size = clock:map(function(time: number)
				local grow = 8 + (math.sin(time * 5) * 0.5 + 0.5) * 12
				return UDim2.fromOffset(props.Size + grow, props.Size + grow)
			end),
			Position = UDim2.fromOffset(props.Size / 2, props.Size / 2),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 4,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Stroke = e("UIStroke", {
				Color = Theme.Colors.StarPale,
				Thickness = 4,
				Transparency = clock:map(function(time: number)
					return 0.15 + (math.sin(time * 5) * 0.5 + 0.5) * 0.55
				end),
			}),
		}),
		Arrow = e(Icon, {
			Name = "Up",
			Color = Theme.Colors.Star,
			Size = UDim2.fromOffset(34, 34),
			Position = clock:map(function(time: number)
				return UDim2.new(0.5, 0, 0, props.Size + 34 + math.abs(math.sin(time * 4)) * 10)
			end),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 4,
		}),
	})
end

-- Ein Knopf der Hauptreihe
local function Cell(props: {
	Icon: string,
	Label: string,
	Accent: Color3?,
	KeyHint: string?,
	Order: number,
	Count: number,
	Highlight: boolean,
	OnActivated: () -> (),
})
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(BUTTON, ROW_HEIGHT),
		LayoutOrder = props.Order,
	}, {
		Button = e(IconButton, {
			Icon = props.Icon,
			Label = props.Label,
			Accent = props.Accent,
			KeyHint = props.KeyHint,
			Sound = "Open",
			OnActivated = props.OnActivated,
		}),
		Dot = props.Count > 0 and e(Dot, { Count = props.Count, Left = props.KeyHint ~= nil }),
		Pulse = props.Highlight and e(Pulse, { Size = BUTTON }),
	})
end

-- Ein Knopf der zweiten Reihe: kleiner, mit eigener schmaler Beschriftung
local function MoreCell(props: {
	Icon: string,
	Label: string,
	Accent: Color3?,
	KeyHint: string?,
	Order: number,
	Count: number,
	OnActivated: () -> (),
})
	local size = HudLayout.MoreButton
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(HudLayout.MoreCell, size + 28),
		LayoutOrder = props.Order,
	}, {
		Holder = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size, size + 4),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Button = e(IconButton, {
				Icon = props.Icon,
				Accent = props.Accent,
				Size = size,
				KeyHint = props.KeyHint,
				Sound = "Open",
				OnActivated = props.OnActivated,
			}),
			Dot = props.Count > 0 and e(Dot, { Count = props.Count, Left = props.KeyHint ~= nil }),
		}),
		Caption = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, -2, 0, 20),
			Position = UDim2.fromOffset(1, size + 8),
		}),
	})
end

-- Die aufgeklappte zweite Reihe (liegt über Controller-Hinweis und Event-Anzeige)
local function MorePanel(props: { Count: number, children: any })
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Pop)
	-- (Hinweise oben rechts weichen der aufgeklappten Reihe aus)
	local space = useHudSpace("LobbyMore")
	local width = props.Count * HudLayout.MoreCell + HudLayout.MorePadding * 2
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, MORE_HEIGHT),
		Position = UDim2.new(1, 0, 0, ROW_HEIGHT + 6),
		AnchorPoint = Vector2.new(1, 0),
		ZIndex = 6,
		ref = space,
	}, {
		Scale = e("UIScale", {
			Scale = shown:map(function(value: number)
				return 0.85 + value * 0.15
			end),
		}),
		Plaque = e(Plaque, { Radius = Theme.Radius.M }),
		Cells = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
		}, {
			Padding = e("UIPadding", {
				PaddingTop = UDim.new(0, HudLayout.MorePadding),
				PaddingLeft = UDim.new(0, HudLayout.MorePadding),
				PaddingRight = UDim.new(0, HudLayout.MorePadding),
			}),
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
			}),
			Items = e(React.Fragment, nil, props.children),
		}),
	})
end

local function HudMenuRow(props: Props)
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local modal = useApp.useAppState(function(state)
		return state.modal
	end)
	local onboarding: OnboardingController.State = useStore(
		OnboardingController.Store,
		function(state: OnboardingController.State)
			return state
		end
	)
	local liveCount = useStore(LiveController.Store, function(state: LiveController.State)
		return state.claimable
	end)
	local passCount = useStore(PassController.Store, function()
		return PassController.claimableCount()
	end)
	local moreOpen, setMoreOpen = React.useState(false)
	local rowSpace = useHudSpace("LobbyRow")

	-- ein Menü geht auf: die zweite Reihe klappt zu
	React.useEffect(function()
		if modal ~= nil then
			setMoreOpen(false)
		end
	end, { modal })
	React.useEffect(function()
		if not moreOpen then
			return
		end
		local thread = task.delay(MORE_TIMEOUT, function()
			setMoreOpen(false)
		end)
		return function()
			pcall(task.cancel, thread)
		end
	end, { moreOpen })

	local counts: { [string]: number } = { Live = liveCount, Pass = passCount }
	local byId: { [string]: HudMenus.HudMenu } = {}
	local ids: { string } = {}
	for _, menu in HudMenus do
		if OnboardingController.hudOpen(onboarding, menu.Id) then
			byId[menu.Id] = menu
			table.insert(ids, menu.Id)
		end
	end
	local main, more = HudLayout.split(ids, props.Width, onboarding.highlight)
	local keyboard = input == "Keyboard"

	local cells: { [string]: any } = {}
	for index, id in main do
		local menu = byId[id]
		cells[id] = e(Cell, {
			Icon = menu.Icon,
			Label = t(menu.LabelKey),
			Accent = (Theme.Colors :: any)[menu.Accent],
			KeyHint = if keyboard and menu.KeyCode then menu.KeyCode.Name else nil,
			Order = index,
			Count = counts[id] or 0,
			Highlight = onboarding.highlight == id and not onboarding.quiet,
			OnActivated = function()
				setMoreOpen(false)
				props.OnToggle(id)
			end,
		})
	end

	local hiddenCount = 0
	local moreCells: { [string]: any } = {}
	for index, id in more do
		local menu = byId[id]
		hiddenCount += counts[id] or 0
		moreCells[id] = e(MoreCell, {
			Icon = menu.Icon,
			Label = t(menu.LabelKey),
			Accent = (Theme.Colors :: any)[menu.Accent],
			KeyHint = if keyboard and menu.KeyCode then menu.KeyCode.Name else nil,
			Order = index,
			Count = counts[id] or 0,
			OnActivated = function()
				setMoreOpen(false)
				props.OnToggle(id)
			end,
		})
	end
	if #more > 0 then
		cells.More = e(Cell, {
			Icon = if moreOpen then "Up" else MORE_ICON,
			Label = t("hud.more"),
			Accent = Theme.Colors.Cream,
			Order = #main + 1,
			Count = if moreOpen then 0 else hiddenCount,
			Highlight = false,
			OnActivated = function()
				setMoreOpen(not moreOpen)
			end,
		})
	end

	local shownButtons = #main + (if #more > 0 then 1 else 0)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(HudLayout.rowWidth(shownButtons), ROW_HEIGHT),
		LayoutOrder = props.LayoutOrder,
		-- über den Nachbarn darunter, damit die zweite Reihe sie verdeckt
		ZIndex = 5,
		-- Hinweise oben rechts (Screens.BadgeUnlock) liegen unter der Leiste
		ref = rowSpace,
	}, {
		Row = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, HudLayout.Gap),
			}),
			Cells = e(React.Fragment, nil, cells),
		}),
		More = moreOpen and #more > 0 and e(MorePanel, { Count = #more }, moreCells),
	})
end

return HudMenuRow
