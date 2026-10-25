--!strict
-- Reiter "Erfolge" des Logbuchs: links die Gruppen (mit Stand "3 / 6" und Zähler, wo etwas
-- abzuholen ist), rechts die Erfolge der gewählten Gruppe als Medaillen-Karten. Jede Karte
-- zeigt die Medaille groß (Client.BadgeLook): noch nicht erreicht als dunkler Schattenriss
-- mit Schloss, erreicht leuchtend – legendäre mit Strahlenkranz. Der Name trägt die Farben
-- der Seltenheit wie im Namensschild (legendär Gold -> Pink -> Violett, episch zweifarbig,
-- sonst einfarbig). Abholbare stehen oben und leuchten; eine abgeholte Medaille lässt sich
-- über dem Kopf zeigen ("Zeigen" / "Ablegen").
-- Ganz oben in den Gruppen: "Abzeichen" – alle Abzeichen, die man tragen kann (keins,
-- Arena-Rang, Saison-Abzeichen, erreichte Erfolge), zum Auswählen fürs Namensschild.
-- Angelegt wird über den Shop-Weg (ShopController.wear, Slot "Badge"; Regeln: BadgeCore).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AchievementCore = require(Shared.Gameplay.AchievementCore)
local Achievements = require(Shared.Config.Achievements)
local BadgeCore = require(Shared.Gameplay.BadgeCore)
local Icons = require(Shared.Config.Icons)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local BadgeLook = require(Shared.Client.BadgeLook)
local BadgeMedal = require(Shared.UI.Components.BadgeMedal)
local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Icon = require(Shared.UI.Components.Icon)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local Pressable = require(Shared.UI.Components.Pressable)
local ShopController = require(Shared.Client.Controllers.ShopController)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local LiveFx = require(script.Parent.LiveFx)
local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local NAV = 214
local NAV_ROW = 54
local GAP = 10
-- virtuelle Gruppe ganz oben: Auswahl des Abzeichens fürs Namensschild
local BADGES = "Badges"
local CELL = Vector2.new(128, 156)

-- Seltenheit aus den Namensfarben (BadgeLook): drei Farben = legendär, zwei = episch
local function rarityOf(look: BadgeLook.Look): string?
	if #look.Colors >= 3 then
		return "Legendary"
	elseif #look.Colors == 2 then
		return "Epic"
	end
	return nil
end

-- Name in den Farben der Seltenheit; wird bei langen Namen kleiner statt abgeschnitten
local function RarityName(props: {
	Text: string,
	Colors: { Color3 },
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	MaxSize: number,
	Transparency: number?,
	Wrapped: boolean?,
	ZIndex: number?,
})
	local single = #props.Colors <= 1
	return e("TextLabel", {
		BackgroundTransparency = 1,
		Text = props.Text,
		FontFace = Theme.Fonts.Display,
		TextScaled = true,
		TextWrapped = props.Wrapped,
		TextColor3 = if single then (props.Colors[1] or Theme.Colors.Cream) else Color3.new(1, 1, 1),
		TextTransparency = props.Transparency or 0,
		Size = props.Size,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		ZIndex = props.ZIndex,
	}, {
		Limit = e("UITextSizeConstraint", { MaxTextSize = props.MaxSize, MinTextSize = 11 }),
		Shade = not single and e("UIGradient", { Color = LiveFx.sequence(props.Colors) }),
		Outline = e("UIStroke", {
			Color = Theme.Colors.Outline,
			Thickness = 1.5,
			Transparency = 0.3 + (props.Transparency or 0) * 0.7,
		}),
	})
end

