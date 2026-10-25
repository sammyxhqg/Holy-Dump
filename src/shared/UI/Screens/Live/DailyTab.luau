--!strict
-- Reiter "Täglich" des Logbuchs: der Kalender mit sieben Kacheln – die Kachel von heute
-- schwebt, leuchtet golden und trägt ein "Heute"-Band, abgeholte bekommen einen Haken-Stempel,
-- Tag 7 ist die große Sonderkachel. Darunter die Zeile "Heute" mit dem Abholen-Knopf; beim
-- Abholen hüpft die Kachel, Funken fliegen, die Belohnungen steigen aus der Kachel auf und
-- ploppen in der Zeile darunter auf. Ganz unten ruhige Zeilen: Freunde, Community-Geschenk
-- und Benachrichtigungen. Kein Zeitdruck: wer einen Tag verpasst, macht beim nächsten weiter.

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
local LiveController = require(Shared.Client.Controllers.LiveController)
local Medallion = require(Shared.UI.Components.Medallion)
local RewardView = require(Shared.UI.Components.RewardView)
local useApp = require(Shared.UI.Hooks.useApp)

local LiveFx = require(script.Parent.LiveFx)
local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local GAP = 8

type TileState = "Claimed" | "Ready" | "Next" | "Later"

-- Kurze Menge für die Kachel: "60" (Währungen) oder "1x" (Kapseln und anderes)
local function shortAmount(reward: RewardCore.Reward): string
	local amount = RewardCore.amount(reward)
	if reward.Kind == "Stardust" or reward.Kind == "PassPoints" or reward.Kind == "Splinters" then
		return tostring(amount)
	end
	return amount .. "x"
end

-- Eine Belohnung in der Kachel: Symbol und Menge (Stack: untereinander, für die Sonderkachel)
local function TileReward(props: {
	Reward: RewardCore.Reward,
	Size: number,
	Fade: number,
	Stack: boolean,
	LayoutOrder: number,
})
	local amount = e(Label, {
		Text = shortAmount(props.Reward),
		Font = Theme.Fonts.Heavy,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Cream,
		TextTransparency = props.Fade,
		Stroke = Theme.Colors.Outline,
		StrokeThickness = 1.5,
		AutomaticSize = if props.Stack then nil else Enum.AutomaticSize.X,
		Size = if props.Stack then UDim2.new(1, 0, 0, 20) else UDim2.fromOffset(0, props.Size),
		LayoutOrder = 2,
	})
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = if props.Stack
			then UDim2.fromOffset(props.Size + 14, props.Size + 20)
			else UDim2.new(1, 0, 0, props.Size),
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = if props.Stack
				then Enum.FillDirection.Vertical
				else Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, if props.Stack then 0 else 4),
		}),
		Symbol = e(Icon, {
			Name = RewardView.icon(props.Reward),
			Size = UDim2.fromOffset(props.Size, props.Size),
			Transparency = props.Fade,
			LayoutOrder = 1,
		}),
		Amount = amount,
	})
end

