--!strict
-- Reiter "Täglich" des Logbuchs: der Kalender mit sieben Kacheln (der Tag, den es heute gibt,
-- leuchtet), der Knopf zum Abholen mit kleiner Feier (Kachel hüpft, Funken fliegen, die
-- Belohnung erscheint) und darunter zwei ruhige Zeilen: Freunde und Benachrichtigungen.
-- Kein Zeitdruck: wer einen Tag verpasst, macht einfach beim nächsten weiter.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local DailyConfig = require(Shared.Config.Daily)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local RewardView = require(Shared.UI.Components.RewardView)
local LiveController = require(Shared.Client.Controllers.LiveController)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local GAP = 8
local SPARKS = 10

type TileState = "Claimed" | "Ready" | "Next" | "Later"

-- Kurze Menge für die Kachel: "60" (Währungen) oder "1x" (Kapseln und anderes)
local function shortAmount(reward: RewardCore.Reward): string
	local amount = RewardCore.amount(reward)
	if reward.Kind == "Stardust" or reward.Kind == "PassPoints" or reward.Kind == "Splinters" then
		return tostring(amount)
	end
	return amount .. "x"
end

-- Sanft pulsierender Rand der Kachel, die heute dran ist
local function ReadyGlow()
	local clock = useMotion.useClock()
	return e("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = Theme.Colors.Star,
		Thickness = 3,
		Transparency = clock:map(function(value: number)
			return 0.15 + 0.3 * (0.5 + 0.5 * math.sin(value * 3))
		end),
	})
end

-- Feier beim Abholen: ein Ring breitet sich aus, Funken fliegen nach außen und verblassen
local function Burst()
	local mounted = useMotion.useMounted()
	local progress = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Gentle)
	local sparks: { [string]: any } = {}
	for index = 1, SPARKS do
		local angle = (index / SPARKS) * math.pi * 2 + (index % 2) * 0.3
		local reach = if index % 2 == 0 then 96 else 68
		sparks["Spark" .. index] = e(Icon, {
			Name = if index % 3 == 0 then "Star" else "Sparkle",
			Color = if index % 2 == 0 then Theme.Colors.Star else Theme.Colors.StarPale,
			Tint = true,
			Size = UDim2.fromOffset(22, 22),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = progress:map(function(value: number)
				local distance = 12 + reach * value
				-- leicht nach oben gezogen, wie aufsteigende Funken
				return UDim2.new(
					0.5,
					math.cos(angle) * distance,
					0.5,
					math.sin(angle) * distance - 26 * value
				)
			end),
			Rotation = progress:map(function(value: number)
				return value * 140 * (if index % 2 == 0 then 1 else -1)
			end),
			Transparency = progress:map(function(value: number)
				return math.clamp(value * value * 1.15, 0, 1)
			end),
			ZIndex = 6,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 6,
	}, {
		Ring = e("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = progress:map(function(value: number)
				local size = 40 + 170 * value
				return UDim2.fromOffset(size, size)
			end),
			ZIndex = 6,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Stroke = e("UIStroke", {
				Color = Theme.Colors.Star,
				Thickness = 3,
				Transparency = progress:map(function(value: number)
					return math.clamp(0.2 + value, 0, 1)
				end),
			}),
		}),
		Sparks = e(React.Fragment, nil, sparks),
	})
end

