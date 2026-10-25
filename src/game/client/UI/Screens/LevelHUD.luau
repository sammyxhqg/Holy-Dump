--!strict
-- Level-HUD: Zeit oben links, Sternenstaub + Kometenscherben + Pause oben rechts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Levels = require(Shared.Config.Levels)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Gamepad = require(Shared.Client.Gamepad)
local IconButton = require(Shared.UI.Components.IconButton)
local Label = require(Shared.UI.Components.Label)
local StardustCounter = require(Shared.UI.Components.StardustCounter)
local useApp = require(Shared.UI.Hooks.useApp)
local useHudSpace = require(Shared.UI.Hooks.useHudSpace)
local useStore = require(Shared.UI.Hooks.useStore)

local RiftController = require(script.Parent.Parent.Parent.Controllers.RiftController)
local RiftHUD = require(script.Parent.RiftHUD)
local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)

local e = React.createElement

local SHARD_IDS = { "A", "B", "C" }

local function Timer()
	local text, setText = React.useBinding("0:00.00")
	local startTime = useStore(LevelController.Store, function(state)
		return state.startTime
	end)
	local endTime = useStore(LevelController.Store, function(state)
		return state.endTime
	end)
	local paused = useApp.useAppState(function(state)
		return state.modal ~= nil
	end)

	React.useEffect(function()
		if paused then
			return
		end
		local connection = RunService.RenderStepped:Connect(function()
			local now = endTime or workspace:GetServerTimeNow()
			setText(Format.time(now - startTime))
		end)
		return function()
			connection:Disconnect()
		end
	end, { startTime, endTime, paused } :: { any })

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(170, 52),
		Position = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1.5, Transparency = 0.4 }),
		Icon = e(Icon, {
			Name = "Timer",
			Color = Theme.Colors.Brass,
			Tint = true,
			Size = UDim2.fromOffset(30, 30),
			Position = UDim2.new(0, 14, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Text = e(Label, {
			Text = text,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -56, 1, 0),
			Position = UDim2.fromOffset(52, 0),
		}),
	})
end

local function Shards()
	local shards = useStore(LevelController.Store, function(state)
		return state.shards
	end)
	local known = useStore(LevelController.Store, function(state)
		return state.knownShards
	end)

	local levelId = useStore(LevelController.Store, function(state)
		return state.levelId
	end)
	local def = if levelId then Levels.ById[levelId] else nil
	local total = if def then def.Shards else #SHARD_IDS
	-- Zeichen und Farbe der Welt (Laternental: Irrlichter)
	local world = Levels.worldOf(levelId)

	local items = {}
	for index, id in SHARD_IDS do
		if index > total then
			break
		end
		local found = shards[id] == true
		local before = known[id] == true
		items[id] = e("Frame", {
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.15,
			Size = UDim2.fromOffset(40, 40),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = if found then world.ShardColor else Theme.Colors.Brass,
				Thickness = 1.5,
				Transparency = if found then 0 else 0.5,
			}),
			Icon = e(Icon, {
				Name = world.ShardIcon,
				Color = if found
					then world.ShardColor
					elseif before then Theme.Colors.CreamMuted
					else Theme.Colors.EnamelLight,
				Tint = true,
				Transparency = if found or before then 0 else 0.2,
				Size = UDim2.fromOffset(26, 26),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		LayoutOrder = 2,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Items = e(React.Fragment, nil, items),
	})
end

-- Bare: nur der Pause-Knopf (Arena-Match: Uhr und Stand zeigt die Arena-Oberfläche selbst)
local function LevelHUD(props: { Bare: boolean? })
	local bare = props.Bare == true
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local stardust = useStore(LevelController.Store, function(state)
		return state.stardust
	end)
	local rift = useStore(RiftController.Store, function(state)
		return state.active
	end)
	-- Hinweise oben rechts (Screens.BadgeUnlock) liegen unter Pause und Sternenstaub
	local space = useHudSpace("Level")

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Timer = not bare and e(Timer),
		TopRight = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(360, if bare then 56 else 140),
			Position = UDim2.new(1, -Theme.Spacing.M, 0, Theme.Spacing.M),
			AnchorPoint = Vector2.new(1, 0),
			ref = space,
		}, {
			Pause = e(IconButton, {
				Icon = "Pause",
				Accent = Theme.Colors.Cream,
				Size = 56,
				Position = UDim2.fromScale(1, 0),
				AnchorPoint = Vector2.new(1, 0),
				Sound = "Open",
				-- Controller: die Menü-Taste (View / Touchpad) pausiert
				KeyImage = if input == "Gamepad" then Gamepad.image(Enum.KeyCode.ButtonSelect) else nil,
				OnActivated = LevelController.pause,
			}),
			Column = not bare and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -70, 1, 0),
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					HorizontalAlignment = Enum.HorizontalAlignment.Right,
					Padding = UDim.new(0, Theme.Spacing.S),
				}),
				Stardust = e(StardustCounter, { Value = stardust, LayoutOrder = 1 }),
				-- im Himmelsriss gibt es keine Scherben: dort stehen Stufe und Modifikatoren
				Shards = not rift and e(Shards),
				Rift = rift and e(RiftHUD.Hud, { LayoutOrder = 2 }),
			}),
		}),
	})
end

return LevelHUD
