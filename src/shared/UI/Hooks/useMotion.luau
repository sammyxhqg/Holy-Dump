--!strict
-- Animations-Hooks auf Basis der Theme-Motion-Tokens.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local useMotion = {}

-- Tweent eine Zahl weich zum Ziel und liefert sie als Binding.
function useMotion.useAnimatedValue(target: number, motion: Theme.MotionToken?): any
	local binding, setBinding = React.useBinding(target)
	local holder = React.useRef(nil :: NumberValue?)

	React.useEffect(function()
		local value = Instance.new("NumberValue")
		value.Value = target
		local connection = value.Changed:Connect(setBinding)
		holder.current = value
		return function()
			connection:Disconnect()
			value:Destroy()
		end
	end, {})

	React.useEffect(function()
		local value = holder.current
		if not value then
			return
		end
		local token = motion or Theme.Motion.Smooth
		local tween = TweenService:Create(
			value,
			TweenInfo.new(token.Time, token.Style, token.Direction),
			{ Value = target }
		)
		tween:Play()
		return function()
			tween:Cancel()
		end
	end, { target })

	return binding
end

-- Laufende Zeit in Sekunden seit dem Mount, als Binding (pro Frame aktualisiert).
function useMotion.useClock(): any
	local binding, setBinding = React.useBinding(0)
	React.useEffect(function()
		local start = os.clock()
		local connection = RunService.RenderStepped:Connect(function()
			setBinding(os.clock() - start)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return binding
end

-- Hält eine Komponente nach visible=false noch "delay" Sekunden gerendert,
-- damit Ausblend-Animationen zu Ende laufen können.
function useMotion.useDelayedUnmount(visible: boolean, delay: number): boolean
	local rendered, setRendered = React.useState(visible)
	React.useEffect(function()
		if visible then
			setRendered(true)
			return
		end
		local thread = task.delay(delay, function()
			setRendered(false)
		end)
		return function()
			task.cancel(thread)
		end
	end, { visible })
	return visible or rendered
end

-- Liefert true einen Frame nach dem Mount (für Einblend-Animationen).
function useMotion.useMounted(): boolean
	local mounted, setMounted = React.useState(false)
	React.useEffect(function()
		local thread = task.defer(setMounted, true)
		return function()
			task.cancel(thread)
		end
	end, {})
	return mounted
end

return useMotion
