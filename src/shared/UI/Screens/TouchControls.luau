--!strict
-- Touch-Steuerung: schwebender Stick auf der linken Bildhälfte – er erscheint dort, wo der
-- Daumen aufsetzt, und wandert mit, wenn der Daumen weiter zieht als der Stick reicht (so
-- muss man nie zurück zur Mitte). Rechts ein großer Sprung-Button, im Bogen darum Aktion und
-- Sprint mit reichlich Abstand (gedrückt halten = halten). Die rechte Bildhälfte außerhalb der
-- Buttons bleibt für die Kamera frei.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Medallion = require(Shared.UI.Components.Medallion)
local useViewport = require(Shared.UI.Hooks.useViewport)

local InputController = require(Shared.Client.Controllers.InputController)

local e = React.createElement

local STICK_RADIUS = 66 -- maximale Auslenkung in Referenz-Pixeln
local STICK_DEADZONE = 0.12
local BASE_SIZE = 160
local KNOB_SIZE = 72
-- Buttons rechts: Sprung groß in der Ecke, Aktion und Sprint im Bogen darum
local JUMP_SIZE = 136
local SIDE_SIZE = 98
local JUMP_INSET = 34 + JUMP_SIZE / 2 -- Abstand der Sprung-Mitte vom Rand
-- Mittenabstand Sprung -> Aktion/Sprint: beide Radien plus ~40 Lücke
local RING = JUMP_SIZE / 2 + SIDE_SIZE / 2 + 40

local function Stick()
	local scale = useViewport.useUIScale()
	local zoneRef = React.useRef(nil :: GuiObject?)
	local origin, setOrigin = React.useBinding(nil :: Vector2?)
	local offset, setOffset = React.useBinding(Vector2.zero)
	local active = React.useRef(nil :: InputObject?)

	-- Bildschirm-Pixel -> Referenz-Pixel innerhalb der Zone
	local function toLocal(position: Vector3): Vector2
		local zone = zoneRef.current
		if not zone then
			return Vector2.zero
		end
		local inset = GuiService:GetGuiInset()
		local screen = Vector2.new(position.X, position.Y) + inset
		return (screen - zone.AbsolutePosition) / scale
	end

	local function release()
		active.current = nil
		setOrigin(nil)
		setOffset(Vector2.zero)
		InputController.setTouchMove(Vector2.zero)
	end

	React.useEffect(function()
		local moved = UserInputService.TouchMoved:Connect(function(input)
			if input ~= active.current then
				return
			end
			local start = origin:getValue()
			if not start then
				return
			end
			local finger = toLocal(input.Position)
			local delta = finger - start
			if delta.Magnitude > STICK_RADIUS then
				-- der Stick wandert mit: der Fuß folgt dem Daumen, der Knopf bleibt am Rand
				delta = delta.Unit * STICK_RADIUS
				setOrigin(finger - delta)
			end
			setOffset(delta)
			local value = delta / STICK_RADIUS
			if value.Magnitude < STICK_DEADZONE then
				value = Vector2.zero
			end
			-- Bildschirm-Y zeigt nach unten, Bewegung "vorwärts" ist oben
			InputController.setTouchMove(Vector2.new(value.X, -value.Y))
		end)
		local ended = UserInputService.TouchEnded:Connect(function(input)
			if input == active.current then
				release()
			end
		end)
		return function()
			moved:Disconnect()
			ended:Disconnect()
			release()
		end
	end, { scale })

	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.45, 0.75),
		Position = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0, 1),
		ref = zoneRef,
		[React.Event.InputBegan] = function(_, input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Touch or active.current then
				return
			end
			active.current = input
			setOrigin(toLocal(input.Position))
			setOffset(Vector2.zero)
		end,
	}, {
		-- Ruheposition, solange kein Finger liegt
		Base = e("Frame", {
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = origin:map(function(value: Vector2?)
				return if value then 0.45 else 0.7
			end),
			Size = UDim2.fromOffset(BASE_SIZE, BASE_SIZE),
			Position = origin:map(function(value: Vector2?)
				if value then
					return UDim2.fromOffset(value.X, value.Y)
				end
				-- etwas Abstand zum linken Rand (Notch/abgerundete Ecken im Querformat)
				return UDim2.new(
					0,
					Theme.Spacing.XXL * 1.5 + BASE_SIZE / 2,
					1,
					-(Theme.Spacing.XL + BASE_SIZE / 2)
				)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 2, Transparency = 0.35 }),
			Knob = e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				Size = UDim2.fromOffset(KNOB_SIZE, KNOB_SIZE),
				Position = offset:map(function(value: Vector2)
					return UDim2.new(0.5, value.X, 0.5, value.Y)
				end),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Core = e("Frame", {
					BackgroundColor3 = Theme.Colors.EnamelLight,
					Size = UDim2.new(1, -8, 1, -8),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				}),
			}),
		}),
	})
