--!strict
-- Platzhalter-Screen für Menüs, die in späteren Phasen gefüllt werden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local HudMenus = require(ReplicatedStorage.Shared.Config.HudMenus)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Badge = require(ReplicatedStorage.Shared.UI.Components.Badge)
local Medallion = require(ReplicatedStorage.Shared.UI.Components.Medallion)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

local function findMenu(id: string?): HudMenus.HudMenu?
	for _, menu in HudMenus do
		if menu.Id == id then
			return menu
		end
	end
	return nil
end

local function PlaceholderMenu(props: { MenuId: string?, Visible: boolean, OnClose: () -> () })
	local t = useApp.useLocale()
	-- Letztes Menü merken, damit der Inhalt beim Ausblenden stehen bleibt
	local lastId = React.useRef(nil :: string?)
	if props.MenuId then
		lastId.current = props.MenuId
	end
	local menu = findMenu(lastId.current)
	if not menu then
		return nil
	end
	local accent = (Theme.Colors :: any)[menu.Accent] or Theme.Colors.Star

	return e(Modal, {
		Visible = props.Visible,
		Title = t(menu.LabelKey),
		Accent = accent,
		Width = 520,
		OnClose = props.OnClose,
	}, {
		Emblem = e(Medallion, {
			Icon = menu.Icon,
			Accent = accent,
			Size = 120,
			LayoutOrder = 1,
		}),
		Soon = e(Badge, {
			Text = t("common.comingSoon"),
			Color = Theme.Colors.Star,
			TextSize = Theme.TextSize.Small,
			LayoutOrder = 2,
		}),
		Body = e(Label, {
			Text = t("placeholder.body"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.TextMuted,
			Wrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = 3,
		}),
	})
end

return PlaceholderMenu
