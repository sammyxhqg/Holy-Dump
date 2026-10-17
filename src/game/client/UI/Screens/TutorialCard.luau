--!strict
-- Anleitungs-Karte für Sternbilder (unten in der Mitte): kleine Zeichnung der Form mit
-- einem Punkt, der die Reihenfolge abfährt, dazu wie man zeichnet (je nach Eingabegerät)
-- und was die Form tut. Gesteuert vom TutorialController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local TutorialController = require(script.Parent.Parent.Parent.Controllers.TutorialController)

local e = React.createElement

local BOX = 92
-- Punkte der Zeichnung (in einem 92er-Kasten), in Zeichenreihenfolge
local DIAGRAMS: { [string]: { Vector2 } } = {
	Bridge = { Vector2.new(14, 46), Vector2.new(78, 46) },
	Rope = { Vector2.new(18, 68), Vector2.new(74, 22) },
	Shield = { Vector2.new(46, 12), Vector2.new(80, 74), Vector2.new(12, 74), Vector2.new(46, 12) },
	Arrow = { Vector2.new(14, 76), Vector2.new(46, 18), Vector2.new(78, 76) },
}
local COLORS: { [string]: Color3 } = {
	Bridge = Theme.Colors.StarPale,
	Rope = Theme.Colors.Mint,
	Shield = Theme.Colors.Cyan,
	Arrow = Theme.Colors.Star,
}

local function Diagram(props: { Shape: string, Active: boolean })
	local clock = useMotion.useClock(props.Active)
	local points = DIAGRAMS[props.Shape] or DIAGRAMS.Bridge
	local color = COLORS[props.Shape] or Theme.Colors.Star
	local children: { [string]: any } = {}
	for index = 1, #points - 1 do
		local a, c = points[index], points[index + 1]
		local delta = c - a
		children["Line" .. index] = e("Frame", {
			BackgroundColor3 = color,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset((a.X + c.X) / 2, (a.Y + c.Y) / 2),
			Size = UDim2.fromOffset(delta.Magnitude, 3),
			Rotation = math.deg(math.atan2(delta.Y, delta.X)),
		})
	end
	for index, point in points do
		if index < #points or points[1] ~= point then
			children["Star" .. index] = e("Frame", {
				BackgroundColor3 = Theme.Colors.StarWhite,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(point.X, point.Y),
				Size = UDim2.fromOffset(11, 11),
				ZIndex = 2,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", { Color = color, Thickness = 2 }),
			})
		end
	end
	-- der Sternenschuss fliegt von der Spitze weg
	if props.Shape == "Arrow" then
		children.Shot = e("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(46, 14),
			Size = clock:map(function(t: number)
				return UDim2.fromOffset(3, 4 + ((t * 1.4) % 1) * 12)
			end),
			BackgroundTransparency = clock:map(function(t: number)
				return ((t * 1.4) % 1) * 0.8
			end),
		})
	end
	-- Punkt, der die Reihenfolge abfährt
	local segments = #points - 1
	children.Cursor = e("Frame", {
		BackgroundColor3 = Theme.Colors.StarWhite,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(15, 15),
		ZIndex = 3,
		Position = clock:map(function(t: number)
			local cycle = segments * 0.7 + 0.5
			local local01 = t % cycle
			if local01 >= segments * 0.7 then
				return UDim2.fromOffset(points[#points].X, points[#points].Y)
			end
			local index = math.floor(local01 / 0.7) + 1
			local alpha = (local01 - (index - 1) * 0.7) / 0.7
			local position = points[index]:Lerp(points[index + 1], alpha)
			return UDim2.fromOffset(position.X, position.Y)
		end),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = color, Thickness = 3, Transparency = 0.3 }),
	})
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		Size = UDim2.fromOffset(BOX, BOX),
		Position = UDim2.new(0, 14, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 16) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.5 }),
		Drawing = e(React.Fragment, nil, children),
	})
end

local function TutorialCard()
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local hint = useStore(TutorialController.Store, function(state: TutorialController.Hint)
		return state
	end)
	local last = React.useRef({ shape = "Bridge", textKey = nil :: string? })
	if hint.shape then
		last.current = { shape = hint.shape, textKey = hint.textKey }
	end
	local shown = useMotion.useAnimatedValue(if hint.shape then 1 else 0, Theme.Motion.Slide)
	-- die Skizze bewegt sich nur, solange die Karte zu sehen ist (samt Ausblenden)
	local live = useMotion.useDelayedUnmount(hint.shape ~= nil, Theme.Motion.Slide.Time + 0.3)
	local shape = last.current.shape

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL + (1 - value) * 50)
		end),
		Size = UDim2.fromOffset(680, 120),
		GroupTransparency = shown:map(function(value: number)
			return 1 - value
		end),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
	}, {
		Plate = e("Frame", {
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.1,
			Size = UDim2.fromScale(1, 1),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 22) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.3 }),
			Diagram = e(Diagram, { Shape = shape, Active = live }),
			Title = e(Label, {
				Text = t("tutorial." .. shape .. ".title"),
				Font = Theme.Fonts.Title,
				TextSize = 26,
				TextColor3 = Theme.Colors.BrassLight,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -136, 0, 28),
				Position = UDim2.fromOffset(122, 12),
			}),
			How = e(Label, {
				Text = t("tutorial.draw." .. input),
				Font = Theme.Fonts.BodyBold,
				TextSize = 16,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				YAlignment = Enum.TextYAlignment.Top,
				Wrapped = true,
				Size = UDim2.new(1, -136, 0, 36),
				Position = UDim2.fromOffset(122, 42),
			}),
			What = e(Label, {
				Text = t(last.current.textKey or ("tutorial." .. shape)),
				Font = Theme.Fonts.Body,
				TextSize = 15,
				TextColor3 = Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Left,
				YAlignment = Enum.TextYAlignment.Top,
				Wrapped = true,
				Size = UDim2.new(1, -136, 0, 36),
				Position = UDim2.fromOffset(122, 78),
			}),
		}),
	})
end

return TutorialCard