-- Medaille mit Bühne: Schein in der Seltenheitsfarbe, Strahlenkranz (legendär), Glanz.
-- Locked: Schattenriss mit Schloss.
local function MedalStage(
	props: {
		Look: BadgeLook.Look,
		Locked: boolean,
		Lit: boolean?, -- abholbar: goldener Schein, pulsiert
		Size: number,
		Pop: any?,
		Seed: number,
		Position: UDim2?,
		AnchorPoint: Vector2?,
		ZIndex: number?,
	}
)
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local look = props.Look
	local size = props.Size
	local legendary = rarityOf(look) == "Legendary"
	local glowColor = if props.Lit then Theme.Colors.Star else look.Colors[1] or look.Accent
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		ZIndex = props.ZIndex,
	}, {
		Rays = legendary and not props.Locked and e(LiveFx.Rays, {
			Color = Theme.Colors.StarPale,
			Size = size * 1.7,
			Count = 12,
			Transparency = 0.35,
		}),
		Glow = not props.Locked and e(LiveFx.Glow, {
			Color = glowColor,
			Size = UDim2.fromOffset(size * 1.75, size * 1.75),
			Transparency = if props.Lit
				then LiveFx.wave(clock, calm, 3, 0, 0.15, props.Seed)
				else LiveFx.wave(clock, calm, 1.6, 0.1, 0.3, props.Seed),
		}),
		Scale = props.Pop and e("UIScale", { Scale = props.Pop }),
		Medal = e(BadgeMedal, {
			Look = look,
			Locked = props.Locked,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}),
		Shine = not props.Locked and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0.86, 0.86),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 3,
		}, {
			Sweep = e(LiveFx.Shine, {
				Period = 4.5 + (props.Seed % 4),
				Delay = 0.8 + (props.Seed % 7) * 0.45,
				Strength = 0.5,
				Radius = math.floor(size * 0.43),
				ZIndex = 3,
			}),
		}),
		Lock = props.Locked and e(Icon, {
			Name = "Lock",
			Size = UDim2.fromOffset(math.floor(size * 0.32), math.floor(size * 0.32)),
			Position = UDim2.new(1, -2, 1, -2),
			AnchorPoint = Vector2.new(1, 1),
			ZIndex = 4,
		}),
	})
end

