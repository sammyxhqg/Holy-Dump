--!strict
-- Dialog: eine Figur spricht eine Zeile. Kleines rundes Porträt (Gesicht des Ausdrucks) mit
-- Namensschild in der Farbe der Figur über einer mittigen Untertitel-Zeile, die sich Buchstabe
-- für Buchstabe aufbaut; dahinter ein weicher dunkler Schein für die Lesbarkeit über dem Bild.
-- Die einzige Dialog-Anzeige des Spiels – Cutscenes (CutsceneOverlay), Eröffnung und Teaser
-- (OpeningOverlay), Server-Momente und Raid (SkyDialogue) zeigen ihre Zeilen hierüber.
--
-- Bewegung (Header, Subtitle): das Porträt springt federnd herein, das Schild gleitet hinter
-- ihm hervor, die Buchstaben steigen einzeln auf; beim Sprechen atmet und wippt das Porträt,
-- bei ! ? … hüpft es. Neue Figur: Überblendung; selbe Figur: nur der Text wechselt. Am Ende
-- blendet alles aus und sinkt sacht. "Bewegung reduzieren": nur Blenden.
-- Wann eine Zeile kommt, wie schnell sie getippt wird und wann sie geht, bestimmt der Aufrufer
-- (Line, Line.Typed) – die Anzeige selbst blättert nie weiter und fängt keine Eingaben ab
-- (Tippen und Klicken gehen durch, z. B. an den CutscenePlayer).
--   Line      Dialogue.Line oder nil (ausblenden)
--   Continue  Weiter-Hinweis am Zeilenende (Text fertig, wartet aufs Weiterblättern)
--   Bottom    Abstand der Textunterkante zum unteren Rand
--   Width     größte Textbreite (Standard 760, nie breiter als das Bild)
--   ZIndex

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AssetIds = require(Shared.Config.AssetIds)
local Theme = require(Shared.Theme)

local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useViewport = require(Shared.UI.Hooks.useViewport)

local Anim = require(script.Anim)
local Header = require(script.Header)
local Model = require(script.Model)
local Speakers = require(script.Speakers)
local Subtitle = require(script.Subtitle)
local TextLayout = require(script.TextLayout)

local e = React.createElement

export type Line = Model.Line

export type Props = {
	Line: Line?,
	Continue: boolean?,
	Bottom: number?,
	Width: number?,
	ZIndex: number?,
}

local TEXT_SIZE = Theme.TextSize.Body + 4
local PORTRAIT = 64
local PORTRAIT_TOUCH = 58
local GAP = 6 -- Kopf bis Text
-- Rand des Auftritts (CanvasGroup) um Text und Kopf: Platz für Schein, Federn und Hinweis
local PAD_X = 150
local PAD_TOP = 34
local PAD_BOTTOM = 64
local GLOW = (AssetIds.Images :: { [string]: string }).fx_glow

