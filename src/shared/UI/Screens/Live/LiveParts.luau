--!strict
-- Bausteine des Logbuchs (tägliche Belohnung, Aufgaben, Erfolge, Codes): Reiter mit Zähler,
-- leuchtender Fortschrittsbalken, Karte je Zustand (abholbar leuchtet), Abholen-Knopf mit
-- Glanz, Stempel "abgeholt", Kopfzeile eines Bereichs, Belohnungen in einer Reihe, Zeit bis
-- zum Wechsel. Bewegung kommt aus LiveFx (eine Uhr, ruhig bei "Bewegung reduzieren").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Pressable = require(Shared.UI.Components.Pressable)
local RewardChip = require(Shared.UI.Components.RewardChip)
local useMotion = require(Shared.UI.Hooks.useMotion)

local LiveFx = require(script.Parent.LiveFx)

local e = React.createElement

local LiveParts = {}

export type CardState = "Ready" | "Open" | "Done" | "Worn" | "Locked"

---------------------------------------------------------------------------
-- Fortschritt
---------------------------------------------------------------------------

-- Fortschrittsbalken: füllt sich beim Erscheinen weich bis Value / Goal, mit Verlauf,
-- Glanzkante oben, leuchtendem Kopf und einem Schimmer, der ab und zu durchläuft
function LiveParts.Bar(props: {
	Value: number,
	Goal: number,
	Color: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
})
	local calm = LiveFx.useCalm()
	local mounted = useMotion.useMounted()
	local share = if props.Goal > 0 then math.clamp(props.Value / props.Goal, 0, 1) else 0
	local fill = useMotion.useAnimatedValue(if mounted or calm then share else 0, Theme.Motion.Slide)
	local color = props.Color or Theme.Colors.Star
	local bright = color:Lerp(Color3.new(1, 1, 1), 0.45)
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.1,
		Size = props.Size or UDim2.new(1, 0, 0, 12),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = color,
			Thickness = 1,
			Transparency = 0.65,
		}),
		Fill = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Visible = share > 0,
			ClipsDescendants = false,
			Size = fill:map(function(value: number)
				return UDim2.fromScale(math.clamp(value, 0.04, 1), 1)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Shade = e("UIGradient", {
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, bright),
					ColorSequenceKeypoint.new(0.45, color),
					ColorSequenceKeypoint.new(1, Theme.shadowOf(color)),
				}),
				Rotation = 90,
			}),
			Sheen = e(
				LiveFx.Shine,
				{ Period = 4.2, Delay = 1.2, Duration = 1.1, Strength = 0.35, Radius = 99 }
			),
			-- leuchtender Kopf am Ende der Füllung
			Head = share < 1 and e(LiveFx.Glow, {
				Color = bright,
				Size = UDim2.new(0, 34, 2.6, 0),
				Position = UDim2.fromScale(1, 0.5),
				Transparency = 0.35,
				ZIndex = 2,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Belohnungen
---------------------------------------------------------------------------

-- Eine Pille, die beim Erscheinen nacheinander aufploppt (Pop in RewardRow)
local function PopChip(props: { Reward: RewardCore.Reward, Compact: boolean?, Dim: boolean?, Index: number })
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local start = LiveFx.useStart()
	return e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.new(),
		LayoutOrder = props.Index,
	}, {
		Scale = not calm and e("UIScale", {
			Scale = clock:map(function(t: number)
				local a = LiveFx.span(t, start + 0.1 + (props.Index - 1) * 0.12, 0.4)
				return 0.01 + 0.99 * LiveFx.ease(a, Enum.EasingStyle.Back)
			end),
		}),
		Chip = e(RewardChip, { Reward = props.Reward, Compact = props.Compact, Dim = props.Dim }),
	})
end

-- Belohnungen nebeneinander (Compact: nur Symbol und Menge; Pop: ploppen nacheinander auf)
function LiveParts.RewardRow(
	props: {
		Rewards: { RewardCore.Reward },
		Compact: boolean?,
		Dim: boolean?,
		Pop: boolean?,
		Auto: boolean?, -- so breit wie die Pillen (in einer Zeile mit anderem)
		Align: Enum.HorizontalAlignment?,
		Vertical: boolean?, -- untereinander statt nebeneinander
		Size: UDim2?,
		Position: UDim2?,
		AnchorPoint: Vector2?,
		LayoutOrder: number?,
		ZIndex: number?,
	}
)
	local chips: { [string]: any } = {}
	for index, reward in props.Rewards do
		chips["Reward" .. index] = if props.Pop
			then e(PopChip, { Reward = reward, Compact = props.Compact, Dim = props.Dim, Index = index })
			else e(RewardChip, {
				Reward = reward,
				Compact = props.Compact,
				Dim = props.Dim,
				LayoutOrder = index,
			})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, 34),
		AutomaticSize = if props.Auto then Enum.AutomaticSize.X else nil,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = if props.Vertical
				then Enum.FillDirection.Vertical
				else Enum.FillDirection.Horizontal,
			HorizontalAlignment = props.Align or Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Chips = e(React.Fragment, nil, chips),
	})