local function AchievementCard(props: {
	Def: Achievements.AchievementDef,
	Value: number,
	Reached: boolean,
	Claimed: boolean,
	Accent: Color3,
	Worn: boolean,
	Celebrate: number?,
	Medal: number,
	Height: number,
	LayoutOrder: number,
	AutoSelect: boolean,
})
	local t = useApp.useLocale()
	local def = props.Def
	local ready = props.Reached and not props.Claimed
	local look: BadgeLook.Look = BadgeLook.of({ Kind = "Achievement", Id = def.Id })
		or {
			Image = Icons.Medal and Icons.Medal.Image,
			Medal = false,
			Accent = props.Accent,
			NameKey = "achievement." .. def.Id,
			Colors = { props.Accent },
		}
	local rarity = rarityOf(look)
	local pop = LiveFx.usePop(props.Celebrate, 0.35)
	local medal = props.Medal
	local state: LiveParts.CardState = if ready
		then "Ready"
		elseif props.Worn then "Worn"
		elseif props.Reached then "Open"
		else "Locked"
	local fade = if props.Reached then 0 else 0.3
	local rewards: { RewardCore.Reward } = AchievementCore.rewards(def)

	local action: any
	if ready then
		action = e(LiveParts.ClaimButton, {
			Text = t("live.claim"),
			TextSize = Theme.TextSize.Small + 2,
			Size = UDim2.new(1, -24, 0, 40),
			Position = UDim2.new(0.5, 0, 1, -10),
			AnchorPoint = Vector2.new(0.5, 1),
			AutoSelect = props.AutoSelect,
			ZIndex = 3,
			OnActivated = function()
				LiveController.claimAchievement(def.Id)
			end,
		})
	elseif props.Claimed then
		-- abgeholt: über dem Kopf zeigen bzw. wieder ablegen (dann steht dort der Arena-Rang)
		action = e(Button, {
			Text = if props.Worn then t("badge.remove") else t("badge.show"),
			Icon = if props.Worn then nil else "Medal",
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.new(1, -24, 0, 40),
			Position = UDim2.new(0.5, 0, 1, -10),
			AnchorPoint = Vector2.new(0.5, 1),
			OnActivated = function()
				ShopController.wear(
					"Badge",
					if props.Worn then BadgeCore.Rank else BadgeCore.achievementValue(def.Id)
				)
			end,
		})
	elseif not props.Reached then
		action = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -24, 0, 34),
			Position = UDim2.new(0.5, 0, 1, -12),
			AnchorPoint = Vector2.new(0.5, 1),
		}, {
			Bar = e(LiveParts.Bar, {
				Value = props.Value,
				Goal = def.Goal,
				Color = props.Accent,
				Size = UDim2.new(1, -62, 0, 12),
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			Count = e(Label, {
				Text = `{math.min(math.floor(props.Value), def.Goal)}/{def.Goal}`,
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0, 58, 1, 0),
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
			}),
		})
	end

	local nameTop = 12 + medal + 6
	return e(LiveParts.Card, {
		State = state,
		Accent = look.Colors[1] or props.Accent,
		Size = UDim2.fromScale(1, 1),
		LayoutOrder = props.LayoutOrder,
		ZIndex = if props.Celebrate then 4 else 1,
	}, {
		-- seltene Erfolge tragen ein kleines Schild oben links
		Rarity = rarity and e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = if props.Reached then 0 else 0.4,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			Position = UDim2.fromOffset(8, 8),
			ZIndex = 5,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Shade = e("UIGradient", { Color = LiveFx.sequence(look.Colors), Rotation = 0 }),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
			Text = e(Label, {
				Text = t("rarity." .. rarity),
				Font = Theme.Fonts.Heavy,
				TextSize = 12,
				TextColor3 = Theme.Colors.TextDark,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				ZIndex = 5,
			}),
		}),
		-- getragen: Band oben rechts
		Worn = props.Worn and e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.new(1, -8, 0, 8),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 5,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gold = LiveFx.gold(),
			Symbol = e(Icon, {
				Name = "Crown",
				Size = UDim2.fromScale(0.8, 0.8),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 5,
			}),
		}),
		Medal = e(MedalStage, {
			Look = look,
			Locked = not props.Reached,
			Lit = ready,
			Size = medal,
			Pop = pop,
			Seed = props.LayoutOrder,
			Position = UDim2.new(0.5, 0, 0, 12),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 2,
		}),
		Name = e(RarityName, {
			Text = t("achievement." .. def.Id),
			Colors = look.Colors,
			MaxSize = Theme.TextSize.Small + 1,
			Transparency = fade,
			Size = UDim2.new(1, -16, 0, 22),
			Position = UDim2.fromOffset(8, nameTop),
			ZIndex = 3,
		}),
		-- (lange Beschreibungen werden etwas kleiner statt abgeschnitten)
		Desc = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = if props.Worn then t("badge.worn") else LiveController.achievementText(def, t),
			FontFace = if props.Worn then Theme.Fonts.BodyBold else Theme.Fonts.Body,
			TextScaled = true,
			TextWrapped = true,
			TextColor3 = if props.Worn then Theme.Colors.Star else Theme.Colors.CreamMuted,
			TextYAlignment = Enum.TextYAlignment.Top,
			Size = UDim2.new(1, -16, 0, 34),
			Position = UDim2.fromOffset(8, nameTop + 23),
			ZIndex = 3,
		}, {
			Limit = e("UITextSizeConstraint", { MaxTextSize = Theme.TextSize.Tiny, MinTextSize = 10 }),
		}),
		Rewards = e(LiveParts.RewardRow, {
			Rewards = rewards,
			Compact = true,
			Dim = props.Claimed,
			Align = Enum.HorizontalAlignment.Center,
			Size = UDim2.new(1, -12, 0, 30),
			Position = UDim2.new(0.5, 0, 0, nameTop + 58),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 3,
		}),
		Action = action,
		["Burst" .. (props.Celebrate or 0)] = props.Celebrate and e(LiveFx.Burst, {
			Count = 18,
			Distance = 130,
			Ring = 190,
			Size = 26,
			Colors = { look.Colors[1] or Theme.Colors.Star, Theme.Colors.Star, Theme.Colors.StarWhite },
			Seed = props.LayoutOrder,
			Position = UDim2.fromOffset(0, -(props.Height / 2 - 12 - medal / 2)),
			ZIndex = 8,
		}),
		["Float" .. (props.Celebrate or 0)] = props.Celebrate
			and e(LiveFx.Float, { Rewards = rewards, Rise = 80, ZIndex = 9 }),
	})
end

---------------------------------------------------------------------------
-- Gruppen links
---------------------------------------------------------------------------

