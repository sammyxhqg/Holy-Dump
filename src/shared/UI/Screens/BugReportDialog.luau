--!strict
-- "Bug melden" (Einstellungen): kleiner Dialog mit einem Textfeld. Die Meldung geht an den
-- Server (ErrorLog): er filtert den Text, hängt Place, Version und Level an und begrenzt, wie
-- oft ein Spieler melden kann. Danach bedankt sich ein kurzer Hinweis (AdminController).
-- Der Dialog liegt anstelle der Einstellungen; schließen führt dorthin zurück.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local ErrorReportController = require(ReplicatedStorage.Shared.Client.Controllers.ErrorReportController)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

local MAX_LENGTH = 300 -- wie ErrorLog.REPORT_LENGTH
local MIN_LENGTH = 4

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function BugReportDialog(props: Props)
	local t = useApp.useLocale()
	local text, setText = React.useState("")
	local length = utf8.len(text) or 0
	local trimmed = string.match(text, "^%s*(.-)%s*$") or ""
	local ready = (utf8.len(trimmed) or 0) >= MIN_LENGTH

	return e(Modal, {
		Visible = props.Visible,
		Title = t("bugreport.title"),
		Accent = Theme.Colors.Cyan,
		Height = 470,
		OnClose = props.OnClose,
	}, {
		Hint = e(Label, {
			Text = t("bugreport.hint"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
		}),
		Box = e("TextBox", {
			Text = text,
			PlaceholderText = t("bugreport.placeholder"),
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
			Size = UDim2.new(1, 0, 0, 140),
			LayoutOrder = 2,
			[React.Change.Text] = function(box: TextBox)
				-- eine Zeile Fließtext, höchstens MAX_LENGTH Zeichen
				local clean = string.gsub(box.Text, "[\r\n\t]", " ")
				local cut = utf8.offset(clean, MAX_LENGTH + 1)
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
		Count = e(Label, {
			Text = length .. " / " .. MAX_LENGTH,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = if length >= MAX_LENGTH then Theme.Colors.Danger else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = 3,
		}),
		Send = e(Button, {
			Text = t("bugreport.send"),
			Variant = "Primary",
			Size = UDim2.fromOffset(300, 64),
			LayoutOrder = 4,
			Disabled = not ready,
			OnActivated = function()
				ErrorReportController.sendBug(trimmed)
				setText("")
				props.OnClose()
			end,
		}),
	})
end

return BugReportDialog
