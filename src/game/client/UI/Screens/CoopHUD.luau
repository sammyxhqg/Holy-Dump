--!strict
-- Koop-Anzeigen im Level:
--   * Gruppen-Leiste links unter der Zeit: alle Mitspieler mit Avatar in Sternfarbe,
--     abgedunkelt mit Stern-Symbol, wenn sie in der Sternblase schweben
--   * Zähler der Freundessterne (nur in Leveln, die welche haben)
--   * Pfeile am Bildschirmrand zu Mitspielern, die gerade nicht im Bild sind
--   * Hinweis, wenn man selbst in der Sternblase schwebt
-- Allein ist nichts davon zu sehen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Config.Levels)
local Party = require(Shared.Config.Party)
local Theme = require(Shared.Theme)

local Avatar = require(Shared.UI.Components.Avatar)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local CoopController = require(script.Parent.Parent.Parent.Controllers.CoopController)
local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)

local e = React.createElement

local ARROW = 58
local EDGE = 54 -- Abstand der Pfeile vom Bildschirmrand

local function MateBadge(props: { Mate: CoopController.Mate, LayoutOrder: number })
	local mate = props.Mate
	local color = Party.colorOf(mate.Slot)
	local mounted = useMotion.useMounted()
	local pop = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Pop)
	local bubble = useMotion.useAnimatedValue(if mate.Bubbled then 1 else 0, Theme.Motion.Pop)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(46, 46),
		LayoutOrder = props.LayoutOrder,
	}, {
		Scale = e("UIScale", { Scale = pop }),
		Avatar = e(Avatar, {
			UserId = mate.UserId,
			Size = 42,
			Color = color.Color,
			Dimmed = mate.Bubbled,
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
		-- in der Sternblase: Ring und Stern über dem Avatar
		Bubble = e("Frame", {
			BackgroundColor3 = color.Pale,
			BackgroundTransparency = 0.55,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = bubble:map(function(value: number)
				return UDim2.fromOffset(50 * value, 50 * value)
			end),
			Visible = bubble:map(function(value: number)
				return value > 0.05
			end),
			ZIndex = 5,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = color.Pale, Thickness = 2 }),
			Star = e(Icon, {
				Name = "Shine",
				Color = Theme.Colors.StarWhite,
				Tint = true,
				Size = UDim2.fromOffset(24, 24),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 6,
			}),
		}),
	})
end

local function FriendStars(props: { LayoutOrder: number })
	local levelId = useStore(LevelController.Store, function(state)
		return state.levelId
	end)
	local found = useStore(LevelController.Store, function(state)
		return state.friendStars
	end)
	local known = useStore(LevelController.Store, function(state)
		return state.knownFriendStars
	end)
	local def = levelId and Levels.ById[levelId]
	local total = def and def.FriendStars or 0
	if total <= 0 then
		return nil
	end
	local have: { [string]: boolean } = {}
	for id in known do
		have[id] = true
	end
	for id in found do
		have[id] = true
	end
	local count = 0
	for _ in have do
		count += 1
	end
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(104, 40),
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Pink, Thickness = 1.5, Transparency = 0.35 }),
		Icon = e(Icon, {
			Name = "FriendStar",
			Color = Theme.Colors.Pink,
			Tint = true,
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Text = e(Label, {
			Text = `{math.min(count, total)}/{total}`,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.new(1, -44, 1, 0),
			Position = UDim2.fromOffset(40, 0),
		}),
	})
end