end

local function HoldButton(props: {
	Action: "Jump" | "Sprint" | "Action",
	Icon: string,
	Accent: Color3,
	Size: number,
	Position: UDim2,
})
	local pressed, setPressed = React.useState(false)
	local current = React.useRef(nil :: InputObject?)

	React.useEffect(function()
		local ended = UserInputService.TouchEnded:Connect(function(input)
			if input == current.current then
				current.current = nil
				setPressed(false)
				InputController.setTouch(props.Action, false)
			end
		end)
		return function()
			ended:Disconnect()
			InputController.setTouch(props.Action, false)
		end
	end, {})

	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Size, props.Size),
		Position = props.Position,
		AnchorPoint = Vector2.new(0.5, 0.5),
		[React.Event.InputBegan] = function(_, input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Touch or current.current then
				return
			end
			current.current = input
			setPressed(true)
			InputController.setTouch(props.Action, true)
		end,
	}, {
		Scale = e("UIScale", { Scale = if pressed then 0.9 else 1 }),
		Medallion = e(Medallion, {
			Icon = props.Icon,
			Accent = props.Accent,
			Size = props.Size,
			Lit = pressed,
		}),
		Glow = pressed and e(Icon, {
			Name = "Glow",
			Color = props.Accent,
			Tint = true,
			Transparency = 0.5,
			Size = UDim2.fromScale(1.6, 1.6),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 0,
		}),
	})
end

export type Props = {
	Action: boolean?, -- false: ohne Aktions-Knopf (Lobby)
	Dragon: boolean?, -- true: Flug als Sternbild-Drache (Aktion = Feuer, Sprint = Schild)
}

local function TouchControls(props: Props)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Stick = e(Stick),
		Jump = e(HoldButton, {
			Action = "Jump",
			Icon = "Up",
			Accent = Theme.Colors.Star,
			Size = JUMP_SIZE,
			Position = UDim2.new(1, -JUMP_INSET, 1, -JUMP_INSET),
		}),
		-- Aktion links neben Sprung, Sprint darüber – im Bogen, mit gut einem Daumen Abstand
		Action = props.Action ~= false and e(HoldButton, {
			Action = "Action",
			Icon = if props.Dragon then "Fire" else "Down",
			Accent = if props.Dragon then Theme.Colors.Star else Theme.Colors.Pink,
			Size = SIDE_SIZE,
			Position = UDim2.new(1, -(JUMP_INSET + RING), 1, -(JUMP_INSET - 22)),
		}),
		Sprint = e(HoldButton, {
			Action = "Sprint",
			Icon = if props.Dragon then "Shield" else "Sprint",
			Accent = Theme.Colors.Cyan,
			Size = SIDE_SIZE,
			Position = UDim2.new(1, -(JUMP_INSET - 22), 1, -(JUMP_INSET + RING)),
		}),
	})
end

return TouchControls
