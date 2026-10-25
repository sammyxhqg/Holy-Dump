--!strict
-- Logbuch: das Menü für alles, was jeden Tag wartet – tägliche Belohnung, Aufgaben, Erfolge
-- und Codes (Reiter), dazu die Zeilen für Freunde und Benachrichtigungen im ersten Reiter.
-- Geöffnet wird es in der Sternwarte; der Stand kommt aus dem LiveController (alle Places).
-- Dieses Modul hält die Reiter zusammen (goldener Reiter = aktiv, weicher Wechsel, am
-- Controller LB/RB) und stellt die gemeinsame Uhr für die Effekte bereit (LiveFx.Clock);
-- die Reiter selbst stehen in DailyTab, QuestsTab, AchievementsTab und CodesTab.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local AudioController = require(Shared.Client.Controllers.AudioController)
local Common = require(Shared.UI.Screens.Collection.Common)
local Gamepad = require(Shared.Client.Gamepad)
local LiveController = require(Shared.Client.Controllers.LiveController)
local Modal = require(Shared.UI.Components.Modal)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local AchievementsTab = require(script.Parent.AchievementsTab)
local CodesTab = require(script.Parent.CodesTab)
local DailyTab = require(script.Parent.DailyTab)
local LiveFx = require(script.Parent.LiveFx)
local LiveParts = require(script.Parent.LiveParts)
local QuestsTab = require(script.Parent.QuestsTab)

local e = React.createElement

local TABS = { "Daily", "Quests", "Achievements", "Codes" }
local WIDTH = 940
local HEIGHT = 620
local TAB_ROW = 60
local TAB_GAP = 10
local RISE = 90
-- Was das Modal um den Inhalt herum braucht: Kopf (84 + 12), Innenabstand oben und unten
local CHROME = 96 + Theme.Spacing.S + Theme.Spacing.L

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

-- Symbol je Reiter (Config.Icons)
local TAB_ICONS: { [string]: string } = {
	Daily = "Calendar",
	Quests = "Quest",
	Achievements = "Trophy",
	Codes = "Code",
}

local function indexOf(id: string): number
	return table.find(TABS, id) or 1
end

-- Reiterwechsel: der neue Reiter gleitet aus der Richtung herein, aus der man kommt
local function TabPage(props: { Direction: number, children: any? })
	local calm = LiveFx.useCalm()
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted or calm then 1 else 0, Theme.Motion.Smooth)
	-- (die Gruppe reicht nach oben über die Reiter hinaus: aufsteigende Belohnungen und
	-- Funken aus der obersten Reihe werden so nicht am Rand abgeschnitten)
	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, RISE),
		GroupTransparency = shown:map(function(value: number)
			return 1 - value
		end),
		Position = shown:map(function(value: number)
			return UDim2.fromOffset((1 - value) * 28 * props.Direction, -RISE)
		end),
	}, {
		Page = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -RISE),
			Position = UDim2.fromOffset(0, RISE),
		}, props.children),
	})
end

-- Tastenbild LB / RB neben den Reitern (nur am Controller)
local function PadKey(props: { Key: Enum.KeyCode, LayoutOrder: number })
	local image = Gamepad.image(props.Key)
	if image == "" then
		return nil
	end
	return e("ImageLabel", {
		BackgroundTransparency = 1,
		Image = image,
		Size = UDim2.fromOffset(34, 34),
		LayoutOrder = props.LayoutOrder,
	})
end