local function GroupButton(props: {
	Text: string,
	Icon: string,
	Accent: Color3,
	Active: boolean,
	Count: number,
	Sub: string?,
	LayoutOrder: number,
	OnActivated: () -> (),
})
	local press = Pressable.usePressable({ OnActivated = props.OnActivated })
	local active = props.Active
	local slide = useMotion.useAnimatedValue(if active then 1 else 0, Theme.Motion.Pop)
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = if active then 0 elseif press.hovered then 0.15 else 0.45,
		Size = UDim2.new(1, -8, 0, NAV_ROW),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
		Shade = e("UIGradient", {
			Color = if active
				then ColorSequence.new(props.Accent:Lerp(Theme.Colors.Enamel, 0.45), Theme.Colors.Enamel)
				else ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.EnamelDeep),
			Rotation = if active then 0 else 90,
		}),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected then Theme.Colors.Cream else props.Accent,
			Thickness = if press.selected then 3 elseif active then 2 else 1.5,
			Transparency = if active or press.selected then 0 elseif press.hovered then 0.3 else 0.7,
		}),
		Scale = e("UIScale", { Scale = press.scale }),
		-- Leuchtstreifen links: gleitet beim Auswählen herein
		Marker = e("Frame", {
			BackgroundColor3 = props.Accent:Lerp(Color3.new(1, 1, 1), 0.3),
			BorderSizePixel = 0,
			Size = slide:map(function(value: number)
				return UDim2.new(0, 5, value * 0.62, 0)
			end),
			Position = UDim2.new(0, 4, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Visible = slide:map(function(value: number)
				return value > 0.02
			end),
			ZIndex = 3,
		}, { Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }) }),
		Symbol = e(Icon, {
			Name = props.Icon,
			Size = UDim2.fromOffset(38, 38),
			Position = UDim2.new(0, 14, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			ZIndex = 2,
		}),
		Name = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if active then Theme.Colors.StarWhite else Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -96, 0, if props.Sub then 24 else NAV_ROW),
			Position = UDim2.fromOffset(58, if props.Sub then 6 else 0),
			ZIndex = 2,
		}),
		Sub = props.Sub and e(Label, {
			Text = props.Sub,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny - 1,
			TextColor3 = if active
				then props.Accent:Lerp(Theme.Colors.Cream, 0.5)
				else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -96, 0, 18),
			Position = UDim2.fromOffset(58, 29),
			ZIndex = 2,
		}),
		Dot = e(LiveParts.CountDot, {
			Count = props.Count,
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
		}),
	})
end

---------------------------------------------------------------------------
-- Abzeichen fürs Namensschild
---------------------------------------------------------------------------

type Option = { Value: string, Name: string, Look: BadgeLook.Look? }

local function BadgeCell(props: {
	Option: Option,
	Worn: boolean,
	AutoSelect: boolean,
	LayoutOrder: number,
})
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local option = props.Option
	local press = Pressable.usePressable({
		AutoSelect = props.AutoSelect,
		OnActivated = function()
			if not props.Worn then
				ShopController.wear("Badge", option.Value)
			end
		end,
	})
	-- angelegt: kurz aufhüpfen
	local pop = LiveFx.usePop(if props.Worn then option.Value else nil, 0.12)
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = if props.Worn or press.hovered then 0 else 0.2,
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	local look = option.Look
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
		Shade = e("UIGradient", {
			Color = ColorSequence.new(
				if props.Worn
					then Theme.Colors.Star:Lerp(Theme.Colors.Enamel, 0.6)
					elseif press.hovered then Theme.Colors.NightLift
					else Theme.Colors.EnamelLight,
				Theme.Colors.EnamelDeep
			),
			Rotation = 90,
		}),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected
				then Theme.Colors.Cream
				elseif props.Worn then Theme.Colors.Star
				else Theme.Colors.Brass,
			Thickness = if press.selected or props.Worn then 3 else 1.5,
			Transparency = if press.selected or props.Worn then 0 elseif press.hovered then 0.25 else 0.65,
		}),
		Scale = e("UIScale", {
			Scale = if pop == 1
				then press.scale
				else React.joinBindings({ press.scale, pop }):map(function(values: { number })
					return values[1] * values[2]
				end),
		}),
		Glow = props.Worn and e(LiveFx.Glow, {
			Color = Theme.Colors.Star,
			Size = UDim2.fromOffset(130, 130),
			Position = UDim2.new(0.5, 0, 0, 52),
			Transparency = LiveFx.wave(clock, calm, 2.4, 0, 0.2),
		}),
		Medal = if look
			then e(BadgeMedal, {
				Look = look,
				Size = UDim2.fromOffset(80, 80),
				Position = UDim2.new(0.5, 0, 0, 12),
				AnchorPoint = Vector2.new(0.5, 0),
				ZIndex = 2,
			})
			else e("Frame", {
				-- "keins": leerer Platz
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(66, 66),
				Position = UDim2.new(0.5, 0, 0, 19),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", { Color = Theme.Colors.CreamMuted, Thickness = 2, Transparency = 0.4 }),
				Dash = e(Label, {
					Text = "–",
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.H3,
					TextColor3 = Theme.Colors.CreamMuted,
				}),
			}),
		Check = props.Worn and e(LiveParts.Stamp, {
			Key = option.Value,
			Size = 28,
			Position = UDim2.new(1, -16, 0, 16),
			ZIndex = 5,
		}),
		Name = e(RarityName, {
			Text = option.Name,
			Colors = if look then look.Colors else { Theme.Colors.CreamMuted },
			MaxSize = Theme.TextSize.Tiny + 1,
			Wrapped = true,
			Size = UDim2.new(1, -12, 0, 44),
			Position = UDim2.new(0.5, 0, 0, 98),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 2,
		}),
	})
