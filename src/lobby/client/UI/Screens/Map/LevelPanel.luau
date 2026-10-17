--!strict
-- Info-Panel am Level-Punkt der Weltkarte: Name, Sammelfortschritt, Bestzeit
-- und Start-Button – oder der Grund, warum das Level noch gesperrt ist.
-- Am Hub-Knoten: Rückweg zur Sternwarte (im Laternental: zurück durchs Kürbistor).
-- Scherben und Botschaft zeigen das Zeichen ihrer Welt (Irrlichter, Tagebuchseite).

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Format = require(Shared.Util.Format)
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local Progress = require(Shared.Gameplay.Progress)
local Theme = require(Shared.Theme)
local WorldMap = require(Shared.Config.WorldMap)

local AudioController = require(Shared.Client.Controllers.AudioController)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Badge = require(Shared.UI.Components.Badge)
local Button = require(Shared.UI.Components.Button)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local Medallion = require(Shared.UI.Components.Medallion)
local Plaque = require(Shared.UI.Components.Plaque)
local PartyController = require(Shared.Client.Controllers.PartyController)
local ToastController = require(Shared.Client.Controllers.ToastController)
local TravelController = require(Shared.Client.Controllers.TravelController)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useProgress = require(Shared.UI.Hooks.useProgress)

local MapController = require(script.Parent.Parent.Parent.Parent.Controllers.MapController)

local Gamepad = require(ReplicatedStorage.Shared.Client.Gamepad)

local e = React.createElement

local PANEL_WIDTH = 600
local PANEL_HEIGHT = 132
local EMBLEM = 84
local ACTION_WIDTH = 150
local SHARD_IDS = { "A", "B", "C" }
local START_ACTION = "SF_MapStart"

local function play(levelId: string)
	if PartyController.isCoop() then
		-- Koop: der Leiter schlägt das Level vor, alle bestätigen (PartyCards);
		-- der Ladebildschirm kommt erst, wenn der Server die Reise beginnt
		if PartyController.isLeader() then
			Net.event(Net.Events.RequestPlayLevel):FireServer(levelId)
		else
			ToastController.show("party.ready.leaderOnly")
		end
		return
	end
	TravelController.begin({ Destination = "Level", LevelId = levelId }, function()
		Net.event(Net.Events.RequestPlayLevel):FireServer(levelId)
	end)
end

type View = {
	Title: string,
	Kicker: string?, -- kleine Zeile über dem Titel ("1-3", "Boss" …)
	Status: string,
	Icon: string?,
	Number: string?,
	Accent: Color3,
	Shards: { boolean }?,
	ShardIcon: string?,
	ShardColor: Color3?,
	MessageIcon: string?,
	Message: boolean?,
	ShowMessage: boolean,
	ActionText: string?,
	OnAction: (() -> ())?,
	BadgeText: string?,
}

