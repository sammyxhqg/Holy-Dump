--!strict
-- Hinweiskarte des Rundflugs in der Eröffnung: Medaillon mit Icon, ein Satz, die Nummer der
-- Station (1–4) und – auf der ersten Karte – die Steuerung passend zum Gerät (Tastatur,
-- Controller mit den Tastenbildern des angeschlossenen Controllers, Touch). Springt mit
-- Überschwingen herein, ein Glanz streicht darüber, zum Schluss gleitet sie nach unten weg.
-- Alles an der Szenenzeit (Clock).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local Gamepad = require(Shared.Client.Gamepad)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)

local OpeningState = require(script.Parent.Parent.Parent.Parent.Opening.State)

local e = React.createElement

local MEDALLION = 92
local SPARK = (Icons.Sparkle and Icons.Sparkle.Image) or ""

export type Props = {
	Card: OpeningState.Card,
	Clock: any,
	Width: number,
	Calm: boolean,
}

local function ease(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)
end

local function span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 0.001), 0, 1)
end

-- Eine Taste der Steuerung: Tastenbild (Controller), Tastenkappe (Tastatur) oder Icon (Touch)
local function Chip(props: {
	Key: string?,
	Image: string?,
	Icon: string?,
	Glyph: string?,
	Text: string,
	Order: number,
})
	local key: any
	if props.Image and props.Image ~= "" then
		key = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = props.Image,
			Size = UDim2.fromOffset(30, 30),
			LayoutOrder = 1,
		})
	elseif props.Icon or props.Glyph then
		key = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			Size = UDim2.fromOffset(32, 32),
			LayoutOrder = 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.3 }),
			Glyph = if props.Icon
				then e(Icon, {
					Name = props.Icon,
					Color = Theme.Colors.Cream,
					Tint = true,
					Size = UDim2.fromOffset(20, 20),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				})
				else e(Label, {
					Text = props.Glyph or "",
					Font = Theme.Fonts.Heavy,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.Cream,
					Size = UDim2.fromScale(1, 1),
				}),
		})
	else
		key = e("Frame", {
			BackgroundColor3 = Theme.Colors.Cream,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 30),
			LayoutOrder = 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 7) }),
			Under = e("UIStroke", { Color = Theme.Colors.BrassDark, Thickness = 2 }),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 9),
				PaddingRight = UDim.new(0, 9),
			}),
			Text = e(Label, {
				Text = props.Key or "",
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.TextDark,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 32),
		LayoutOrder = props.Order,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 7),
		}),
		Key = key,
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
		}),
	})
end

-- Steuerung je Gerät: Laufen, Springen, Sprinten
local function Controls(props: { Input: string, LayoutOrder: number })
	local t = useApp.useLocale()
	local chips: { [string]: any }
	if props.Input == "Gamepad" then
		-- (ohne Tastenbild: der Name der Taste als Kappe)
		local function image(keyCode: Enum.KeyCode): string?
			local found = Gamepad.image(keyCode)
			return if found ~= "" then found else nil
		end
		chips = {
			Move = e(Chip, {
				Image = image(Enum.KeyCode.Thumbstick1),
				Key = "L",
				Text = t("opening.control.move"),
				Order = 1,
			}),
			Jump = e(Chip, {
				Image = image(Enum.KeyCode.ButtonA),
				Key = Gamepad.name(Enum.KeyCode.ButtonA),
				Text = t("opening.control.jump"),
				Order = 2,
			}),
			Sprint = e(Chip, {
				Image = image(Enum.KeyCode.ButtonR2),
				Key = Gamepad.name(Enum.KeyCode.ButtonR2),
				Text = t("opening.control.sprint"),
				Order = 3,
			}),
		}
	elseif props.Input == "Touch" then
		chips = {
			Move = e(Chip, { Glyph = "◎", Text = t("opening.touch.move"), Order = 1 }),
			Jump = e(Chip, { Icon = "Up", Text = t("opening.touch.jump"), Order = 2 }),
			Sprint = e(Chip, { Icon = "Sprint", Text = t("opening.touch.sprint"), Order = 3 }),
		}
	else
		chips = {
			Move = e(Chip, { Key = "W A S D", Text = t("opening.control.move"), Order = 1 }),
			Jump = e(Chip, { Key = t("opening.key.space"), Text = t("opening.control.jump"), Order = 2 }),
			Sprint = e(Chip, { Key = t("opening.key.shift"), Text = t("opening.control.sprint"), Order = 3 }),
		}
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 32),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Wraps = true,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 16),
		}),
		Chips = e(React.Fragment, nil, chips),
	})
end