end

local function BadgePicker(props: { State: LiveController.AchievementState, Size: UDim2, Columns: number })
	local t = useApp.useLocale()
	local loaded = useStore(ShopController.Store, function(value: ShopController.State)
		return value.loaded
	end)
	local unlocked = useStore(ShopController.Store, function(value: ShopController.State)
		return value.unlocked
	end)
	local worn = useStore(ShopController.Store, function(value: ShopController.State)
		return value.selected.Badge
	end)

	local rankLook: BadgeLook.Look = {
		Image = Icons.Arena and Icons.Arena.Image,
		Medal = false,
		Accent = Theme.Colors.Brass,
		NameKey = "badge.rank",
		Colors = { Theme.Colors.BrassLight },
	}
	-- trägt man den Rang schon, zeigt die Zelle ihn richtig (Emblem und Stufe)
	local shown = BadgeCore.parse(Players.LocalPlayer:GetAttribute(BadgeCore.Attribute))
	if worn == BadgeCore.Rank and shown and shown.Kind == "Rank" then
		rankLook = BadgeLook.of(shown) or rankLook
	end
	local options: { Option } = {
		{ Value = BadgeCore.None, Name = t("badge.none"), Look = nil },
		{ Value = BadgeCore.Rank, Name = t("badge.rank"), Look = rankLook },
	}
	for _, cosmetic in Seasons.Cosmetics do
		if cosmetic.Kind == "Badge" and cosmetic.Rank and unlocked[cosmetic.Id] then
			table.insert(options, {
				Value = cosmetic.Id,
				Name = t(cosmetic.NameKey),
				Look = BadgeLook.of({ Kind = "Season", Rank = cosmetic.Rank, Number = cosmetic.Season }),
			})
		end
	end
	local earned = 0
	for _, def in Achievements.List do
		if props.State.Done[def.Id] ~= nil then
			earned += 1
			table.insert(options, {
				Value = BadgeCore.achievementValue(def.Id),
				Name = t("achievement." .. def.Id),
				Look = BadgeLook.of({ Kind = "Achievement", Id = def.Id }),
			})
		end
	end

	-- Gamepad: das getragene Abzeichen ist gleich ausgewählt (sonst das erste)
	local wornIndex = 1
	for index, option in options do
		if loaded and worn == option.Value then
			wornIndex = index
		end
	end
	local cells: { [string]: any } = {}
	for index, option in options do
		cells["Cell" .. index] = e(BadgeCell, {
			Option = option,
			Worn = loaded and worn == option.Value,
			AutoSelect = index == wornIndex,
			LayoutOrder = index,
		})
	end

	local more = earned < #Achievements.List
	return e(Common.Well, {
		Size = props.Size,
		Position = UDim2.fromScale(1, 0),
		AnchorPoint = Vector2.new(1, 0),
		Color = Theme.Colors.Star,
	}, {
		Header = e(LiveParts.Header, {
			Icon = "Medal",
			Title = t("badge.hint"),
			Color = Theme.Colors.Star,
			Size = UDim2.new(1, -28, 0, 42),
			Position = UDim2.fromOffset(14, 6),
		}),
		Cells = e("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -16, 1, if more then -86 else -58),
			Position = UDim2.fromOffset(8, 52),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.Colors.Brass,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Selectable = false,
		}, {
			Grid = e("UIGridLayout", {
				CellSize = UDim2.new(1 / props.Columns, -GAP, 0, CELL.Y),
				CellPadding = UDim2.fromOffset(GAP, GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Padding = e("UIPadding", {
				PaddingTop = UDim.new(0, 6),
				PaddingLeft = UDim.new(0, 6),
				PaddingRight = UDim.new(0, 6),
				PaddingBottom = UDim.new(0, 8),
			}),
			Items = e(React.Fragment, nil, cells),
		}),
		More = more and e(Label, {
			Text = t("badge.more"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -28, 0, 26),
			Position = UDim2.new(0, 14, 1, -8),
			AnchorPoint = Vector2.new(0, 1),
		}),
	})
end

---------------------------------------------------------------------------
-- Reiter
---------------------------------------------------------------------------

local function AchievementsTab(props: { State: LiveController.State, Width: number, Height: number })
	local t = useApp.useLocale()
	local state = props.State.achievements
	local group, setGroupState = React.useState(Achievements.Groups[1].Id)
	local wornBadge = useStore(ShopController.Store, function(value: ShopController.State)
		return value.selected.Badge or ""
	end)
	local wornAchievement = BadgeCore.achievementOf(wornBadge)

	-- gerade abgeholt: diese Karte feiert; abgeholte bleiben bis zum Gruppenwechsel an ihrem
	-- Platz (sonst spränge die Karte mitten in der Feier ans Ende der Liste)
	local party, setParty = React.useState(nil :: { Id: string, N: number }?)
	local recent, setRecent = React.useState({} :: { [string]: boolean })
	local counter = React.useRef(0)
	React.useEffect(function()
		local connection = LiveController.Claimed:Connect(function(what: string, payload: { [string]: any })
			local id = payload.Id
			if what == "Achievement" and type(id) == "string" then
				counter.current += 1
				setParty({ Id = id, N = counter.current })
				setRecent(function(old: { [string]: boolean })
					local copy = table.clone(old)
					copy[id] = true
					return copy
				end)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	local function setGroup(id: string)
		setGroupState(id)
		setRecent({})
	end

	-- je Gruppe: was es dort abzuholen gibt und wie viel erreicht ist
	local waiting: { [string]: number } = {}
	local reached: { [string]: number } = {}
	local total: { [string]: number } = {}
	local reachedTotal = 0
	for _, def in Achievements.List do
		total[def.Group] = (total[def.Group] or 0) + 1
		if state.Done[def.Id] ~= nil then
			reachedTotal += 1
			reached[def.Group] = (reached[def.Group] or 0) + 1
			if not state.Claimed[def.Id] then
				waiting[def.Group] = (waiting[def.Group] or 0) + 1
			end
		end
	end

	local chips: { [string]: any } = {
		[BADGES] = e(GroupButton, {
			Text = t("badge.group"),
			Icon = "Medal",
			Accent = Theme.Colors.Star,
			Active = group == BADGES,
			Count = 0,
			LayoutOrder = -1,
			OnActivated = function()
				setGroup(BADGES)
			end,
		}),
		Divider = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BackgroundTransparency = 0.7,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -36, 0, 1),
			LayoutOrder = 0,
		}),
	}
	local accent = Theme.Colors.Brass
	local icon = "Star"
	for index, def in Achievements.Groups do
		local color = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Brass
		if def.Id == group then
			accent = color
			icon = def.Icon
		end
		chips[def.Id] = e(GroupButton, {
			Text = t("achievement.group." .. def.Id),
			Icon = def.Icon,
			Accent = color,
			Active = def.Id == group,
			Count = waiting[def.Id] or 0,
			Sub = `{reached[def.Id] or 0} / {total[def.Id] or 0}`,
			LayoutOrder = index,
			OnActivated = function()
				setGroup(def.Id)
			end,
		})
	end

	-- Reihenfolge: abholbar (und gerade abgeholt), offen (wie in der Config), abgeholt
	local list: { { Def: Achievements.AchievementDef, Rank: number, Index: number } } = {}
	for index, def in Achievements.List do
		if def.Group == group then
			local isReached = state.Done[def.Id] ~= nil
			local claimed = state.Claimed[def.Id] == true
			table.insert(list, {
				Def = def,
				Rank = if isReached and (not claimed or recent[def.Id])
					then 1
					elseif not isReached then 2
					else 3,
				Index = index,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return a.Index < b.Index
	end)

	local compact = props.Height < 400
	local medal = if compact then 76 else 92
	local cardHeight = medal + 166
	local listWidth = props.Width - NAV - GAP - 16 - 12
	local columns = if listWidth >= 600 then 3 else 2
	local badgeColumns = math.max(3, math.floor((listWidth + GAP) / (CELL.X + GAP)))

	local cards: { [string]: any } = {}
	for position, item in list do
		local def = item.Def
		local claimed = state.Claimed[def.Id] == true
		cards[def.Id] = e(AchievementCard, {
			Def = def,
			Value = state.Progress[def.Id] or 0,
			Reached = state.Done[def.Id] ~= nil,
			Claimed = claimed,
			Accent = accent,
			Worn = wornAchievement == def.Id,
			Celebrate = if party and party.Id == def.Id and claimed then party.N else nil,
			Medal = medal,
			Height = cardHeight,
			LayoutOrder = position,
			AutoSelect = position == 1 and item.Rank == 1 and not claimed,
		})
	end

	local groupReached = reached[group] or 0
	local groupTotal = total[group] or 0
	local panelSize = UDim2.new(1, -(NAV + GAP), 1, 0)

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Groups = e("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(0, NAV, 1, 0),
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Theme.Colors.Brass,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Selectable = false,
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			-- Platz für die Zähler und das Aufleuchten beim Darüberfahren
			Padding = e("UIPadding", {
				PaddingTop = UDim.new(0, 4),
				PaddingBottom = UDim.new(0, 6),
			}),
			Chips = e(React.Fragment, nil, chips),
		}),
		Picker = group == BADGES
			and e(BadgePicker, { State = state, Size = panelSize, Columns = badgeColumns }),
		List = group ~= BADGES and e(Common.Well, {
			Size = panelSize,
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = accent,
		}, {
			Stage = e(IconStage, {
				Name = icon,
				Accent = accent,
				Shape = "Round",
				Lit = true,
				Size = UDim2.fromOffset(46, 46),
				Position = UDim2.fromOffset(12, 8),
			}),
			Title = e(Label, {
				Text = t("achievement.group." .. group),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small + 4,
				TextColor3 = accent:Lerp(Theme.Colors.Cream, 0.15),
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.5, -66, 0, 26),
				Position = UDim2.fromOffset(66, 6),
			}),
			-- Fortschritt der Gruppe
			GroupBar = e(LiveParts.Bar, {
				Value = groupReached,
				Goal = math.max(1, groupTotal),
				Color = accent,
				Size = UDim2.new(0.4, -40, 0, 10),
				Position = UDim2.fromOffset(66, 40),
			}),
			GroupCount = e(Label, {
				Text = `{groupReached} / {groupTotal}`,
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = accent:Lerp(Theme.Colors.Cream, 0.5),
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.fromOffset(60, 18),
				Position = UDim2.new(0.4, 34, 0, 36),
			}),
			Total = e("Frame", {
				BackgroundColor3 = Theme.Colors.NightDeep,
				BackgroundTransparency = 0.25,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 30),
				Position = UDim2.new(1, -12, 0, 16),
				AnchorPoint = Vector2.new(1, 0),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1, Transparency = 0.5 }),
				Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 12) }),
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
				}),
				Symbol = e(Icon, { Name = "Trophy", Size = UDim2.fromOffset(24, 24), LayoutOrder = 1 }),
				Text = e(Label, {
					Text = string.format(t("achievement.total"), reachedTotal, #Achievements.List),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = Theme.Colors.CreamMuted,
					AutomaticSize = Enum.AutomaticSize.X,
					Size = UDim2.fromScale(0, 1),
					LayoutOrder = 2,
				}),
			}),
			-- (eigener Schlüssel je Gruppe: die Liste beginnt wieder oben)
			["Cards" .. group] = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -12, 1, -66),
				Position = UDim2.fromOffset(6, 62),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				Selectable = false,
			}, {
				Grid = e("UIGridLayout", {
					CellSize = UDim2.new(1 / columns, -GAP, 0, cardHeight),
					CellPadding = UDim2.fromOffset(GAP, GAP),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				-- (Rand, damit leuchtende Ränder und Hüpfer nicht abgeschnitten werden)
				Padding = e("UIPadding", {
					PaddingTop = UDim.new(0, 6),
					PaddingLeft = UDim.new(0, 6),
					PaddingRight = UDim.new(0, 4),
					PaddingBottom = UDim.new(0, 8),
				}),
				Items = e(React.Fragment, nil, cards),
			}),
		}),
	})
end

return AchievementsTab
