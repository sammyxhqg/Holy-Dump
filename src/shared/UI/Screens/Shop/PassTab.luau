--!strict
-- Reiter "Sternenpass" im Shop: ein großes Banner mit dem Stand der laufenden Saison (Stufe,
-- Punkte, wartende Belohnungen, echtes Enddatum) und dem Weg ins Pass-Menü. Gekauft wird hier
-- nichts – Premium und Stufen stehen unter "Pakete", der Pass selbst im eigenen Menü.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local PassConfig = require(Shared.Config.Pass)
local PassCore = require(Shared.Gameplay.PassCore)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local IconStage = require(Shared.UI.Components.IconStage)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local PassController = require(Shared.Client.Controllers.PassController)
local ShopController = require(Shared.Client.Controllers.ShopController)
local Parts = require(script.Parent.ShopParts)

local e = React.createElement

-- Modal-Id des Sternenpass-Menüs (so mountet es die App)
local PASS_MODAL = "Pass"

export type Props = {
	Width: number,
	Height: number,
}

-- Enddatum der Saison und die Zeit bis dahin: "Endet am 30.11.2026 · noch 37 Tage"
local function endsText(t: (key: string) -> string, ends: number, now: number): string?
	if ends <= now then
		return nil
	end
	local date = os.date("!" .. t("pass.dateFormat"), ends) :: string
	local left = ends - now
	if left >= 86400 then
		local days = math.floor(left / 86400)
		return string.format(t(Locale.countKey("pass.ends.days", days)), date, days)
	end
	return string.format(t("pass.ends.hours"), date, math.max(1, math.floor(left / 3600)))
end