local function HintCard(props: Props)
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local card = props.Card
	local clock = props.Clock
	local calm = props.Calm
	local width = math.min(620, props.Width)
	local color = card.Color

	local enter = clock:map(function(now: number)
		return span(now, card.At, 0.55)
	end)
	local leave = clock:map(function(now: number)
		return span(now, card.Until - 0.05, 0.35)
	end)

	local dots: { [string]: any } = {}
	for index = 1, card.Count do
		local current = index == card.Index
		dots["D" .. index] = e("Frame", {
			BackgroundColor3 = if current then color else Theme.Colors.CreamMuted,
			BackgroundTransparency = if current then 0 else 0.55,
			Size = if current then UDim2.fromOffset(18, 7) else UDim2.fromOffset(7, 7),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
	end

	-- Funken beim Aufspringen (aus dem Medaillon)
	local sparks: { [string]: any } = {}
	if not calm and SPARK ~= "" then
		local random = Random.new(card.Index * 7)
		for index = 1, 10 do
			local angle = index / 10 * math.pi * 2 + random:NextNumber(-0.3, 0.3)
			local reach = random:NextNumber(36, 64)
			local life = random:NextNumber(0.5, 0.85)
			local size = random:NextNumber(12, 22)
			local a = clock:map(function(now: number)
				return span(now, card.At + 0.12, life)
			end)
			sparks["S" .. index] = e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = SPARK,
				ImageColor3 = color:Lerp(Color3.new(1, 1, 1), 0.4),
				ImageTransparency = a:map(function(value: number)
					return if value <= 0 or value >= 1 then 1 else value ^ 2
				end),
				Size = a:map(function(value: number)
					local s = size * (1 - value * 0.6)
					return UDim2.fromOffset(s, s)
				end),
				Position = a:map(function(value: number)
					local eased = ease(value, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
					return UDim2.new(
						0.5,
						math.cos(angle) * reach * eased,
						0.5,
						math.sin(angle) * reach * eased
					)
				end),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 6,
			})
		end
	end

	local hasControls = card.Controls
	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = React.joinBindings({ enter = enter, leave = leave }):map(function(values: any)
			return 1 - math.clamp(values.enter * 2.2, 0, 1) + values.leave
		end),
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromOffset(width + 40, 0),
		Position = React.joinBindings({ enter = enter, leave = leave }):map(function(values: any)
			local rise = (1 - ease(values.enter, Enum.EasingStyle.Back, Enum.EasingDirection.Out)) * 26
			local fall = ease(values.leave, Enum.EasingStyle.Quad, Enum.EasingDirection.In) * 30
			return UDim2.new(0.5, 0, 1, -98 + rise + fall)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = 5,
	}, {
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 20),
			PaddingRight = UDim.new(0, 20),
			PaddingTop = UDim.new(0, 24),
			PaddingBottom = UDim.new(0, 8),
		}),
		Scale = e("UIScale", {
			Scale = enter:map(function(value: number)
				return if calm
					then 1
					else 0.82 + 0.18 * ease(value, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			end),
		}),
		Card = e("Frame", {
			BackgroundColor3 = Theme.Colors.Enamel,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = Theme.Panel.RimThickness }),
			-- (mindestens so hoch wie das Medaillon samt Rand: bei einzeiligem Text ragte es oben
			-- und unten aus der Karte und wurde von der CanvasGroup abgeschnitten)
			MinHeight = e("UISizeConstraint", { MinSize = Vector2.new(0, MEDALLION + 14) }),
			Gradient = e("UIGradient", {
				Color = ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.EnamelDeep),
				Rotation = 90,
			}),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, MEDALLION + 34),
				PaddingRight = UDim.new(0, 22),
				PaddingTop = UDim.new(0, 18),
				PaddingBottom = UDim.new(0, 18),
			}),
			Body = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				-- (senkrecht mittig neben dem Medaillon, auch wenn die Karte höher ist als der Text)
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Vertical,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 10),
				}),
				Text = e("TextLabel", {
					BackgroundTransparency = 1,
					Text = t(card.Key),
					FontFace = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Body + 1,
					TextColor3 = Theme.Colors.Cream,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
					LineHeight = 1.08,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.fromScale(1, 0),
					LayoutOrder = 1,
				}),
				Controls = hasControls and e(Controls, { Input = input, LayoutOrder = 2 }),
			}),
			-- Glanz, der einmal schräg über die Karte streicht
			Shine = not calm and e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Size = UDim2.new(1, MEDALLION + 56, 1, 36),
				Position = UDim2.fromOffset(-(MEDALLION + 34), -18),
				ZIndex = 4,
			}, {
				Round = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
				Band = e("UIGradient", {
					Rotation = 20,
					Offset = clock:map(function(now: number)
						local a = span(now, card.At + 0.35, 0.8)
						return Vector2.new(
							-1.2 + 2.4 * ease(a, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
							0
						)
					end),
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.4, 1),
						NumberSequenceKeypoint.new(0.5, 0.7),
						NumberSequenceKeypoint.new(0.6, 1),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
		}),
		-- Medaillon mit Icon sitzt links über der Kante
		Medallion = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			Size = UDim2.fromOffset(MEDALLION, MEDALLION),
			Position = UDim2.new(0, 14, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Rotation = enter:map(function(value: number)
				return if calm
					then 0
					else (1 - ease(value, Enum.EasingStyle.Back, Enum.EasingDirection.Out)) * -40
			end),
			ZIndex = 5,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = color, Thickness = 4 }),
			Glyph = e(Icon, {
				Name = card.Icon,
				Color = color,
				Tint = true,
				Art = true,
				Size = UDim2.fromScale(0.72, 0.72),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
			Sparks = e(React.Fragment, nil, sparks),
		}),
		-- Station n von 4
		Dots = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(card.Count * 14 + 12, 10),
			Position = UDim2.new(1, -26, 0, -16),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 6,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 5),
			}),
			Dots = e(React.Fragment, nil, dots),
		}),
	})
end

return HintCard
