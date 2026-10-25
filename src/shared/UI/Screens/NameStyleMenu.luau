--!strict
-- VIP-Namensstil (aus den Einstellungen): der eigene Name im Namensschild in einer Farbe oder
-- als Verlauf aus bis zu drei Farben. Oben die Vorschau (wie das Schild über dem Kopf), darunter
-- fertige Stile zum Antippen und eigene Farben (Farbton, Kräftig, Hell je Farbe). "Übernehmen"
-- schickt den Stil an den Server (NameStyleService prüft: nur VIPs, Werte begrenzt), sichtbar
-- wird er über das Attribut SF_NameStyle (Gameplay.NameStyleCore).
--
-- Ohne VIP: nur die Vorschau – die fertigen Stile wechseln von selbst durch (antippen geht nicht,
-- eigene Farben gibt es nicht), ein freundlicher Hinweis sagt, wo es den Pass gibt (kein
-- Kauf-Knopf).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local NameStyleCore = require(Shared.Gameplay.NameStyleCore)
local Net = require(Shared.Net)
local Shop = require(Shared.Config.Shop)
local Theme = require(Shared.Theme)

local AudioController = require(Shared.Client.Controllers.AudioController)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local Pressable = require(Shared.UI.Components.Pressable)
local useApp = require(Shared.UI.Hooks.useApp)
local usePadSteps = require(Shared.UI.Hooks.usePadSteps)

local e = React.createElement

local PREVIEW_HEIGHT = 110
local CHIP = 46
local STOP = 42
local TRACK_WIDTH, TRACK_HEIGHT, KNOB = 300, 16, 30
-- Ohne VIP wechselt die Vorschau so oft den Stil
local DEMO_INTERVAL = 2.2
local HUE_STEPS = 36

local localPlayer = Players.LocalPlayer

type Hsv = { H: number, S: number, V: number }

local function toHsv(color: Color3): Hsv
	local h, s, v = color:ToHSV()
	return { H = h, S = s, V = math.max(v, NameStyleCore.MinValue) }
end

local function fromHsv(hsv: Hsv): Color3
	return Color3.fromHSV(hsv.H, hsv.S, math.max(hsv.V, NameStyleCore.MinValue))
end

local function sequence(colors: { Color3 }): ColorSequence
	if #colors <= 1 then
		return ColorSequence.new(colors[1] or Theme.Colors.Cream)
	end
	local keys = {}
	for index, color in colors do
		table.insert(keys, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keys)
end

-- Eigener Stil und VIP-Status aus den Attributen (kommen vom Server)
local function useOwnStyle(): ({ Color3 }?, boolean)
	local function read(): ({ Color3 }?, boolean)
		return NameStyleCore.parse(localPlayer:GetAttribute(NameStyleCore.Attribute)),
			localPlayer:GetAttribute(Shop.VipAttribute) == true
	end
	local style, setStyle = React.useState(function()
		return (read())
	end)
	local vip, setVip = React.useState(function()
		local _, value = read()
		return value
	end)
	React.useEffect(function()
		local function update()
			local nextStyle, nextVip = read()
			setStyle(nextStyle)
			setVip(nextVip)
		end
		update()
		local connections = {
			localPlayer:GetAttributeChangedSignal(NameStyleCore.Attribute):Connect(update),
			localPlayer:GetAttributeChangedSignal(Shop.VipAttribute):Connect(update),
		}
		return function()
			for _, connection in connections do
				connection:Disconnect()
			end
		end
	end, {})
	return style, vip
end

---------------------------------------------------------------------------
-- Vorschau: der Name wie im Schild über dem Kopf
---------------------------------------------------------------------------

local function Preview(props: { Colors: { Color3 }, Caption: string, LayoutOrder: number })
	local colors = props.Colors
	return e("Frame", {
		-- (weiß: die Farben kommen ganz aus dem Verlauf darunter)
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, 0, 0, PREVIEW_HEIGHT),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Sky = e("UIGradient", {
			Color = ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.NightDeep),
			Rotation = 90,
		}),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1, Transparency = 0.5 }),
		Name = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = localPlayer.DisplayName,
			FontFace = Theme.Fonts.Display,
			TextSize = 40,
			TextColor3 = if #colors > 1 then Color3.new(1, 1, 1) else colors[1] or Theme.Colors.Cream,
			Size = UDim2.new(1, -24, 0, 54),
			Position = UDim2.new(0.5, 0, 0, 16),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			-- wie im Schild: kräftige dunkle Kontur
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 3 }),
			Colors = #colors > 1 and e("UIGradient", { Color = sequence(colors) }),
		}),
		Caption = e(Label, {
			Text = props.Caption,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.CreamMuted,
			Wrapped = true,
			Size = UDim2.new(1, -24, 0, 34),
			Position = UDim2.new(0.5, 0, 1, -8),
			AnchorPoint = Vector2.new(0.5, 1),
		}),
	})
