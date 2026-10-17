--!strict
-- Einladen-Menü: alle Spieler auf diesem Server mit Avatar und "Einladen", darunter
-- der Knopf, um Roblox-Freunde von außerhalb ins Spiel zu holen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Party)
local PartyCore = require(Shared.Gameplay.PartyCore)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local PartyController = require(Shared.Client.Controllers.PartyController)
local PartyStore = require(Shared.Client.Stores.PartyStore)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

local ROW = 64
local INVITED_TIME = 6 -- so lange zeigt der Knopf "Eingeladen"

-- Spieler auf dem Server (ohne einen selbst), neu bei jedem Kommen und Gehen
local function useOthers(): { Player }
	local list, setList = React.useState({} :: { Player })
	React.useEffect(function()
		local function refresh()
			local others = {}
			for _, player in Players:GetPlayers() do
				if player ~= Players.LocalPlayer then
					table.insert(others, player)
				end
			end
			table.sort(others, function(a, b)
				return a.DisplayName:lower() < b.DisplayName:lower()
			end)
			setList(others)
		end
		refresh()
		local added = Players.PlayerAdded:Connect(refresh)
		local removed = Players.PlayerRemoving:Connect(function()
			task.defer(refresh)
		end)
		return function()
			added:Disconnect()
			removed:Disconnect()
		end
	end, {})
	return list
end

local function PlayerRow(props: { Player: Player, Member: boolean, Full: boolean, LayoutOrder: number })
	local t = useApp.useLocale()
	local invited, setInvited = React.useState(false)
	local player = props.Player

	React.useEffect(function()
		if not invited then
			return
		end
		local thread = task.delay(INVITED_TIME, function()
			setInvited(false)
		end)
		return function()
			pcall(task.cancel, thread)
		end
	end, { invited })

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.35,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Avatar = e(Avatar, {
			UserId = player.UserId,
			Size = 46,
			Color = if props.Member then Config.colorOfPlayer(player).Color else Theme.Colors.Brass,
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Name = e(Label, {
			Text = player.DisplayName,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -250, 0, 26),
			Position = UDim2.fromOffset(68, 9),
		}),
		Handle = e(Label, {
			Text = "@" .. player.Name,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -250, 0, 18),
			Position = UDim2.fromOffset(68, 36),
		}),
		Action = if props.Member
			then e(Label, {
				Text = t("party.inParty"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Mint,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(160, ROW),
				Position = UDim2.new(1, -16, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			})
			else e(Button, {
				Text = if invited then t("party.invited") else t("party.invite"),
				Variant = if invited then "Secondary" else "Primary",
				Disabled = invited or props.Full,
				Size = UDim2.fromOffset(150, 46),
				TextSize = Theme.TextSize.Small,
				Position = UDim2.new(1, -10, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				OnActivated = function()
					PartyController.invite(player.UserId)
					setInvited(true)
				end,
			}),
	})
end

local function InviteMenu(props: { Visible: boolean, OnClose: () -> () })
	local t = useApp.useLocale()
	local others = useOthers()
	local party = useStore(PartyStore, function(state: PartyStore.PartyState)
		return state.party
	end)
	local full = party ~= nil and #party.Members >= Config.MaxSize

	-- Der Körper des Modals ist eine Liste: Hinweis, Spieler, Freunde-Knopf
	local children: { [string]: any } = {
		Hint = e(Label, {
			Text = if #others == 0 then t("party.menu.empty") else t("party.menu.hint"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, 0, 0, 48),
			LayoutOrder = 1,
		}),
		Friends = e(Button, {
			Text = t("party.menu.friends"),
			Icon = "Friends",
			Variant = "Secondary",
			Size = UDim2.fromOffset(340, 58),
			TextSize = Theme.TextSize.Small,
			LayoutOrder = 100,
			OnActivated = PartyController.inviteFriends,
		}),
	}
	for index, player in others do
		children["Player" .. player.UserId] = e(PlayerRow, {
			Player = player,
			Member = party ~= nil and PartyCore.find(party, player.UserId) ~= nil,
			Full = full,
			LayoutOrder = 1 + index,
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("party.menu.title"),
		Accent = Theme.Colors.Pink,
		OnClose = props.OnClose,
		Width = 600,
		Height = 520,
	}, children)
end

return InviteMenu
