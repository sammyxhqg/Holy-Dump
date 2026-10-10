--!strict
-- Party-Leiste links im Lobby- und Karten-HUD: Mitglieder mit Avatar in ihrer
-- Sternfarbe, Krone für den Leiter, Haken für "bereit". Der Leiter kann ein Mitglied
-- antippen und es zum Leiter machen oder hinauswerfen. Darunter Einladen / Verlassen.
-- Ohne Party steht hier nur der Knopf zum Einladen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Party)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Label = require(Shared.UI.Components.Label)
local PartyController = require(Shared.Client.Controllers.PartyController)
local PartyStore = require(Shared.Client.Stores.PartyStore)
local Pressable = require(Shared.UI.Components.Pressable)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

local WIDTH = 250
local ROW = 60

-- Eigenschaften eines TextButtons um Zustand und Ereignisse des Pressable ergänzen
local function pressable(press: Pressable.Result, props: { [any]: any }): { [any]: any }
	props.ref = press.ref
	props.SelectionImageObject = Pressable.NoSelectionImage
	for key, handler in press.events do
		props[key] = handler
	end
	return props
end

local function openMenu()
	AppStore:set({ modal = "Party" })
end

local function Chip(props: { Text: string, Color: Color3, LayoutOrder: number, OnActivated: () -> () })
	local press = Pressable.usePressable({ OnActivated = props.OnActivated })
	return e(
		"TextButton",
		pressable(press, {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = if press.hovered
				then props.Color:Lerp(Theme.Colors.Cream, 0.2)
				else props.Color,
			Size = UDim2.new(0.5, -3, 1, 0),
			LayoutOrder = props.LayoutOrder,
		}),
		{
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
			Text = e(Label, {
				Text = props.Text,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.TextDark,
				Size = UDim2.fromScale(1, 1),
			}),
		}
	)
end

local function MemberRow(props: {
	Member: any,
	Leader: boolean,
	CanManage: boolean,
	Selecting: boolean,
	Open: boolean,
	OnToggle: () -> (),
	LayoutOrder: number,
})
	local t = useApp.useLocale()
	local member = props.Member
	local color = Config.colorOf(member.Slot)
	local mounted = useMotion.useMounted()
	local pop = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Pop)
	local open = useMotion.useAnimatedValue(if props.Open then 1 else 0, Theme.Motion.Slide)
	local press = Pressable.usePressable({ OnActivated = props.OnToggle, Disabled = not props.CanManage })

	local status = if not member.Online
		then t("party.offline")
		elseif props.Leader then t("party.leader")
		elseif props.Selecting then (if member.Ready then t("party.ready") else t("party.notReady"))
		else t(color.NameKey)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = open:map(function(value: number)
			return UDim2.new(1, 0, 0, ROW + value * 38)
		end),
		LayoutOrder = props.LayoutOrder,
		ClipsDescendants = true,
	}, {
		Row = e(
			"TextButton",
			pressable(press, {
				Text = "",
				AutoButtonColor = false,
				BackgroundColor3 = Theme.Colors.Panel,
				BackgroundTransparency = if press.hovered and props.CanManage then 0 else 0.12,
				Size = UDim2.new(1, 0, 0, ROW - 6),
				Selectable = props.CanManage,
			}),
			{
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", {
					Color = color.Color,
					Thickness = 1.5,
					Transparency = if member.Online then 0.35 else 0.75,
				}),
				Scale = e("UIScale", { Scale = pop }),
				Avatar = e(Avatar, {
					UserId = member.UserId,
					Size = 44,
					Color = color.Color,
					Crown = props.Leader,
					Ready = props.Selecting and member.Ready,
					Dimmed = not member.Online,
					Position = UDim2.new(0, 5, 0.5, 0),
					AnchorPoint = Vector2.new(0, 0.5),
				}),
				Name = e(Label, {
					Text = member.Name,
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = if member.Online then color.Pale else Theme.Colors.CreamMuted,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -70, 0, 22),
					Position = UDim2.fromOffset(58, 7),
				}),
				Status = e(Label, {
					Text = status,
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = if props.Selecting
							and member.Ready
							and member.Online
						then Theme.Colors.Mint
						else Theme.Colors.CreamMuted,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -70, 0, 18),
					Position = UDim2.fromOffset(58, 29),
				}),
			}
		),
		Actions = props.CanManage and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -16, 0, 30),
			Position = UDim2.fromOffset(8, ROW - 2),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Promote = e(Chip, {
				Text = t("party.promote"),
				Color = Theme.Colors.Star,
				LayoutOrder = 1,
				OnActivated = function()
					PartyController.promote(member.UserId)
					props.OnToggle()
				end,
			}),
			Kick = e(Chip, {
				Text = t("party.kick"),
				Color = Theme.Colors.Danger,
				LayoutOrder = 2,
				OnActivated = function()
					PartyController.kick(member.UserId)
					props.OnToggle()
				end,
			}),
		}),
	})
end

local function PartyPanel(props: { Top: number })
	local t = useApp.useLocale()
	local party = useStore(PartyStore, function(state: PartyStore.PartyState)
		return state.party
	end)
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local opened, setOpened = React.useState(nil :: number?)

	local me = Players.LocalPlayer.UserId
	local children: { [string]: any } = {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	}

	if party then
		local leading = party.Leader == me
		for index, member in party.Members do
			local userId = member.UserId
			children["Member" .. userId] = e(MemberRow, {
				Member = member,
				Leader = party.Leader == userId,
				CanManage = leading and userId ~= me,
				Selecting = party.Selected ~= nil,
				Open = opened == userId,
				OnToggle = function()
					setOpened(function(current: number?): number?
						return if current == userId then nil else userId
					end)
				end,
				LayoutOrder = index,
			})
		end
		children.Buttons = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 44),
			LayoutOrder = 10,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Invite = leading and #party.Members < Config.MaxSize and e(Button, {
				Text = t("party.invite"),
				Variant = "Primary",
				Size = UDim2.fromOffset(128, 40),
				TextSize = Theme.TextSize.Tiny,
				LayoutOrder = 1,
				Sound = "Open",
				OnActivated = openMenu,
			}),
			Leave = e(Button, {
				Text = t("party.leave"),
				Variant = "Secondary",
				Size = UDim2.fromOffset(112, 40),
				TextSize = Theme.TextSize.Tiny,
				LayoutOrder = 2,
				OnActivated = PartyController.leave,
			}),
		})
	else
		children.Start = e(Button, {
			Text = t("party.start"),
			Icon = "Star",
			Variant = "Secondary",
			Size = UDim2.fromOffset(WIDTH - 20, 48),
			TextSize = Theme.TextSize.Small,
			LayoutOrder = 1,
			Sound = "Open",
			OnActivated = openMenu,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH, 400),
		Position = shown:map(function(value: number)
			return UDim2.fromOffset(Theme.Spacing.M - (1 - value) * (WIDTH + 60), props.Top)
		end),
	}, children)
end

return PartyPanel
