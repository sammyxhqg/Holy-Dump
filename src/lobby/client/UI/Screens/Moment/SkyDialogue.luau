--!strict
-- Sätze, die jemand in der Lobby zu ALLEN spricht (Nox im Raid, Server-Momente) – in der
-- gemeinsamen Dialog-Anzeige (UI/Components/Dialogue), aber ohne Cutscene: die Spieler laufen
-- weiter, niemand blättert. Was schon zu sehen ist, ergibt sich allein aus der Server-Zeit
-- (Line.At): bei allen erscheint derselbe Buchstabe im selben Moment, und wer später dazukommt,
-- sieht den Satz an der richtigen Stelle (oder gar nicht mehr). Nach dem Tippen bleibt er
-- Line.Hold Sekunden stehen, dann blendet die Anzeige ihn aus.
--   Line     { Speaker, Key, Expression, At, Hold } oder nil
--   Bottom   Abstand zum unteren Rand (Standard Theme.Spacing.L)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AudioController = require(Shared.Client.Controllers.AudioController)
local Theme = require(Shared.Theme)

local Dialogue = require(Shared.UI.Components.Dialogue)
local Speakers = require(Shared.UI.Components.Dialogue.Speakers)
local useApp = require(Shared.UI.Hooks.useApp)
local useViewport = require(Shared.UI.Hooks.useViewport)

local e = React.createElement

export type Line = { Speaker: string, Key: string, Expression: string, At: number, Hold: number }

export type Props = { Line: Line?, Bottom: number? }

local CHARS_PER_SECOND = 36

local function SkyDialogue(props: Props)
	local t = useApp.useLocale()
	local canvas = useViewport.useCanvasSize()
	-- Handy: schmaler, damit der Text zwischen Stick und Knöpfen Platz hat
	local touch = useApp.useAppState(function(app)
		return app.input == "Touch"
	end)
	local line = props.Line
	local text = if line then t(line.Key) else ""
	local total = utf8.len(text) or #text
	-- Sekunden seit Beginn des Satzes (jeden Frame, ohne neu zu rendern)
	local elapsed, setElapsed = React.useBinding(-1)
	-- der Satz ist durch (getippt und Hold vorbei): ausblenden
	local overLine, setOverLine = React.useState(nil :: Line?)
	local ends = if line then total / CHARS_PER_SECOND + line.Hold else 0
	local over = line ~= nil and (overLine == line or workspace:GetServerTimeNow() - line.At > ends)

	React.useEffect(function()
		if not line then
			setElapsed(-1)
			return
		end
		local speaker = Speakers.get(line.Speaker)
		local lastBlip = 0
		local connection: RBXScriptConnection? = nil
		local function step()
			local value = workspace:GetServerTimeNow() - line.At
			setElapsed(value)
			-- Fantasie-Stimme: ein kurzer Laut alle paar Buchstaben, solange der Text läuft
			local count = math.floor(value * CHARS_PER_SECOND)
			if value > 0 and count < total and count - lastBlip >= 3 then
				lastBlip = count
				AudioController.play(speaker.Voice, 0.9 + math.random() * 0.22)
			end
			if value > ends then
				setOverLine(line)
				if connection then
					connection:Disconnect()
					connection = nil
				end
			end
		end
		step()
		if workspace:GetServerTimeNow() - line.At <= ends then
			connection = RunService.RenderStepped:Connect(step)
		end
		return function()
			if connection then
				connection:Disconnect()
			end
		end
	end, { line, total, ends } :: { any })

	local width = if touch then math.clamp(canvas.X - 2 * 290, 420, 760) else 760
	local shown: Dialogue.Line? = if line and not over
		then {
			Id = line,
			Speaker = line.Speaker,
			Text = text,
			Expression = line.Expression,
			Typed = elapsed:map(function(value: number)
				return math.max(0, value) * CHARS_PER_SECOND
			end),
		}
		else nil

	return e(Dialogue, {
		Line = shown,
		Bottom = props.Bottom or Theme.Spacing.L,
		Width = width,
		ZIndex = 4,
	})
end

return SkyDialogue
