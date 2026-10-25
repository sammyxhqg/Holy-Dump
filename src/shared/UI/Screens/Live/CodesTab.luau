--!strict
-- Reiter "Codes" des Logbuchs: ein großes Feld für den Code (leuchtet, solange man tippt),
-- der Knopf zum Einlösen und darunter die Antwort – bei Erfolg mit Funken und den
-- Belohnungen, die nacheinander aufploppen; bei einem Fehler wackelt das Feld kurz und ein
-- freundlicher Satz erklärt, warum es nicht geklappt hat. Geprüft wird auf dem Server
-- (LiveController.redeem).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Codes = require(Shared.Config.Codes)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local LiveController = require(Shared.Client.Controllers.LiveController)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local LiveFx = require(script.Parent.LiveFx)
local LiveParts = require(script.Parent.LiveParts)

local e = React.createElement

local COLUMN = 560
local BOX = 66

-- Antwort auf den Code: springt weich auf (eigener Schlüssel je Antwort)
local function ResultCard(props: { Result: LiveController.CodeResult, Height: number })
	local t = useApp.useLocale()
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local start = LiveFx.useStart()
	local result = props.Result
	local ok = result.Ok
	local color = if ok then Theme.Colors.Mint else Theme.Colors.Coral
	local rewards = if ok and result.Rewards then result.Rewards else nil
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, props.Height),
		LayoutOrder = 5,
	}, {
		Card = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(1, 1),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
			Shade = e("UIGradient", {
				Color = ColorSequence.new(color:Lerp(Theme.Colors.Enamel, 0.75), Theme.Colors.EnamelDeep),
				Rotation = 90,
			}),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = color,
				Thickness = 2,
				Transparency = 0.2,
			}),
			Scale = not calm and e("UIScale", {
				Scale = clock:map(function(time: number)
					return 0.7 + 0.3 * LiveFx.ease(LiveFx.span(time, start, 0.4), Enum.EasingStyle.Back)
				end),
			}),
			Mark = if ok
				then e(LiveParts.Stamp, {
					Key = 1,
					Size = 40,
					Position = UDim2.new(0, 34, 0.5, 0),
				})
				else e("Frame", {
					BackgroundColor3 = Theme.Colors.Coral,
					Size = UDim2.fromOffset(40, 40),
					Position = UDim2.new(0, 34, 0.5, 0),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
					Rim = e("UIStroke", { Color = Theme.Colors.EnamelDeep, Thickness = 2 }),
					Text = e(Label, {
						Text = "!",
						Font = Theme.Fonts.Display,
						TextSize = Theme.TextSize.H3,
						TextColor3 = Theme.Colors.EnamelDeep,
					}),
				}),
			Text = e(Label, {
				Text = t(if ok then "code.success" else (result.Key or "code.error.busy")),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = color:Lerp(Theme.Colors.Cream, 0.3),
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = if rewards then UDim2.new(1, -78, 0, 30) else UDim2.new(1, -78, 1, 0),
				Position = UDim2.fromOffset(66, if rewards then 8 else 0),
			}),
			Rewards = rewards and e(LiveParts.RewardRow, {
				Rewards = rewards,
				Pop = true,
				Size = UDim2.new(1, -78, 0, 36),
				Position = UDim2.new(0, 66, 1, -8),
				AnchorPoint = Vector2.new(0, 1),
			}),
		}),
		Burst = ok and e(LiveFx.Burst, { Count = 18, Distance = 220, Ring = 260, Size = 28, Seed = 5 }),
	})
end

