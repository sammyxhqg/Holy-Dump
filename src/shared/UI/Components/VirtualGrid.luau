--!strict
-- Scrollendes Raster, das nur die sichtbaren Zellen baut. Wichtig für das Inventar: bis
-- zu 200 Sternwesen mit je einer 3D-Vorschau wären auf dem Handy zu viel auf einmal.
-- Die Spaltenzahl ergibt sich aus der Breite; Render(index) liefert den Inhalt einer Zelle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)
local useViewport = require(ReplicatedStorage.Shared.UI.Hooks.useViewport)

local e = React.createElement

local MARGIN = 6 -- Luft am Rand, damit angehobene Zellen nicht abgeschnitten werden

export type Props = {
	Count: number,
	Cell: Vector2,
	Gap: number?,
	Size: UDim2?,
	Position: UDim2?,
	LayoutOrder: number?,
	KeyOf: (index: number) -> string,
	Render: (index: number) -> any,
}

local function VirtualGrid(props: Props)
	local size, setSize = React.useState(Vector2.zero)
	local firstRow, setFirstRow = React.useState(0)
	local gap = props.Gap or Theme.Spacing.S
	local scale = useViewport.useUIScale()

	local inner = math.max(0, size.X - MARGIN * 2 - 6)
	local columns = math.max(1, math.floor((inner + gap) / (props.Cell.X + gap)))
	local rows = math.ceil(props.Count / columns)
	local rowHeight = props.Cell.Y + gap
	local left = MARGIN + math.max(0, (inner - (columns * props.Cell.X + (columns - 1) * gap)) / 2)
	local visible = math.ceil(size.Y / rowHeight) + 1

	local children: { [string]: any } = {}
	if size.X > 0 then
		for row = math.max(0, firstRow - 1), math.min(rows - 1, firstRow + visible) do
			for column = 0, columns - 1 do
				local index = row * columns + column + 1
				if index <= props.Count then
					children[props.KeyOf(index)] = e("Frame", {
						BackgroundTransparency = 1,
						Size = UDim2.fromOffset(props.Cell.X, props.Cell.Y),
						Position = UDim2.fromOffset(
							left + column * (props.Cell.X + gap),
							MARGIN + row * rowHeight
						),
					}, {
						Cell = props.Render(index),
					})
				end
			end
		end
	end

	return e("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		LayoutOrder = props.LayoutOrder,
		CanvasSize = UDim2.fromOffset(0, MARGIN * 2 + rows * rowHeight),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.Brass,
		ScrollBarImageTransparency = 0.4,
		Selectable = false,
		-- AbsoluteSize kommt in Pixeln, das Raster rechnet in skalierten Einheiten
		[React.Change.AbsoluteSize] = function(frame: ScrollingFrame)
			local absolute = frame.AbsoluteSize
			local new = Vector2.new(math.floor(absolute.X / scale), math.floor(absolute.Y / scale))
			setSize(function(old: Vector2)
				return if new == old then old else new
			end)
		end,
		[React.Change.CanvasPosition] = function(frame: ScrollingFrame)
			local row = math.floor(frame.CanvasPosition.Y / scale / rowHeight)
			setFirstRow(function(old: number)
				return if row == old then old else row
			end)
		end,
	}, children)
end

return VirtualGrid