-- Pfeil am Rand zu einem Mitspieler außerhalb des Bildes
local function Arrow(props: { Mate: CoopController.Mate })
	local clock = useMotion.useClock()
	local canvas = useViewport.useCanvasSize()
	local mate = props.Mate
	local color = Party.colorOf(mate.Slot)
	local player = Players:GetPlayerByUserId(mate.UserId)

	-- Lage auf dem Bildschirm: nil = im Bild, sonst (Position am Rand, Richtung in Grad)
	local function locate(): (Vector2?, number)
		local camera = workspace.CurrentCamera
		local character = player and player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not camera or not root then
			return nil, 0
		end
		local view = camera.ViewportSize
		local point = camera:WorldToViewportPoint(root.Position)
		local x, y = point.X / view.X, point.Y / view.Y
		if point.Z < 0 then
			-- hinter der Kamera: am gegenüberliegenden Rand zeigen
			x, y = 1 - x, 1 - y
		end
		local inside = point.Z > 0 and x > 0.04 and x < 0.96 and y > 0.06 and y < 0.94
		if inside then
			return nil, 0
		end
		local dx, dy = x - 0.5, y - 0.5
		if point.Z < 0 and math.abs(dx) < 0.01 and math.abs(dy) < 0.01 then
			dy = 0.5
		end
		-- auf den Rand des Bildes schieben
		local scale = 0.5 / math.max(math.abs(dx), math.abs(dy), 0.001)
		local edgeX = math.clamp((0.5 + dx * scale) * canvas.X, EDGE, canvas.X - EDGE)
		local edgeY = math.clamp((0.5 + dy * scale) * canvas.Y, EDGE + 40, canvas.Y - EDGE)
		return Vector2.new(edgeX, edgeY), math.deg(math.atan2(dy, dx))
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(ARROW, ARROW),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = clock:map(function()
			local position = locate()
			return if position then UDim2.fromOffset(position.X, position.Y) else UDim2.fromOffset(-200, -200)
		end),
		Visible = clock:map(function()
			return locate() ~= nil
		end),
	}, {
		-- Spitze: gedrehter Träger mit einem Dreieck am Rand
		Pointer = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(ARROW + 30, ARROW + 30),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = clock:map(function()
				local _, angle = locate()
				return angle
			end),
		}, {
			Tip = e("Frame", {
				BackgroundColor3 = color.Color,
				BorderSizePixel = 0,
				Size = UDim2.fromOffset(16, 16),
				Position = UDim2.fromScale(1, 0.5),
				AnchorPoint = Vector2.new(0.9, 0.5),
				Rotation = 45,
			}),
		}),
		Avatar = e(Avatar, {
			UserId = mate.UserId,
			Size = ARROW - 10,
			Color = color.Color,
			Dimmed = mate.Bubbled,
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
	})
end

local function BubbleHint()
	local t = useApp.useLocale()
	local bubbled = useStore(LevelController.Store, function(state)
		return state.bubble
	end)
	local shown = useMotion.useAnimatedValue(if bubbled then 1 else 0, Theme.Motion.Slide)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(520, 86),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL + (1 - value) * 200)
		end),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
	}, {
		Plaque = e(Plaque, { Radius = Theme.Radius.L }),
		Title = e(Label, {
			Text = t("coop.bubble.title"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.BrassLight,
			Size = UDim2.new(1, -30, 0, 28),
			Position = UDim2.fromOffset(15, 12),
		}),
		Text = e(Label, {
			Text = t("coop.bubble.text"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.new(1, -30, 0, 24),
			Position = UDim2.fromOffset(15, 44),
		}),
	})
end

local function CoopHUD()
	local mates = useStore(CoopController.Store, function(state: CoopController.CoopState)
		return state.mates
	end)
	local coop = #mates >= 2

	local strip: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
		}),
	}
	local arrows: { [string]: any } = {}
	if coop then
		for index, mate in mates do
			strip["Mate" .. mate.UserId] = e(MateBadge, { Mate = mate, LayoutOrder = index })
			if not mate.Self then
				arrows["Arrow" .. mate.UserId] = e(Arrow, { Mate = mate })
			end
		end
		strip.FriendStars = e(FriendStars, { LayoutOrder = 10 })
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Strip = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(420, 50),
			Position = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M + 60),
		}, strip),
		Arrows = e(React.Fragment, nil, arrows),
		Bubble = e(BubbleHint),
	})
end

return CoopHUD