local function Tile(
	props: {
		Day: number,
		Def: DailyConfig.DayDef,
		State: TileState,
		Celebrate: number?, -- Nummer der Abholung, die gerade gefeiert wird
		LayoutOrder: number,
		OnActivated: () -> (),
	}
)
	local t = useApp.useLocale()
	local state = props.State
	local special = props.Def.Special == true

	-- Hüpfer beim Abholen: kurz größer, dann zurück (Motion.Pop schwingt über)
	local popped, setPopped = React.useState(false)
	React.useEffect(function()
		if not props.Celebrate then
			return
		end
		setPopped(true)
		local thread = task.delay(0.2, setPopped, false)
		return function()
			task.cancel(thread)
		end
	end, { props.Celebrate })
	local pop = useMotion.useAnimatedValue(if popped then 1 else 0, Theme.Motion.Pop)

	local dim = state == "Claimed" and not props.Celebrate
	local fade = if dim then 0.5 else 0
	local lines: { [string]: any } = {}
	for index, reward in props.Def.Rewards do
		lines["Line" .. index] = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 28),
			LayoutOrder = index,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Symbol = e(Icon, {
				Name = RewardView.icon(reward),
				Size = UDim2.fromOffset(30, 30),
				Transparency = fade,
				LayoutOrder = 1,
			}),
			Amount = e(Label, {
				Text = shortAmount(reward),
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				TextTransparency = fade,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 26),
				LayoutOrder = 2,
			}),
		})
	end

	local footer = if state == "Claimed"
		then t("daily.tile.claimed")
		elseif state == "Ready" then t("daily.tile.today")
		elseif state == "Next" then t("daily.tile.tomorrow")
		else ""
	local footerColor = if state == "Claimed"
		then Theme.Colors.Mint
		elseif state == "Ready" then Theme.Colors.Star
		else Theme.Colors.CreamMuted

	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Active = state == "Ready",
		Selectable = false,
		BackgroundTransparency = 1,
		-- sieben Kacheln über die ganze Breite, die besondere ist doppelt so breit
		Size = if special then UDim2.new(0.25, -6, 1, 0) else UDim2.new(0.125, -7, 1, 0),
		LayoutOrder = props.LayoutOrder,
		ZIndex = if props.Celebrate then 5 else 1,
		[React.Event.Activated] = function()
			if state == "Ready" then
				props.OnActivated()
			end
		end,
	}, {
		Face = e("Frame", {
			BackgroundColor3 = if state == "Ready" or special
				then Theme.Colors.Enamel
				else Theme.Colors.EnamelDeep,
			BackgroundTransparency = if dim then 0.55 elseif state == "Later" then 0.2 else 0,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
			Scale = e("UIScale", {
				Scale = pop:map(function(value: number)
					return 1 + 0.14 * value
				end),
			}),
			Rim = if state == "Ready"
				then e(ReadyGlow)
				else e("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = if state == "Claimed"
						then Theme.Colors.Mint
						elseif special then Theme.Colors.Star
						else Theme.Colors.Brass,
					Thickness = if state == "Next" or special then 2 else 1.5,
					Transparency = if state == "Next" then 0.1 elseif dim then 0.6 else 0.5,
				}),
			Day = e(Label, {
				Text = string.format(t("daily.tile.day"), props.Day),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = if special then Theme.Colors.Star else Theme.Colors.BrassLight,
				TextTransparency = fade,
				Size = UDim2.new(1, 0, 0, 26),
				Position = UDim2.fromOffset(0, 6),
			}),
			Rewards = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -8, 1, -58),
				Position = UDim2.fromOffset(4, 32),
			}, {
				Layout = e("UIListLayout", {
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 2),
				}),
				Lines = e(React.Fragment, nil, lines),
			}),
			Footer = e(Label, {
				Text = footer,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = footerColor,
				Size = UDim2.new(1, 0, 0, 20),
				Position = UDim2.new(0, 0, 1, -6),
				AnchorPoint = Vector2.new(0, 1),
			}),
		}),
		-- (eigener Schlüssel je Abholung: die Feier spielt jedes Mal von vorn)
		["Burst" .. (props.Celebrate or 0)] = props.Celebrate and e(Burst),
	})
end

