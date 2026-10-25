--!strict
-- Eine Zeile Untertitel: fertige Zeilen stehen als ganze Texte, die vordersten Buchstaben
-- (ein paar Plätze vor der Schreibmaschine) blenden einzeln ein – sie steigen von unten auf,
-- federn auf ihre Größe und glühen kurz in der Farbe der Figur nach; ! ? … springen etwas
-- größer. Eine abgelöste Zeile schwebt nach oben weg. Bei "Bewegung reduzieren" nur Blenden.
-- Der Weiter-Hinweis (Continue) wippt am Ende der letzten Zeile.
--   Entry    Zeile (Dialogue.Model) – v (getippte Zeichen) wird pro Bild gelesen
--   Layout   Satzbau (Dialogue.TextLayout)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local Gamepad = require(Shared.Client.Gamepad)
local useApp = require(Shared.UI.Hooks.useApp)

local Anim = require(script.Parent.Anim)
local Model = require(script.Parent.Model)
local TextLayout = require(script.Parent.TextLayout)

local e = React.createElement

local RAMP = 4 -- so viele Buchstaben blenden gleichzeitig ein
local SLOTS = RAMP + 2
local RISE = 9

export type Props = {
	Entry: Model.Entry,
	Layout: TextLayout.Layout,
	Clock: any,
	Calm: boolean,
	TextSize: number,
	Tint: Color3, -- Farbe der Figur (Nachglühen frischer Buchstaben)
	Continue: boolean,
	Bottom: number, -- Unterkante im Auftritt
	ZIndex: number?,
}

-- Weiter-Hinweis: Messing-Knopf mit ▼ (Controller: Bild der A-Taste), wippt
local function ContinueHint(props: { Clock: any, Calm: boolean, Position: UDim2 })
	local gamepad = useApp.useAppState(function(app)
		return app.input == "Gamepad"
	end)
	local born = React.useRef(os.clock())
	local image = if gamepad then Gamepad.image(Enum.KeyCode.ButtonA) else ""
	local appear = props.Clock:map(function(now: number)
		return Anim.span(now, born.current, 0.25)
	end)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(28, 28),
		Position = props.Clock:map(function(now: number)
			local bob = if props.Calm then 0 else math.sin(now * 5.5) * 3
			return props.Position + UDim2.fromOffset(0, bob)
		end),
		AnchorPoint = Vector2.new(0, 0.5),
		ZIndex = 5,
	}, {
		Scale = e("UIScale", {
			Scale = appear:map(function(value: number)
				return if props.Calm then 1 else 0.4 + 0.6 * Anim.back(value)
			end),
		}),
		Key = if image ~= ""
			then e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = image,
				ImageTransparency = appear:map(function(value: number)
					return 1 - value
				end),
				Size = UDim2.fromScale(1, 1),
			})
			else e("Frame", {
				BackgroundColor3 = Theme.Colors.Brass,
				BackgroundTransparency = appear:map(function(value: number)
					return 1 - value
				end),
				Size = UDim2.fromScale(1, 1),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", {
					Color = Theme.Colors.EnamelDeep,
					Thickness = 2,
					Transparency = appear:map(function(value: number)
						return 1 - value
					end),
				}),
				Arrow = e("TextLabel", {
					BackgroundTransparency = 1,
					Text = "▼",
					FontFace = Theme.Fonts.BodyBold,
					TextSize = 13,
					TextColor3 = Theme.Colors.TextDark,
					TextTransparency = appear:map(function(value: number)
						return 1 - value
					end),
					Size = UDim2.fromScale(1, 1),
					Position = UDim2.fromOffset(0, 1),
				}),
			}),
	})
end