end

---------------------------------------------------------------------------
-- Reiter
---------------------------------------------------------------------------

-- Roter Zähler: so viel wartet dort aufs Abholen (atmet sanft)
function LiveParts.CountDot(
	props: { Count: number, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number? }
)
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	if props.Count <= 0 then
		return nil
	end
	local zIndex = props.ZIndex or 4
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Danger,
		Size = UDim2.fromOffset(24, 24),
		Position = props.Position or UDim2.new(1, 6, 0, -8),
		AnchorPoint = props.AnchorPoint or Vector2.new(1, 0),
		ZIndex = zIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.EnamelDeep, Thickness = 2 }),
		Scale = e("UIScale", { Scale = LiveFx.wave(clock, calm, 4, 0.94, 1.08) }),
		Text = e(Label, {
			Text = tostring(math.min(props.Count, 99)),
			Font = Theme.Fonts.Heavy,
			TextSize = 14,
			TextColor3 = Theme.Colors.StarWhite,
			ZIndex = zIndex,
		}),
	})
end

-- Reiter oben im Logbuch: Symbol und Name; der aktive leuchtet golden
function LiveParts.Tab(props: {
	Text: string,
	Icon: string?,
	Active: boolean,
	Count: number,
	Width: number,
	Height: number?,
	LayoutOrder: number,
	OnActivated: () -> (),
})
	local press = Pressable.usePressable({ OnActivated = props.OnActivated })
	local height = props.Height or 46
	local active = props.Active
	local lift = useMotion.useAnimatedValue(if active then 1 else 0, Theme.Motion.Pop)
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(props.Width, height),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, height / 2) }),
		Fill = if active
			then LiveFx.gold()
			else e("UIGradient", {
				Color = ColorSequence.new(
					if press.hovered then Theme.Colors.NightLift else Theme.Colors.EnamelLight,
					Theme.Colors.EnamelDeep
				),
				Rotation = 90,
			}),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected
				then Theme.Colors.Cream
				elseif active then Theme.Colors.StarShadow
				else Theme.Colors.Brass,
			Thickness = if press.selected then 3 else 2,
			Transparency = if active or press.selected or press.hovered then 0 else 0.5,
		}),
		Scale = e("UIScale", {
			Scale = lift:map(function(value: number)
				return 1 + value * 0.04
			end),
		}),
		Shine = active and e(LiveFx.Shine, { Period = 5, Delay = 0.3, Strength = 0.4, Radius = height / 2 }),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 4,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Symbol = props.Icon and e(Icon, {
				Name = props.Icon,
				Size = UDim2.fromOffset(height - 6, height - 6),
				LayoutOrder = 1,
				ZIndex = 4,
			}),
			Text = e(Label, {
				Text = props.Text,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small + 1,
				TextColor3 = if active then Theme.Colors.TextDark else Theme.Colors.Cream,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
				ZIndex = 4,
			}),
		}),
		Dot = e(LiveParts.CountDot, { Count = props.Count, ZIndex = 5 }),
	})
end

---------------------------------------------------------------------------
-- Karten
---------------------------------------------------------------------------

-- Hintergrund einer Zeile oder Karte je Zustand:
--   Ready  abholbar: goldener Hauch, Rand pulsiert, weicher Schein
--   Open   noch offen: Emaille
--   Done   abgeholt: blass
--   Worn   getragen (Abzeichen): goldener Rand, ruhig
--   Locked noch nicht erreicht (Erfolge): dunkler, leiser Rand
function LiveParts.Card(props: {
	State: CardState,
	Accent: Color3?,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
	Radius: number?,
	Scale: any?,
	children: any?,
})
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local state = props.State
	local accent = props.Accent or Theme.Colors.Brass
	local radius = props.Radius or 16
	local top = if state == "Ready"
		then Theme.Colors.NightLift:Lerp(Theme.Colors.Violet, 0.3)
		elseif state == "Worn" then Theme.Colors.NightLift:Lerp(Theme.Colors.Star, 0.1)
		elseif state == "Done" or state == "Locked" then Theme.Colors.EnamelDeep
		else accent:Lerp(Theme.Colors.EnamelLight, 0.82)
	local bottom = if state == "Done" or state == "Locked"
		then Theme.Colors.EnamelDeep
		else Theme.Colors.EnamelDeep:Lerp(Theme.Colors.Enamel, 0.5)
	return e("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = if state == "Done" then 0.45 elseif state == "Locked" then 0.25 else 0.02,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, radius) }),
		Shade = e("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 }),
		Scale = props.Scale and e("UIScale", { Scale = props.Scale }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if state == "Ready" or state == "Worn"
				then Theme.Colors.Star
				elseif state == "Done" then Theme.Colors.Mint
				elseif state == "Locked" then Theme.Colors.Brass
				else accent,
			Thickness = if state == "Ready" then 2.5 elseif state == "Worn" then 2.5 else 1.5,
			Transparency = if state == "Ready"
				then LiveFx.wave(clock, calm, 3.2, 0, 0.45)
				elseif state == "Worn" then 0.05
				elseif state == "Done" then 0.6
				elseif state == "Locked" then 0.75
				else 0.45,
		}),
		Content = e(React.Fragment, nil, props.children),
	})
