--!strict
-- ScreenGui mit virtueller Canvas: Inhalte werden in Referenz-Pixeln gebaut
-- und per UIScale an den Bildschirm angepasst. Insets steuern die Safe Area.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useViewport = require(ReplicatedStorage.Shared.UI.Hooks.useViewport)

local e = React.createElement

export type Props = {
	Name: string, -- nur Doku; der Instanzname kommt vom Element-Key
	DisplayOrder: number,
	Insets: Enum.ScreenInsets,
	Enabled: boolean?,
	children: any?,
}

local function ScaledScreen(props: Props)
	local scale = useViewport.useUIScale()
	-- freie Kamera der Entwickler: keine UI im Bild
	local hidden = useApp.useAppState(function(state)
		return state.uiHidden
	end)
	return e("ScreenGui", {
		DisplayOrder = props.DisplayOrder,
		ScreenInsets = props.Insets,
		IgnoreGuiInset = props.Insets == Enum.ScreenInsets.None,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = not hidden and (if props.Enabled == nil then true else props.Enabled),
	}, {
		Canvas = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1 / scale, 1 / scale),
		}, {
			Scale = e("UIScale", { Scale = scale }),
			Content = e(React.Fragment, nil, props.children),
		}),
	})
end

return ScaledScreen
