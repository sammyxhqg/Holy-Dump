--!strict
-- Anzeige im Himmelsriss (anstelle der Kometenscherben): Stufe bzw. "Tages-Riss", die
-- Modifikatoren als kleine Marken und wie weit der Lauf schon ist (Checkpoints).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local ModifierMark = require(Shared.UI.Components.ModifierMark)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local LevelController = require(script.Parent.Parent.Parent.Controllers.LevelController)
local RiftController = require(script.Parent.Parent.Parent.Controllers.RiftController)

local e = React.createElement

local function RiftHUD(props: { LayoutOrder: number? })
	local t = useApp.useLocale()
	local rift: RiftController.State = useStore(RiftController.Store, function(state)
		return state
	end)
	local checkpoint = useStore(LevelController.Store, function(state)
		return state.checkpoint
	end)
	if not rift.active then
		return nil
	end

	local marks: { [string]: any } = {}
	for index, id in rift.modifiers do
		marks[id] = e(ModifierMark, { Id = id, LayoutOrder = index })
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 74),
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 6),
		}),
		Plate = e("Frame", {
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.15,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			LayoutOrder = 1,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Violet, Thickness = 1.5, Transparency = 0.2 }),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 14) }),
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Icon = e(Icon, {
				Name = "Rift",
				Color = Theme.Colors.Violet,
				Tint = true,
				Size = UDim2.fromOffset(22, 22),
				LayoutOrder = 1,
			}),
			Name = e(Label, {
				Text = if rift.daily then t("rift.daily") else string.format(t("rift.tier"), rift.tier),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 2,
			}),
			Progress = rift.checkpoints > 0 and e(Label, {
				Text = `{math.min(checkpoint, rift.checkpoints)} / {rift.checkpoints}`,
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.CreamMuted,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				LayoutOrder = 3,
			}),
		}),
		Marks = #rift.modifiers > 0 and e("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			LayoutOrder = 2,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Items = e(React.Fragment, nil, marks),
		}),
	})
end

return {
	Hud = RiftHUD,
	ModifierMark = ModifierMark,
}
