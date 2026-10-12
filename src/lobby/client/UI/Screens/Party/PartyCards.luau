--!strict
-- Karten der Party, die von selbst erscheinen:
--   Einladung        "<Name> lädt dich ein" mit Annehmen / Ablehnen und Ablaufbalken
--   Wiederbeitritt   "Deine Gruppe spielt weiter" mit Zurück / Hier bleiben
--   Bereit-Abfrage   der Leiter hat ein Level gewählt: alle bestätigen, dann Countdown

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Party)
local RiftCore = require(ReplicatedStorage.Shared.Gameplay.RiftCore)
local Levels = require(Shared.Config.Levels)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Button = require(Shared.UI.Components.Button)
local Label = require(Shared.UI.Components.Label)
local PartyController = require(Shared.Client.Controllers.PartyController)
local PartyStore = require(Shared.Client.Stores.PartyStore)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

local CARD_WIDTH = 470
local CARD_HEIGHT = 118

local function fill(text: string, name: string): string
	return (string.gsub(text, "{name}", name))
end

-- Karte, die von oben hereingleitet
local function Card(props: { Index: number, Height: number?, children: any })
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local height = props.Height or CARD_HEIGHT
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CARD_WIDTH, height),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = shown:map(function(value: number)
			local y = 96 + (props.Index - 1) * (height + 10)
			return UDim2.new(0.5, 0, 0, y - (1 - value) * 240)
		end),
		ZIndex = Theme.ZIndex.Toast,
	}, {
		Plaque = e(Plaque, { Radius = Theme.Radius.L }),
		Content = e(React.Fragment, nil, props.children),
	})
end

local function TwoButtons(props: { Yes: string, No: string, OnYes: () -> (), OnNo: () -> () })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -32, 0, 46),
		Position = UDim2.new(0, 16, 1, -14),
		AnchorPoint = Vector2.new(0, 1),
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 10),
		}),
		No = e(Button, {
			Text = props.No,
			Variant = "Secondary",
			Size = UDim2.fromOffset(150, 44),
			TextSize = Theme.TextSize.Tiny,
			LayoutOrder = 1,
			OnActivated = props.OnNo,
		}),
		Yes = e(Button, {
			Text = props.Yes,
			Variant = "Primary",
			Size = UDim2.fromOffset(170, 44),
			TextSize = Theme.TextSize.Small,
			LayoutOrder = 2,
			AutoSelect = true,
			OnActivated = props.OnYes,
		}),
	})
end

local function InviteCard(props: { Invite: PartyStore.Invite, Index: number })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local invite = props.Invite
	return e(Card, { Index = props.Index }, {
		Avatar = e(Avatar, {
			UserId = invite.UserId,
			Size = 50,
			Color = Config.colorOf(1).Color,
			Crown = true,
			Position = UDim2.fromOffset(16, 12),
		}),
		Text = e(Label, {
			Text = fill(t("party.invite.text"), invite.Name),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -96, 0, 44),
			Position = UDim2.fromOffset(80, 12),
		}),
		-- Ablaufbalken
		Timer = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 22, 1, -6),
			AnchorPoint = Vector2.new(0, 1),
			Size = clock:map(function()
				local left =
					math.clamp((invite.Expires - workspace:GetServerTimeNow()) / Config.InviteTimeout, 0, 1)
				return UDim2.new(left, -44 * left, 0, 3)
			end),
		}),
		Buttons = e(TwoButtons, {
			Yes = t("party.invite.accept"),
			No = t("party.invite.decline"),
			OnYes = function()
				PartyController.accept(invite.PartyId)
			end,
			OnNo = function()
				PartyController.decline(invite.PartyId)
			end,
		}),
	})
end

local function RejoinCard(props: { Offer: PartyStore.RejoinOffer, Index: number })
	local t = useApp.useLocale()
	local offer = props.Offer
	local def = offer.LevelId and Levels.ById[offer.LevelId]
	local where = if offer.Where == "Level" and def
		then fill(t("party.rejoin.level"), t(def.NameKey))
		elseif offer.Where == "Level" and RiftCore.isRift(offer.LevelId) then fill(
			t("party.rejoin.level"),
			t("area.rift.name")
		)
		else t("party.rejoin.lobby")
	return e(Card, { Index = props.Index }, {
		Title = e(Label, {
			Text = t("party.rejoin.title"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.BrassLight,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -36, 0, 26),
			Position = UDim2.fromOffset(20, 10),
		}),
		Where = e(Label, {
			Text = where,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -36, 0, 22),
			Position = UDim2.fromOffset(20, 36),
		}),
		Buttons = e(TwoButtons, {
			Yes = t("party.rejoin.accept"),
			No = t("party.rejoin.decline"),
			OnYes = function()
				PartyController.rejoin(true)
			end,
			OnNo = function()
				PartyController.rejoin(false)
			end,
		}),
	})
