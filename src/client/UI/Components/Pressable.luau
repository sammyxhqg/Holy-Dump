--!strict
-- Gemeinsame Interaktions-Logik für alle Buttons: Hover, Drücken,
-- Gamepad-Auswahl, Sounds und Auto-Select. Liefert Zustand + Event-Props.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(script.Parent.Parent.Parent.Controllers.AudioController)
local AppStore = require(script.Parent.Parent.Parent.Stores.AppStore)
local useMotion = require(script.Parent.Parent.Hooks.useMotion)

-- Leeres Auswahl-Bild: die Auswahl wird stattdessen als Hover dargestellt
local NO_SELECTION_IMAGE = Instance.new("Frame")
NO_SELECTION_IMAGE.BackgroundTransparency = 1
NO_SELECTION_IMAGE.Size = UDim2.fromScale(0, 0)

export type Options = {
	OnActivated: () -> (),
	Disabled: boolean?,
	AutoSelect: boolean?,
	Sound: string?, -- Standard: "Click"
}

export type Result = {
	hovered: boolean,
	pressed: boolean,
	scale: any, -- Binding
	sink: any, -- Binding 0..1 für "nach unten drücken"
	ref: any,
	events: { [any]: any },
}

local function usePressable(options: Options): Result
	local hovered, setHovered = React.useState(false)
	local pressed, setPressed = React.useState(false)
	local ref = React.useRef(nil :: GuiObject?)

	local active = not options.Disabled
	local targetScale = if not active
		then 1
		elseif pressed then Theme.Motion.Scale.Press
		elseif hovered then Theme.Motion.Scale.Hover
		else 1
	local scale =
		useMotion.useAnimatedValue(targetScale, if pressed then Theme.Motion.Snappy else Theme.Motion.Pop)
	local sink = useMotion.useAnimatedValue(if pressed and active then 1 else 0, Theme.Motion.Snappy)

	-- Gamepad: beim Erscheinen automatisch auswählen
	React.useEffect(function()
		if options.AutoSelect and AppStore:get().input == "Gamepad" and ref.current then
			GuiService.SelectedObject = ref.current
		end
	end, { options.AutoSelect })

	local function setHover(value: boolean)
		if value and not hovered and active then
			AudioController.play("Hover")
		end
		setHovered(value)
	end

	local events = {
		[React.Event.Activated] = function()
			if active then
				AudioController.play(options.Sound or "Click")
				options.OnActivated()
			end
		end,
		[React.Event.MouseEnter] = function()
			setHover(true)
		end,
		[React.Event.MouseLeave] = function()
			setHover(false)
			setPressed(false)
		end,
		[React.Event.SelectionGained] = function()
			setHover(true)
		end,
		[React.Event.SelectionLost] = function()
			setHover(false)
			setPressed(false)
		end,
		[React.Event.InputBegan] = function(_: GuiObject, input: InputObject)
			local kind = input.UserInputType
			if
				kind == Enum.UserInputType.MouseButton1
				or kind == Enum.UserInputType.Touch
				or input.KeyCode == Enum.KeyCode.ButtonA
			then
				setPressed(true)
			end
		end,
		[React.Event.InputEnded] = function(_: GuiObject, input: InputObject)
			local kind = input.UserInputType
			if
				kind == Enum.UserInputType.MouseButton1
				or kind == Enum.UserInputType.Touch
				or input.KeyCode == Enum.KeyCode.ButtonA
			then
				setPressed(false)
				if kind == Enum.UserInputType.Touch then
					setHovered(false)
				end
			end
		end,
	}

	return {
		hovered = hovered and active,
		pressed = pressed and active,
		scale = scale,
		sink = sink,
		ref = ref,
		events = events,
	}
end

return {
	usePressable = usePressable,
	NoSelectionImage = NO_SELECTION_IMAGE,
}