-- Ruhige Zeile: Symbol, Text, rechts ein Knopf (wenn es einen gibt)
local function QuietRow(props: {
	Icon: string,
	Color: Color3,
	Text: string,
	ButtonText: string?,
	Height: number,
	LayoutOrder: number,
	OnActivated: (() -> ())?,
})
	local action = props.OnActivated
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, props.Height),
		LayoutOrder = props.LayoutOrder,
	}, {
		Symbol = e(Icon, {
			Name = props.Icon,
			Color = props.Color,
			Tint = true,
			Art = true,
			Size = UDim2.fromOffset(32, 32),
			Position = UDim2.new(0, 2, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, if action then -290 else -44, 1, 0),
			Position = UDim2.fromOffset(40, 0),
		}),
		Go = action and props.ButtonText and e(Button, {
			Text = props.ButtonText,
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(236, props.Height - 2),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
			OnActivated = action,
		}),
	})
end

-- Height: Höhe, die der Reiter im Menü hat (auf kleinen Handys rückt alles enger zusammen;
-- reicht auch das nicht, lässt sich der Reiter scrollen)
local function DailyTab(props: { State: LiveController.State, Height: number })
	local t = useApp.useLocale()
	local state = props.State
	local daily = state.daily
	local social = state.social

	-- zuletzt abgeholt (in dieser Sitzung): für die Feier und die Zeile "Bekommen"
	local claim, setClaim =
		React.useState(nil :: { Id: number, Day: number, Rewards: { RewardCore.Reward } }?)
	local counter = React.useRef(0)
	React.useEffect(function()
		local connection = LiveController.Claimed:Connect(function(what: string, payload: { [string]: any })
			if what == "Daily" and type(payload.Day) == "number" then
				counter.current += 1
				setClaim({
					Id = counter.current,
					Day = payload.Day,
					Rewards = if type(payload.Rewards) == "table" then payload.Rewards else {},
				})
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	local tiles: { [string]: any } = {}
	for day, def in DailyConfig.Days do
		local tileState: TileState = if day <= daily.Claimed
			then "Claimed"
			elseif day == daily.Next then (if daily.CanClaim then "Ready" else "Next")
			else "Later"
		tiles["Day" .. day] = e(Tile, {
			Day = day,
			Def = def,
			State = tileState,
			Celebrate = if claim and claim.Day == day and not daily.CanClaim then claim.Id else nil,
			LayoutOrder = day,
			OnActivated = LiveController.claimDaily,
		})
	end

	-- Zeile unter dem Kalender: was es heute gibt, was gerade kam oder was morgen wartet
	local shown = DailyConfig.Days[daily.Next]
	local infoLabel = t(if daily.CanClaim then "daily.info.today" else "daily.info.tomorrow")
	local infoRewards = if shown then shown.Rewards else {}
	if claim and not daily.CanClaim then
		infoLabel = t("daily.info.got")
		infoRewards = claim.Rewards
	end

	local compact = props.Height < 412
	local calendarHeight = if compact then 148 else 172
	local rowHeight = if compact then 44 else 50
	-- ruhige Zeilen: Freunde, Community, (Benachrichtigungen)
	local quietRows = if state.canNotify then 3 else 2
	local quietHeight = quietRows * rowHeight + (quietRows - 1) * 4 + 12
	local infoTop = 32 + calendarHeight + 10
	-- Platz, den der Inhalt braucht; ist mehr da, rutschen die ruhigen Zeilen an den unteren Rand
	local needed = infoTop + 72 + 10 + quietHeight
	local scrolls = needed > props.Height
	local friendText = t(if social.FriendToday then "social.friend.done" else "social.friend.hint")
	if social.Invited > 0 then
		friendText ..= "  " .. string.format(t("social.invite.count"), social.Invited, social.InvitedMax)
	end

	return e(if scrolls then "ScrollingFrame" else "Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = if scrolls then UDim2.fromOffset(0, needed) else nil,
		ScrollBarThickness = if scrolls then 4 else nil,
		ScrollBarImageColor3 = if scrolls then Theme.Colors.Brass else nil,
		ScrollingDirection = if scrolls then Enum.ScrollingDirection.Y else nil,
		Selectable = if scrolls then false else nil,
	}, {
		Head = e(Common.Text, {
			Text = t("daily.head"),
			Color = Theme.Colors.CreamMuted,
			TextSize = Theme.TextSize.Tiny + 1,
			Left = true,
			Size = UDim2.new(1, -230, 0, 26),
		}),
		Streak = daily.Streak >= 2 and e(Label, {
			Text = string.format(t(Locale.countKey("daily.streak", daily.Streak)), daily.Streak),
			Font = Theme.Fonts.BodyBold,
			TextColor3 = Theme.Colors.BrassLight,
			TextSize = Theme.TextSize.Tiny + 1,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(220, 26),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Calendar = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, calendarHeight),
			Position = UDim2.fromOffset(0, 32),
			-- über den Nachbarn: die Funken der Feier fliegen über den Kalender hinaus
			ZIndex = 2,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, GAP),
			}),
			Tiles = e(React.Fragment, nil, tiles),
		}),
		Info = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 72),
			Position = UDim2.fromOffset(0, infoTop),
		}, {
			Label = e(Label, {
				Text = infoLabel,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0, 120, 1, 0),
			}),
			-- höchstens zwei Belohnungen je Zeile: lange Namen passen so auch neben den Knopf
			Rewards = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -372, 1, 0),
				Position = UDim2.fromOffset(124, 0),
			}, {
				Layout = e("UIListLayout", {
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 4),
				}),
				First = e(LiveParts.RewardRow, {
					Rewards = table.move(infoRewards, 1, 2, 1, {}),
					LayoutOrder = 1,
				}),
				Second = #infoRewards > 2 and e(LiveParts.RewardRow, {
					Rewards = table.move(infoRewards, 3, #infoRewards, 1, {}),
					LayoutOrder = 2,
				}),
			}),
			Claim = daily.CanClaim and e(Button, {
				Text = t("live.claim"),
				Icon = "Gift",
				Variant = "Primary",
				Size = UDim2.fromOffset(236, 60),
				Position = UDim2.fromScale(1, 0.5),
				AnchorPoint = Vector2.new(1, 0.5),
				AutoSelect = true,
				Sound = "Open",
				OnActivated = LiveController.claimDaily,
			}),
			Note = not daily.CanClaim and e(Label, {
				Text = t("daily.note.done"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.Mint,
				XAlignment = Enum.TextXAlignment.Right,
				Wrapped = true,
				Size = UDim2.new(0, 236, 1, 0),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		}),
		-- Freunde und Benachrichtigungen: leise Angebote, nichts drängt sich auf
		Quiet = e(Common.Well, {
			Size = UDim2.new(1, if scrolls then -8 else 0, 0, quietHeight),
			Position = UDim2.fromOffset(0, math.max(needed, props.Height) - quietHeight),
			Color = Theme.Colors.Pink,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 12),
				PaddingRight = UDim.new(0, 8),
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 6),
			}),
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }),
			Friends = e(QuietRow, {
				Icon = "Friends",
				Color = Theme.Colors.Pink,
				Text = friendText,
				ButtonText = t("social.invite.button"),
				Height = rowHeight,
				LayoutOrder = 1,
				OnActivated = if state.canInvite then LiveController.invite else nil,
			}),
			-- Community: einmaliges Geschenk für den Beitritt zur Gruppe (Config.Social.Community)
			Community = e(QuietRow, {
				Icon = "Gift",
				Color = Theme.Colors.Star,
				Text = t(if social.Community then "social.community.done" else "social.community.hint"),
				ButtonText = t("social.community.button"),
				Height = rowHeight,
				LayoutOrder = 2,
				OnActivated = if social.Community or type(social.GroupId) ~= "number"
					then nil
					else function()
						LiveController.joinCommunity(social.GroupId)
					end,
			}),
			Notify = state.canNotify and e(QuietRow, {
				Icon = "Bell",
				Color = Theme.Colors.Cyan,
				Text = t("social.notify.hint"),
				ButtonText = t("social.notify.button"),
				Height = rowHeight,
				LayoutOrder = 3,
				OnActivated = LiveController.askNotify,
			}),
		}),
	})
end

return DailyTab
