--!strict
-- Anzeige eines Server-Moments über der Lobby: großer Schriftzug zu Beginn (Banner) und der
-- Dialog (SkyDialogue), wenn jemand zu allen spricht. Liest nur den Store des MomentControllers;
-- die Spieler behalten meist die Steuerung, darum liegt alles am Rand und nichts ist anklickbar.
-- Kino-Szenen (Store.letterbox): schwarze Balken oben und unten fahren herein, der Dialog
-- sitzt dann über dem unteren Balken (die Lobby-App blendet ihr HUD solange aus).
--   Bottom   Abstand des Dialogs zum unteren Rand

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local MomentController = require(script.Parent.Parent.Parent.Parent.Controllers.MomentController)
local SkyDialogue = require(script.Parent.SkyDialogue)

local e = React.createElement

local function MomentOverlay(props: { Bottom: number? })
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	local line = useStore(MomentController.Store, function(state: MomentController.State)
		return state.line
	end)
	local banner = useStore(MomentController.Store, function(state: MomentController.State)
		return state.banner
	end)
	local letterbox = useStore(MomentController.Store, function(state: MomentController.State)
		return state.letterbox == true
	end)
	local bars = useMotion.useAnimatedValue(if letterbox then 1 else 0, Theme.Motion.Gentle)
	-- Balkenhöhe: ein Zehntel des Bildes, auf flachen Handy-Bildschirmen etwas weniger
	local barHeight = math.floor(math.clamp(canvas.Y * 0.1, 36, 110))
	-- letzten Schriftzug merken, damit er beim Ausblenden nicht leer wird
	local last = React.useRef({ title = "", subtitle = "" })
	if banner then
		last.current = {
			title = t(banner.Title),
			subtitle = if banner.Subtitle then t(banner.Subtitle) else "",
		}
	end
	local shown = useMotion.useAnimatedValue(if banner then 1 else 0, Theme.Motion.Gentle)
	local width = math.min(900, canvas.X - Theme.Spacing.L * 2)

	return e(React.Fragment, nil, {
		BarTop = e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			Size = bars:map(function(value: number)
				return UDim2.new(1, 0, 0, barHeight * value)
			end),
			Visible = bars:map(function(value: number)
				return value > 0.01
			end),
			ZIndex = 1,
		}),
		BarBottom = e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = bars:map(function(value: number)
				return UDim2.new(1, 0, 0, barHeight * value)
			end),
			Visible = bars:map(function(value: number)
				return value > 0.01
			end),
			ZIndex = 1,
		}),
		Banner = e("CanvasGroup", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- ohne Kinobalken ist das HUD oben wieder da: dann etwas tiefer, sonst liegt der
			-- Schriftzug über den Menüknöpfen
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, if letterbox then 0.27 else 0.4, (1 - value) * 24)
			end),
			Size = UDim2.fromOffset(width, 150),
			GroupTransparency = shown:map(function(value: number)
				return 1 - value
			end),
			Visible = shown:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Title = e(Label, {
				Text = last.current.title,
				Font = Theme.Fonts.Title,
				TextSize = 68,
				TextColor3 = Theme.Colors.BrassLight,
				Stroke = Theme.Colors.Outline,
				StrokeThickness = 4,
				Size = UDim2.new(1, 0, 0, 84),
			}),
			Line = e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 90),
				Size = shown:map(function(value: number)
					return UDim2.fromOffset(360 * value, 3)
				end),
			}),
			Subtitle = e(Label, {
				Text = last.current.subtitle,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Cream,
				Soft = true,
				Size = UDim2.new(1, 0, 0, 34),
				Position = UDim2.fromOffset(0, 100),
			}),
		}),
		Dialogue = e(SkyDialogue, {
			Line = line,
			Bottom = if letterbox then barHeight + Theme.Spacing.S else props.Bottom,
		}),
	})
end

return MomentOverlay
