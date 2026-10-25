--!strict
-- Wer spricht: rundes Porträt mit dem Gesicht des Ausdrucks und Namensschild in der Farbe der
-- Figur. Das Porträt springt federnd herein (wächst, dreht sich dabei leicht ein), ein Ring
-- schwingt nach außen; das Schild gleitet hinter dem Porträt hervor. Solange die Figur spricht,
-- atmet und wippt das Porträt und plappert leicht mit; bei ! ? … hüpft es kurz, bei einem neuen
-- Ausdruck nickt es. Bei "Bewegung reduzieren" steht alles still (nur Blenden).
--   Run      Auftritt (Dialogue.Model) – wird pro Bild gelesen
--   Clock    Uhr-Bindung (os.clock)
--   Size     Durchmesser des Porträts

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AssetIds = require(Shared.Config.AssetIds)
local Theme = require(Shared.Theme)

local useApp = require(Shared.UI.Hooks.useApp)

local Anim = require(script.Parent.Anim)
local Model = require(script.Parent.Model)
local Speakers = require(script.Parent.Speakers)

local e = React.createElement

local PILL_HEIGHT = 32
local OVERLAP = 14 -- so weit steckt das Schild hinter dem Porträt
local NAME_SIZE = Theme.TextSize.Small + 1
local NAME_FONT = Enum.Font.FredokaOne
local GLOW = (AssetIds.Images :: { [string]: string }).fx_glow

export type Props = {
	Run: Model.Run,
	Clock: any,
	Calm: boolean,
	Size: number,
	Position: any,
	ZIndex: number?,
}

