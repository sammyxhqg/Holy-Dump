--!strict
-- Karte für den Flug als Sternbild-Drache (unten in der Mitte): die vier Dinge, die der
-- Drache kann, mit der passenden Taste je Eingabegerät. Feuer und Schild zeigen ihre
-- Abklingzeit als Balken. Darüber eine Warnung, wenn man von der Strecke abkommt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local DragonFlight = require(Shared.Config.DragonFlight)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local DragonController = require(script.Parent.Parent.Parent.Controllers.DragonController)

local e = React.createElement

local CELL = 148
local HEIGHT = 74
local CELLS = {
	{ Id = "steer", Icon = "Dragon", Accent = Theme.Colors.Star },
	{ Id = "climb", Icon = "Up", Accent = Theme.Colors.Mint },
	{ Id = "fire", Icon = "Fire", Accent = Theme.Colors.Pink },
	{ Id = "shield", Icon = "Shield", Accent = Theme.Colors.Cyan },
}

local function Cell(
	props: {
		Index: number,
		Icon: string,
		Accent: Color3,
		Title: string,
		Key: string,
		Clock: any,
		-- (os.clock() wieder bereit, Abklingzeit) – nil: immer bereit
		ReadyAt: number?,
		Cooldown: number?,
		-- leuchtet, solange aktiv (Schild)
		ActiveUntil: number?,
	}
)
	local readyAt, cooldown, activeUntil = props.ReadyAt, props.Cooldown, props.ActiveUntil
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CELL, HEIGHT),
		Position = UDim2.fromOffset(12 + (props.Index - 1) * CELL, 0),
	}, {
		Icon = e(Icon, {
			Name = props.Icon,
			Color = props.Accent,
			Tint = true,
			Size = UDim2.fromOffset(34, 34),
			Position = UDim2.new(0, 8, 0.5, -3),
			AnchorPoint = Vector2.new(0, 0.5),
			Transparency = props.Clock:map(function()
				return if readyAt and os.clock() < readyAt then 0.6 else 0
			end),
		}),
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = props.Accent,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -52, 0, 22),
			Position = UDim2.fromOffset(50, if props.Key == "" then 23 else 13),
		}),
		Key = props.Key ~= "" and e(Label, {
			Text = props.Key,
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -52, 0, 18),
			Position = UDim2.fromOffset(50, 36),
		}),
		-- Abklingzeit: Balken füllt sich, bis es wieder geht
		Bar = readyAt and cooldown and e("Frame", {
			BackgroundColor3 = props.Accent,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 8, 1, -7),
			Size = props.Clock:map(function()
				local now = os.clock()
				local filled = 1 - math.clamp((readyAt - now) / cooldown, 0, 1)
				return UDim2.fromOffset((CELL - 24) * filled, 3)
			end),
			BackgroundTransparency = props.Clock:map(function()
				local now = os.clock()
				if activeUntil and now < activeUntil then
					return 0
				end
				return if now < readyAt then 0.35 else 1
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
	})
end

local function DragonCard()
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local dragon = useStore(DragonController.Store, function(state: DragonController.DragonState)
		return state
	end)
	-- Uhr nur, solange die Karte zu sehen ist (samt Ausfahren): sonst lief sie jedes Bild in
	-- jedem Level mit
	local live = useMotion.useDelayedUnmount(dragon.flying == true, Theme.Motion.Slide.Time + 0.3)
	local clock = useMotion.useClock(live)
	local shown = useMotion.useAnimatedValue(if dragon.flying then 1 else 0, Theme.Motion.Slide)
	local warn =
		useMotion.useAnimatedValue(if dragon.flying and dragon.offCourse then 1 else 0, Theme.Motion.Smooth)

	local cells = {}
	for index, cell in CELLS do
		local readyAt: number? = nil
		local cooldown: number? = nil
		local activeUntil: number? = nil
		if cell.Id == "fire" then
			readyAt, cooldown = dragon.fireReady, DragonFlight.FireCooldown
		elseif cell.Id == "shield" then
			readyAt, cooldown, activeUntil =
				dragon.shieldReady, DragonFlight.ShieldCooldown, dragon.shieldUntil
		end
		cells[cell.Id] = e(Cell, {
			Index = index,
			Icon = cell.Icon,
			Accent = cell.Accent,
			Title = t("dragon." .. cell.Id),
			Key = t("dragon.key." .. cell.Id .. "." .. input),
			Clock = clock,
			ReadyAt = readyAt,
			Cooldown = cooldown,
			ActiveUntil = activeUntil,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CELL * #CELLS + 24, HEIGHT),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL + (1 - value) * 220)
		end),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
	}, {
		Plaque = e(Plaque, { Radius = Theme.Radius.L }),
		Cells = e(React.Fragment, nil, cells),
		-- abgekommen: Hinweis über der Karte
		Warning = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 34),
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, -10),
			Visible = warn:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Scale = e("UIScale", {
				Scale = clock:map(function(time: number)
					return 1 + math.sin(time * 7) * 0.05
				end),
			}),
			Text = e(Label, {
				Text = t("dragon.offCourse"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Pink,
				Size = UDim2.fromScale(1, 1),
				TextTransparency = warn:map(function(value: number)
					return 1 - value
				end),
			}),
		}),
	})
end

return DragonCard
