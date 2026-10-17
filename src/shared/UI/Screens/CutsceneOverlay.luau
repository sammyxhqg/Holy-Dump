--!strict
-- Alles, was eine Cutscene über das Bild legt: Abblende, Blitz, Kinobalken,
-- Dialogbox (Porträt, Name, Tipp-Text) und der Hinweis zum Überspringen.
-- Liest nur den CutsceneStore; gesteuert wird alles vom CutscenePlayer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Theme = require(Shared.Theme)

local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local Gamepad = require(ReplicatedStorage.Shared.Client.Gamepad)

local e = React.createElement

local BAR_HEIGHT = 64
local BOX_HEIGHT = 148
local PORTRAIT = 116

-- Figuren, die sprechen können: Name und Farbe von Namensschild und Porträt
local SPEAKERS: { [string]: { NameKey: string, Color: Color3, Back: Color3 } } = {
	Pip = { NameKey = "name.pip", Color = Theme.Colors.Star, Back = Color3.fromRGB(255, 205, 96) },
	Lumi = { NameKey = "name.lumi", Color = Theme.Colors.Pink, Back = Color3.fromRGB(255, 214, 232) },
	Nox = { NameKey = "name.nox", Color = Theme.Colors.Violet, Back = Color3.fromRGB(70, 44, 120) },
	Umbra = { NameKey = "name.umbra", Color = Theme.Colors.Coral, Back = Color3.fromRGB(58, 36, 96) },
	-- Laternental (Kürbisnacht): die kleine Hexe und ihr Kürbis-Wächter
	Grusella = {
		NameKey = "name.grusella",
		Color = Color3.fromRGB(255, 150, 60),
		Back = Color3.fromRGB(96, 56, 150),
	},
	Kuerbert = {
		NameKey = "name.kuerbert",
		Color = Color3.fromRGB(255, 196, 90),
		Back = Color3.fromRGB(120, 64, 30),
	},
	-- Erinnerung an ein Sternenkind (Geheim-Szene)
	Memory = { NameKey = "name.memory", Color = Theme.Colors.CreamMuted, Back = Color3.fromRGB(96, 84, 150) },
}

-- Store-Wert als Binding (ändert sich jeden Frame – ohne neu zu rendern)
local function useCutsceneBinding(selector: (CutsceneStore.CutsceneState) -> number): any
	local binding, setBinding = React.useBinding(selector(CutsceneStore:get()))
	React.useEffect(function()
		setBinding(selector(CutsceneStore:get()))
		local connection = CutsceneStore.Changed:Connect(function(state)
			setBinding(selector(state))
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return binding
end

local function Cover(props: { Color: Color3, Amount: any, ZIndex: number })
	return e("Frame", {
		BackgroundColor3 = props.Color,
		BackgroundTransparency = props.Amount:map(function(value: number)
			return 1 - value
		end),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 600, 1, 600),
		Position = UDim2.fromOffset(-300, -300),
		Visible = props.Amount:map(function(value: number)
			return value > 0.001
		end),
		ZIndex = props.ZIndex,
	})
end

local function Bars()
	local bars = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.bars
	end)
	local progress = useMotion.useAnimatedValue(if bars then 1 else 0, Theme.Motion.Slide)
	local function bar(top: boolean)
		return e("Frame", {
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			Size = progress:map(function(value: number)
				return UDim2.new(1, 600, 0, BAR_HEIGHT * value + 300)
			end),
			Position = if top then UDim2.fromOffset(-300, -300) else UDim2.new(0, -300, 1, 300),
			AnchorPoint = Vector2.new(0, if top then 0 else 1),
			ZIndex = 2,
		})
	end
	return e(React.Fragment, nil, {
		Top = bar(true),
		Bottom = bar(false),
	})
end

