--!strict
-- Gemeinsame Interaktions-Logik für alle Buttons: Hover, Drücken,
-- Gamepad-Auswahl, Sounds und Auto-Select. Liefert Zustand + Event-Props.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local FocusController = require(ReplicatedStorage.Shared.Client.Controllers.FocusController)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

-- Leeres Auswahl-Bild: die Gamepad-Auswahl wird selbst als Ring dargestellt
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
	hovered: boolean, -- Maus darüber oder per Gamepad ausgewählt
	selected: boolean, -- nur Gamepad-Auswahl (zeigt den Fokus-Ring)
	pressed: boolean,
	scale: any, -- Binding
	sink: any, -- Binding 0..1 für "nach unten drücken"
	ref: any,
	events: { [any]: any },
}

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.KeyCode == Enum.KeyCode.ButtonA
end

local function usePressable(options: Options): Result
	local hovered, setHovered = React.useState(false)
	local selected, setSelected = React.useState(false)
	local pressed, setPressed = React.useState(false)
	local ref = React.useRef(nil :: GuiObject?)

	local active = not options.Disabled
	local lifted = hovered or selected
	local targetScale = if not active
		then 1
		elseif pressed then Theme.Motion.Scale.Press
		elseif lifted then Theme.Motion.Scale.Hover
		else 1
	local scale =
		useMotion.useAnimatedValue(targetScale, if pressed then Theme.Motion.Snappy else Theme.Motion.Pop)
	local sink = useMotion.useAnimatedValue(if pressed and active then 1 else 0, Theme.Motion.Snappy)

	-- Gamepad: beim Erscheinen automatisch auswählen (und als Vorschlag merken, falls
	-- der Controller erst später in die Hand genommen wird)
	React.useEffect(function()
		local instance = ref.current
		if not options.AutoSelect or not instance then
			return
		end
		FocusController.offer(instance)
		return function()
			FocusController.withdraw(instance)
		end
	end, { options.AutoSelect })

	local function lift()
		if not lifted and active then
			AudioController.play("Hover")
		end
	end

	local events = {
		[React.Event.Activated] = function()
			if active then
				AudioController.play(options.Sound or "Click")
				options.OnActivated()
			end
		end,
		[React.Event.MouseEnter] = function()
			lift()
			setHovered(true)
		end,
		[React.Event.MouseLeave] = function()
			setHovered(false)
			setPressed(false)
		end,
		[React.Event.SelectionGained] = function()
			lift()
			setSelected(true)
		end,
		[React.Event.SelectionLost] = function()
			setSelected(false)
			setPressed(false)
		end,
		[React.Event.InputBegan] = function(_: GuiObject, input: InputObject)
			if isPress(input) then
				setPressed(true)
			end
		end,
		[React.Event.InputEnded] = function(_: GuiObject, input: InputObject)
			if isPress(input) then
				setPressed(false)
				if input.UserInputType == Enum.UserInputType.Touch then
					setHovered(false)
				end
			end
		end,
	}

	return {
		hovered = lifted and active,
		selected = selected and active,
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
