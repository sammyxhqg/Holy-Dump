--!strict
-- Sternenpass: die Stufenleiste der laufenden Saison. Zwei Reihen (kostenlos / Premium),
-- dazwischen die Stufen mit dem Fortschritt; darunter die gewählte Belohnung groß (in 3D, wo
-- es ein Modell gibt) und die ruhige Erklärung zur Premium-Spur.
--
-- Die Leiste baut nur die Spalten, die gerade zu sehen sind (50 Stufen x 2 Karten wären auf
-- dem Handy zu viel auf einmal). Abgeholt wird auf dem Server (PassService); das Kauf-Fenster
-- für Premium öffnet Roblox erst nach einem Klick auf den Knopf hier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Config = require(Shared.Config.Pass)
local PassCore = require(Shared.Gameplay.PassCore)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Shop = require(Shared.Config.Shop)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local Pressable = require(Shared.UI.Components.Pressable)
local RewardView = require(Shared.UI.Components.RewardView)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local PassController = require(Shared.Client.Controllers.PassController)
local ShopController = require(Shared.Client.Controllers.ShopController)

local e = React.createElement

local WIDTH = 1120
local HEIGHT = 640
local HEAD = 58
local COLUMN = 104 -- Breite einer Stufe
local GAP = 6
local STEP = COLUMN + GAP
local RAIL = 38 -- Streifen mit den Stufennummern zwischen den beiden Reihen
local LABELS = 104 -- Spalte mit "Kostenlos" / "Premium" links
local SCROLLBAR = 12

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

type Focus = { Tier: number, Track: PassCore.Track }

type CellState = "Locked" | "Ready" | "Claimed" | "Premium"

-- Zustand einer Karte: abgeholt, abholbar, noch nicht erreicht oder (Premium-Spur ohne Premium)
local function cellState(pass: PassCore.Pass, tier: number, track: PassCore.Track): CellState
	if PassCore.isClaimed(pass, tier, track) then
		return "Claimed"
	elseif track == "Paid" and not pass.Premium then
		return "Premium"
	elseif tier <= PassCore.tier(pass.Points) then
		return "Ready"
	end
	return "Locked"
end

-- Kurzer Text unten auf der Karte: Menge oder Art
local function cellText(reward: RewardCore.Reward, t: (key: string) -> string): string
	local amount = RewardCore.amount(reward)
	if reward.Kind == "Stardust" or reward.Kind == "Splinters" or reward.Kind == "PassPoints" then
		return tostring(amount)
	end
	local kind = RewardView.kind(reward, t)
	return if amount > 1 then `{amount}x {kind}` else kind
end

local function Cell(props: {
	Reward: RewardCore.Reward,
	State: CellState,
	Paid: boolean,
	Active: boolean,
	Height: number,
	Position: UDim2,
	AutoSelect: boolean?,
	OnFocus: () -> (),
})
	local t = useApp.useLocale()
	local press = Pressable.usePressable({ OnActivated = props.OnFocus, AutoSelect = props.AutoSelect })
	-- Gamepad: die Auswahl wandert mit, die Vorschau unten zeigt sie sofort
	local selected = press.selected
	local onFocus = props.OnFocus
	React.useEffect(function()
		if selected then
			onFocus()
		end
	end, { selected })

	local ready = props.State == "Ready"
	local claimed = props.State == "Claimed"
	local dim = props.State == "Locked" or props.State == "Premium"
	local accent = if props.Paid then Theme.Colors.Violet else Theme.Colors.Brass
	local rim = if press.selected or props.Active
		then Theme.Colors.Cream
		elseif ready then Theme.Colors.Star
		else accent
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if ready then Theme.Colors.EnamelLight else Theme.Colors.EnamelDeep,
		BackgroundTransparency = if dim then 0.45 else 0.05,
		Size = UDim2.fromOffset(COLUMN, props.Height),
		Position = props.Position,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	local icon = math.min(58, props.Height - 38)
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = rim,
			Thickness = if props.Active or press.selected then 3 else 2,
			Transparency = if props.Active or ready or press.hovered then 0 else 0.55,
		}),
		-- vollfarbiges Symbol auf einem Lichthof in der Leitfarbe der Belohnung
		Symbol = e(IconStage, {
			Name = RewardView.icon(props.Reward),
			Shape = "Bare",
			Accent = RewardView.color(props.Reward),
			Lit = ready,
			Dim = dim or claimed,
			IconScale = 0.9,
			Size = UDim2.fromOffset(icon, icon),
			Position = UDim2.new(0.5, 0, 0, 4),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
		-- Farbtupfer: verrät bei Kosmetik schon in der Leiste die Farbe
		Dot = props.Reward.Kind == "Cosmetic" and e("Frame", {
			BackgroundColor3 = RewardView.color(props.Reward),
			BackgroundTransparency = if dim or claimed then 0.4 else 0,
			Size = UDim2.fromOffset(14, 14),
			Position = UDim2.fromOffset(8, 8),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.NightDeep, Thickness = 1.5 }),
		}),
		Lock = props.State == "Premium" and e(Icon, {
			Name = "Lock",
			Size = UDim2.fromOffset(24, 24),
			Position = UDim2.new(1, -4, 0, 4),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Text = e(Label, {
			Text = if claimed
				then t("pass.cell.claimed")
				elseif ready then t("pass.cell.ready")
				else cellText(props.Reward, t),
			Font = Theme.Fonts.Heavy,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = if claimed
				then Theme.Colors.Mint
				elseif ready then Theme.Colors.Star
				else Theme.Colors.Cream,
			TextTransparency = if dim then 0.35 else 0,
			Size = UDim2.new(1, -8, 0, 20),
			Position = UDim2.new(0.5, 0, 1, -6),
			AnchorPoint = Vector2.new(0.5, 1),
		}),
	})