local function Dialogue()
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	-- einzelne Felder statt der ganzen Tabelle: Visible ändert sich jeden Frame
	local speaker = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.dialogue and state.dialogue.Speaker
	end)
	local text = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.dialogue and state.dialogue.Text
	end)
	local face = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.dialogue and state.dialogue.Face
	end)
	local done = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.dialogue ~= nil and state.dialogue.Done
	end)
	local visible = useCutsceneBinding(function(state)
		return if state.dialogue then state.dialogue.Visible else 0
	end)
	local clock = useMotion.useClock()

	-- letzte Zeile merken, damit die Box beim Ausblenden nicht leer wird
	local last = React.useRef({ speaker = "Pip", text = "", face = "" })
	if speaker and text then
		last.current = { speaker = speaker, text = text, face = face or "" }
	end
	local shown = useMotion.useAnimatedValue(if speaker then 1 else 0, Theme.Motion.Smooth)

	local line = last.current
	local meta = SPEAKERS[line.speaker] or SPEAKERS.Pip
	local width = math.min(900, canvas.X - Theme.Spacing.L * 2)

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = shown:map(function(value: number)
			return 1 - value
		end),
		Size = UDim2.fromOffset(width, BOX_HEIGHT + 30),
		Position = shown:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -Theme.Spacing.L + (1 - value) * 24)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
		ZIndex = 5,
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
				Size = UDim2.fromOffset(PORTRAIT, PORTRAIT),
				Position = UDim2.new(0, 16, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				Rim = e("UIStroke", { Color = meta.Color, Thickness = 3 }),
				Face = e("ImageLabel", {
					BackgroundTransparency = 1,
					Image = line.face,
					Size = UDim2.fromScale(0.92, 0.92),
					Position = UDim2.fromScale(0.5, 0.5),
					AnchorPoint = Vector2.new(0.5, 0.5),
				}),
			}),

			Text = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = line.text,
				MaxVisibleGraphemes = visible,
				FontFace = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Body + 2,
				TextColor3 = Theme.Colors.Cream,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				LineHeight = 1.1,
				Size = UDim2.new(1, -(PORTRAIT + 68), 1, -46),
				Position = UDim2.fromOffset(PORTRAIT + 36, 30),
			}),

			-- "weiter"-Pfeil wippt, sobald der Text fertig ist
			Next = done and e("TextLabel", {
				BackgroundTransparency = 1,
				Text = "▼",
				FontFace = Theme.Fonts.BodyBold,
				TextSize = 20,
				TextColor3 = Theme.Colors.Brass,
				Size = UDim2.fromOffset(24, 24),
				Position = clock:map(function(now: number)
					return UDim2.new(1, -22, 1, -14 + math.sin(now * 6) * 3)
				end),
				AnchorPoint = Vector2.new(1, 1),
			}),
		}),

		-- Namensschild sitzt auf der oberen Kante
		Name = e("Frame", {
			BackgroundColor3 = meta.Color,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 36),
			Position = UDim2.fromOffset(PORTRAIT + 28, 12),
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

-- Namensbanner im unteren Drittel: Titel in der Logo-Schrift mit Messinglinie,
-- darunter der Untertitel. Gleitet von links herein.
local function Banner()
	local title = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.banner and state.banner.Title
	end)
	local subtitle = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.banner and state.banner.Subtitle
	end)
	local last = React.useRef({ title = "", subtitle = "" })
	if title then
		last.current = { title = title, subtitle = subtitle or "" }
	end
	local shown = useMotion.useAnimatedValue(if title then 1 else 0, Theme.Motion.Slide)

	local function layer(color: Color3, offset: number, z: number)
		return e("TextLabel", {
			BackgroundTransparency = 1,
			Text = last.current.title,
			FontFace = Theme.Fonts.Title,
			TextSize = 84,
			TextColor3 = color,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 92),
			Position = UDim2.fromOffset(0, offset),
			ZIndex = z,
		})
	end

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = shown:map(function(value: number)
			return 1 - value
		end),
		Size = UDim2.fromOffset(760, 170),
		Position = shown:map(function(value: number)
			return UDim2.new(0, 70 - (1 - value) * 140, 0.6, 0)
		end),
		Visible = shown:map(function(value: number)
			return value > 0.01
		end),
		ZIndex = 5,
	}, {
		Depth = layer(Theme.Colors.BrassDark, 5, 1),
		Face = layer(Theme.Colors.Brass, 0, 2),
		Line = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BorderSizePixel = 0,
			Size = shown:map(function(value: number)
				return UDim2.fromOffset(520 * value, 3)
			end),
			Position = UDim2.fromOffset(2, 104),
		}),
		Subtitle = e(Label, {
			Text = last.current.subtitle,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.H3,
			TextColor3 = Theme.Colors.Cream,
			Soft = true,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 36),
			Position = UDim2.fromOffset(4, 116),
		}),
	})
