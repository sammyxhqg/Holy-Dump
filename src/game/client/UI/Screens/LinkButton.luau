--!strict
-- Verbinden-Knopf für Tastatur und Controller (unten rechts): zeigt die Taste und lässt
-- sich auch mit der Maus halten. Leuchtet, solange man hält, und pulsiert, wenn ein
-- Mitspieler nah genug zum Verbinden ist. Auf Touch-Geräten sitzt derselbe Knopf bei
-- den Steuer-Knöpfen (TouchControls).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local InputController = require(Shared.Client.Controllers.InputController)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local FriendController = require(script.Parent.Parent.Parent.Controllers.FriendController)

local e = React.createElement

local SIZE = 86

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function LinkButton()
	local t = useApp.useLocale()
	local clock = useMotion.useClock()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local friend = useStore(FriendController.Store, function(state: FriendController.FriendState)
		return state
	end)
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	local held = useMotion.useAnimatedValue(if friend.linking then 1 else 0, Theme.Motion.Snappy)

	-- im Drachen wird nichts gehalten: Knopf macht Platz
	if friend.shape == "Dragon" then
		return nil
	end
	local accent = Theme.Colors.Mint
	local key = if input == "Gamepad" then "L1" else "F"

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(SIZE + 60, SIZE + 44),
		AnchorPoint = Vector2.new(1, 1),
		Position = shown:map(function(value: number)
			return UDim2.new(1, -Theme.Spacing.L + (1 - value) * 220, 1, -Theme.Spacing.L)
		end),
	}, {
		-- Aufforderung: Ring pulsiert, wenn ein Freund in der Nähe ist
		Pulse = e("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, SIZE / 2),
			Size = clock:map(function(time: number)
				local wave = if friend.nearby
						and not friend.linking
						and not friend.shape
					then (time * 1.2) % 1
					else 0
				local size = SIZE + wave * 34
				return UDim2.fromOffset(size, size)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = accent,
				Thickness = 3,
				Transparency = clock:map(function(time: number)
					if not friend.nearby or friend.linking or friend.shape then
						return 1
					end
					return 0.2 + ((time * 1.2) % 1) * 0.8
				end),
			}),
		}),
		Button = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Selectable = false,
			BackgroundColor3 = held:map(function(value: number)
				return Theme.Colors.Enamel:Lerp(accent, value * 0.85)
			end),
			Size = UDim2.fromOffset(SIZE, SIZE),
			Position = UDim2.fromScale(0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0),
			[React.Event.InputBegan] = function(_: any, object: InputObject)
				if isPress(object) then
					InputController.setTouch("Link", true)
				end
			end,
			[React.Event.InputEnded] = function(_: any, object: InputObject)
				if isPress(object) or object.UserInputType == Enum.UserInputType.MouseMovement then
					InputController.setTouch("Link", false)
				end
			end,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				Color = Theme.Colors.Brass,
				Thickness = 3,
			}),
			Scale = e("UIScale", {
				Scale = held:map(function(value: number)
					return 1 - value * 0.06
				end),
			}),
			Icon = e(Icon, {
				Name = "Link",
				Color = if friend.linking then Theme.Colors.TextDark else accent,
				Tint = true,
				Size = UDim2.fromOffset(46, 46),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
			-- Tasten-Hinweis
			Key = e("Frame", {
				BackgroundColor3 = Theme.Colors.Star,
				Size = UDim2.fromOffset(if #key > 1 then 36 else 28, 26),
				Position = UDim2.new(1, 2, 0, -2),
				AnchorPoint = Vector2.new(1, 0),
				ZIndex = 3,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 8) }),
				Rim = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 2 }),
				Text = e(Label, {
					Text = key,
					Font = Theme.Fonts.Heavy,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = Theme.Colors.TextDark,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 4,
				}),
			}),
		}),
		Caption = e(Label, {
			Text = t("coop.link.button") .. " (" .. t("coop.link.buttonHold") .. ")",
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			Soft = true,
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromOffset(0, SIZE + 8),
		}),
	})
end

return LinkButton