end

---------------------------------------------------------------------------
-- Runde Farbknöpfe (fertige Stile) und eckige (Farben des eigenen Stils)
---------------------------------------------------------------------------

local function Swatch(props: {
	Colors: { Color3 },
	Selected: boolean,
	Disabled: boolean,
	Round: boolean,
	Size: number,
	LayoutOrder: number,
	Glyph: string?,
	OnActivated: () -> (),
})
	local press = Pressable.usePressable({ OnActivated = props.OnActivated, Disabled = props.Disabled })
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(props.Size, props.Size),
		LayoutOrder = props.LayoutOrder,
		Selectable = not props.Disabled,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	local ring = if props.Selected or press.selected then Theme.Colors.Cream else Theme.Colors.Outline
	return e("TextButton", buttonProps, {
		Scale = e("UIScale", { Scale = press.scale }),
		Corner = e("UICorner", {
			CornerRadius = if props.Round then UDim.new(0.5, 0) else UDim.new(0, Theme.Radius.S),
		}),
		Colors = e("UIGradient", { Color = sequence(props.Colors), Rotation = 30 }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = ring,
			Thickness = if props.Selected then 4 else 2,
		}),
		Glyph = props.Glyph and e(Label, {
			Text = props.Glyph,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 2,
			Size = UDim2.fromScale(1, 1),
		}),
	})
end

---------------------------------------------------------------------------
-- Farbregler: Rille im Farbverlauf, runder Knopf in der gewählten Farbe
---------------------------------------------------------------------------

local function ColorSlider(
	props: {
		Label: string,
		Value: number, -- 0..1
		Min: number?,
		Track: ColorSequence,
		Knob: Color3,
		Step: number,
		Disabled: boolean,
		LayoutOrder: number,
		OnChange: (value: number) -> (),
	}
)
	local trackRef = React.useRef(nil :: GuiObject?)
	local dragging, setDragging = React.useState(false)
	local selected, setSelected = React.useState(false)
	local low = props.Min or 0
	local alpha = math.clamp((props.Value - low) / (1 - low), 0, 1)
	local onChange = props.OnChange

	local function setFromX(x: number)
		local track = trackRef.current
		if not track or props.Disabled then
			return
		end
		local relative = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		onChange(low + relative * (1 - low))
	end

	-- Ziehen: global verfolgen, damit der Finger die Rille verlassen darf
	React.useEffect(function()
		if not dragging then
			return
		end
		local moved = UserInputService.InputChanged:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			then
				setFromX(input.Position.X)
			end
		end)
		local ended = UserInputService.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				setDragging(false)
			end
		end)
		return function()
			moved:Disconnect()
			ended:Disconnect()
		end
	end, { dragging, onChange } :: { any })

	-- Gamepad: links/rechts, solange ausgewählt
	usePadSteps(selected and not props.Disabled, function(direction: number)
		onChange(math.clamp(props.Value + direction * props.Step, low, 1))
		AudioController.play("Hover")
	end)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = props.LayoutOrder,
	}, {
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if props.Disabled then Theme.Colors.CreamMuted else Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -(TRACK_WIDTH + 24), 1, 0),
		}),
		Hit = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, TRACK_WIDTH, 1, 0),
			Position = UDim2.new(1, -KNOB / 2, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
			Selectable = not props.Disabled,
			SelectionImageObject = Pressable.NoSelectionImage,
			ref = function(instance: GuiObject?)
				trackRef.current = instance
				if instance then
					instance.NextSelectionLeft = instance
					instance.NextSelectionRight = instance
				end
			end,
			[React.Event.InputBegan] = function(_: GuiObject, input: InputObject)
				if
					not props.Disabled
					and (
						input.UserInputType == Enum.UserInputType.MouseButton1
						or input.UserInputType == Enum.UserInputType.Touch
					)
				then
					setDragging(true)
					setFromX(input.Position.X)
				end
			end,
			[React.Event.SelectionGained] = function()
				setSelected(true)
			end,
			[React.Event.SelectionLost] = function()
				setSelected(false)
			end,
		}, {
			Groove = e("Frame", {
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, TRACK_HEIGHT),
				Position = UDim2.fromScale(0, 0.5),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Colors = e("UIGradient", { Color = props.Track }),
				Edge = e("UIStroke", {
					Color = if selected then Theme.Colors.Cream else Theme.Colors.Outline,
					Thickness = if selected then 2 else 1.5,
				}),
			}),
			Knob = e("Frame", {
				BackgroundColor3 = props.Knob,
				Size = UDim2.fromOffset(KNOB, KNOB),
				Position = UDim2.fromScale(alpha, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 2,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", {
					Color = if dragging or selected then Theme.Colors.StarWhite else Theme.Colors.Cream,
					Thickness = if dragging or selected then 4 else 3,
				}),
			}),
		}),
	})
