--!strict
-- Logbuch: das Menü für alles, was jeden Tag wartet – tägliche Belohnung, Aufgaben, Erfolge
-- und Codes (Reiter), dazu die Zeilen für Freunde und Benachrichtigungen im ersten Reiter.
-- Geöffnet wird es in der Sternwarte; der Stand kommt aus dem LiveController (alle Places).
-- Dieses Modul hält die Reiter zusammen und zeigt "Codes"; die übrigen Reiter stehen in
-- DailyTab, QuestsTab und AchievementsTab.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Codes = require(Shared.Config.Codes)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local Modal = require(Shared.UI.Components.Modal)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local AchievementsTab = require(script.Parent.AchievementsTab)
local DailyTab = require(script.Parent.DailyTab)
local LiveParts = require(script.Parent.LiveParts)
local QuestsTab = require(script.Parent.QuestsTab)

local e = React.createElement

local TABS = { "Daily", "Quests", "Achievements", "Codes" }
local WIDTH = 940
local HEIGHT = 620
local TAB_ROW = 52
-- Was das Modal um den Inhalt herum braucht: Kopf (84 + 12), Innenabstand oben und unten
local CHROME = 96 + Theme.Spacing.S + Theme.Spacing.L

local function CodesTab(props: { State: LiveController.State })
	local t = useApp.useLocale()
	local text, setText = React.useState("")
	local result = props.State.code
	local busy = props.State.codeBusy

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Column = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 540, 1, 0),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Hint = e(Common.Text, {
				Text = t("code.hint"),
				Color = Theme.Colors.CreamMuted,
				TextSize = Theme.TextSize.Tiny + 1,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 44),
			}),
			Box = e("TextBox", {
				Text = text,
				PlaceholderText = t("code.placeholder"),
				PlaceholderColor3 = Theme.Colors.TextMuted,
				ClearTextOnFocus = false,
				BackgroundColor3 = Theme.Colors.NightDeep,
				TextColor3 = Theme.Colors.Cream,
				FontFace = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				Size = UDim2.new(1, 0, 0, 60),
				Position = UDim2.fromOffset(0, 50),
				[React.Change.Text] = function(box: TextBox)
					-- nur Buchstaben und Ziffern, groß geschrieben (so prüft auch der Server)
					local clean = string.upper((string.gsub(box.Text, "[^%w]", "")))
					clean = string.sub(clean, 1, Codes.MaxLength)
					if clean ~= box.Text then
						box.Text = clean
					end
					setText(clean)
					if result then
						LiveController.clearCode()
					end
				end,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
				Rim = e("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = Theme.Colors.Mint,
					Thickness = 2,
				}),
			}),
			Go = e(Button, {
				Text = t(if busy then "code.checking" else "code.redeem"),
				Icon = "Code",
				Variant = "Primary",
				Size = UDim2.fromOffset(280, 60),
				Position = UDim2.new(0.5, 0, 0, 122),
				AnchorPoint = Vector2.new(0.5, 0),
				Disabled = busy or #text < 3,
				OnActivated = function()
					LiveController.redeem(text)
				end,
			}),
			-- Antwort: was es gab – oder freundlich, warum es nicht geklappt hat
			Result = result and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 84),
				Position = UDim2.fromOffset(0, 192),
			}, {
				Text = e(Label, {
					Text = t(if result.Ok then "code.success" else (result.Key or "code.error.busy")),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Small,
					TextColor3 = if result.Ok then Theme.Colors.Mint else Theme.Colors.Coral,
					Wrapped = true,
					Size = UDim2.new(1, 0, 0, 44),
				}),
				Rewards = result.Ok and result.Rewards and e(LiveParts.RewardRow, {
					Rewards = result.Rewards,
					Align = Enum.HorizontalAlignment.Center,
					Size = UDim2.new(1, 0, 0, 36),
					Position = UDim2.fromOffset(0, 46),
				}),
			}),
		}),
	})
end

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

local function LiveMenu(props: Props)
	local t = useApp.useLocale()
	local state: LiveController.State = useStore(LiveController.Store, function(current)
		return current
	end)
	local tab, setTab = React.useState("Daily")
	local canvas = useViewport.useCanvasSize()
	-- Höhe, die den Reitern bleibt (das Modal schrumpft auf kleinen Bildschirmen)
	local panelHeight = math.min(HEIGHT, canvas.Y - Theme.Spacing.L * 2)
	local bodyHeight = math.max(120, panelHeight - CHROME - TAB_ROW)

	React.useEffect(function()
		if not props.Visible then
			return
		end
		LiveController.refresh()
		LiveController.checkCapabilities()
		LiveController.clearCode()
		-- dort aufschlagen, wo etwas wartet
		local current = LiveController.Store:get() :: LiveController.State
		if current.claimableDaily > 0 then
			setTab("Daily")
		elseif current.claimableQuests > 0 then
			setTab("Quests")
		elseif current.claimableAchievements > 0 then
			setTab("Achievements")
		end
	end, { props.Visible })

	local counts: { [string]: number } = {
		Daily = state.claimableDaily,
		Quests = state.claimableQuests,
		Achievements = state.claimableAchievements,
		Codes = 0,
	}
	local chips: { [string]: any } = {}
	for index, id in TABS do
		chips[id] = e(LiveParts.Tab, {
			Text = t("live.tab." .. id),
			Icon = TAB_ICONS[id],
			Active = tab == id,
			Count = counts[id],
			Color = Theme.Colors.Star,
			Width = 180,
			LayoutOrder = index,
			OnActivated = function()
				setTab(id)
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
		body = e(QuestsTab, { State = state })
	elseif tab == "Achievements" then
		body = e(AchievementsTab, { State = state })
	else
		body = e(CodesTab, { State = state })
	end

	return e(Modal, {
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
			Size = UDim2.new(1, 0, 0, 40),
			ZIndex = 2,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Chips = e(React.Fragment, nil, chips),
		}),
		Body = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -TAB_ROW),
			Position = UDim2.fromOffset(0, TAB_ROW),
		}, {
			-- (eigener Schlüssel je Reiter: jeder Reiter beginnt frisch)
			[tab] = body,
		}),
	})
end

return LiveMenu
