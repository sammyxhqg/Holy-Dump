--!strict
-- "Erinnerungen": Liste aller Cutscenes. Schon gesehene lassen sich noch
-- einmal abspielen, die anderen bleiben ein Geheimnis ("???").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Cutscenes = require(Shared.Config.Cutscenes)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local useApp = require(Shared.UI.Hooks.useApp)
local useProgress = require(Shared.UI.Hooks.useProgress)

local e = React.createElement

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local sorted = table.clone(Cutscenes.List)
table.sort(sorted, function(a, b)
	return a.Order < b.Order
end)

local function Row(props: {
	Index: number,
	Title: string,
	Seen: boolean,
	WatchText: string,
	LockedText: string,
	OnWatch: () -> (),
})
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.25,
		Size = UDim2.new(1, 0, 0, 78),
		LayoutOrder = props.Index,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", {
			Color = Theme.Colors.Brass,
			Thickness = 1.5,
			Transparency = if props.Seen then 0.45 else 0.8,
		}),
		Icon = e(Icon, {
			Name = if props.Seen then "Star" else "Lock",
			Color = if props.Seen then Theme.Colors.Star else Theme.Colors.CreamMuted,
			Tint = true,
			Size = UDim2.fromOffset(34, 34),
			Position = UDim2.new(0, 20, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Title = e(Label, {
			Text = if props.Seen then props.Title else "? ? ?",
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 2,
			TextColor3 = if props.Seen then Theme.Colors.Cream else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -250, 1, 0),
			Position = UDim2.fromOffset(70, 0),
		}),
		Watch = props.Seen and e(Button, {
			Text = props.WatchText,
			Icon = "Next",
			Variant = "Primary",
			TextSize = Theme.TextSize.Small + 2,
			Size = UDim2.fromOffset(160, 54),
			Position = UDim2.new(1, -14, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			AutoSelect = props.Index == 1,
			OnActivated = props.OnWatch,
		}),
		Locked = not props.Seen and e(Label, {
			Text = props.LockedText,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 160, 1, 0),
			Position = UDim2.new(1, -20, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

local function MemoriesMenu(props: Props)
	local t = useApp.useLocale()
	local progress = useProgress()

	local rows: { [string]: any } = {}
	for index, def in sorted do
		rows[def.Id] = e(Row, {
			Index = index + 1,
			Title = t(def.TitleKey),
			Seen = progress.snapshot.Cutscenes[def.Id] == true,
			WatchText = t("memories.watch"),
			LockedText = t("memories.locked"),
			OnWatch = function()
				props.OnClose()
				-- replay = true: wird nicht erneut als gesehen gemeldet
				task.spawn(CutscenePlayer.play, def.Id, true)
			end,
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("memories.title"),
		Accent = Theme.Colors.Pink,
		OnClose = props.OnClose,
		Height = 460,
	}, {
		Hint = e(Label, {
			Text = t("memories.hint"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, 0, 0, 44),
			LayoutOrder = 1,
		}),
		Rows = e(React.Fragment, nil, rows),
	})
end

return MemoriesMenu
