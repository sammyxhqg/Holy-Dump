--!strict
-- Schilder über den Level-Punkten der Weltkarte (BillboardGuis per Portal):
-- runde Emaille-Plakette mit Level-Nummer bzw. Schloss, Messingring in der
-- Farbe des Zustands, darunter Punkte für gefundene Kometenscherben.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Config.Levels)
local Progress = require(Shared.Gameplay.Progress)
local Theme = require(Shared.Theme)
local WorldMap = require(Shared.Config.WorldMap)

local Icon = require(Shared.UI.Components.Icon)
local useApp = require(Shared.UI.Hooks.useApp)
local useProgress = require(Shared.UI.Hooks.useProgress)
local useWorld = require(Shared.UI.Hooks.useWorld)

local e = React.createElement

local SHARD_IDS = { "A", "B", "C" }

local function NodeLabel(props: { Pad: Instance, Snapshot: Progress.Snapshot })
	local levelId = props.Pad:GetAttribute("LevelId")
	local def = type(levelId) == "string" and Levels.ById[levelId]
	if not def or not props.Pad:IsA("BasePart") then
		return nil
	end
	local snapshot = props.Snapshot
	-- Geheimlevel bleibt ohne Schild, bis der Weg dorthin sichtbar ist
	if not Progress.isPathOpen(snapshot, def.Id) then
		if def.RequiresSecret then
			return nil
		end
	end
	local completed = Progress.isCompleted(snapshot, def.Id)
	local open = Progress.isUnlocked(snapshot, def.Id) and def.Built
	local ring = if completed
		then Theme.Colors.Mint
		elseif open then Theme.Colors.Star
		else Theme.Colors.CreamMuted
	local found = (snapshot.Levels[def.Id] and snapshot.Levels[def.Id].Shards) or {}
	local shardColor = Levels.worldOf(def.Id).ShardColor

	local pips = {}
	for index = 1, def.Shards do
		pips["Pip" .. index] = e("Frame", {
			BackgroundColor3 = if found[SHARD_IDS[index]] then shardColor else Theme.Colors.EnamelDeep,
			Size = UDim2.fromScale(0.16, 0.16),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 1, Transparency = 0.3 }),
		})
	end

	local glyph = if def.Kind == "Boss"
		then "Arena"
		elseif def.Kind == "Secret" then "Rift"
		elseif def.Kind == "Special" then "Dragon"
		else nil

	return e("BillboardGui", {
		Adornee = props.Pad,
		Size = UDim2.fromScale(5, 6.4),
		-- kamerabezogen: der Level-Punkt ist ein liegender Zylinder, sein
		-- "oben" zeigt zur Seite
		StudsOffset = Vector3.new(0, 6, 0),
		LightInfluence = 0,
		MaxDistance = 260,
		ResetOnSpawn = false,
	}, {
		Plate = e("Frame", {
			BackgroundColor3 = Theme.Colors.Enamel,
			Size = UDim2.fromScale(1, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = ring, Thickness = 3 }),
			Number = (open or completed) and not glyph and e("TextLabel", {
				BackgroundTransparency = 1,
				Text = tostring(def.Order),
				FontFace = Theme.Fonts.Title,
				TextScaled = true,
				TextColor3 = ring,
				Size = UDim2.fromScale(0.6, 0.6),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
			Glyph = (not (open or completed) or glyph) and e(Icon, {
				Name = if open or completed then glyph :: string else "Lock",
				Color = ring,
				Tint = true,
				Size = UDim2.fromScale(0.56, 0.56),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Pips = def.Shards > 0 and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0.2),
			Position = UDim2.fromScale(0, 0.82),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0.06, 0),
			}),
			Items = e(React.Fragment, nil, pips),
		}),
	})
end

local function ExitLabel(props: { Part: Instance })
	local t = useApp.useLocale()
	if not props.Part:IsA("BasePart") then
		return nil
	end
	-- (jede Karte hat ihren Rückweg: das Bauskript setzt Attribut Map am Ausgang)
	local map = WorldMap.get(props.Part:GetAttribute("Map")) or WorldMap.Maps[WorldMap.Default]
	return e("BillboardGui", {
		Adornee = props.Part,
		Size = UDim2.fromScale(11, 3),
		StudsOffset = Vector3.new(0, 8, 0),
		LightInfluence = 0,
		MaxDistance = 220,
		ResetOnSpawn = false,
	}, {
		Plate = e("Frame", {
			BackgroundColor3 = Theme.Colors.Enamel,
			BackgroundTransparency = 0.08,
			Size = UDim2.fromScale(1, 1),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 2 }),
			Name = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = t(map.ExitKey),
				FontFace = Theme.Fonts.Display,
				TextScaled = true,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.fromScale(0.86, 0.62),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
	})
end

local function MapLabels()
	local pads = useWorld.useTagged(WorldMap.Tags.Node)
	local exits = useWorld.useTagged(WorldMap.Tags.Exit)
	local state = useProgress()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local labels = {}
	for index, pad in pads do
		labels["SF_MapNode_" .. index] = e(NodeLabel, { Pad = pad, Snapshot = state.snapshot })
	end
	for index, part in exits do
		labels["SF_MapExit_" .. index] = e(ExitLabel, { Part = part })
	end
	return ReactRoblox.createPortal(labels, playerGui)
end

return MapLabels