end

-- Die Stufenleiste: scrollt waagerecht, baut nur sichtbare Spalten
local function Track(props: {
	Tiers: { Config.Tier },
	Pass: PassCore.Pass,
	Focus: Focus,
	CellHeight: number,
	OnFocus: (focus: Focus) -> (),
})
	local scale = useViewport.useUIScale()
	local ref = React.useRef(nil :: ScrollingFrame?)
	local width, setWidth = React.useState(0)
	local first, setFirst = React.useState(0)

	local count = #props.Tiers
	local reached = PassCore.tier(props.Pass.Points)
	local inTier, perTier = PassCore.progress(props.Pass.Points)
	local total = count * STEP - GAP
	local railY = props.CellHeight
	local paidY = props.CellHeight + RAIL

	-- beim Öffnen zur aktuellen Stufe springen
	React.useEffect(function()
		local thread = task.delay(0.05, function()
			local frame = ref.current
			if frame then
				frame.CanvasPosition = Vector2.new(math.max(0, reached - 2) * STEP * scale, 0)
			end
		end)
		return function()
			task.cancel(thread)
		end
	end, {})

	local children: { [string]: any } = {}
	-- Schiene mit Fortschritt: bis zur Mitte der erreichten Stufe, dazu der Anteil der laufenden
	local fill = if reached >= count
		then total
		else math.max(0, reached - 0.5) * STEP + (inTier / perTier) * STEP * (if reached == 0
			then 0.5
			else 1)
	children.Rail = e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(total, 8),
		Position = UDim2.fromOffset(0, railY + RAIL / 2),
		AnchorPoint = Vector2.new(0, 0.5),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Fill = e("Frame", {
			BackgroundColor3 = Theme.Colors.Star,
			BorderSizePixel = 0,
			Size = UDim2.new(0, math.clamp(fill, 0, total), 1, 0),
		}, { Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }) }),
	})

	local visible = if width > 0 then math.ceil(width / STEP) + 2 else 0
	for tier = math.max(1, first), math.min(count, first + visible) do
		local x = (tier - 1) * STEP
		local entry = props.Tiers[tier]
		local got = tier <= reached
		children["Free" .. tier] = e(Cell, {
			Reward = entry.Free,
			State = cellState(props.Pass, tier, "Free"),
			Paid = false,
			Active = props.Focus.Tier == tier and props.Focus.Track == "Free",
			Height = props.CellHeight,
			Position = UDim2.fromOffset(x, 0),
			AutoSelect = props.Focus.Tier == tier and props.Focus.Track == "Free",
			OnFocus = function()
				props.OnFocus({ Tier = tier, Track = "Free" })
			end,
		})
		children["Paid" .. tier] = e(Cell, {
			Reward = entry.Paid,
			State = cellState(props.Pass, tier, "Paid"),
			Paid = true,
			Active = props.Focus.Tier == tier and props.Focus.Track == "Paid",
			Height = props.CellHeight,
			Position = UDim2.fromOffset(x, paidY),
			OnFocus = function()
				props.OnFocus({ Tier = tier, Track = "Paid" })
			end,
		})
		children["Number" .. tier] = e("Frame", {
			BackgroundColor3 = if got then Theme.Colors.Star else Theme.Colors.EnamelDeep,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.fromOffset(x + COLUMN / 2, railY + RAIL / 2),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = if got then Theme.Colors.StarShadow else Theme.Colors.Brass,
				Thickness = 2,
				Transparency = if got then 0 else 0.5,
			}),
			Text = e(Label, {
				Text = tostring(tier),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = if got then Theme.Colors.TextDark else Theme.Colors.CreamMuted,
			}),
		})
	end

	return e("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -LABELS, 1, 0),
		Position = UDim2.fromOffset(LABELS, 0),
		CanvasSize = UDim2.fromOffset(total + 4, 0),
		ScrollingDirection = Enum.ScrollingDirection.X,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Theme.Colors.Brass,
		ScrollBarImageTransparency = 0.3,
		Selectable = false,
		ref = ref,
		-- AbsoluteSize und CanvasPosition kommen in Pixeln, die Leiste rechnet in skalierten Einheiten
		[React.Change.AbsoluteSize] = function(frame: ScrollingFrame)
			local new = math.floor(frame.AbsoluteSize.X / scale)
			setWidth(function(old: number)
				return if new == old then old else new
			end)
		end,
		[React.Change.CanvasPosition] = function(frame: ScrollingFrame)
			local column = math.floor(frame.CanvasPosition.X / scale / STEP)
			setFirst(function(old: number)
				return if column == old then old else column
			end)
		end,
	}, children)
