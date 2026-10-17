--!strict
-- Modales Panel als Sternwarten-Plakette: Emaille, Messing-Doppelkante,
-- Sternbild-Ornament, Titel in der Logo-Schrift. Gleitet weich ein/aus,
-- schließt per Medaillon-Button, Klick auf den Hintergrund oder Gamepad-B.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Icon = require(script.Parent.Icon)
local IconButton = require(script.Parent.IconButton)
local Plaque = require(script.Parent.Plaque)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useViewport = require(ReplicatedStorage.Shared.UI.Hooks.useViewport)

local e = React.createElement

local HEADER = 84

export type Props = {
	Visible: boolean,
	Title: string,
	Accent: Color3?, -- Farbe des Sterns im Zierstrich unter dem Titel
	OnClose: () -> (),
	Width: number?,
	Height: number?, -- Standard: Theme.Size.PanelMaxHeight
	Scroll: boolean?, -- false: der Inhalt füllt das Panel selbst (kein Scrollen, kein Listen-Layout)
	Sticky: boolean?, -- true: ein Tipp auf den Hintergrund schließt nicht (z. B. laufender Tausch)
	children: any?,
}

-- Titel wie das Logo: Messing mit dunkler Extrusion
local function Title(props: { Text: string })
	local function layer(color: Color3, offset: number, z: number)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = props.Text,
			FontFace = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = color,
			Size = UDim2.fromScale(1, 1),
			Position = UDim2.fromOffset(0, offset),
			ZIndex = z,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -140, 0, 40),
		Position = UDim2.new(0.5, 0, 0, 22),
		AnchorPoint = Vector2.new(0.5, 0),
	}, {
		Depth = layer(Theme.Colors.BrassDark, 3, 1),
		Face = layer(Theme.Colors.Brass, 0, 2),
	})
end

-- Zierstrich: zwei feine Linien mit einem kleinen Stern in der Mitte
local function Flourish(props: { Accent: Color3, Y: number })
	local function line(side: number)
		return e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(90, 1),
			Position = UDim2.new(0.5, side * 18, 0.5, 0),
			AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.fromOffset(0, props.Y),
	}, {
		Left = line(-1),
		Right = line(1),
		Star = e(Icon, {
			Name = "Star",
			Color = props.Accent,
			Tint = true,
			Size = UDim2.fromOffset(16, 16),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
	})
end

local function ModalContent(props: Props)
	local mounted = useMotion.useMounted()
	local shown = props.Visible and mounted
	local progress = useMotion.useAnimatedValue(if shown then 1 else 0, Theme.Motion.Slide)
	local canvas = useViewport.useCanvasSize()
	local panelRef = React.useRef(nil :: GuiObject?)

	-- Tipp auf den Hintergrund: schließen mit demselben Ton wie der Schließen-Knopf
	local onClose = props.OnClose
	local closeByBackdrop = React.useCallback(function()
		AudioController.play("Close")
		onClose()
	end, { onClose })

	local width = math.min(props.Width or Theme.Size.PanelWidth, canvas.X - Theme.Spacing.L * 2)
	local height = math.min(props.Height or Theme.Size.PanelMaxHeight, canvas.Y - Theme.Spacing.L * 2)

	-- Gamepad: B schließt, Auswahl springt ins Panel
	React.useEffect(function()
		if not props.Visible then
			return
		end
		ContextActionService:BindActionAtPriority("SF_CloseModal", function(_, state)
			if state == Enum.UserInputState.Begin then
				AudioController.play("Close") -- (wie der Schließen-Knopf)
				props.OnClose()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)

		local thread = task.delay(0.05, function()
			local panel = panelRef.current
			if AppStore:get().input == "Gamepad" and panel then
				-- hat sich ein Knopf im Panel schon selbst ausgewählt (AutoSelect)? Dann bleibt es dabei
				local selected = GuiService.SelectedObject
				if not (selected and selected:IsDescendantOf(panel)) then
					GuiService:Select(panel)
				end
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
				return 1 - value * (1 - Theme.Panel.Backdrop)
			end),
			-- Übergroß, damit auch Topbar und Safe-Area-Ränder abgedunkelt werden
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			[React.Event.Activated] = if props.Sticky then nil else closeByBackdrop,
		}),

		Panel = e("CanvasGroup", {
			BackgroundTransparency = 1,
			GroupTransparency = progress:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromOffset(width, height),
			Position = progress:map(function(value: number)
				return UDim2.new(0.5, 0, 0.5, (1 - value) * 36)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			-- (immer über dem Hintergrund, unabhängig von der Reihenfolge der Kinder)
			ZIndex = 2,
			ref = panelRef,
		}, {
			-- fängt Tipps auf leere Stellen im Panel ab – sonst gingen sie durch Rahmen und
			-- Texte hindurch an den Hintergrund und schlössen das Menü
			Sink = e("TextButton", {
				Text = "",
				AutoButtonColor = false,
				Selectable = false,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 0,
			}),
			Plaque = e(Plaque, { Ornament = true }),
			Title = e(Title, { Text = props.Title }),
			Flourish = e(Flourish, { Accent = props.Accent or Theme.Colors.Brass, Y = 66 }),
			Close = e(IconButton, {
				Icon = "Close",
				Accent = Theme.Colors.Cream,
				Size = 44,
				Position = UDim2.new(1, -Theme.Spacing.L, 0, Theme.Spacing.L),
				AnchorPoint = Vector2.new(1, 0),
				Sound = "Close",
				OnActivated = props.OnClose,
			}),

			Fixed = props.Scroll == false and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 1, -(HEADER + 12)),
				Position = UDim2.fromOffset(0, HEADER + 4),
			}, {
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, Theme.Spacing.L),
					PaddingRight = UDim.new(0, Theme.Spacing.L),
					PaddingTop = UDim.new(0, Theme.Spacing.S),
					PaddingBottom = UDim.new(0, Theme.Spacing.L),
				}),
				Content = e(React.Fragment, nil, props.children),
			}),

			Body = props.Scroll ~= false and e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 1, -(HEADER + 12)),
				Position = UDim2.fromOffset(0, HEADER + 4),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollBarImageTransparency = 0.4,
				Selectable = false,
			}, {
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, Theme.Spacing.XL),
					PaddingRight = UDim.new(0, Theme.Spacing.XL),
					PaddingTop = UDim.new(0, Theme.Spacing.S),
					PaddingBottom = UDim.new(0, Theme.Spacing.XL),
				}),
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, Theme.Spacing.S),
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
