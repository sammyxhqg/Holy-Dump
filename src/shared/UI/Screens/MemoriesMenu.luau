--!strict
-- "Erinnerungen": Liste aller Cutscenes. Schon gesehene lassen sich noch
-- einmal abspielen, die anderen bleiben ein Geheimnis ("???"). Szenen der Event-Welten
-- (Laternental) stehen erst da, wenn man sie gesehen hat. Wer im Laternental war, findet
-- darunter "Grusellas Tagebuch": die gefundenen Seiten zum Nachlesen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Cutscenes = require(Shared.Config.Cutscenes)
local Levels = require(Shared.Config.Levels)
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

-- Tagebuchseiten: die Botschaften der Event-Welten (Laternental), in Level-Reihenfolge
local DIARY_WORLD = 10
local pages: { Levels.LevelDef } = {}
for _, def in Levels.List do
	if def.World == DIARY_WORLD and def.HasMessage then
		table.insert(pages, def)
	end
end
table.sort(pages, function(a, b)
	return a.Order < b.Order
end)

local function Page(props: { Index: number, Order: number, Text: string?, LockedText: string })
	local found = props.Text ~= nil
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.25,
		Size = UDim2.new(1, 0, 0, if found then 104 else 56),
		LayoutOrder = props.Index,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", {
			Color = Color3.fromRGB(255, 150, 60),
			Thickness = 1.5,
			Transparency = if found then 0.4 else 0.8,
		}),
		Icon = e(Icon, {
			Name = if found then Levels.Worlds[DIARY_WORLD].MessageIcon else "Lock",
			Color = if found then Color3.fromRGB(255, 170, 80) else Theme.Colors.CreamMuted,
			Tint = true,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromOffset(20, if found then 18 else 13),
		}),
		Number = e(Label, {
			Text = tostring(props.Order),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.fromOffset(30, 18),
			Position = UDim2.fromOffset(20, if found then 50 else 38),
		}),
		Text = e(Label, {
			Text = props.Text or props.LockedText,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if found then Theme.Colors.StarPale else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -90, 1, -16),
			Position = UDim2.fromOffset(66, 8),
		}),
	})
end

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
		-- (ersetzte Szenen stehen nicht mehr in der Liste: an ihrer Stelle steht die neue, und
		-- wer die alte gesehen hat, kann die neue ansehen)
		if Cutscenes.ReplacedBy[def.Id] then
			continue
		end
		local seen = Cutscenes.isSeen(progress.snapshot.Cutscenes, def.Id)
		-- (Szenen der Event-Welten bleiben unsichtbar, bis man sie erlebt hat)
		if def.World and not seen then
			continue
		end
		rows[def.Id] = e(Row, {
			Index = index + 1,
			Title = t(def.TitleKey),
			Seen = seen,
			WatchText = t("memories.watch"),
			LockedText = t("memories.locked"),
			OnWatch = function()
				props.OnClose()
				-- replay = true: wird nicht erneut als gesehen gemeldet
				task.spawn(CutscenePlayer.play, def.Id, true)
			end,
		})
	end

	-- Grusellas Tagebuch: sobald man im Laternental war (ein Level begonnen oder eine Szene gesehen)
	local visited = false
	for _, def in Levels.List do
		if def.World == DIARY_WORLD and progress.snapshot.Levels[def.Id] ~= nil then
			visited = true
		end
	end
	if visited and #pages > 0 then
		rows.DiaryTitle = e(Label, {
			Text = t("memories.diary"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 2,
			TextColor3 = Color3.fromRGB(255, 170, 80),
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 40),
			LayoutOrder = 1000,
		})
		for index, def in pages do
			local own = progress.snapshot.Levels[def.Id]
			rows["Diary_" .. def.Id] = e(Page, {
				Index = 1000 + index,
				Order = index,
				Text = if own and own.Message then t(def.MessageKey) else nil,
				LockedText = t("memories.diary.locked"),
			})
		end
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
