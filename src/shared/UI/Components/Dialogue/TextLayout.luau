--!strict
-- Satzbau des Dialogtexts: bricht den Text selbst in Zeilen um (zentriert) und kennt die
-- Lage jedes Buchstabens – so kann jeder Buchstabe einzeln einblenden und sich heben, während
-- die fertigen Zeilen als ganze Texte stehen (gemessen mit TextService, dieselbe Schrift).
-- Index = Graphem im ganzen Text (wie die Zähler der Schreibmaschine); Leerzeichen am
-- Zeilenumbruch fallen weg, zählen aber mit.
-- Texte mit RichText-Auszeichnung werden nicht zerlegt (Plain: ein Textfeld wie bisher).

local TextService = game:GetService("TextService")

export type Glyph = {
	Char: string,
	Index: number,
	X: number, -- linke Kante, relativ zum Textblock
	Y: number, -- obere Kante der Zeile
	W: number,
	Emphasis: boolean, -- ! ? … (kleiner Hüpfer)
	Space: boolean,
}

export type Row = {
	Text: string,
	From: number, -- erstes Graphem (Index im ganzen Text)
	Count: number,
	X: number,
	Y: number,
	W: number,
}

export type Layout = {
	Text: string,
	Rows: { Row },
	Glyphs: { [number]: Glyph },
	Emphasis: { number }, -- Indizes mit Hüpfer
	Total: number, -- Grapheme im ganzen Text
	Width: number,
	Height: number,
	RowHeight: number,
	Plain: boolean,
}

local TextLayout = {}

TextLayout.Font = Enum.Font.BuilderSansBold
TextLayout.FontFace = Font.fromEnum(TextLayout.Font)

local EMPHASIS: { [string]: boolean } = { ["!"] = true, ["?"] = true, ["…"] = true }
local HUGE = Vector2.new(100000, 1000)

local cache: { [string]: Layout } = {}
local cached = 0

local function graphemes(text: string): { string }
	local list = {}
	for first, last in utf8.graphemes(text) do
		table.insert(list, string.sub(text, first, last))
	end
	return list
end

local function compute(text: string, size: number, maxWidth: number): Layout
	local widths: { [string]: number } = {}
	local function width(s: string): number
		local known = widths[s]
		if known then
			return known
		end
		local value = TextService:GetTextSize(s, size, TextLayout.Font, HUGE).X
		widths[s] = value
		return value
	end
	local rowHeight = math.ceil(TextService:GetTextSize("Hg", size, TextLayout.Font, HUGE).Y * 1.08)
	local chars = graphemes(text)
	local total = #chars

	local function plain(): Layout
		local bounds = TextService:GetTextSize(text, size, TextLayout.Font, Vector2.new(maxWidth, 1000))
		return {
			Text = text,
			Rows = {},
			Glyphs = {},
			Emphasis = {},
			Total = total,
			Width = math.min(maxWidth, bounds.X),
			Height = math.max(rowHeight, bounds.Y),
			RowHeight = rowHeight,
			Plain = true,
		}
	end
	-- RichText-Auszeichnung: nicht zerlegen
	if string.find(text, "<[%a/]") then
		return plain()
	end

	-- Zeilen: Wörter hintereinander, solange sie passen (ein zu langes Wort steht allein)
	local ranges: { { number } } = {}
	local rowFrom, rowTo = 0, 0 -- 0 = Zeile noch leer
	local index = 1
	local function close()
		if rowFrom > 0 then
			table.insert(ranges, { rowFrom, rowTo })
		end
		rowFrom, rowTo = 0, 0
	end
	local function joined(from: number, to: number): string
		return table.concat(chars, "", from, to)
	end
	while index <= total do
		local char = chars[index]
		if char == "\n" then
			close()
			index += 1
		elseif char == " " then
			index += 1
		else
			local wordEnd = index
			while wordEnd < total and chars[wordEnd + 1] ~= " " and chars[wordEnd + 1] ~= "\n" do
				wordEnd += 1
			end
			if rowFrom == 0 then
				rowFrom, rowTo = index, wordEnd
			elseif width(joined(rowFrom, wordEnd)) <= maxWidth then
				rowTo = wordEnd
			else
				close()
				rowFrom, rowTo = index, wordEnd
			end
			index = wordEnd + 1
		end
	end
	close()

	local rows: { Row } = {}
	local glyphs: { [number]: Glyph } = {}
	local emphasis: { number } = {}
	local widest = 0
	for number, range in ranges do
		local rowText = joined(range[1], range[2])
		local rowWidth = width(rowText)
		widest = math.max(widest, rowWidth)
		table.insert(rows, {
			Text = rowText,
			From = range[1],
			Count = range[2] - range[1] + 1,
			X = 0,
			Y = (number - 1) * rowHeight,
			W = rowWidth,
		})
	end
	if widest > maxWidth * 1.5 then
		-- (ein riesiges Wort o. Ä.: lieber das normale Textfeld)
		return plain()
	end
	for _, row in rows do
		row.X = math.floor((widest - row.W) / 2)
		-- Lage jedes Buchstabens: rechte Kante = Breite bis einschließlich, minus eigene Breite
		local prefix = ""
		for offset = 0, row.Count - 1 do
			local at = row.From + offset
			local char = chars[at]
			prefix ..= char
			local own = width(char)
			local isSpace = char == " "
			glyphs[at] = {
				Char = char,
				Index = at,
				X = row.X + (if isSpace then 0 else width(prefix) - own),
				Y = row.Y,
				W = own,
				Emphasis = EMPHASIS[char] == true,
				Space = isSpace,
			}
			if EMPHASIS[char] then
				table.insert(emphasis, at)
			end
		end
	end
	return {
		Text = text,
		Rows = rows,
		Glyphs = glyphs,
		Emphasis = emphasis,
		Total = total,
		Width = math.max(1, widest),
		Height = math.max(rowHeight, #rows * rowHeight),
		RowHeight = rowHeight,
		Plain = false,
	}
end

-- Satzbau für Text in dieser Größe und höchstens dieser Breite (gemerkt)
function TextLayout.get(text: string, size: number, maxWidth: number): Layout
	local key = `{size}|{math.floor(maxWidth)}|{text}`
	local known = cache[key]
	if known then
		return known
	end
	local ok, result = pcall(compute, text, size, math.floor(maxWidth))
	local layout: Layout = if ok
		then result
		else {
			Text = text,
			Rows = {},
			Glyphs = {},
			Emphasis = {},
			Total = utf8.len(text) or #text,
			Width = maxWidth,
			Height = size * 2.4,
			RowHeight = math.ceil(size * 1.3),
			Plain = true,
		}
	if cached > 80 then
		table.clear(cache)
		cached = 0
	end
	cache[key] = layout
	cached += 1
	return layout
end

return TextLayout