end

-- Bereit-Abfrage unten in der Mitte
local function ReadyCard(props: { Party: any })
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local party = props.Party
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local me = Players.LocalPlayer.UserId
	local leading = party.Leader == me
	local def = Levels.ById[party.Selected]
	-- der Leiter kann auch einen Himmelsriss wählen (Kennung statt Level-Id)
	local rift = RiftCore.parse(party.Selected)
	local riftName = if rift
		then t("area.rift.name") .. " · " .. (if rift.Daily
			then t("rift.daily")
			else string.format(t("rift.tier"), rift.Tier))
		else ""

	local mine = false
	local avatars: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 12),
		}),
	}
	for index, member in party.Members do
		if member.UserId == me then
			mine = member.Ready
		end
		if member.Online then
			avatars["Member" .. member.UserId] = e(Avatar, {
				UserId = member.UserId,
				Size = 52,
				Color = Config.colorOf(member.Slot).Color,
				Crown = party.Leader == member.UserId,
				Ready = member.Ready,
				LayoutOrder = index,
			})
		end
	end

	local counting = party.CountdownEnd ~= nil
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(560, 150),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = shown:map(function(value: number)
			-- über der Level-Karte der Weltkarte (die steht unten in der Mitte)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL - 150 + (1 - value) * 400)
		end),
		ZIndex = Theme.ZIndex.Toast,
	}, {
		Plaque = e(Plaque, { Radius = Theme.Radius.L, Ornament = true }),
		Kicker = e(Label, {
			Text = if counting then t("party.ready.starting") else t("party.ready.title"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -40, 0, 18),
			Position = UDim2.fromOffset(24, 14),
		}),
		Level = e(Label, {
			Text = if def then t(def.NameKey) else riftName,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Brass,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -40, 0, 30),
			Position = UDim2.fromOffset(24, 34),
		}),
		Members = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(280, 56),
			Position = UDim2.new(0, 26, 1, -18),
			AnchorPoint = Vector2.new(0, 1),
		}, avatars),
		-- Countdown: große Zahl, die bei jedem Sprung aufploppt
		Count = counting and e(Label, {
			Text = clock:map(function()
				local left = (party.CountdownEnd :: number) - workspace:GetServerTimeNow()
				return tostring(math.max(1, math.ceil(left)))
			end),
			Font = Theme.Fonts.Logo,
			TextSize = 76,
			TextColor3 = Theme.Colors.Star,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.fromOffset(150, 110),
			Position = UDim2.new(1, -24, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
		}, {
			Scale = e("UIScale", {
				Scale = clock:map(function()
					local left = (party.CountdownEnd :: number) - workspace:GetServerTimeNow()
					local phase = left - math.floor(left) -- 1 -> 0 innerhalb einer Sekunde
					return 1 + math.max(0, phase - 0.75) * 1.4
				end),
			}),
		}),
		Action = not counting and e(Button, {
			Text = if leading
				then t("party.ready.cancel")
				elseif mine then t("party.ready.undo")
				else t("party.ready.confirm"),
			Variant = if leading or mine then "Secondary" else "Primary",
			Size = UDim2.fromOffset(190, 62),
			TextSize = Theme.TextSize.Body,
			Position = UDim2.new(1, -24, 1, -20),
			AnchorPoint = Vector2.new(1, 1),
			AutoSelect = not leading,
			OnActivated = function()
				if leading then
					PartyController.cancel()
				else
					PartyController.ready(not mine)
				end
			end,
		}),
	})
end

local function PartyCards()
	local state = useStore(PartyStore, function(value: PartyStore.PartyState)
		return value
	end)
	local children: { [string]: any } = {}
	local index = 0
	if state.rejoin then
		index += 1
		children.Rejoin = e(RejoinCard, { Offer = state.rejoin, Index = index })
	end
	for _, invite in state.invites do
		index += 1
		children["Invite" .. invite.PartyId] = e(InviteCard, { Invite = invite, Index = index })
	end
	local party = state.party
	if party and party.Selected then
		children.Ready = e(ReadyCard, { Party = party })
	end
	return e(React.Fragment, nil, children)
end

return PartyCards