end

-- Koop: Stand der Abstimmung übers Überspringen, unter dem Knopf
local function Vote()
	local text = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.vote
	end)
	if not text then
		return nil
	end
	return e(Label, {
		Text = text,
		Font = Theme.Fonts.BodyBold,
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = Theme.Colors.Cream,
		Soft = true,
		XAlignment = Enum.TextXAlignment.Right,
		Size = UDim2.fromOffset(420, 22),
		Position = UDim2.new(1, -Theme.Spacing.L, 0, BAR_HEIGHT + Theme.Spacing.M + 46),
		AnchorPoint = Vector2.new(1, 0),
		ZIndex = 6,
	})
end

-- Oben rechts: gedrückt halten überspringt (Taste oder dieser Knopf)
local function Skip()
	local t = useApp.useLocale()
	local input = useApp.useAppState(function(state)
		return state.input
	end)
	local progress = useCutsceneBinding(function(state)
		return state.skip
	end)
	local text = if input == "Touch"
		then t("cutscene.skip.touch")
		else string.format(
			t("cutscene.skip"),
			if input == "Gamepad" then Gamepad.name(Enum.KeyCode.ButtonB) else t("cutscene.skip.key")
		)

	return e("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.25,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		Position = UDim2.new(1, -Theme.Spacing.L, 0, BAR_HEIGHT + Theme.Spacing.M),
		AnchorPoint = Vector2.new(1, 0),
		Selectable = false,
		ZIndex = 6,
		[React.Event.InputBegan] = function(_: any, object: InputObject)
			if
				object.UserInputType == Enum.UserInputType.MouseButton1
				or object.UserInputType == Enum.UserInputType.Touch
			then
				CutscenePlayer.setSkipHeld(true)
			end
		end,
		[React.Event.InputEnded] = function(_: any, object: InputObject)
			if
				object.UserInputType == Enum.UserInputType.MouseButton1
				or object.UserInputType == Enum.UserInputType.Touch
				or object.UserInputType == Enum.UserInputType.MouseMovement
			then
				CutscenePlayer.setSkipHeld(false)
			end
		end,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.Colors.Brass,
			Thickness = 1.5,
			Transparency = 0.4,
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 18),
			PaddingRight = UDim.new(0, 18),
		}),
		Fill = e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			-- selbst eine Pille (so breit wie hoch bis zur vollen Breite), damit die
			-- Füllung genau in der runden Form des Knopfs bleibt; reicht über das
			-- Padding hinaus
			Size = progress:map(function(value: number)
				return UDim2.new(value, 40 - 4 * value, 1, 0)
			end),
			Position = UDim2.fromOffset(-18, 0),
			Visible = progress:map(function(value: number)
				return value > 0.01
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		}),
		Text = e(Label, {
			Text = text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.Cream,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 2,
		}),
	})
end

local function CutsceneOverlay()
	local active = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.active ~= nil
	end)
	local fade = useCutsceneBinding(function(state)
		return state.fade
	end)
	local flash = useCutsceneBinding(function(state)
		return state.flash
	end)
	local outro = useStore(CutsceneStore, function(state: CutsceneStore.CutsceneState)
		return state.outro
	end)
	if not active then
		return nil
	end
	return e(React.Fragment, nil, {
		Bars = e(Bars),
		Flash = e(Cover, { Color = Theme.Colors.StarWhite, Amount = flash, ZIndex = 1 }),
		Fade = e(Cover, { Color = Color3.new(0, 0, 0), Amount = fade, ZIndex = 4 }),
		Dialogue = e(Dialogue),
		Banner = e(Banner),
		Skip = not outro and e(Skip),
		Vote = not outro and e(Vote),
	})
end

return CutsceneOverlay
