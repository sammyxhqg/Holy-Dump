--!strict
-- Platzhalter-Screen für Menüs, die in späteren Phasen gefüllt werden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local HudMenus = require(ReplicatedStorage.Shared.Config.HudMenus)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Badge = require(script.Parent.Parent.Components.Badge)
local Icon = require(script.Parent.Parent.Components.Icon)
local Label = require(script.Parent.Parent.Components.Label)
local Modal = require(script.Parent.Parent.Components.Modal)
local useApp = require(script.Parent.Parent.Hooks.useApp)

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
		Emblem = e("Frame", {
			BackgroundColor3 = accent,
			Size = UDim2.fromOffset(132, 132),
			LayoutOrder = 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gradient = e("UIGradient", {
				Color = Theme.sequence(accent:Lerp(Theme.Colors.StarWhite, 0.45), accent),
				Rotation = 90,
			}),
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = Theme.Stroke.Thick }),
			Icon = e(Icon, {
				Name = menu.Icon,
				Size = UDim2.fromScale(0.6, 0.6),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Soon = e(Badge, {
			Text = t("common.comingSoon"),
			Color = Theme.Colors.Star,
			TextSize = Theme.TextSize.Body,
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