local function PassTab(props: Props)
	local t = useApp.useLocale()
	local calm = Parts.useCalm()
	local clock = useMotion.useClock(not calm)
	local state: PassController.State = useStore(PassController.Store, function(value: PassController.State)
		return value
	end)
	local reached = PassCore.tier(state.points)
	local inTier, perTier = PassCore.progress(state.points)
	local waiting = #PassCore.claimable(PassController.pass(state))
	local running = state.season ~= 0
	local complete = reached >= PassConfig.Tiers
	local ratio = if complete then 1 else math.clamp(inTier / math.max(perTier, 1), 0, 1)
	local fill = Parts.useEntrance(calm, Theme.Motion.Gentle)
	local accent = Theme.Colors.Violet

	local inner = props.Height - 28
	local compact = inner < 390
	local art = math.floor(math.min(inner - 30, props.Width * 0.34))
	local right = art + 30
	local ends = if running then endsText(t, state.ends, ShopController.now()) else nil

	local chips: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Season = running and e(Parts.Chip, {
			Text = t("season." .. state.season),
			Icon = "Calendar",
			Color = accent,
			LayoutOrder = 1,
		}),
		Ends = ends and e(Parts.Chip, {
			Text = ends,
			Icon = "Timer",
			LayoutOrder = 2,
		}),
		Premium = running and state.premium and e(Parts.Chip, {
			Text = t("pass.premium.active"),
			Icon = "PassPremium",
			Color = Theme.Colors.Star,
			LayoutOrder = 3,
		}),
	}

	return e(Parts.Panel, {
		Size = UDim2.fromScale(1, 1),
		Accent = accent,
	}, {
		-- feines Sternbild im Hintergrund
		Ornament = e(Icon, {
			Name = "Ornament",
			Color = accent,
			Tint = true,
			Size = UDim2.fromOffset(inner * 0.9, inner * 0.9),
			Position = UDim2.fromScale(1, 0.5),
			AnchorPoint = Vector2.new(0.8, 0.5),
			Transparency = 0.82,
		}),
		Art = e(Parts.Stage, {
			Accent = accent,
			Clock = clock,
			Calm = calm,
			Size = UDim2.fromOffset(art, art),
			Position = UDim2.fromScale(0, 0.5),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Symbol = e(IconStage, {
				Name = if state.premium then "PassPremium" else "Pass",
				Accent = accent,
				Shape = "Round",
				Lit = true,
				Size = UDim2.fromScale(0.62, 0.62),
				Position = UDim2.fromScale(0.5, 0.47),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Title = e(Label, {
			Text = t("pass.title"),
			Font = Theme.Fonts.Title,
			TextSize = if compact then Theme.TextSize.H3 else Theme.TextSize.H2 + 4,
			TextColor3 = Color3.new(1, 1, 1),
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -right, 0, if compact then 32 else 42),
			Position = UDim2.fromOffset(right, 6),
		}, {
			Gold = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
					ColorSequenceKeypoint.new(0.5, Theme.Colors.Star),
					ColorSequenceKeypoint.new(1, Theme.Colors.StarWarm),
				}),
			}),
			Depth = e("UIStroke", { Color = Theme.Colors.BrassDark, Thickness = 2 }),
		}),
		Chips = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -right, 0, 30),
			Position = UDim2.fromOffset(right, if compact then 38 else 50),
		}, chips),
		Info = not compact and e(Label, {
			Text = t(if running then "shop.pass.info" else "pass.none"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			YAlignment = Enum.TextYAlignment.Top,
			Wrapped = true,
			Size = UDim2.new(1, -right, 0, 52),
			Position = UDim2.fromOffset(right, 92),
		}),

		-- Stand: Stufe als Medaillon, Balken, Punkte
		Progress = running and e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.3,
			Size = UDim2.new(1, -right, 0, if compact then 58 else 70),
			Position = UDim2.fromOffset(right, if compact then 76 else 152),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = accent,
				Thickness = 1.5,
				Transparency = 0.5,
			}),
			Medal = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				Size = UDim2.fromOffset(if compact then 46 else 54, if compact then 46 else 54),
				Position = UDim2.new(0, 8, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Fill = e("UIGradient", {
					Rotation = 90,
					Color = ColorSequence.new(accent:Lerp(Color3.new(1, 1, 1), 0.3), Theme.shadowOf(accent)),
				}),
				Rim = e("UIStroke", {
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					Color = Theme.Colors.BrassLight,
					Thickness = 2,
				}),
				Tier = e(Label, {
					Text = tostring(reached),
					Font = Theme.Fonts.Display,
					TextSize = if compact then Theme.TextSize.Body else Theme.TextSize.H3,
					TextColor3 = Theme.Colors.StarWhite,
					Stroke = Theme.Colors.Outline,
					StrokeThickness = 1.5,
				}),
			}),
			Tier = e(Label, {
				Text = string.format(t("pass.tier"), reached),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small + 2,
				TextColor3 = Theme.Colors.Star,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(0.5, -70, 0, 24),
				Position = UDim2.fromOffset(if compact then 64 else 74, if compact then 4 else 8),
			}),
			Points = e(Label, {
				Text = if complete
					then t("pass.complete")
					else string.format(t("pass.points"), inTier, perTier),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.new(0.5, -14, 0, 24),
				Position = UDim2.new(0.5, 0, 0, if compact then 4 else 8),
			}),
			Bar = e("Frame", {
				BackgroundColor3 = Theme.Colors.NightDeep,
				Size = UDim2.new(1, if compact then -78 else -88, 0, 16),
				Position = UDim2.new(0, if compact then 64 else 74, 1, if compact then -10 else -14),
				AnchorPoint = Vector2.new(0, 1),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
				Rim = e("UIStroke", { Color = Theme.Colors.BrassDark, Thickness = 1.5, Transparency = 0.3 }),
				Fill = e("Frame", {
					BackgroundColor3 = Color3.new(1, 1, 1),
					BorderSizePixel = 0,
					Size = fill:map(function(value: number)
						return UDim2.fromScale(math.max(0.04, ratio * value), 1)
					end),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Gold = e("UIGradient", {
						Rotation = 90,
						Color = ColorSequence.new({
							ColorSequenceKeypoint.new(0, Theme.Colors.StarPale),
							ColorSequenceKeypoint.new(0.5, Theme.Colors.Star),
							ColorSequenceKeypoint.new(1, Theme.Colors.StarShadow),
						}),
					}),
				}),
			}),
		}),
		Waiting = running and waiting > 0 and e(Parts.Chip, {
			Text = string.format(t(Locale.countKey("shop.pass.waiting", waiting)), waiting),
			Icon = "Gift",
			Color = Theme.Colors.TextDark,
			Fill = Theme.Colors.Mint,
			TextSize = Theme.TextSize.Tiny + 1,
			Position = UDim2.fromOffset(right, if compact then 142 else 234),
		}),
		Open = e(Button, {
			Text = t("shop.pass.open"),
			Icon = "Pass",
			Variant = "Primary",
			TextSize = if compact then Theme.TextSize.Small else nil,
			Size = UDim2.fromOffset(math.min(320, props.Width - right - 40), if compact then 56 else 68),
			Position = UDim2.new(0, right, 1, if compact then -36 else -44),
			AnchorPoint = Vector2.new(0, 1),
			AutoSelect = true,
			Sound = "Open",
			OnActivated = function()
				AppStore:set({ modal = PASS_MODAL })
			end,
		}),
		Fair = e(Parts.Fair, {
			Size = UDim2.new(1, -right, 0, 32),
			Position = UDim2.new(0, right, 1, 0),
		}),
	})
end

return PassTab