-- Ein Auftritt: Kopf, Zeilen (die aktuelle und abgelöste), Schein; blendet als Ganzes
local function RunView(props: {
	Run: Model.Run,
	Clock: any,
	Calm: boolean,
	Width: number,
	Bottom: number,
	Portrait: number,
	Continue: boolean,
})
	local run = props.Run
	local clock = props.Clock
	local calm = props.Calm
	local speaker = Speakers.get(run.speaker)
	local newest = run.entries[#run.entries]
	local newestLayout = newest.layout :: TextLayout.Layout
	local tallest = 0
	for _, entry in run.entries do
		local layout = entry.layout :: TextLayout.Layout
		tallest = math.max(tallest, layout.Height)
	end
	-- Kopf und Schein folgen der Größe der neuesten Zeile weich
	local textHeight = useMotion.useAnimatedValue(newestLayout.Height, Theme.Motion.Smooth)
	local textWidth = useMotion.useAnimatedValue(newestLayout.Width, Theme.Motion.Smooth)
	local headerHeight = props.Portrait + 12
	local width = props.Width + PAD_X * 2
	local height = PAD_TOP + headerHeight + GAP + tallest + PAD_BOTTOM

	local alpha = clock:map(function(now: number)
		local enter = Anim.span(now - run.bornAt, 0, if calm then 0.3 else 0.16)
		return enter * (1 - Anim.ease(Model.runExit(run, now), Enum.EasingStyle.Quad))
	end)

	local children: { [string]: any } = {}
	-- Schein hinter dem Text: ein weiches dunkles Band (zu den Seiten auslaufend), darüber
	-- ein runder Schatten-Schein – hält den Text über hellen Bildern lesbar
	local shade = React.joinBindings({ w = textWidth, h = textHeight, now = clock })
	local function shadeAlpha(now: number): number
		return Anim.span(now - run.bornAt, 0.02, 0.35)
	end
	local function spread(now: number): number
		return if calm then 1 else 0.7 + 0.3 * Anim.ease(Anim.span(now - run.bornAt, 0, 0.5))
	end
	local shadePosition = textHeight:map(function(value: number)
		return UDim2.new(0.5, 0, 1, -PAD_BOTTOM - value / 2)
	end)
	children.Band = e("Frame", {
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = clock:map(function(now: number)
			return 1 - shadeAlpha(now) * 0.5
		end),
		BorderSizePixel = 0,
		Size = shade:map(function(value: any)
			return UDim2.fromOffset((value.w + 200) * spread(value.now), value.h + 26)
		end),
		Position = shadePosition,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 1,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Fade = e("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.22, 0.15),
				NumberSequenceKeypoint.new(0.78, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	if GLOW then
		children.Shade = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = Theme.Colors.NightDeep,
			ImageTransparency = clock:map(function(now: number)
				return 1 - shadeAlpha(now) * 0.7
			end),
			Size = shade:map(function(value: any)
				return UDim2.fromOffset((value.w + 280) * spread(value.now), value.h + 150)
			end),
			Position = shadePosition,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 1,
		})
	end

	for _, entry in run.entries do
		children["Text" .. entry.key] = e(Subtitle, {
			Entry = entry,
			Layout = entry.layout :: TextLayout.Layout,
			Clock = clock,
			Calm = calm,
			TextSize = TEXT_SIZE,
			Tint = speaker.Color,
			Continue = props.Continue and entry == newest and run.goneAt == nil,
			Bottom = PAD_BOTTOM,
			ZIndex = 3,
		})
	end

	children.Header = e(Header, {
		Run = run,
		Clock = clock,
		Calm = calm,
		Size = props.Portrait,
		Position = textHeight:map(function(value: number)
			return UDim2.new(0.5, 0, 1, -PAD_BOTTOM - value - GAP)
		end),
		ZIndex = 4,
	})

	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		GroupTransparency = alpha:map(function(value: number)
			return 1 - value
		end),
		Visible = alpha:map(function(value: number)
			return value > 0.005
		end),
		Size = UDim2.fromOffset(width, height),
		Position = clock:map(function(now: number)
			local sink = if calm then 0 else Anim.ease(Model.runExit(run, now), Enum.EasingStyle.Quad) * 16
			return UDim2.new(0.5, 0, 1, -props.Bottom + PAD_BOTTOM + sink)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = run.key,
	}, children)
end

local function Dialogue(props: Props)
	local calm = useApp.useSetting("ReduceMotion") == true
	local touch = useApp.useAppState(function(app)
		return app.input == "Touch"
	end)
	local canvas = useViewport.useCanvasSize()
	local stateRef = React.useRef(nil :: Model.State?)
	local _, setTick = React.useState(0)
	local clock, setClock = React.useBinding(os.clock())
	if not stateRef.current then
		stateRef.current = Model.new()
	end
	local state = stateRef.current :: Model.State
	local now = os.clock()
	Model.reconcile(state, props.Line, now)
	local wait = Model.prune(state, now)
	local active = #state.runs > 0

	-- Aufräumen, sobald etwas ganz ausgeblendet ist
	React.useEffect(function()
		if not wait then
			return
		end
		local thread = task.delay(wait + 0.02, function()
			setTick(function(count: number)
				return count + 1
			end)
		end)
		return function()
			task.cancel(thread)
		end
	end)

	-- Uhr und Tipp-Stand pro Bild (nur solange etwas zu sehen ist)
	React.useEffect(function()
		if not active then
			return
		end
		local connection = RunService.RenderStepped:Connect(function()
			local time = os.clock()
			Model.tick(state, time)
			setClock(time)
		end)
		return function()
			connection:Disconnect()
		end
	end, { active })

	if not active then
		return nil
	end

	local width = math.clamp(math.min(props.Width or 760, canvas.X - 64), 240, 900)
	local runs: { [string]: any } = {}
	local open = state.runs[#state.runs]
	for _, run in state.runs do
		for _, entry in run.entries do
			entry.layout = TextLayout.get(entry.line.Text, TEXT_SIZE, width)
		end
		runs["Run" .. run.key] = e(RunView, {
			Run = run,
			Clock = clock,
			Calm = calm,
			Width = width,
			Bottom = props.Bottom or Theme.Spacing.XXL,
			Portrait = if touch then PORTRAIT_TOUCH else PORTRAIT,
			Continue = props.Continue == true and run == open,
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 5,
	}, runs)
end

return Dialogue
