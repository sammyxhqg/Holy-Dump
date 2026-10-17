--!strict
-- Laternen-Ring (Laternental): solange die eigene Laterne leuchtet, zeigt rechts unter den
-- Sammel-Zählern ein Ring aus zwölf Lichtpunkten, wie lange noch. In den letzten Sekunden
-- (Config.HollowMechanics.Lantern.WarnTime) flackert er. Daten: HollowController.Store.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local HollowMechanics = require(Shared.Config.HollowMechanics)
local Theme = require(Shared.Theme)

local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local HollowController = require(script.Parent.Parent.Parent.Controllers.HollowController)

local e = React.createElement

local DOTS = 12
local SIZE = 84
local ORANGE = HollowMechanics.Lantern.Color

local function LanternRing()
	local state = useStore(HollowController.Store, function(value: HollowController.HollowState)
		return value
	end)
	-- Rest (0..1) und Flackern (0..1) laufen als Bindings, ohne die Liste neu zu bauen
	local left, setLeft = React.useBinding(0)
	local flicker, setFlicker = React.useBinding(0)
	-- (brennt die Laterne von selbst aus, ändert sich im Store nichts: der Ring meldet das
	-- Ende selbst, damit er neu gezeichnet wird und verschwindet)
	local _, setExpired = React.useState(0)
	local lit = state.lanternUntil > os.clock()

	React.useEffect(function()
		if not lit then
			setLeft(0)
			return
		end
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local remaining = state.lanternUntil - os.clock()
			if remaining <= 0 then
				connection:Disconnect()
				setLeft(0)
				setExpired(state.lanternUntil)
				return
			end
			setLeft(math.clamp(remaining / math.max(state.lanternDuration, 0.1), 0, 1))
			if remaining < HollowMechanics.Lantern.WarnTime then
				setFlicker(if math.floor(os.clock() * 8) % 2 == 0 then 1 else 0.35)
			else
				setFlicker(1)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { state.lanternUntil, state.lanternDuration, lit } :: { any })

	local shown = useMotion.useAnimatedValue(if lit then 1 else 0, Theme.Motion.Pop)

	local dots = {}
	for index = 1, DOTS do
		local angle = (index - 1) / DOTS * math.pi * 2 - math.pi / 2
		local radius = SIZE / 2 - 9
		dots["Dot" .. index] = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = ORANGE,
			-- Punkt index brennt, solange mehr als (index - 1) / DOTS übrig ist
			BackgroundTransparency = React.joinBindings({ left = left, flicker = flicker })
				:map(function(values: { left: number, flicker: number })
					local on = values.left * DOTS > index - 1
					return if on then 1 - values.flicker else 0.85
				end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		})
	end

	return e("CanvasGroup", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Theme.Spacing.M, 0, Theme.Spacing.M + 150),
		Size = UDim2.fromOffset(SIZE, SIZE),
		BackgroundTransparency = 1,
		GroupTransparency = shown:map(function(value: number)
			return 1 - value
		end),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
	}, {
		Plate = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.3 }),
		}),
		-- der kleine Kürbis in der Mitte
		Pumpkin = e("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.54),
			Size = UDim2.fromOffset(30, 26),
			BackgroundColor3 = ORANGE,
			BackgroundTransparency = flicker:map(function(value: number)
				return 1 - value
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.45, 0) }),
			Stem = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 0, 2),
				Size = UDim2.fromOffset(6, 8),
				BackgroundColor3 = Theme.Colors.Mint,
				BorderSizePixel = 0,
			}),
		}),
		Dots = e(React.Fragment, nil, dots),
	})
end

return LanternRing
