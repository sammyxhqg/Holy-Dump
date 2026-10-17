--!strict
-- Dialogbox für Sätze, die jemand in der Lobby zu ALLEN spricht (Nox im Raid, Server-Momente):
-- Porträt, Namensschild und Tipp-Text im selben Stil wie die Cutscene-Dialoge – aber ohne
-- Cutscene: die Spieler laufen weiter, niemand blättert. Was schon zu sehen ist, ergibt sich
-- allein aus der Server-Zeit (Line.At): bei allen erscheint derselbe Buchstabe im selben
-- Moment, und wer später dazukommt, sieht den Satz an der richtigen Stelle (oder gar nicht mehr).
--   Line     { Speaker, Key, Expression, At, Hold } oder nil
--   Bottom   Abstand zum unteren Rand (Standard Theme.Spacing.L)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Theme = require(Shared.Theme)

local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useViewport = require(Shared.UI.Hooks.useViewport)

local e = React.createElement

export type Line = { Speaker: string, Key: string, Expression: string, At: number, Hold: number }

export type Props = { Line: Line?, Bottom: number? }

local CHARS_PER_SECOND = 36
local FADE = 0.25
local BOX_HEIGHT = 132
local PORTRAIT = 100

-- Figuren, die sprechen können (wie in der CutsceneOverlay)
local SPEAKERS: { [string]: { NameKey: string, Color: Color3, Back: Color3, FaceSet: string, Voice: string } } =
	{
		Nox = {
			NameKey = "name.nox",
			Color = Theme.Colors.Violet,
			Back = Color3.fromRGB(70, 44, 120),
			FaceSet = "face_nox_",
			Voice = "VoiceNox",
		},
		Pip = {
			NameKey = "name.pip",
			Color = Theme.Colors.Star,
			Back = Color3.fromRGB(255, 205, 96),
			FaceSet = "face_",
			Voice = "VoicePip",
		},
		Lumi = {
			NameKey = "name.lumi",
			Color = Theme.Colors.Pink,
			Back = Color3.fromRGB(255, 214, 232),
			FaceSet = "face_lumi_",
			Voice = "VoiceLumi",
		},
		-- die kleine Hexe aus dem Laternental (Kürbisnacht)
		Grusella = {
			NameKey = "name.grusella",
			Color = Color3.fromRGB(255, 150, 60),
			Back = Color3.fromRGB(96, 56, 150),
			FaceSet = "face_grusella_",
			Voice = "VoiceGrusella",
		},
	}

local function SkyDialogue(props: Props)
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	-- Handy: schmaler und kleiner, damit die Box zwischen Stick und Knöpfen Platz hat
	local touch = useApp.useAppState(function(app)
		return app.input == "Touch"
	end)
	local line = props.Line
	local text = if line then t(line.Key) else ""
	local total = utf8.len(text) or #text
	local hold = if line then line.Hold else 0
	-- Sekunden seit Beginn des Satzes (jeden Frame, ohne neu zu rendern)
	local elapsed, setElapsed = React.useBinding(-1)

	React.useEffect(function()
		if not line then
			setElapsed(-1)
			return
		end
		local meta = SPEAKERS[line.Speaker] or SPEAKERS.Nox
		local ends = total / CHARS_PER_SECOND + line.Hold + FADE
		local lastBlip = 0
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function()
			local value = workspace:GetServerTimeNow() - line.At
			setElapsed(value)
			-- Fantasie-Stimme: ein kurzer Laut alle paar Buchstaben, solange der Text läuft
			local count = math.floor(value * CHARS_PER_SECOND)
			if value > 0 and count < total and count - lastBlip >= 3 then
				lastBlip = count
				AudioController.play(meta.Voice, 0.9 + math.random() * 0.22)
			end
			if value > ends + 0.1 and connection then
				connection:Disconnect()
				connection = nil
			end
		end)
		return function()
			if connection then
				connection:Disconnect()
			end
		end
	end, { line, total } :: { any })

	if not line then
		return nil
	end

	local meta = SPEAKERS[line.Speaker] or SPEAKERS.Nox
	local face = (AssetIds.Images :: any)[meta.FaceSet .. string.lower(line.Expression)] or ""
	local portrait = if touch then 78 else PORTRAIT
	local width = if touch
		then math.clamp(canvas.X - 2 * 290, 420, 820)
		else math.min(820, canvas.X - Theme.Spacing.L * 2)
	local alpha = elapsed:map(function(value: number)
		local ends = total / CHARS_PER_SECOND + hold
		return math.clamp(math.min(value / FADE, (ends + FADE - value) / FADE), 0, 1)
	end)

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = alpha:map(function(value: number)
			return 1 - value
		end),
		Size = UDim2.fromOffset(width, BOX_HEIGHT + 28),
		Position = alpha:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -(props.Bottom or Theme.Spacing.L) + (1 - value) * 20)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = alpha:map(function(value: number)
			return value > 0.01
		end),
		ZIndex = 4,
	}, {
		Box = e("Frame", {
			BackgroundColor3 = Theme.Colors.Enamel,
			Size = UDim2.new(1, -4, 0, BOX_HEIGHT - 4),
			Position = UDim2.new(0.5, 0, 1, -2),
			AnchorPoint = Vector2.new(0.5, 1),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.L) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = Theme.Panel.RimThickness }),
			Gradient = e("UIGradient", {
				Color = ColorSequence.new(Theme.Colors.EnamelLight, Theme.Colors.EnamelDeep),
				Rotation = 90,
			}),

			Portrait = e("Frame", {
				BackgroundColor3 = meta.Back,
				Size = UDim2.fromOffset(portrait, portrait),
				Position = UDim2.new(0, 16, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", { Color = meta.Color, Thickness = 3 }),
				Face = e("ImageLabel", {
					BackgroundTransparency = 1,
					Image = face,
					Size = UDim2.fromScale(0.92, 0.92),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
			}),

			Text = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = text,
				MaxVisibleGraphemes = elapsed:map(function(value: number)
					return math.clamp(math.floor(value * CHARS_PER_SECOND), 0, total)
				end),
				FontFace = Theme.Fonts.BodyBold,
				TextSize = if touch then Theme.TextSize.Small + 2 else Theme.TextSize.Body + 1,
				TextColor3 = Theme.Colors.Cream,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				LineHeight = 1.1,
				Size = UDim2.new(1, -(portrait + 60), 1, -42),
				Position = UDim2.fromOffset(portrait + 34, 28),
			}),
		}),

		-- Namensschild sitzt auf der oberen Kante
		Name = e("Frame", {
			BackgroundColor3 = meta.Color,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			Position = UDim2.fromOffset(portrait + 26, 10),
			ZIndex = 2,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.EnamelDeep, Thickness = 2.5 }),
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 18),
				PaddingRight = UDim.new(0, 18),
			}),
			Text = e(Label, {
				Text = t(meta.NameKey),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small + 2,
				TextColor3 = Theme.Colors.TextDark,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
			}),
		}),
	})
end

return SkyDialogue