local function CodesTab(props: { State: LiveController.State, Height: number })
	local t = useApp.useLocale()
	local clock = LiveFx.useClock()
	local calm = LiveFx.useCalm()
	local text, setText = React.useState("")
	local focused, setFocused = React.useState(false)
	local result = props.State.code
	local busy = props.State.codeBusy

	-- jede neue Antwort zählt einmal: eigener Schlüssel (Feier spielt von vorn), Startzeit
	-- fürs Wackeln bei einem Fehler
	local memo =
		React.useRef({ Result = nil :: LiveController.CodeResult?, Count = 0, Shake = nil :: number? })
	local seen = memo.current :: { Result: LiveController.CodeResult?, Count: number, Shake: number? }
	if result ~= seen.Result then
		seen.Result = result
		if result then
			seen.Count += 1
			seen.Shake = if result.Ok then nil else clock:getValue()
		end
	end
	local answer = seen.Count
	local shake = seen.Shake

	local compact = props.Height < 400
	local heroHeight = if compact then 66 else 108
	local iconSize = if compact then 38 else 78
	local resultHeight = if compact then 84 else 96
	local lift = useMotion.useAnimatedValue(if focused then 1 else 0, Theme.Motion.Pop)

	local rim = if result and not result.Ok
		then Theme.Colors.Coral
		elseif result and result.Ok then Theme.Colors.Mint
		elseif focused then Theme.Colors.Star
		else Theme.Colors.Brass
	local from = shake
	local offset: any = UDim2.new()
	if from and not calm then
		offset = clock:map(function(time: number)
			local a = LiveFx.span(time, from, 0.5)
			if a <= 0 or a >= 1 then
				return UDim2.new()
			end
			return UDim2.fromOffset(math.sin(a * math.pi * 7) * 12 * (1 - a), 0)
		end)
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Column = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(0, COLUMN, 1, 0),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, if compact then 6 else 10),
			}),
			-- Kopf: das Code-Symbol schwebt in seinem Schein, kleine Funken blinken
			Hero = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, heroHeight),
				LayoutOrder = 1,
			}, {
				Glow = e(LiveFx.Glow, {
					Color = Theme.Colors.Star,
					Size = UDim2.fromOffset(iconSize * 2.2, iconSize * 2.2),
					Position = UDim2.new(0.5, 0, 0, iconSize / 2),
					Transparency = LiveFx.wave(clock, calm, 2, 0, 0.25),
				}),
				Symbol = e(Icon, {
					Name = "Code",
					Size = UDim2.fromOffset(iconSize, iconSize),
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = if calm
						then UDim2.new(0.5, 0, 0, iconSize / 2)
						else clock:map(function(time: number)
							return UDim2.new(0.5, 0, 0, iconSize / 2 + math.sin(time * 1.8) * 3)
						end),
					Rotation = if calm
						then 0
						else clock:map(function(time: number)
							return math.sin(time * 1.2) * 4
						end),
					ZIndex = 2,
				}),
				SparkA = e(Icon, {
					Name = "Sparkle",
					Color = Theme.Colors.StarPale,
					Tint = true,
					Size = UDim2.fromOffset(22, 22),
					Position = UDim2.new(0.5, -iconSize * 0.75, 0, iconSize * 0.2),
					AnchorPoint = Vector2.new(0.5, 0.5),
					Transparency = LiveFx.wave(clock, calm, 3, 0.05, 0.9),
					ZIndex = 2,
				}),
				SparkB = e(Icon, {
					Name = "Sparkle",
					Color = Theme.Colors.Star,
					Tint = true,
					Size = UDim2.fromOffset(16, 16),
					Position = UDim2.new(0.5, iconSize * 0.72, 0, iconSize * 0.75),
					AnchorPoint = Vector2.new(0.5, 0.5),
					Transparency = LiveFx.wave(clock, calm, 3, 0.05, 0.9, math.pi),
					ZIndex = 2,
				}),
				Title = e(Label, {
					Text = t("code.title"),
					Font = Theme.Fonts.Display,
					TextSize = if compact then Theme.TextSize.Small + 2 else Theme.TextSize.H3,
					TextColor3 = Theme.Colors.BrassLight,
					Size = UDim2.new(1, 0, 0, 28),
					Position = UDim2.fromScale(0, 1),
					AnchorPoint = Vector2.new(0, 1),
				}),
			}),
			Hint = e(Label, {
				Text = t("code.hint"),
				Font = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, if compact then 22 else 40),
				LayoutOrder = 2,
			}),
			BoxRow = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, BOX),
				LayoutOrder = 3,
			}, {
				Glow = focused and e(LiveFx.Glow, {
					Color = Theme.Colors.Star,
					Size = UDim2.new(1, 120, 1, 90),
					Transparency = LiveFx.wave(clock, calm, 3, 0.1, 0.35),
				}),
				Box = e("TextBox", {
					Text = text,
					PlaceholderText = t("code.placeholder"),
					PlaceholderColor3 = Theme.Colors.TextMuted,
					ClearTextOnFocus = false,
					BackgroundColor3 = Theme.Colors.NightDeep,
					TextColor3 = Theme.Colors.Cream,
					FontFace = Theme.Fonts.Display,
					TextSize = Theme.TextSize.H3,
					Size = UDim2.fromScale(1, 1),
					Position = offset,
					ZIndex = 2,
					[React.Event.Focused] = function()
						setFocused(true)
					end,
					[React.Event.FocusLost] = function()
						setFocused(false)
					end,
					[React.Change.Text] = function(box: TextBox)
						-- nur Buchstaben und Ziffern, groß geschrieben (so prüft auch der Server)
						local clean = string.upper((string.gsub(box.Text, "[^%w]", "")))
						clean = string.sub(clean, 1, Codes.MaxLength)
						if clean ~= box.Text then
							box.Text = clean
						end
						setText(clean)
						if result then
							LiveController.clearCode()
						end
					end,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0, 18) }),
					Padding = e("UIPadding", {
						PaddingLeft = UDim.new(0, 60),
						PaddingRight = UDim.new(0, 60),
					}),
					Scale = e("UIScale", {
						Scale = lift:map(function(value: number)
							return 1 + value * 0.025
						end),
					}),
					Rim = e("UIStroke", {
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
						Color = rim,
						Thickness = if focused then 3 else 2,
						Transparency = if focused or result then 0 else 0.35,
					}),
					Symbol = e(Icon, {
						Name = "Code",
						Size = UDim2.fromOffset(38, 38),
						Position = UDim2.new(0, -48, 0.5, 0),
						AnchorPoint = Vector2.new(0, 0.5),
						Transparency = if focused or text ~= "" then 0 else 0.35,
						ZIndex = 2,
					}),
				}),
			}),
			Go = e(Button, {
				Text = t(if busy then "code.checking" else "code.redeem"),
				Icon = "Gift",
				Variant = "Primary",
				Size = UDim2.fromOffset(300, if compact then 56 else 62),
				Disabled = busy or #text < 3,
				LayoutOrder = 4,
				OnActivated = function()
					LiveController.redeem(text)
				end,
			}),
			-- Antwort: was es gab – oder freundlich, warum es nicht geklappt hat
			["Result" .. answer] = result and e(ResultCard, { Result = result, Height = resultHeight }),
		}),
	})
end

return CodesTab