local function LiveMenu(props: Props)
	local t = useApp.useLocale()
	local calm = LiveFx.useCalm()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local state: LiveController.State = useStore(LiveController.Store, function(current)
		return current
	end)
	local tab, setTab = React.useState("Daily")
	local direction = React.useRef(1)
	local canvas = useViewport.useCanvasSize()
	-- eine Uhr für alle Effekte – läuft nur, solange das Logbuch offen ist
	local clock = useMotion.useClock(props.Visible and not calm)
	-- Höhe, die den Reitern bleibt (das Modal schrumpft auf kleinen Bildschirmen)
	local panelHeight = math.min(HEIGHT, canvas.Y - Theme.Spacing.L * 2)
	local panelWidth = math.min(WIDTH, canvas.X - Theme.Spacing.L * 2)
	local bodyHeight = math.max(120, panelHeight - CHROME - TAB_ROW)
	local bodyWidth = panelWidth - Theme.Spacing.L * 2
	local pad = input == "Gamepad"
	local tabWidth = math.min(196, math.floor((bodyWidth - (if pad then 96 else 0) - TAB_GAP * 3) / 4))

	local function switch(id: string)
		if id == tab then
			return
		end
		direction.current = if indexOf(id) > indexOf(tab) then 1 else -1
		setTab(id)
	end

	React.useEffect(function()
		if not props.Visible then
			return
		end
		LiveController.refresh()
		LiveController.checkCapabilities()
		LiveController.clearCode()
		-- dort aufschlagen, wo etwas wartet
		local current = LiveController.Store:get() :: LiveController.State
		direction.current = 1
		if current.claimableDaily > 0 then
			setTab("Daily")
		elseif current.claimableQuests > 0 then
			setTab("Quests")
		elseif current.claimableAchievements > 0 then
			setTab("Achievements")
		end
	end, { props.Visible })

	-- Controller: LB / RB blättern durch die Reiter
	React.useEffect(function()
		if not props.Visible then
			return
		end
		ContextActionService:BindActionAtPriority("SF_LogbookTabs", function(_, inputState, object)
			if inputState ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			local step = if object.KeyCode == Enum.KeyCode.ButtonR1 then 1 else -1
			local index = indexOf(tab) + step
			if index >= 1 and index <= #TABS then
				AudioController.play("Click")
				direction.current = step
				setTab(TABS[index])
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
		return function()
			ContextActionService:UnbindAction("SF_LogbookTabs")
		end
	end, { props.Visible, tab } :: { any })

	local counts: { [string]: number } = {
		Daily = state.claimableDaily,
		Quests = state.claimableQuests,
		Achievements = state.claimableAchievements,
		Codes = 0,
	}
	local chips: { [string]: any } = {
		PadLeft = pad and e(PadKey, { Key = Enum.KeyCode.ButtonL1, LayoutOrder = 0 }),
		PadRight = pad and e(PadKey, { Key = Enum.KeyCode.ButtonR1, LayoutOrder = 99 }),
	}
	for index, id in TABS do
		chips[id] = e(LiveParts.Tab, {
			Text = t("live.tab." .. id),
			Icon = TAB_ICONS[id],
			Active = tab == id,
			Count = counts[id],
			Width = tabWidth,
			LayoutOrder = index,
			OnActivated = function()
				switch(id)
			end,
		})
	end

	local body: any
	if not state.loaded then
		body = e(Common.Text, {
			Text = t("live.loading"),
			Color = Theme.Colors.CreamMuted,
			Size = UDim2.fromScale(1, 1),
		})
	elseif tab == "Daily" then
		body = e(DailyTab, { State = state, Height = bodyHeight })
	elseif tab == "Quests" then
		body = e(QuestsTab, { State = state, Height = bodyHeight })
	elseif tab == "Achievements" then
		body = e(AchievementsTab, { State = state, Width = bodyWidth, Height = bodyHeight })
	else
		body = e(CodesTab, { State = state, Height = bodyHeight })
	end

	return e(LiveFx.Clock.Provider, { value = clock }, {
		Modal = e(Modal, {
			Visible = props.Visible,
			Title = t("live.title"),
			Accent = Theme.Colors.Star,
			Width = WIDTH,
			Height = HEIGHT,
			Scroll = false,
			OnClose = props.OnClose,
		}, {
			Tabs = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 48),
				ZIndex = 2,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, TAB_GAP),
				}),
				Chips = e(React.Fragment, nil, chips),
			}),
			Body = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 1, -TAB_ROW),
				Position = UDim2.fromOffset(0, TAB_ROW),
			}, {
				-- (eigener Schlüssel je Reiter: jeder Reiter beginnt frisch und gleitet herein)
				[tab] = e(TabPage, { Direction = direction.current }, { Content = body }),
			}),
		}),
	})
end

return LiveMenu