local function Header(props: Props)
	local t = useApp.useLocale()
	local run = props.Run
	local clock = props.Clock
	local calm = props.Calm
	local size = props.Size
	local speaker = Speakers.get(run.speaker)
	local name = t(speaker.NameKey)
	local nameWidth = TextService:GetTextSize(name, NAME_SIZE, NAME_FONT, Vector2.new(10000, 100)).X
	-- Schild: links unter dem Porträt, sichtbar ab dessen rechter Kante
	local pillWidth = nameWidth + OVERLAP + 12 + 18
	local width = size + pillWidth - OVERLAP
	local height = size + 12
	local phase = run.key * 1.7 -- (zwei Figuren wippen nicht im Gleichtakt)

	local function age(now: number): number
		return now - run.bornAt
	end

	-- Porträt: Feder beim Auftritt, Atmen, Wippen, Plappern, Hüpfer, Nicken
	local pose = clock:map(function(now: number)
		if calm then
			return { scale = 1, rotation = 0, y = 0 }
		end
		local a = age(now)
		local spring = Anim.spring(a)
		local hop = Anim.hop(Anim.span(now, run.bounceAt, 0.34))
		local nod = Anim.hop(Anim.span(now, run.faceAt, 0.3))
		local talk = run.talk
		local scale = (0.3 + 0.7 * spring)
			* (1 + 0.022 * math.sin(now * 3.1 + phase))
			* (1 + 0.075 * hop - 0.07 * nod)
			* (1 + 0.03 * talk * math.abs(math.sin(now * 11 + phase)))
		local rotation = -16 * (1 - spring) + talk * math.sin(now * 9.5 + phase) * 2.2
		local y = math.sin(now * 2.2 + phase) * 2.2 - hop * 7 + nod * 2
		return { scale = scale, rotation = rotation, y = y }
	end)

	-- Schild: gleitet nach dem Porträt hinter ihm hervor
	local slide = clock:map(function(now: number)
		local a = Anim.span(age(now), if calm then 0 else 0.14, if calm then 0.3 else 0.42)
		return if calm then a else Anim.back(a)
	end)
	local pillAlpha = clock:map(function(now: number)
		return Anim.span(age(now), if calm then 0 else 0.12, if calm then 0.3 else 0.12)
	end)

	local children: { [string]: any } = {}

	children.Clip = e("Frame", {
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromOffset(width - size / 2 + 6, PILL_HEIGHT + 8),
		Position = UDim2.fromOffset(size / 2, height / 2),
		AnchorPoint = Vector2.new(0, 0.5),
		ZIndex = 1,
	}, {
		Pill = e("Frame", {
			BackgroundColor3 = speaker.Color,
			BackgroundTransparency = pillAlpha:map(function(value: number)
				return 1 - value
			end),
			Size = UDim2.fromOffset(pillWidth, PILL_HEIGHT),
			Position = slide:map(function(value: number)
				local final = size / 2 - OVERLAP
				if calm then
					return UDim2.new(0, final, 0.5, 0)
				end
				return UDim2.new(0, final - (1 - value) * (pillWidth + 4), 0.5, 0)
			end),
			AnchorPoint = Vector2.new(0, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", {
				Color = Theme.Colors.EnamelDeep,
				Thickness = 2.5,
				Transparency = pillAlpha:map(function(value: number)
					return 1 - value
				end),
			}),
			-- oben heller, unten satter (wie glasiert)
			Gloss = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(206, 200, 222)),
			}),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, OVERLAP + 12),
				PaddingRight = UDim.new(0, 18),
			}),
			Name = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = name,
				FontFace = Font.fromEnum(NAME_FONT),
				TextSize = NAME_SIZE,
				TextColor3 = Theme.Colors.TextDark,
				TextTransparency = pillAlpha:map(function(value: number)
					return 1 - value
				end),
				TextXAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.fromScale(1, 1),
			}),
		}),
	})

	local portrait: { [string]: any } = {
		Scale = e("UIScale", {
			Scale = pose:map(function(value)
				return value.scale
			end),
		}),
		Disc = e("Frame", {
			BackgroundColor3 = speaker.Back,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = speaker.Color, Thickness = 3 }),
			Depth = e("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(196, 192, 214)),
			}),
			Face = e("ImageLabel", {
				BackgroundTransparency = 1,
				Image = run.face,
				Size = UDim2.fromScale(0.92, 0.92),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 2,
			}),
			-- feine helle Innenlinie (Glanz)
			Inner = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -7, 1, -7),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				ZIndex = 3,
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Line = e("UIStroke", { Color = Theme.Colors.StarWhite, Thickness = 1.5, Transparency = 0.6 }),
			}),
		}),
	}
	if GLOW then
		-- Schein in der Farbe der Figur, pulsiert sacht, solange sie spricht
		portrait.Glow = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = speaker.Color,
			ImageTransparency = clock:map(function(now: number)
				local enter = Anim.span(age(now), 0.05, 0.4)
				local pulse = if calm then 0 else run.talk * (0.5 + 0.5 * math.sin(now * 5 + phase)) * 0.2
				return 1 - enter * (0.62 + pulse)
			end),
			Size = UDim2.fromScale(2.3, 2.3),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 1,
		})
	end
	if not calm then
		-- Ring schwingt beim Auftritt nach außen und verglimmt
		local burst = clock:map(function(now: number)
			return Anim.span(age(now), 0.06, 0.55)
		end)
		portrait.Burst = e("Frame", {
			BackgroundTransparency = 1,
			Size = burst:map(function(value: number)
				local grow = 1 + 0.75 * Anim.ease(value)
				return UDim2.fromScale(grow, grow)
			end),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = burst:map(function(value: number)
				return value > 0 and value < 1
			end),
			ZIndex = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Ring = e("UIStroke", {
				Color = speaker.Color,
				Thickness = burst:map(function(value: number)
					return 3.5 * (1 - value) + 0.5
				end),
				Transparency = burst:map(function(value: number)
					return 0.15 + 0.85 * value
				end),
			}),
		})
	end

	children.Portrait = e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Position = pose:map(function(value)
			return UDim2.fromOffset(size / 2, height / 2 + value.y)
		end),
		Rotation = pose:map(function(value)
			return value.rotation
		end),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 2,
	}, portrait)

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		Position = props.Position,
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = props.ZIndex,
	}, children)
end

return Header
