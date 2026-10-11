--!strict
-- Entwickler: Nachricht an alle Spieler auf allen Servern schreiben (Einstellungen >
-- Entwickler). Darunter die Vorschau der Karte, wie sie bei allen erscheint. Der Knopf
-- löst erst beim zweiten Drücken aus. Geprüft, gefiltert und verteilt wird auf dem Server
-- (DevService, Config.DevMessages).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local DevMessages = require(ReplicatedStorage.Shared.Config.DevMessages)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Common = require(script.Parent.Collection.Common)
local DevController = require(ReplicatedStorage.Shared.Client.Controllers.DevController)
local DevMessageBanner = require(script.Parent.DevMessageBanner)
local MenuRows = require(ReplicatedStorage.Shared.UI.Components.MenuRows)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function DevMessageMenu(props: Props)
	local t = useApp.useLocale()
	local text, setText = React.useState("")
	local length = utf8.len(text) or 0
	local player = Players.LocalPlayer

	return e(Modal, {
		Visible = props.Visible,
		Title = t("dev.message.title"),
		Accent = Theme.Colors.Star,
		OnClose = props.OnClose,
	}, {
		Hint = e(Common.Text, {
			Text = t("dev.message.hint"),
			Color = Theme.Colors.CreamMuted,
			Left = true,
			Wrapped = true,
			Auto = true,
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = 1,
		}),
		Box = e("TextBox", {
			Text = text,
			PlaceholderText = t("dev.message.placeholder"),
			PlaceholderColor3 = Theme.Colors.CreamMuted,
			ClearTextOnFocus = false,
			MultiLine = false,
			TextWrapped = true,
			FontFace = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			BackgroundTransparency = 0.2,
			Size = UDim2.new(1, 0, 0, 104),
			LayoutOrder = 2,
			[React.Change.Text] = function(box: TextBox)
				-- eine Zeile Fließtext, höchstens MaxLength Zeichen
				local clean = string.gsub(box.Text, "[\r\n\t]", " ")
				local cut = utf8.offset(clean, DevMessages.MaxLength + 1)
				if cut then
					clean = string.sub(clean, 1, cut - 1)
				end
				if clean ~= box.Text then
					box.Text = clean
				end
				setText(clean)
			end,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
			Rim = e("UIStroke", {
				Color = Theme.Colors.Brass,
				Thickness = 2,
				Transparency = 0.45,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 14),
				PaddingRight = UDim.new(0, 14),
				PaddingTop = UDim.new(0, 10),
				PaddingBottom = UDim.new(0, 10),
			}),
		}),
		Count = e(Common.Text, {
			Text = length .. " / " .. DevMessages.MaxLength,
			Color = if length >= DevMessages.MaxLength then Theme.Colors.Danger else Theme.Colors.CreamMuted,
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = 3,
		}),
		Header = e(MenuRows.SectionHeader, {
			Text = t("dev.message.preview"),
			First = false,
			LayoutOrder = 4,
		}),
		Preview = e(DevMessageBanner.Card, {
			UserId = player.UserId,
			Display = player.DisplayName,
			Name = player.Name,
			Text = if text ~= "" then text else t("dev.message.placeholder"),
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = 5,
		}),
		Send = e(MenuRows.ConfirmRow, {
			Label = t("dev.message.send.label"),
			ButtonText = t("dev.message.send"),
			ConfirmText = t("settings.dev.reset.confirm"),
			LayoutOrder = 6,
			Disabled = string.match(text, "%S") == nil,
			OnConfirmed = function()
				DevController.sendMessage(text)
				setText("")
			end,
		}),
	})
end

return DevMessageMenu
