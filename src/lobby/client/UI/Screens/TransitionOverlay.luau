--!strict
-- Play-Übergang: Ein leuchtender Stern zieht mit weichem Lichtschweif über
-- den Bildschirm und öffnet sich zu einem sanften Lichtblitz. Unter dem Blitz
-- wird in die Lobby gewechselt (der Spawn läuft da schon), danach blendet das
-- Licht aus. Gesamtdauer ca. 1,3 s.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local GameFlowController = require(script.Parent.Parent.Parent.Controllers.GameFlowController)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useViewport = require(ReplicatedStorage.Shared.UI.Hooks.useViewport)

local e = React.createElement

local FLY_TIME = 0.6
local FLASH_TIME = 0.32
local REVEAL_TIME = 0.45
local STAR_SIZE = 96
local TRAIL_LENGTH = 260

local START = Vector2.new(-0.08, 0.95)
local CONTROL = Vector2.new(0.18, 0.2)
local FINISH = Vector2.new(0.5, 0.42)

type Stage = "Idle" | "Fly" | "Flash" | "Hold" | "Reveal"

local function ease(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)
end

-- Quadratische Bézier-Kurve der Flugbahn und ihre Richtung
local function curve(t: number): Vector2
	local inv = 1 - t
	return START * inv * inv + CONTROL * 2 * inv * t + FINISH * t * t
end

local function tangent(t: number): Vector2
	return (CONTROL - START) * 2 * (1 - t) + (FINISH - CONTROL) * 2 * t
end

local function image(name: string): string
	return Icons[name] and Icons[name].Image or ""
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

	local fly, setFly = React.useBinding(0)
	local flash, setFlash = React.useBinding(0)
	local reveal, setReveal = React.useBinding(0)

	local function goTo(nextStage: Stage)
		stageStart.current = os.clock()
		setStage(nextStage)
	end

	React.useEffect(function()
		if phase == "Transition" and stage == "Idle" then
			lobbyReady.current = false
			setFly(0)
			setFlash(0)
			setReveal(0)
			AudioController.play("Whoosh")
			goTo("Fly")
		elseif phase == "Lobby" or phase == "Map" then
			-- (ein neuer Spieler landet nach "Spielen" direkt auf der Weltkarte beim Intro)
			lobbyReady.current = true
		end
	end, { phase })

	React.useEffect(function()
		if stage == "Idle" then
			return
		end
		local connection = RunService.RenderStepped:Connect(function()
			local elapsed = os.clock() - stageStart.current
			if stage == "Fly" then
				setFly(math.min(elapsed / FLY_TIME, 1))
				if elapsed >= FLY_TIME then
					AudioController.play("Sparkle")
					goTo("Flash")
				end
			elseif stage == "Flash" then
				setFlash(math.min(elapsed / FLASH_TIME, 1))
				if elapsed >= FLASH_TIME then
					goTo("Hold")
					task.spawn(function()
						if not GameFlowController.enterLobby() then
							setStage("Idle")
						end
					end)
				end
			elseif stage == "Hold" then
				if lobbyReady.current then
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

	local eased = fly:map(function(value: number)
		return ease(value, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut)
	end)
	local starPosition = eased:map(function(t: number)
		local p = curve(t)
		return UDim2.fromScale(p.X, p.Y)
	end)
	-- Schweif zeigt entgegen der Flugrichtung
	local trailRotation = eased:map(function(t: number)
		local d = tangent(math.max(t, 0.01)) * canvas
		return math.deg(math.atan2(d.Y, d.X)) + 180
	end)
	local fade = React.joinBindings({ flash = flash, reveal = reveal })

	-- Roblox dreht um die Mitte eines Frames: deshalb ein Drehpunkt der Größe 0
	-- am Stern, an dem der Schweif nach "rechts" hängt und mitgedreht wird
	local function trail(width: number, thickness: number, color: Color3, opacity: number)
		return e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(0, 0),
			Position = starPosition,
			Rotation = trailRotation,
			ZIndex = 2,
		}, {
			Streak = e("Frame", {
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Size = UDim2.fromOffset(width, thickness),
				Position = UDim2.fromOffset(0, -thickness / 2),
				BackgroundTransparency = fade:map(function(v)
					return math.max(v.flash, v.reveal)
				end),
				ZIndex = 2,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Gradient = e("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1 - opacity),
						NumberSequenceKeypoint.new(0.3, 1 - opacity * 0.5),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			}),
		})
	end

	-- Lichtblitz: weicher, radialer Schein, der vom Stern aus den Bildschirm füllt
	local flashSize = flash:map(function(value: number)
		local grow = ease(value, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local px = STAR_SIZE * 2 + grow * diagonal * 3.2
		return UDim2.fromOffset(px, px)
	end)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Theme.ZIndex.Transition,
	}, {
		TrailSoft = trail(TRAIL_LENGTH, 26, Theme.Colors.Star, 0.35),
		TrailCore = trail(TRAIL_LENGTH * 0.8, 6, Theme.Colors.StarWhite, 0.9),

		Halo = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image("Glow"),
			ImageColor3 = Theme.Colors.Star,
			Size = UDim2.fromOffset(STAR_SIZE * 3.2, STAR_SIZE * 3.2),
			Position = starPosition,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ImageTransparency = fade:map(function(v)
				return 0.35 + math.max(v.flash, v.reveal) * 0.65
			end),
			ZIndex = 3,
		}),
		Star = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image("Shine"),
			Size = flash:map(function(value: number)
				local s = STAR_SIZE * (1 + value * 1.5)
				return UDim2.fromOffset(s, s)
			end),
			Position = starPosition,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = fly:map(function(value: number)
				return value * 90
			end),
			ImageTransparency = reveal,
			ZIndex = 4,
		}),

		Flash = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image("Glow"),
			ImageColor3 = Theme.Colors.StarPale,
			Size = flashSize,
			Position = UDim2.fromScale(FINISH.X, FINISH.Y),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ImageTransparency = fade:map(function(v)
				if v.flash <= 0 then
					return 1
				end
				return v.reveal
			end),
			ZIndex = 5,
		}),
		-- Volle Deckung am Ende des Blitzes, damit der Kamerawechsel unsichtbar ist
		Fill = e("Frame", {
			BackgroundColor3 = Theme.Colors.StarWhite,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 400, 1, 400),
			Position = UDim2.fromOffset(-200, -200),
			BackgroundTransparency = fade:map(function(v)
				local cover = ease((v.flash - 0.55) / 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				return math.max(1 - cover, ease(v.reveal, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			end),
			ZIndex = 6,
		}),
	})
end

return TransitionOverlay