local function buildView(nodeId: string, t: (string) -> string, state: any): View?
	if nodeId == "Hub" then
		local map = MapController.current()
		local hollow = map.Id ~= WorldMap.Default
		return {
			Title = t(map.ExitKey),
			Status = t(if hollow then "map.hollow.exit.hint" else "map.exit.hint"),
			Icon = "Home",
			Accent = Theme.Colors.Star,
			ShowMessage = false,
			ActionText = t(if hollow then "map.hollow.exit.button" else "map.exit.button"),
			OnAction = MapController.leave,
		}
	end
	local def = Levels.ById[nodeId]
	if not def then
		return nil
	end
	local snapshot: Progress.Snapshot = state.snapshot
	local worldDef = Levels.worldOf(def.Id)
	local progress = snapshot.Levels[def.Id] or {}
	local found = progress.Shards or {}
	local shards = {}
	for index = 1, def.Shards do
		shards[index] = found[SHARD_IDS[index]] == true
	end

	local view: View = {
		Title = t(def.NameKey),
		Kicker = if def.Kind == "Boss"
			then t("map.boss")
			elseif def.Kind == "Secret" then t("map.secret")
			elseif def.Kind == "Special" then t("map.special")
			else def.Id,
		Status = "",
		Number = if def.Kind == "Level" then tostring(def.Order) else nil,
		Icon = if def.Kind == "Boss"
			then "Arena"
			elseif def.Kind == "Secret" then "Rift"
			elseif def.Kind == "Special" then "Dragon"
			else nil,
		Accent = Theme.Colors.Star,
		Shards = if def.Shards > 0 then shards else nil,
		ShardIcon = worldDef.ShardIcon,
		ShardColor = worldDef.ShardColor,
		MessageIcon = worldDef.MessageIcon,
		Message = progress.Message == true,
		ShowMessage = def.HasMessage,
	}

	local reason = if state.loaded then Progress.lockReason(snapshot, def.Id) else nil
	if not state.loaded then
		view.Status = t("levels.loading")
		view.BadgeText = t("levels.loading")
	elseif reason == "Previous" and def.UnlockedBy then
		view.Status = string.format(t("map.locked.previous"), t(Levels.ById[def.UnlockedBy].NameKey))
		view.Accent = Theme.Colors.CreamMuted
		view.Icon, view.Number = "Lock", nil
		view.BadgeText = t("levels.locked")
	elseif reason == "Shards" then
		view.Status = string.format(
			t(
				if worldDef.Number == 1
					then "map.locked.shards"
					else Locale.countKey("map.locked.wisps", def.RequiresShards or 0)
			),
			def.RequiresShards or 0,
			Progress.shardCount(snapshot, def.World)
		)
		view.Accent = Theme.Colors.Cyan
		view.Icon, view.Number = "Lock", nil
		view.BadgeText = t("levels.locked")
	elseif reason ~= nil then
		view.Status = t("map.locked.secret")
		view.Icon, view.Number = "Lock", nil
		view.BadgeText = t("levels.locked")
	elseif not def.Built then
		view.Status = t("map.notBuilt")
		view.Accent = Theme.Colors.CreamMuted
		view.BadgeText = t("common.comingSoon")
	else
		view.Status = if progress.BestTime
			then string.format(t("map.best"), Format.time(progress.BestTime))
			elseif progress.Completed then t("map.completed")
			else t("map.notPlayed")
		if progress.Completed then
			view.Accent = Theme.Colors.Mint
		end
		view.ActionText = t("map.start")
		view.OnAction = function()
			play(def.Id)
		end
	end
	return view
end