local function Tile(
	props: {
		Day: number,
		Def: DailyConfig.DayDef,
		State: TileState,
		Height: number,
		Celebrate: number?, -- Nummer der Abholung, die gerade gefeiert wird
		LayoutOrder: number,
		OnActivated: () -> (),
	}
)
	local t = useApp.useLocale()
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local state = props.State
	local special = props.Def.Special == true
	local ready = state == "Ready"
	local claimed = state == "Claimed"
	local pop = LiveFx.usePop(props.Celebrate, 0.2)

	local fade = if claimed and not props.Celebrate then 0.45 else 0
	local count = #props.Def.Rewards
	-- Platz für die Belohnungen: zwischen Tagesname oben und Fußzeile unten
	local area = props.Height - 30 - 26
	local iconSize = if special
		then math.clamp(area - 26, 30, 50)
		else math.clamp(math.floor((area - (count - 1) * 2) / count), 24, if count == 1 then 52 else 36)
	local rewards: { [string]: any } = {}
	for index, reward in props.Def.Rewards do
		rewards["R" .. index] = e(TileReward, {
			Reward = reward,
			Size = iconSize,
			Fade = fade,
			Stack = special,
			LayoutOrder = index,
		})
	end

	local footer = if claimed
		then t("daily.tile.claimed")
		elseif ready then t("daily.tile.today")
		elseif state == "Next" then t("daily.tile.tomorrow")
		else ""
	local footerColor = if claimed
		then Theme.Colors.Mint
		elseif ready then Theme.Colors.Star
		else Theme.Colors.CreamMuted

	-- heute: goldene Kachel (wie der aktive Reiter), sonst Emaille
	local top = if ready
		then Theme.Colors.StarPale
		elseif special then Theme.Colors.Violet:Lerp(Theme.Colors.EnamelLight, 0.55)
		elseif claimed then Theme.Colors.EnamelDeep
		else Theme.Colors.EnamelLight
	local bottom = if ready
		then Theme.Colors.StarWarm
		elseif special then Theme.Colors.Enamel
		else Theme.Colors.EnamelDeep

	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Active = ready,
		Selectable = false,
		BackgroundTransparency = 1,
		-- sieben Kacheln über die ganze Breite, die besondere ist doppelt so breit
		Size = if special then UDim2.new(0.25, -6, 1, 0) else UDim2.new(0.125, -7, 1, 0),
		LayoutOrder = props.LayoutOrder,
		ZIndex = if props.Celebrate then 5 elseif ready then 3 else 1,
		[React.Event.Activated] = function()
			if ready then
				props.OnActivated()
			end
		end,
	}, {
		-- Lichthof hinter der Kachel von heute
		Halo = (ready or (special and not claimed)) and e(LiveFx.Glow, {
			Color = if ready then Theme.Colors.Star else Theme.Colors.Violet,
			Size = UDim2.new(1.6, 60, 1.3, 60),
			Transparency = if ready then LiveFx.wave(clock, calm, 2.6, 0, 0.2) else 0.25,
		}),
		Face = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = if claimed and not props.Celebrate then 0.35 else 0,
			Size = UDim2.fromScale(1, 1),
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- heute: schwebt sanft auf und ab
			Position = if ready and not calm
				then clock:map(function(time: number)
					return UDim2.new(0.5, 0, 0.5, -3 + math.sin(time * 2.2) * 3)
				end)
				else UDim2.fromScale(0.5, 0.5),
			ZIndex = 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
			Shade = e("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 }),
			Scale = e("UIScale", { Scale = pop }),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = if ready
					then Theme.Colors.StarWhite
					elseif claimed then Theme.Colors.Mint
					elseif special then Theme.Colors.Violet
					else Theme.Colors.Brass,
				Thickness = if ready then 3 elseif state == "Next" or special then 2 else 1.5,
				Transparency = if ready
					then LiveFx.wave(clock, calm, 3, 0, 0.5)
					elseif state == "Next" then 0.15
					else 0.55,
			}),
			Shine = (ready or (special and not claimed)) and e(LiveFx.Shine, {
				Period = if ready then 3.2 else 5.5,
				Delay = 0.6,
				Strength = if ready then 0.3 else 0.55,
				Radius = 16,
				ZIndex = 2,
			}),
			Day = e(Label, {
				Text = string.format(t("daily.tile.day"), props.Day),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = if ready
					then Theme.Colors.TextDark
					elseif special then Theme.Colors.Violet:Lerp(Theme.Colors.Cream, 0.4)
					else Theme.Colors.BrassLight,
				TextTransparency = fade,
				Size = UDim2.new(1, 0, 0, 24),
				Position = UDim2.fromOffset(0, 8),
				ZIndex = 3,
			}),
			Rewards = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -8, 0, area),
				Position = UDim2.fromOffset(4, 31),
				ZIndex = 3,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = if special
						then Enum.FillDirection.Horizontal
						else Enum.FillDirection.Vertical,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 2),
				}),
				Lines = e(React.Fragment, nil, rewards),
			}),
			-- Fußzeile: heute als dunkles Band auf Gold, sonst ein leiser Text
			Footer = footer ~= "" and e("Frame", {
				BackgroundColor3 = Theme.Colors.Enamel,
				BackgroundTransparency = if ready then 0 else 1,
				Size = UDim2.new(1, -12, 0, 22),
				Position = UDim2.new(0.5, 0, 1, -6),
				AnchorPoint = Vector2.new(0.5, 1),
				ZIndex = 3,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Text = e(Label, {
					Text = footer,
					Font = if ready then Theme.Fonts.Display else Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = footerColor,
					ZIndex = 3,
				}),
			}),
			Stamp = claimed and e(LiveParts.Stamp, {
				Key = props.Celebrate,
				Size = 28,
				Position = UDim2.new(1, -14, 0, 14),
				ZIndex = 4,
			}),
		}),
		-- (eigener Schlüssel je Abholung: die Feier spielt jedes Mal von vorn)
		["Burst" .. (props.Celebrate or 0)] = props.Celebrate
			and e(LiveFx.Burst, { Count = 16, Distance = 120, Ring = 200, Seed = props.Day, ZIndex = 8 }),
		["Float" .. (props.Celebrate or 0)] = props.Celebrate
			and e(LiveFx.Float, { Rewards = props.Def.Rewards, Rise = 110, ZIndex = 9 }),
	})