end

local function hueTrack(): ColorSequence
	local keys = {}
	for index = 0, 6 do
		table.insert(keys, ColorSequenceKeypoint.new(index / 6, Color3.fromHSV((index / 6) % 1, 0.85, 1)))
	end
	return ColorSequence.new(keys)
end
local HUE_TRACK = hueTrack()

---------------------------------------------------------------------------
-- Menü
---------------------------------------------------------------------------

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function NameStyleMenu(props: Props)
	local t = useApp.useLocale()
	local saved, vip = useOwnStyle()
	local draft, setDraft = React.useState(function(): { Color3 }
		return saved or NameStyleCore.Presets[1].Colors
	end)
	local stop, setStop = React.useState(1)
	local demo, setDemo = React.useState(1)

	-- beim Öffnen: mit dem gespeicherten Stil beginnen
	React.useEffect(function()
		if props.Visible then
			setDraft(saved or NameStyleCore.Presets[1].Colors)
			setStop(1)
		end
	end, { props.Visible })

	-- ohne VIP: die Vorschau zeigt nacheinander die fertigen Stile
	React.useEffect(function()
		if not props.Visible or vip then
			return
		end
		local running = true
		local thread = task.spawn(function()
			while running do
				task.wait(DEMO_INTERVAL)
				setDemo(function(current: number)
					return current % #NameStyleCore.Presets + 1
				end)
			end
		end)
		return function()
			running = false
			pcall(task.cancel, thread)
		end
	end, { props.Visible, vip } :: { any })

	local locked = not vip
	local shown = if locked then NameStyleCore.Presets[demo].Colors else draft
	local index = math.clamp(stop, 1, #draft)
	local hsv = toHsv(draft[index])
	local draftKey = NameStyleCore.key(draft)
	local savedKey = NameStyleCore.key(saved)

	local function setColor(changed: Hsv)
		local nextDraft = table.clone(draft)
		nextDraft[index] = fromHsv(changed)
		setDraft(nextDraft)
	end

	local children: { [string]: any } = {}
	children.Preview = e(Preview, {
		Colors = shown,
		Caption = t("namestyle.preview"),
		LayoutOrder = 1,
	})
	if locked then
		children.Locked = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			Size = UDim2.new(1, 0, 0, 74),
			LayoutOrder = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Star, Thickness = 1, Transparency = 0.4 }),
			Crown = e(Icon, {
				Name = "Vip",
				Size = UDim2.fromOffset(40, 40),
				Position = UDim2.new(0, 14, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}),
			Text = e(Label, {
				Text = t("namestyle.locked"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.StarPale,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, -78, 1, -8),
				Position = UDim2.fromOffset(64, 4),
			}),
		})
	end

	-- fertige Stile
	children.PresetsHeader = e(Label, {
		Text = t("namestyle.presets"),
		Font = Theme.Fonts.BodyBold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Brass,
		XAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = 3,
	})
	local presets: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Wraps = true,
			Padding = UDim.new(0, 10),
		}),
	}
	for order, preset in NameStyleCore.Presets do
		presets[preset.Id] = e(Swatch, {
			Colors = preset.Colors,
			Selected = NameStyleCore.key(shown) == NameStyleCore.key(preset.Colors),
			Disabled = locked,
			Round = true,
			Size = CHIP,
			LayoutOrder = order,
			OnActivated = function()
				setDraft(table.clone(preset.Colors))
				setStop(1)
			end,
		})
	end
	children.Presets = e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, CHIP),
		LayoutOrder = 4,
	}, presets)

	-- eigene Farben und Übernehmen (ohne VIP nicht: dort bleibt es bei der Vorschau)
	if not locked then
		-- eigene Farben: welche Farbe gerade dran ist, dazu oder weg
		children.CustomHeader = e(Label, {
			Text = t("namestyle.custom"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Brass,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = 5,
		})
		local stops: { [string]: any } = {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
			}),
		}
		for order, color in draft do
			stops["Stop" .. order] = e(Swatch, {
				Colors = { color },
				Selected = order == index and not locked,
				Disabled = locked,
				Round = false,
				Size = STOP,
				LayoutOrder = order,
				Glyph = tostring(order),
				OnActivated = function()
					setStop(order)
				end,
			})
		end
		if #draft < NameStyleCore.MaxStops then
			stops.Add = e(Button, {
				Text = t("namestyle.add"),
				Icon = "Plus",
				Variant = "Secondary",
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.fromOffset(170, 44),
				LayoutOrder = 10,
				Disabled = locked,
				OnActivated = function()
					local nextDraft = table.clone(draft)
					-- neue Farbe: Farbton der letzten ein Stück weitergedreht
					local last = toHsv(draft[#draft])
					table.insert(nextDraft, fromHsv({ H = (last.H + 0.12) % 1, S = last.S, V = last.V }))
					setDraft(nextDraft)
					setStop(#nextDraft)
				end,
			})
		end
		if #draft > 1 then
			stops.Remove = e(Button, {
				Text = t("namestyle.remove"),
				Icon = "Minus",
				Variant = "Secondary",
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.fromOffset(170, 44),
				LayoutOrder = 11,
				Disabled = locked,
				OnActivated = function()
					local nextDraft = table.clone(draft)
					table.remove(nextDraft, index)
					setDraft(nextDraft)
					setStop(math.min(index, #nextDraft))
				end,
			})
		end
		children.Stops = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 50),
			LayoutOrder = 6,
		}, stops)

		-- Regler für die gewählte Farbe
		children.Hue = e(ColorSlider, {
			Label = t("namestyle.hue"),
			Value = hsv.H,
			Track = HUE_TRACK,
			Knob = Color3.fromHSV(hsv.H, 0.85, 1),
			Step = 1 / HUE_STEPS,
			Disabled = locked,
			LayoutOrder = 7,
			OnChange = function(value: number)
				setColor({ H = value % 1, S = hsv.S, V = hsv.V })
			end,
		})
		children.Saturation = e(ColorSlider, {
			Label = t("namestyle.saturation"),
			Value = hsv.S,
			Track = ColorSequence.new(Color3.fromHSV(hsv.H, 0, hsv.V), Color3.fromHSV(hsv.H, 1, hsv.V)),
			Knob = fromHsv(hsv),
			Step = 0.05,
			Disabled = locked,
			LayoutOrder = 8,
			OnChange = function(value: number)
				setColor({ H = hsv.H, S = value, V = hsv.V })
			end,
		})
		children.Value = e(ColorSlider, {
			Label = t("namestyle.value"),
			Value = hsv.V,
			Min = NameStyleCore.MinValue,
			Track = ColorSequence.new(
				Color3.fromHSV(hsv.H, hsv.S, NameStyleCore.MinValue),
				Color3.fromHSV(hsv.H, hsv.S, 1)
			),
			Knob = fromHsv(hsv),
			Step = 0.05,
			Disabled = locked,
			LayoutOrder = 9,
			OnChange = function(value: number)
				setColor({ H = hsv.H, S = hsv.S, V = value })
			end,
		})

		-- Übernehmen / zurück zur Shop-Farbe
		local wearing = not locked and draftKey == savedKey
		children.Actions = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 62),
			LayoutOrder = 10,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, Theme.Spacing.M),
			}),
			Reset = saved ~= nil and not locked and e(Button, {
				Text = t("namestyle.reset"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(190, 56),
				LayoutOrder = 1,
				OnActivated = function()
					Net.event(Net.Events.NameStyle):FireServer({})
				end,
			}),
			Saved = wearing and e(Label, {
				Text = t("namestyle.saved"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Mint,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(220, 56),
				LayoutOrder = 2,
			}),
			Save = not wearing and e(Button, {
				Text = t("namestyle.save"),
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(210, 56),
				LayoutOrder = 3,
				Disabled = locked,
				Sound = "Sparkle",
				OnActivated = function()
					Net.event(Net.Events.NameStyle):FireServer(NameStyleCore.packAll(draft))
				end,
			}),
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("namestyle.title"),
		Accent = Theme.Colors.Pink,
		-- ohne VIP nur Vorschau und Stile: kleineres Panel
		Height = if locked then 420 else nil,
		OnClose = props.OnClose,
	}, children)
end

return NameStyleMenu
