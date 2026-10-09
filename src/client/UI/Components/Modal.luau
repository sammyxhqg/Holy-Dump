--!strict
-- Modales Panel mit abgedunkeltem Hintergrund. Gleitet weich ein/aus,
-- schließt per Close-Button, Klick auf den Hintergrund oder Gamepad-B.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AppStore = require(script.Parent.Parent.Parent.Stores.AppStore)
local IconButton = require(script.Parent.IconButton)
local Label = require(script.Parent.Label)
local useMotion = require(script.Parent.Parent.Hooks.useMotion)
local useViewport = require(script.Parent.Parent.Hooks.useViewport)

local e = React.createElement

export type Props = {
	Visible: boolean,
	Title: string,
	Icon: string?,
	Accent: Color3?,
	OnClose: () -> (),
	Width: number?,
	children: any?,
}

local function ModalContent(props: Props)
	local mounted = useMotion.useMounted()
	local shown = props.Visible and mounted
	local progress = useMotion.useAnimatedValue(if shown then 1 else 0, Theme.Motion.Slide)
	local canvas = useViewport.useCanvasSize()
	local panelRef = React.useRef(nil :: GuiObject?)

	local width = math.min(props.Width or Theme.Size.PanelWidth, canvas.X - Theme.Spacing.L * 2)
	local height = math.min(Theme.Size.PanelMaxHeight, canvas.Y - Theme.Spacing.L * 2)
	local accent = props.Accent or Theme.Colors.Star

	-- Gamepad: B schließt, Auswahl springt ins Panel
	React.useEffect(function()
		if not props.Visible then
			return
		end
		ContextActionService:BindActionAtPriority("SF_CloseModal", function(_, state)
			if state == Enum.UserInputState.Begin then
				props.OnClose()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)

		local thread = task.delay(0.05, function()
			if AppStore:get().input == "Gamepad" and panelRef.current then
				GuiService:Select(panelRef.current)
			end
		end)
		return function()
			task.cancel(thread)
			ContextActionService:UnbindAction("SF_CloseModal")
		end
	end, { props.Visible })

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Theme.ZIndex.Modal,
	}, {
		Backdrop = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			Selectable = false,
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = progress:map(function(value: number)
				return 1 - value * 0.5
			end),
			-- Übergroß, damit auch Topbar und Safe-Area-Ränder abgedunkelt werden
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			[React.Event.Activated] = props.OnClose,
		}),

		Panel = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = progress:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromOffset(width, height),
			Position = progress:map(function(value: number)
				return UDim2.new(0.5, 0, 0.5, (1 - value) * 48)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ref = panelRef,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
			-- Eigener Hintergrund-Frame: ein UIGradient direkt auf der CanvasGroup
			-- würde den gesamten Inhalt mit einfärben
			Background = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				-- Eingerückt, damit die Kontur nicht von der CanvasGroup abgeschnitten wird
				Size = UDim2.new(1, -Theme.Stroke.Thick * 2, 1, -Theme.Stroke.Thick * 2),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 0,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
				Gradient = e("UIGradient", { Color = Theme.Gradients.Panel, Rotation = 90 }),
				Stroke = e("UIStroke", {
					Color = accent,
					Thickness = Theme.Stroke.Thick,
					Transparency = 0.15,
				}),
			}),

			Header = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 84),
			}, {
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, Theme.Spacing.XL),
					PaddingRight = UDim.new(0, Theme.Spacing.L),
				}),
				Title = e(Label, {
					Text = props.Title,
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.H2,
					TextColor3 = accent,
					Stroke = Theme.Colors.Outline,
					StrokeThickness = Theme.Stroke.Medium,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -80, 1, 0),
				}),
				Close = e(IconButton, {
					Icon = "Close",
					Accent = Theme.Colors.Pink,
					Size = 60,
					Position = UDim2.new(1, 0, 0.5, 0),
					AnchorPoint = Vector2.new(1, 0.5),
					Sound = "Close",
					OnActivated = props.OnClose,
				}),
			}),

			Divider = e("Frame", {
				BackgroundColor3 = accent,
				BackgroundTransparency = 0.6,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -Theme.Spacing.XL * 2, 0, 3),
				Position = UDim2.new(0.5, 0, 0, 84),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			}),

			Body = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 1, -96),
				Position = UDim2.fromOffset(0, 92),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = 6,
				ScrollBarImageColor3 = Theme.Colors.TextMuted,
				Selectable = false,
			}, {
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, Theme.Spacing.XL),
					PaddingRight = UDim.new(0, Theme.Spacing.XL),
					PaddingTop = UDim.new(0, Theme.Spacing.M),
					PaddingBottom = UDim.new(0, Theme.Spacing.XL),
				}),
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, Theme.Spacing.M),
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
				}),
				Content = e(React.Fragment, nil, props.children),
			}),
		}),
	})
end

local function Modal(props: Props)
	local render = useMotion.useDelayedUnmount(props.Visible, Theme.Motion.Slide.Time)
	if not render then
		return nil
	end
	return e(ModalContent, props)
end

return Modal
