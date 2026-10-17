--!strict
-- Inseln besuchen: die eigene, die der Spieler im selben Server, die von Freunden (auch
-- wenn sie gerade nicht online sind – dann sieht man den zuletzt gespeicherten Stand) und
-- die beliebtesten Inseln (Leaderboard nach Likes). Besucher können nichts verändern.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local IslandController = require(script.Parent.Parent.Parent.Parent.Controllers.IslandController)

local e = React.createElement

local ROW = 56
local TAB_WIDTH = 200
local FOOT = 58 -- Fußzeile mit dem Knopf "Meine Insel"
local FRIEND_LIMIT = 60

type Entry = { UserId: number, Name: string, Note: string? }

-- Freunde des Spielers (einmal je Öffnen geladen)
local function useFriends(active: boolean): ({ Entry }, boolean)
	local list, setList = React.useState({} :: { Entry })
	local loading, setLoading = React.useState(false)
	React.useEffect(function()
		if not active then
			return
		end
		local alive = true
		setLoading(true)
		task.spawn(function()
			local entries: { Entry } = {}
			pcall(function()
				local pages = Players:GetFriendsAsync(Players.LocalPlayer.UserId)
				while #entries < FRIEND_LIMIT do
					for _, friend in pages:GetCurrentPage() do
						table.insert(entries, {
							UserId = friend.Id,
							Name = if friend.DisplayName ~= "" then friend.DisplayName else friend.Username,
						})
					end
					if pages.IsFinished then
						break
					end
					pages:AdvanceToNextPageAsync()
				end
			end)
			if alive then
				setList(entries)
				setLoading(false)
			end
		end)
		return function()
			alive = false
		end
	end, { active })
	return list, loading
end

local function usePlayers(): { Entry }
	local list, setList = React.useState({} :: { Entry })
	React.useEffect(function()
		local function refresh()
			local entries: { Entry } = {}
			for _, other in Players:GetPlayers() do
				if other ~= Players.LocalPlayer then
					table.insert(entries, { UserId = other.UserId, Name = other.DisplayName })
				end
			end
			table.sort(entries, function(a, b)
				return string.lower(a.Name) < string.lower(b.Name)
			end)
			setList(entries)
		end
		refresh()
		local added = Players.PlayerAdded:Connect(refresh)
		local removing = Players.PlayerRemoving:Connect(function()
			task.defer(refresh)
		end)
		return function()
			added:Disconnect()
			removing:Disconnect()
		end
	end, {})
	return list
end

local function Row(props: {
	Entry: Entry,
	Order: number,
	ButtonText: string,
	Disabled: boolean?,
	OnVisit: () -> (),
})
	local entry = props.Entry
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.4,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = props.Order,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Avatar = e(Avatar, {
			UserId = entry.UserId,
			Size = 40,
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Name = e(Label, {
			Text = entry.Name,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -330, 1, 0),
			Position = UDim2.fromOffset(62, 0),
		}),
		Note = entry.Note and e(Label, {
			Text = entry.Note,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Star,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 110, 1, 0),
			Position = UDim2.new(1, -176, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Go = e(Button, {
			Text = props.ButtonText,
			Variant = "Secondary",
			TextSize = Theme.TextSize.Tiny + 2,
			Size = UDim2.fromOffset(160, 42),
			Position = UDim2.new(1, -8, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Disabled = props.Disabled,
			OnActivated = props.OnVisit,
		}),
	})
end

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function VisitMenu(props: Props)
	local t = useApp.useLocale()
	local tab, setTab = React.useState("Here")
	local board = useStore(IslandController.Store, function(state)
		return state.board
	end)
	local checking = useStore(IslandController.Store, function(state)
		return state.checking
	end)
	local missing = useStore(IslandController.Store, function(state)
		return state.missing
	end)
	local here = usePlayers()
	local friends, loadingFriends = useFriends(props.Visible and tab == "Friends")

	React.useEffect(function()
		if props.Visible and tab == "Top" then
			IslandController.requestBoard()
		end
	end, { props.Visible, tab } :: { any })

	local entries: { Entry } = {}
	local empty = "island.visit.empty.here"
	if tab == "Here" then
		entries = here
	elseif tab == "Friends" then
		entries = friends
		empty = if loadingFriends then "rift.menu.loading" else "island.visit.empty.friends"
	else
		empty = if board then "island.visit.empty.top" else "rift.menu.loading"
		for rank, entry in board or {} do
			table.insert(entries, {
				UserId = entry.UserId,
				Name = `{rank}.  {entry.Name}`,
				Note = string.format(t(Locale.countKey("island.likes", entry.Likes)), entry.Likes),
			})
		end
	end

	local rows: { [string]: any } = {}
	for index, entry in entries do
		-- das Menü bleibt offen, bis der Server die Insel bereitgestellt hat: gibt es sie nicht,
		-- steht das danach am Knopf
		local none = missing[tostring(entry.UserId)] == true
		rows[tostring(entry.UserId)] = e(Row, {
			Entry = entry,
			Order = index,
			ButtonText = if none
				then t("island.visit.none")
				elseif checking == entry.UserId then "..."
				else t("island.visit.go"),
			Disabled = none or checking ~= nil,
			OnVisit = function()
				IslandController.visit(entry.UserId)
			end,
		})
	end

	local function chip(id: string, order: number)
		return e(Common.Chip, {
			Text = t("island.visit.tab." .. id),
			Active = tab == id,
			Color = Theme.Colors.Mint,
			Width = TAB_WIDTH,
			LayoutOrder = order,
			OnActivated = function()
				setTab(id)
			end,
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("island.visit.title"),
		Accent = Theme.Colors.Mint,
		Width = 720,
		Height = 560,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		-- Reiter über die ganze Breite; "Meine Insel" steht unten, damit sich nichts überdeckt
		Tabs = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Here = chip("Here", 1),
			Friends = chip("Friends", 2),
			Top = chip("Top", 3),
		}),
		Mine = e(Button, {
			Text = t("hud.island"),
			Icon = "Island",
			Variant = "Primary",
			TextSize = Theme.TextSize.Tiny + 2,
			Size = UDim2.fromOffset(260, FOOT - 8),
			Position = UDim2.fromScale(0.5, 1),
			AnchorPoint = Vector2.new(0.5, 1),
			OnActivated = function()
				props.OnClose()
				IslandController.visitOwn()
			end,
		}),
		List = e(Common.Well, {
			Size = UDim2.new(1, 0, 1, -50 - FOOT),
			Position = UDim2.fromOffset(0, 50),
			Color = Theme.Colors.Mint,
		}, {
			Empty = #entries == 0 and e(Common.Text, {
				Text = t(empty),
				Color = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.new(1, -40, 1, 0),
				Position = UDim2.fromOffset(20, 0),
			}),
			Scroll = #entries > 0 and e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -16, 1, -16),
				Position = UDim2.fromOffset(8, 8),
				CanvasSize = UDim2.fromOffset(0, #entries * (ROW + 6)),
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollingDirection = Enum.ScrollingDirection.Y,
			}, {
				Layout = e(
					"UIListLayout",
					{ SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }
				),
				Rows = e(React.Fragment, nil, rows),
			}),
		}),
	})
end

return VisitMenu