local function Subtitle(props: Props)
	local entry = props.Entry
	local layout = props.Layout
	local clock = props.Clock
	local calm = props.Calm
	local size = props.TextSize
	local total = layout.Total
	local rowHeight = layout.RowHeight
	local glow = props.Tint:Lerp(Theme.Colors.StarWhite, 0.45)

	-- abgelöst: blendet aus und schwebt nach oben
	local leave = clock:map(function(now: number)
		return Model.entryExit(entry, now)
	end)
	local function typed(): number
		return math.clamp(entry.v, 0, total)
	end

	local children: { [string]: any } = {}

	if layout.Plain then
		children.Text = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = layout.Text,
			RichText = true,
			FontFace = TextLayout.FontFace,
			TextSize = size,
			TextColor3 = Theme.Colors.Cream,
			TextWrapped = true,
			TextTransparency = leave,
			MaxVisibleGraphemes = clock:map(function()
				return math.floor(typed())
			end),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
		}, {
			Outline = e("UIStroke", {
				Color = Theme.Colors.Outline,
				Thickness = 2.5,
				LineJoinMode = Enum.LineJoinMode.Round,
				Transparency = leave:map(function(value: number)
					return 0.25 + 0.75 * value
				end),
			}),
		})
	else
		for number, row in layout.Rows do
			children["Row" .. number] = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = row.Text,
				FontFace = TextLayout.FontFace,
				TextSize = size,
				TextColor3 = Theme.Colors.Cream,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTransparency = leave,
				MaxVisibleGraphemes = clock:map(function()
					local shown = math.clamp(math.floor(typed()) - row.From + 1, 0, row.Count)
					return if shown >= row.Count then -1 else shown
				end),
				Size = UDim2.fromOffset(row.W + 8, rowHeight),
				Position = UDim2.fromOffset(row.X, row.Y),
				ZIndex = 2,
			}, {
				Outline = e("UIStroke", {
					Color = Theme.Colors.Outline,
					Thickness = 2.5,
					LineJoinMode = Enum.LineJoinMode.Round,
					Transparency = leave:map(function(value: number)
						return 0.25 + 0.75 * value
					end),
				}),
			})
		end
		-- die vordersten Buchstaben einzeln (Plätze wandern mit der Schreibmaschine mit)
		for slot = 1, SLOTS do
			local state = clock:map(function()
				local v = typed()
				local index = math.floor(v) + slot
				local glyph = layout.Glyphs[index]
				if v >= total or not glyph or glyph.Space then
					return false
				end
				local p = math.clamp((v - index) / RAMP + 1, 0, 1)
				if p <= 0 then
					return false
				end
				return { glyph = glyph, p = p }
			end)
			children["Fresh" .. slot] = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = state:map(function(value: any)
					return if value then value.glyph.Char else ""
				end),
				FontFace = TextLayout.FontFace,
				TextSize = state:map(function(value: any)
					if not value or calm then
						return size
					end
					local p = value.p
					local grow = 0.55 + 0.45 * Anim.back(p)
					if value.glyph.Emphasis then
						grow += 0.35 * Anim.hop(p)
					end
					return math.floor(size * grow + 0.5)
				end),
				TextColor3 = state:map(function(value: any)
					if not value then
						return Theme.Colors.Cream
					end
					return glow:Lerp(Theme.Colors.Cream, Anim.ease(value.p, Enum.EasingStyle.Quad))
				end),
				TextTransparency = state:map(function(value: any)
					return if value then 1 - value.p else 1
				end),
				Visible = state:map(function(value: any)
					return value ~= false
				end),
				Size = state:map(function(value: any)
					local width = if value then value.glyph.W else 0
					return UDim2.fromOffset(width + 16, rowHeight)
				end),
				Position = state:map(function(value: any)
					if not value then
						return UDim2.fromOffset(0, 0)
					end
					local glyph = value.glyph
					local p = value.p
					local lift = 0
					if not calm then
						lift = (1 - Anim.ease(p, Enum.EasingStyle.Cubic)) * RISE
						if glyph.Emphasis then
							lift -= Anim.hop(p) * 5
						end
					end
					return UDim2.fromOffset(glyph.X + glyph.W / 2, glyph.Y + rowHeight / 2 + lift)
				end),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 3,
			}, {
				Outline = e("UIStroke", {
					Color = Theme.Colors.Outline,
					Thickness = 2.5,
					LineJoinMode = Enum.LineJoinMode.Round,
					Transparency = state:map(function(value: any)
						return if value then 1 - value.p * 0.75 else 1
					end),
				}),
			})
		end
	end

	if props.Continue then
		local last = layout.Rows[#layout.Rows]
		local position = if last
			then UDim2.fromOffset(last.X + last.W + 10, last.Y + rowHeight / 2)
			else UDim2.fromOffset(layout.Width + 10, layout.Height - rowHeight / 2)
		children.Continue = e(ContinueHint, { Clock = clock, Calm = calm, Position = position })
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(layout.Width, layout.Height),
		Position = leave:map(function(value: number)
			local lift = if calm then 0 else Anim.ease(value, Enum.EasingStyle.Quad) * 14
			return UDim2.new(0.5, 0, 1, -props.Bottom - lift)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = props.ZIndex,
	}, children)
end

return Subtitle