end

-- Text "Endet am 10.01.2027 · noch 12 Tage"
local function endsText(t: (key: string) -> string, ends: number, now: number): string
	local left = math.max(0, ends - now)
	-- (die Saison endet um 0:00 Uhr UTC: der letzte Tag ist der davor)
	local date = os.date("!" .. t("pass.dateFormat"), math.max(0, ends - 1)) :: string
	if left >= 86400 then
		local days = math.ceil(left / 86400)
		return string.format(t(Locale.countKey("pass.ends.days", days)), date, days)
	end
	return string.format(t("pass.ends.hours"), date, math.max(1, math.ceil(left / 3600)))
end

local function PassMenu(props: Props)
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	local state: PassController.State = useStore(PassController.Store, function(value: PassController.State)
		return value
	end)
	local shop: ShopController.State = useStore(ShopController.Store, function(value: ShopController.State)
		return value
	end)
	local chosen, setChosen = React.useState(nil :: Focus?)

	React.useEffect(function()
		if props.Visible then
			PassController.sync()
			ShopController.open(false)
			setChosen(nil)
		end
	end, { props.Visible })

	local pass = PassController.pass(state)
	local tiers = PassCore.tiers(state.season)
	local reached = PassCore.tier(state.points)
	local inTier, perTier = PassCore.progress(state.points)
	local claimable = PassCore.claimable(pass)

	-- Platz: auf flachen Bildschirmen (Handy quer) werden die Karten niedriger
	local inner = math.min(HEIGHT, canvas.Y - Theme.Spacing.L * 2) - 126
	local cellHeight = if inner < 500 then 76 else 96
	local trackHeight = cellHeight * 2 + RAIL + SCROLLBAR
	local bottomY = HEAD + 8 + trackHeight + 8

	-- Gezeigte Belohnung: die gewählte – sonst die erste abholbare, sonst die nächste Stufe
	local focus: Focus = chosen
		or (if claimable[1] then { Tier = claimable[1].Tier, Track = claimable[1].Track } else nil)
		or { Tier = math.clamp(reached + 1, 1, Config.Tiers), Track = "Free" }
	local reward = if tiers then PassCore.reward(state.season, focus.Tier, focus.Track) else nil
	local focusState: CellState = cellState(pass, focus.Tier, focus.Track)

	local premiumDef = Shop.Products[Config.PremiumProduct]
	local premiumPrice = shop.prices["Product:" .. Config.PremiumProduct]
	local now = ShopController.now()

	local body: any
	if not state.loaded then
		body = e(Common.Text, {
			Text = t("pass.loading"),
			Color = Theme.Colors.CreamMuted,
			Size = UDim2.fromScale(1, 1),
		})
	elseif not tiers or not reward then
		-- Zwischensaison
		body = e(Common.Text, {
			Text = t("pass.none"),
			Color = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -80, 1, 0),
			Position = UDim2.fromOffset(40, 0),
		})
	else
		local slot = RewardView.slot(reward)
		local worn = slot ~= nil and shop.selected[slot] == reward.Id
		local missing = math.max(0, focus.Tier * Config.PointsPerTier - state.points)
		local statusText = if focusState == "Claimed"
			then t("pass.state.claimed")
			elseif focusState == "Ready" then t("pass.state.ready")
			elseif focusState == "Premium" then t("pass.state.premium")
			else string.format(t("pass.state.locked"), missing)

		body = e(React.Fragment, nil, {
			Head = e("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, HEAD) }, {
				Season = e(Label, {
					Text = t("season." .. state.season),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					TextColor3 = Theme.Colors.BrassLight,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.fromOffset(300, 30),
				}),
				Ends = e(Common.Text, {
					Text = endsText(t, state.ends, now),
					Color = Theme.Colors.CreamMuted,
					TextSize = Theme.TextSize.Tiny + 1,
					Left = true,
					Size = UDim2.fromOffset(300, 22),
					Position = UDim2.fromOffset(0, 32),
				}),
				Progress = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -580, 1, 0),
					Position = UDim2.fromOffset(310, 0),
				}, {
					Tier = e(Label, {
						Text = string.format(t("pass.tier"), reached),
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.Body,
						TextColor3 = Theme.Colors.Star,
						XAlignment = Enum.TextXAlignment.Left,
						Size = UDim2.new(0.5, 0, 0, 30),
					}),
					Points = e(Label, {
						Text = if reached >= Config.Tiers
							then t("pass.complete")
							else string.format(t("pass.points"), inTier, perTier),
						Font = Theme.Fonts.BodyBold,
						TextSize = Theme.TextSize.Tiny + 1,
						TextColor3 = Theme.Colors.CreamMuted,
						XAlignment = Enum.TextXAlignment.Right,
						Size = UDim2.new(0.5, 0, 0, 30),
						Position = UDim2.fromScale(0.5, 0),
					}),
					Bar = e("Frame", {
						BackgroundColor3 = Theme.Colors.NightDeep,
						Size = UDim2.new(1, 0, 0, 14),
						Position = UDim2.fromOffset(0, 36),
					}, {
						Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
						Fill = e("Frame", {
							BackgroundColor3 = Theme.Colors.Star,
							BorderSizePixel = 0,
							Size = UDim2.fromScale(math.clamp(inTier / perTier, 0.02, 1), 1),
						}, { Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }) }),
					}),
				}),
				All = #claimable > 0 and e(Button, {
					Text = string.format(t("pass.claimAll"), #claimable),
					Variant = "Primary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(250, 54),
					Position = UDim2.fromScale(1, 0),
					AnchorPoint = Vector2.new(1, 0),
					Sound = "Open",
					OnActivated = PassController.claimAll,
				}),
			}),

			Rows = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, trackHeight),
				Position = UDim2.fromOffset(0, HEAD + 8),
			}, {
				Free = e(Common.Text, {
					Text = t("pass.track.free"),
					Font = Theme.Fonts.Display,
					Color = Theme.Colors.Brass,
					TextSize = Theme.TextSize.Small,
					Left = true,
					Size = UDim2.fromOffset(LABELS - 8, cellHeight),
				}),
				Paid = e(Common.Text, {
					Text = t("pass.track.paid"),
					Font = Theme.Fonts.Display,
					Color = Theme.Colors.Violet,
					TextSize = Theme.TextSize.Small,
					Left = true,
					Size = UDim2.fromOffset(LABELS - 8, cellHeight - 22),
					Position = UDim2.fromOffset(0, cellHeight + RAIL),
				}),
				PaidState = e(Common.Text, {
					Text = t(if state.premium then "pass.premium.active" else "pass.premium.locked"),
					Font = Theme.Fonts.BodyBold,
					Color = if state.premium then Theme.Colors.Mint else Theme.Colors.CreamMuted,
					TextSize = Theme.TextSize.Tiny,
					Left = true,
					Size = UDim2.fromOffset(LABELS - 8, 20),
					Position = UDim2.fromOffset(0, cellHeight * 2 + RAIL - 24),
				}),
				Track = e(Track, {
					Tiers = tiers,
					Pass = pass,
					Focus = focus,
					CellHeight = cellHeight,
					OnFocus = setChosen,
				}),
			}),

			Detail = e(Common.Well, {
				Size = UDim2.new(0.58, -7, 1, -bottomY),
				Position = UDim2.fromOffset(0, bottomY),
				Color = RewardView.color(reward),
			}, {
				View = e(RewardView.View, {
					Reward = reward,
					Spin = true,
					Size = UDim2.new(0, 150, 1, -20),
					Position = UDim2.fromOffset(12, 10),
				}),
				Where = e(Common.Text, {
					Text = string.format(
						t("pass.detail.where"),
						focus.Tier,
						t(if focus.Track == "Paid" then "pass.track.paid" else "pass.track.free")
					),
					Color = Theme.Colors.CreamMuted,
					TextSize = Theme.TextSize.Tiny + 1,
					Left = true,
					Size = UDim2.new(1, -190, 0, 20),
					Position = UDim2.fromOffset(176, 10),
				}),
				Name = e(Label, {
					Text = RewardView.name(reward, t),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.H3,
					TextColor3 = Theme.Colors.Cream,
					XAlignment = Enum.TextXAlignment.Left,
					Wrapped = true,
					Size = UDim2.new(1, -190, 0, 56),
					Position = UDim2.fromOffset(176, 30),
				}),
				Kind = e(Common.Text, {
					Text = RewardView.kind(reward, t) .. "  ·  " .. statusText,
					Font = Theme.Fonts.BodyBold,
					Color = if focusState == "Ready"
						then Theme.Colors.Star
						elseif focusState == "Claimed" then Theme.Colors.Mint
						else Theme.Colors.CreamMuted,
					TextSize = Theme.TextSize.Tiny + 1,
					Left = true,
					Wrapped = true,
					Size = UDim2.new(1, -190, 0, 40),
					Position = UDim2.fromOffset(176, 88),
				}),
				Claim = focusState == "Ready" and e(Button, {
					Text = t("pass.claim"),
					Variant = "Primary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(210, 52),
					Position = UDim2.new(0, 176, 1, -10),
					AnchorPoint = Vector2.new(0, 1),
					Sound = "Open",
					OnActivated = function()
						PassController.claim(focus.Tier, focus.Track)
					end,
				}),
				Wear = focusState == "Claimed" and slot ~= nil and e(Button, {
					Text = t(if worn then "shop.unwear" else "shop.wear"),
					Variant = "Secondary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(210, 52),
					Position = UDim2.new(0, 176, 1, -10),
					AnchorPoint = Vector2.new(0, 1),
					OnActivated = function()
						ShopController.wear(slot :: string, if worn then "" else reward.Id or "")
					end,
				}),
			}),

			Premium = e(Common.Well, {
				Size = UDim2.new(0.42, -7, 1, -bottomY),
				Position = UDim2.new(1, 0, 0, bottomY),
				AnchorPoint = Vector2.new(1, 0),
				Color = Theme.Colors.Violet,
			}, {
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, 16),
					PaddingRight = UDim.new(0, 16),
					PaddingTop = UDim.new(0, 10),
					PaddingBottom = UDim.new(0, 10),
				}),
				Title = e(Common.Text, {
					Text = t("pass.premium.title"),
					Font = Theme.Fonts.Display,
					Color = Theme.Colors.Violet,
					Left = true,
					Size = UDim2.new(1, 0, 0, 26),
				}),
				Info = e(Common.Text, {
					Text = t(if state.premium then "pass.premium.thanks" else "pass.premium.info"),
					Color = Theme.Colors.Cream,
					TextSize = Theme.TextSize.Tiny + 1,
					Left = true,
					Wrapped = true,
					Size = UDim2.new(1, 0, 1, -112),
					Position = UDim2.fromOffset(0, 28),
				}),
				Buy = not state.premium and premiumDef ~= nil and premiumDef.Id ~= 0 and e(Button, {
					-- der Preis steht dabei, sobald Roblox ihn geliefert hat
					Text = if premiumPrice
						then string.format(t("pass.premium.buyPrice"), premiumPrice)
						else t("pass.premium.buy"),
					Variant = "Secondary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.new(1, 0, 0, 52),
					Position = UDim2.new(0, 0, 1, -26),
					AnchorPoint = Vector2.new(0, 1),
					OnActivated = PassController.buyPremium,
				}),
				Soon = not state.premium and (premiumDef == nil or premiumDef.Id == 0) and e(Common.Text, {
					Text = t("shop.soon"),
					Color = Theme.Colors.CreamMuted,
					TextSize = Theme.TextSize.Tiny + 1,
					Left = true,
					Size = UDim2.new(1, 0, 0, 52),
					Position = UDim2.new(0, 0, 1, -26),
					AnchorPoint = Vector2.new(0, 1),
				}),
				Fair = e(Common.Text, {
					Text = t("shop.fair"),
					Color = Theme.Colors.CreamMuted,
					TextSize = Theme.TextSize.Tiny,
					Left = true,
					Size = UDim2.new(1, 0, 0, 20),
					Position = UDim2.fromScale(0, 1),
					AnchorPoint = Vector2.new(0, 1),
				}),
			}),
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("pass.title"),
		Accent = Theme.Colors.Violet,
		Width = WIDTH,
		Height = HEIGHT,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Body = body,
	})
end

return PassMenu
