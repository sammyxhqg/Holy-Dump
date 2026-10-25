--!strict
-- HUD der Weltkarte: Weltname mit Fortschritt oben links, Sternenstaub und
-- Kometenscherben oben rechts, darunter Rückweg zur Sternwarte und Einstellungen.
-- Gilt für jede Karte (MapController.Store): im Laternental heißen die Scherben Irrlichter
-- und haben ihr eigenes Zeichen (Config.Levels.Worlds).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Config.Levels)
local Progress = require(Shared.Gameplay.Progress)
local Store = require(Shared.Util.Store)
local Theme = require(Shared.Theme)
local WorldMap = require(Shared.Config.WorldMap)

local AppStore = require(Shared.Client.Stores.AppStore)
local Icon = require(Shared.UI.Components.Icon)
local IconButton = require(Shared.UI.Components.IconButton)
local PadHint = require(Shared.UI.Components.PadHint)
local Label = require(Shared.UI.Components.Label)
local StardustCounter = require(Shared.UI.Components.StardustCounter)
local useApp = require(Shared.UI.Hooks.useApp)
local useHudSpace = require(Shared.UI.Hooks.useHudSpace)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useProgress = require(Shared.UI.Hooks.useProgress)
local useStore = require(Shared.UI.Hooks.useStore)

local LevelPanel = require(script.Parent.LevelPanel)
local MapController = require(script.Parent.Parent.Parent.Parent.Controllers.MapController)

local e = React.createElement

local function Pill(props: { Width: number, LayoutOrder: number?, Position: UDim2?, children: any })
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(props.Width, 52),
		Position = props.Position,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.4 }),
		Content = e(React.Fragment, nil, props.children),
	})
end

local function MapHUD()
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(app)
		return app.input
	end)
	local state = useProgress()
	local mounted = useMotion.useMounted()
	local shown = useMotion.useAnimatedValue(if mounted then 1 else 0, Theme.Motion.Slide)
	-- Hinweise oben rechts (Screens.BadgeUnlock) liegen unter dieser Ecke
	local space = useHudSpace("Map")

	local mapId = useStore(MapController.Store, function(current: MapController.State)
		return current.map
	end)
	local map = WorldMap.get(mapId) or WorldMap.Maps[WorldMap.Default]
	local world = map.World
	local worldDef = Levels.Worlds[world] or Levels.Worlds[1]
	local percent = Progress.worldPercent(state.snapshot, world)
	local shards = Progress.shardCount(state.snapshot, world)
	local shardTotal = Progress.shardTotal(world)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		-- Weltname + Fortschritt
		World = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(360, 60),
			Position = shown:map(function(value: number)
				return UDim2.fromOffset(Theme.Spacing.M - (1 - value) * 420, Theme.Spacing.M)
			end),
		}, {
			Pill = e(Pill, { Width = 340 }, {
				Icon = e(Icon, {
					Name = "Map",
					Color = Theme.Colors.Brass,
					Tint = true,
					Size = UDim2.fromOffset(28, 28),
					Position = UDim2.new(0, 14, 0.5, 0),
					AnchorPoint = Vector2.new(0, 0.5),
				}),
				Name = e(Label, {
					Text = t(worldDef.NameKey),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -60, 0, 24),
					Position = UDim2.fromOffset(52, 5),
				}),
				Percent = e(Label, {
					Text = string.format(t("map.percent"), percent),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = Theme.Colors.CreamMuted,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -60, 0, 18),
					Position = UDim2.fromOffset(52, 28),
				}),
			}),
		}),

		TopRight = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(420, 220),
			Position = shown:map(function(value: number)
				return UDim2.new(1, -Theme.Spacing.M + (1 - value) * 460, 0, Theme.Spacing.M)
			end),
			AnchorPoint = Vector2.new(1, 0),
			ref = space,
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Stardust = e(StardustCounter, { LayoutOrder = 1 }),
			Shards = e(Pill, { Width = 150, LayoutOrder = 2 }, {
				Icon = e(Icon, {
					Name = worldDef.ShardIcon,
					Color = worldDef.ShardColor,
					Tint = true,
					Size = UDim2.fromOffset(28, 28),
					Position = UDim2.new(0, 14, 0.5, 0),
					AnchorPoint = Vector2.new(0, 0.5),
				}),
				Text = e(Label, {
					Text = string.format("%d / %d", shards, shardTotal),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Body,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, -56, 1, 0),
					Position = UDim2.fromOffset(50, 0),
				}),
			}),
			-- Controller: welche Taste die Auswahl ins HUD holt
			Pad = input == "Gamepad" and e(PadHint, { LayoutOrder = 5 }),
			Menus = e("Frame", {
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 96),
				LayoutOrder = 4,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Right,
					Padding = UDim.new(0, Theme.Spacing.L),
				}),
				Home = e(IconButton, {
					Icon = "Home",
					-- (auf jeder Karte zurück zur Sternwarte; der Name des Rückwegs – "Kürbistor" –
					-- wäre unter dem runden Knopf zu lang und liefe in die Nachbar-Beschriftung)
					Label = t("map.exit.name"),
					Accent = Theme.Colors.Star,
					Size = 64,
					LayoutOrder = 1,
					Sound = "Open",
					OnActivated = MapController.leave,
				}),
				Memories = e(IconButton, {
					Icon = "Star",
					Label = t("hud.memories"),
					Accent = Theme.Colors.Pink,
					Size = 64,
					LayoutOrder = 2,
					Sound = "Open",
					OnActivated = function()
						local current = AppStore:get().modal
						AppStore:set({ modal = if current == "Memories" then Store.None else "Memories" })
					end,
				}),
				Settings = e(IconButton, {
					Icon = "Gear",
					Label = t("hud.settings"),
					Accent = Theme.Colors.Cream,
					Size = 64,
					LayoutOrder = 3,
					Sound = "Open",
					OnActivated = function()
						local current = AppStore:get().modal
						AppStore:set({ modal = if current == "Settings" then Store.None else "Settings" })
					end,
				}),
			}),
		}),

		Panel = e(LevelPanel),
	})
end

return MapHUD