end

-- Abholen-Knopf: Messing mit Glanz, der regelmäßig darüberstreicht, und sanftem Atmen
function LiveParts.ClaimButton(props: {
	Text: string,
	Icon: string?,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	AutoSelect: boolean?,
	LayoutOrder: number?,
	ZIndex: number?,
	OnActivated: () -> (),
})
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Breath = e("UIScale", { Scale = LiveFx.wave(clock, calm, 3.2, 0.98, 1.03) }),
		Glow = e(LiveFx.Glow, {
			Color = Theme.Colors.Star,
			Size = UDim2.new(1, 50, 1, 40),
			Transparency = LiveFx.wave(clock, calm, 3.2, 0, 0.3),
		}),
		Button = e(Button, {
			Text = props.Text,
			Icon = props.Icon,
			Variant = "Primary",
			TextSize = props.TextSize,
			Size = UDim2.fromScale(1, 1),
			AutoSelect = props.AutoSelect,
			Sound = "Open",
			OnActivated = props.OnActivated,
		}),
		-- (nur über der Vorderseite, nicht über der Unterkante des Knopfs)
		Shine = e(LiveFx.Shine, {
			Period = 2.8,
			Delay = 0.5,
			Strength = 0.35,
			Radius = Theme.Radius.M,
			Size = UDim2.new(1, 0, 1, -6),
			ZIndex = 6,
		}),
	})
end

-- Stempel "abgeholt": Haken auf mintgrüner Scheibe; Key (Nummer einer Feier) lässt ihn
-- groß hereinfallen
function LiveParts.Stamp(props: {
	Key: any?,
	Size: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	ZIndex: number?,
})
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local start = LiveFx.useStart()
	local size = props.Size or 30
	local zIndex = props.ZIndex or 6
	local slam = props.Key ~= nil and not calm
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Mint,
		Size = UDim2.fromOffset(size, size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5),
		Rotation = -10,
		ZIndex = zIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.EnamelDeep, Thickness = 2 }),
		Scale = slam and e("UIScale", {
			Scale = clock:map(function(t: number)
				local a = LiveFx.span(t, start + 0.15, 0.4)
				if a <= 0 then
					return 0.01
				end
				return 2.2 + (1 - 2.2) * LiveFx.ease(a, Enum.EasingStyle.Back)
			end),
		}),
		Check = e(Icon, {
			Name = "Check",
			Color = Theme.Colors.EnamelDeep,
			Tint = true,
			Size = UDim2.fromScale(0.68, 0.68),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = zIndex,
		}),
	})
end

-- Kopfzeile eines Bereichs: Symbol, Titel in der Akzentfarbe, rechts eine kleine Pille
-- (z. B. "neu in 5 Std.")
function LiveParts.Header(props: {
	Icon: string,
	Title: string,
	Color: Color3,
	Note: string?,
	NoteIcon: string?,
	Size: UDim2?,
	Position: UDim2?,
})
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, 40),
		Position = props.Position,
	}, {
		Glow = e(LiveFx.Glow, {
			Color = props.Color,
			Size = UDim2.fromOffset(70, 70),
			Position = UDim2.new(0, 20, 0.5, 0),
			Transparency = 0.15,
		}),
		Symbol = e(Icon, {
			Name = props.Icon,
			Size = UDim2.fromOffset(40, 40),
			Position = UDim2.fromScale(0, 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 2,
		}),
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 3,
			TextColor3 = props.Color:Lerp(Theme.Colors.Cream, 0.15),
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -190, 1, 0),
			Position = UDim2.fromOffset(48, 0),
		}),
		Note = props.Note and e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.25,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 28),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(1, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = props.Color, Thickness = 1, Transparency = 0.55 }),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 12) }),
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Symbol = props.NoteIcon and e(Icon, {
				Name = props.NoteIcon,
				Size = UDim2.fromOffset(20, 20),
				LayoutOrder = 1,
			}),
			Text = e(Label, {
				Text = props.Note,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.CreamMuted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
		}),
	})
end

-- Zeit bis zu einem Wechsel in Worten: "neu in 5 Std." (keine tickende Uhr)
function LiveParts.resetText(t: (key: string) -> string, seconds: number): string
	local left = math.max(0, seconds)
	if left >= 2 * 86400 then
		local days = math.floor(left / 86400)
		return string.format(t(Locale.countKey("live.reset.days", days)), days)
	elseif left >= 3600 then
		return string.format(t("live.reset.hours"), math.ceil(left / 3600))
	end
	return string.format(t("live.reset.minutes"), math.max(1, math.ceil(left / 60)))
end

return LiveParts