local function LevelPanel()
	local t = useApp.useLocale()
	local state = useProgress()
	local nodeId = useApp.useAppState(function(app)
		return app.nearbyNode
	end)
	local input = useApp.useAppState(function(app)
		return app.input
	end)
	local covered = useApp.useAppState(function(app)
		return app.modal ~= nil or app.travel ~= nil or app.fade
	end)

	local lastId = React.useRef(nil :: string?)
	if nodeId then
		lastId.current = nodeId
	end
	local visible = nodeId ~= nil and not covered
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Pop)

	local view = lastId.current and buildView(lastId.current, t, state)
	local onAction = view and view.OnAction

	React.useEffect(function()
		if nodeId then
			AudioController.play("Notice")
		end
	end, { nodeId })

	-- E / Controller X löst die Aktion aus, solange das Panel sichtbar ist
	React.useEffect(function()
		if not visible or not onAction then
			return
		end
		ContextActionService:BindAction(START_ACTION, function(_, inputState)
			-- während einer Cutscene blättert dieselbe Taste nur im Dialog weiter
			if CutsceneStore:get().active then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				AudioController.play("Click")
				onAction()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
		return function()
			ContextActionService:UnbindAction(START_ACTION)
		end
	end, { visible, onAction } :: { any })

	if not view then
		return nil
	end
	local keyHint = if input == "Keyboard"
		then "E"
		elseif input == "Gamepad" then Gamepad.name(Enum.KeyCode.ButtonX)
		else nil

	local collectibles = {}
	for index, found in view.Shards or {} do
		collectibles["Shard" .. index] = e(Icon, {
			Name = view.ShardIcon or "Shard",
			Color = if found then (view.ShardColor or Theme.Colors.Cyan) else Theme.Colors.CreamMuted,
			Tint = true,
			Transparency = if found then 0 else 0.65,
			Size = UDim2.fromOffset(24, 24),
			LayoutOrder = index,
		})
	end
	if view.ShowMessage then
		collectibles.Message = e(Icon, {
			Name = view.MessageIcon or "Shine",
			Size = UDim2.fromOffset(24, 24),
			Transparency = if view.Message then 0 else 0.75,
			LayoutOrder = 10,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT),
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.XL + (1 - value) * (PANEL_HEIGHT + 70))
		end),
		AnchorPoint = Vector2.new(0.5, 1),
	}, {
		Scale = e("UIScale", {
			Scale = progress:map(function(value: number)
				return 0.9 + value * 0.1
			end),
		}),
		Plaque = e(Plaque, { Radius = Theme.Radius.L, Ornament = true }),

		Emblem = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(EMBLEM, EMBLEM),
			Position = UDim2.new(0, Theme.Spacing.L, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Medal = e(Medallion, {
				Icon = view.Icon or "Star",
				Accent = view.Accent,
				Size = EMBLEM,
			}),
			-- Level-Nummer liegt über dem Medaillon-Icon
			Number = view.Number and e("Frame", {
				BackgroundColor3 = Theme.Colors.Enamel,
				Size = UDim2.fromScale(0.62, 0.62),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 3,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Text = e(Label, {
					Text = view.Number,
					Font = Theme.Fonts.Title,
					TextSize = 34,
					TextColor3 = view.Accent,
					Size = UDim2.fromScale(1, 1),
				}),
			}),
		}),

		Texts = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(
				1,
				-(EMBLEM + Theme.Spacing.L * 3 + ACTION_WIDTH + Theme.Spacing.M),
				1,
				-Theme.Spacing.M * 2
			),
			Position = UDim2.new(0, EMBLEM + Theme.Spacing.L * 2, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 1),
			}),
			Kicker = view.Kicker and e(Label, {
				Text = view.Kicker,
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.CreamMuted,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, 16),
				LayoutOrder = 1,
			}),
			Name = e(Label, {
				Text = view.Title,
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H3,
				TextColor3 = Theme.Colors.Brass,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, 0, 0, 30),
				LayoutOrder = 2,
			}),
			Status = e(Label, {
				Text = view.Status,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 20),
				LayoutOrder = 3,
			}),
			Collectibles = next(collectibles) ~= nil and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 26),
				LayoutOrder = 4,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 4),
				}),
				Icons = e(React.Fragment, nil, collectibles),
			}),
		}),

		Action = if view.OnAction and view.ActionText
			then e(Button, {
				Text = view.ActionText,
				Variant = "Primary",
				Size = UDim2.fromOffset(ACTION_WIDTH, 58),
				TextSize = Theme.TextSize.Small,
				Position = UDim2.new(1, -Theme.Spacing.L, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				OnActivated = view.OnAction,
			})
			else view.BadgeText and e(Badge, {
				Text = view.BadgeText,
				Color = Theme.Colors.EnamelDeep,
				TextColor = Theme.Colors.CreamMuted,
				TextSize = 15,
				Position = UDim2.new(1, -Theme.Spacing.L, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
			}),
		Key = view.OnAction and keyHint and e(Badge, {
			Text = keyHint,
			TextSize = 13,
			Position = UDim2.new(1, -Theme.Spacing.L + 6, 0.5, -36),
			AnchorPoint = Vector2.new(1, 0.5),
		}),
	})
end

return LevelPanel
