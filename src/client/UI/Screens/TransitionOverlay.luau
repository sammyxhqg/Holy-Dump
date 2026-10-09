--!strict
-- Play-Übergang: Ein Stern saust mit Funkenschweif über den Bildschirm,
-- explodiert in goldenes Licht, das den Bildschirm füllt. Verdeckt erfolgt
-- der Spawn, danach blendet das Licht weich in die Lobby aus.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(script.Parent.Parent.Parent.Controllers.AudioController)
local GameFlowController = require(script.Parent.Parent.Parent.Controllers.GameFlowController)
local Icon = require(script.Parent.Parent.Components.Icon)
local useApp = require(script.Parent.Parent.Hooks.useApp)
local useViewport = require(script.Parent.Parent.Hooks.useViewport)

local e = React.createElement

local FLY_TIME = Theme.Motion.Sweep.Time
local BURST_TIME = 0.55
local REVEAL_TIME = Theme.Motion.Gentle.Time
local MIN_HOLD = 0.25
local TRAIL_COUNT = 7
local TRAIL_GAP = 0.035

local START = Vector2.new(-0.12, 0.92)
local CONTROL = Vector2.new(0.2, 0.15)
local FINISH = Vector2.new(0.5, 0.45)

type Stage = "Idle" | "Fly" | "Burst" | "Hold" | "Reveal"

local function ease(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)
end

-- Quadratische Bézier-Kurve für die Flugbahn des Sterns
local function curve(alpha: number): Vector2
	local inv = 1 - alpha
	return START * inv * inv + CONTROL * 2 * inv * alpha + FINISH * alpha * alpha
end

local function TransitionOverlay()
	local phase = useApp.useAppState(function(state)
		return state.phase
	end)
	local canvas = useViewport.useCanvasSize()
	local diagonal = canvas.Magnitude

	local stage, setStage = React.useState("Idle" :: Stage)
	local stageStart = React.useRef(0)
	local lobbyReady = React.useRef(false)

	local starAlpha, setStarAlpha = React.useBinding(0)
	local burst, setBurst = React.useBinding(0)
	local reveal, setReveal = React.useBinding(0)

	local function goTo(nextStage: Stage)
		stageStart.current = os.clock()
		setStage(nextStage)
	end

	-- Start beim Wechsel in die Übergangsphase
	React.useEffect(function()
		if phase == "Transition" and stage == "Idle" then
			lobbyReady.current = false
			setStarAlpha(0)
			setBurst(0)
			setReveal(0)
			AudioController.play("Whoosh")
			goTo("Fly")
		elseif phase == "Lobby" then
			lobbyReady.current = true
		end
	end, { phase })

	-- Ablaufsteuerung pro Frame
	React.useEffect(function()
		if stage == "Idle" then
			return
		end
		local connection = RunService.RenderStepped:Connect(function()
			local elapsed = os.clock() - stageStart.current
			if stage == "Fly" then
				setStarAlpha(math.min(elapsed / FLY_TIME, 1))
				if elapsed >= FLY_TIME then
					AudioController.play("Sparkle")
					goTo("Burst")
				end
			elseif stage == "Burst" then
				setBurst(math.min(elapsed / BURST_TIME, 1))
				if elapsed >= BURST_TIME then
					goTo("Hold")
					-- Bildschirm ist verdeckt: jetzt spawnen
					task.spawn(function()
						if not GameFlowController.enterLobby() then
							setStage("Idle")
						end
					end)
				end
			elseif stage == "Hold" then
				if lobbyReady.current and elapsed >= MIN_HOLD then
					goTo("Reveal")
				end
			elseif stage == "Reveal" then
				setReveal(math.min(elapsed / REVEAL_TIME, 1))
				if elapsed >= REVEAL_TIME then
					setStage("Idle")
				end
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { stage })

	if stage == "Idle" then
		return nil
	end

	local function starPosition(offset: number)
		return starAlpha:map(function(alpha: number)
			local eased = ease(alpha - offset, Theme.Motion.Sweep.Style, Theme.Motion.Sweep.Direction)
			local point = curve(eased)
			return UDim2.fromScale(point.X, point.Y)
		end)
	end

	local trail = {}
	for index = 1, TRAIL_COUNT do
		local size = 70 * (1 - index / (TRAIL_COUNT + 2))
		trail["Trail" .. index] = e(Icon, {
			Name = "Sparkle",
			Color = if index % 2 == 0 then Theme.Colors.StarPale else Theme.Colors.Star,
			Tint = true,
			Size = UDim2.fromOffset(size, size),
			Position = starPosition(index * TRAIL_GAP),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Transparency = burst:map(function(value: number)
				return 0.2 + index * 0.08 + value
			end),
			Rotation = index * 25,
			ZIndex = 2,
		})
	end

	-- Deckende Lichtscheibe: wächst beim Burst, blendet beim Reveal aus
	local coverSize = burst:map(function(value: number)
		local grow = ease(value, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
		local px = grow * diagonal * 1.25
		return UDim2.fromOffset(px, px)
	end)
	local coverTransparency = reveal:map(function(value: number)
		return ease(value, Theme.Motion.Gentle.Style, Theme.Motion.Gentle.Direction)
	end)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Theme.ZIndex.Transition,
	}, {
		Trail = e(React.Fragment, nil, trail),
		Star = e(Icon, {
			Name = "Star",
			Color = Theme.Colors.Star,
			Size = burst:map(function(value: number)
				local size = 110 + ease(value, Enum.EasingStyle.Back, Enum.EasingDirection.In) * 260
				return UDim2.fromOffset(size, size)
			end),
			Position = starPosition(0),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = starAlpha:map(function(alpha: number)
				return alpha * 540
			end),
			Transparency = reveal:map(function(value: number)
				return value
			end),
			ZIndex = 4,
		}),
		Cover = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = coverSize,
			Position = UDim2.fromScale(FINISH.X, FINISH.Y),
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = coverTransparency,
			ZIndex = 3,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Gradient = e("UIGradient", {
				Color = Theme.sequence(Theme.Colors.StarWhite, Theme.Colors.StarPale, Theme.Colors.Star),
				Rotation = 90,
			}),
		}),
	})
end

return TransitionOverlay