end

-- Ruhige Zeile: Medaillon, Text, rechts ein Knopf (wenn es einen gibt)
local function QuietRow(
	props: {
		Icon: string,
		Color: Color3,
		Text: string,
		ButtonText: string?,
		Done: boolean?,
		Gift: boolean?, -- wartet ein Geschenk: Text in Messing, Symbol leuchtet
		Height: number,
		LayoutOrder: number,
		OnActivated: (() -> ())?,
	}
)
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local action = props.OnActivated
	local size = props.Height - 6
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, props.Height),
		LayoutOrder = props.LayoutOrder,
	}, {
		Glow = props.Gift and e(LiveFx.Glow, {
			Color = props.Color,
			Size = UDim2.fromOffset(size * 2, size * 2),
			Position = UDim2.new(0, size / 2, 0.5, 0),
			Transparency = LiveFx.wave(clock, calm, 2.4, 0.05, 0.3),
		}),
		Symbol = e(Medallion, {
			Icon = props.Icon,
			Accent = props.Color,
			Size = size,
			Position = UDim2.fromScale(0, 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 2,
		}),
		Check = props.Done and e(LiveParts.Stamp, {
			Size = 20,
			Position = UDim2.new(0, size - 2, 1, -8),
			ZIndex = 3,
		}),
		Text = e(Label, {
			Text = props.Text,
			Font = if props.Gift then Theme.Fonts.BodyBold else Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if props.Gift then Theme.Colors.BrassLight else Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, if action then -(size + 236) else -(size + 16), 1, 0),
			Position = UDim2.fromOffset(size + 12, 0),
		}),
		Go = action and props.ButtonText and e(Button, {
			Text = props.ButtonText,
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(212, props.Height),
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
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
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

	local compact = props.Height < 412
	local headHeight = 26
	local todayHeight = if compact then 64 else 72
	local rowHeight = if compact then 38 else 46
	local gap = if compact then 8 else 10
	-- ruhige Zeilen: Freunde, Community, (Benachrichtigungen)
	local quietRows = if state.canNotify then 3 else 2
	local quietHeight = quietRows * rowHeight + (quietRows - 1) * 2 + 12
	-- der Kalender nimmt sich, was übrig bleibt (große Kacheln auf großen Bildschirmen)
	local calendarHeight =
		math.clamp(props.Height - (headHeight + 10 + gap * 2 + todayHeight + quietHeight), 136, 186)
	local calendarTop = headHeight + 10
	local todayTop = calendarTop + calendarHeight + gap
	-- Platz, den der Inhalt braucht; ist mehr da, rutschen die ruhigen Zeilen an den unteren Rand
	local needed = todayTop + todayHeight + gap + quietHeight
	local scrolls = needed > props.Height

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
			Height = calendarHeight,
			Celebrate = if claim and claim.Day == day and not daily.CanClaim then claim.Id else nil,
			LayoutOrder = day,
			OnActivated = LiveController.claimDaily,
		})
	end

	-- Zeile unter dem Kalender: was es heute gibt, was gerade kam oder was morgen wartet
	local shown = DailyConfig.Days[daily.Next]
	local infoLabel = t(if daily.CanClaim then "daily.info.today" else "daily.info.tomorrow")
	local infoRewards = if shown then shown.Rewards else {}
	local got = claim ~= nil and not daily.CanClaim
	if claim and got then
		infoLabel = t("daily.info.got")
		infoRewards = claim.Rewards
	end

	local friendText = t(if social.FriendToday then "social.friend.done" else "social.friend.hint")
	if social.Invited > 0 then
		friendText ..= "  " .. string.format(t("social.invite.count"), social.Invited, social.InvitedMax)
	end
	local width = if scrolls then UDim2.new(1, -8, 0, 0) else UDim2.fromScale(1, 0)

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
			Size = UDim2.new(1, -240, 0, headHeight),
		}),
		-- Tage in Folge: kleine Pille mit Flamme
		Streak = daily.Streak >= 2 and e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, headHeight + 2),
			Position = UDim2.new(1, if scrolls then -8 else 0, 0, -1),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.StarWarm, Thickness = 1.5, Transparency = 0.3 }),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 12) }),
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 4),
			}),
			Flame = e(Icon, { Name = "Fire", Size = UDim2.fromOffset(24, 24), LayoutOrder = 1 }),
			Text = e(Label, {
				Text = string.format(t(Locale.countKey("daily.streak", daily.Streak)), daily.Streak),
				Font = Theme.Fonts.BodyBold,
				TextColor3 = Theme.Colors.BrassLight,
				TextSize = Theme.TextSize.Tiny + 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
		Calendar = e("Frame", {
			BackgroundTransparency = 1,
			Size = width + UDim2.fromOffset(0, calendarHeight),
			Position = UDim2.fromOffset(0, calendarTop),
			-- über den Nachbarn: die Funken der Feier fliegen über den Kalender hinaus
			ZIndex = 3,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, GAP),
			}),
			Tiles = e(React.Fragment, nil, tiles),
		}),
		Today = e(LiveParts.Card, {
			State = if daily.CanClaim then "Ready" else "Open",
			Accent = Theme.Colors.Star,
			Size = width + UDim2.fromOffset(0, todayHeight),
			Position = UDim2.fromOffset(0, todayTop),
			ZIndex = 2,
		}, {
			Glow = e(LiveFx.Glow, {
				Color = Theme.Colors.Star,
				Size = UDim2.fromOffset(todayHeight * 2, todayHeight * 2),
				Position = UDim2.new(0, 12 + (todayHeight - 16) / 2, 0.5, 0),
				Transparency = if daily.CanClaim then LiveFx.wave(clock, calm, 2.4, 0, 0.2) else 0.45,
			}),
			Gift = e(Icon, {
				Name = if got then "Check" else "Gift",
				Color = Theme.Colors.Mint,
				Tint = got,
				Size = UDim2.fromOffset(todayHeight - 16, todayHeight - 16),
				Position = UDim2.new(0, 12, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				Rotation = if daily.CanClaim and not calm
					then clock:map(function(time: number)
						return math.sin(time * 3) * 6
					end)
					else 0,
				ZIndex = 2,
			}),
			Label = e(Label, {
				Text = infoLabel,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small + 1,
				TextColor3 = if daily.CanClaim then Theme.Colors.StarPale else Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0, 110, 1, 0),
				Position = UDim2.fromOffset(todayHeight + 4, 0),
			}),
			-- höchstens zwei Belohnungen je Zeile: lange Namen passen so auch neben den Knopf
			-- (eigener Schlüssel je Abholung: "Bekommen" ploppt jedes Mal neu auf)
			["Rewards" .. (if got and claim then claim.Id else 0)] = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -(todayHeight + 118 + 262), 1, 0),
				Position = UDim2.fromOffset(todayHeight + 116, 0),
			}, {
				Layout = e("UIListLayout", {
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 4),
				}),
				First = e(LiveParts.RewardRow, {
					Rewards = table.move(infoRewards, 1, 2, 1, {}),
					Pop = got,
					Size = UDim2.new(1, 0, 0, if #infoRewards > 2 then 30 else 34),
					LayoutOrder = 1,
				}),
				Second = #infoRewards > 2 and e(LiveParts.RewardRow, {
					Rewards = table.move(infoRewards, 3, #infoRewards, 1, {}),
					Pop = got,
					Size = UDim2.new(1, 0, 0, 30),
					LayoutOrder = 2,
				}),
			}),
			Claim = daily.CanClaim and e(LiveParts.ClaimButton, {
				Text = t("live.claim"),
				Icon = "Gift",
				Size = UDim2.fromOffset(236, todayHeight - 14),
				Position = UDim2.new(1, -10, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				AutoSelect = true,
				ZIndex = 3,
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
				Position = UDim2.new(1, -14, 0, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		}),
		-- Freunde, Community und Benachrichtigungen: leise Angebote, nichts drängt sich auf
		Quiet = e(Common.Well, {
			Size = width + UDim2.fromOffset(0, quietHeight),
			Position = UDim2.fromOffset(0, math.max(needed, props.Height) - quietHeight),
			Color = Theme.Colors.Pink,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 8),
				PaddingTop = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 6),
			}),
			Layout = e("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
			Friends = e(QuietRow, {
				Icon = "Friends",
				Color = Theme.Colors.Pink,
				Text = friendText,
				ButtonText = t("social.invite.button"),
				Done = social.FriendToday,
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
				Done = social.Community,
				Gift = not social.Community,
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
