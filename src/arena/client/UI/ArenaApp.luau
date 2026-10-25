--!strict
-- Oberfläche eines Arena-Matches (liegt über der Level-Oberfläche des Gameplay-Clients):
--   Hud    während der Runde: Uhr, Anzeige des Modus (Widget), Ereignis-Feed, Hinweise
--   Menus  Vorstellung (Titelkarte, Versus), Warteraum, 3-2-1-LOS, Ansagen, Blitz,
--          Standbild am Ende, Wiederholung des besten Moments, MVP-Karte, Siegerehrung,
--          Ergebnis
-- Alles Angezeigte kommt vom Server (ArenaService) über den ArenaController; die Bausteine
-- liegen nebenan (Intro, Hud, Finale, Replay, TitleText, Fx, ArenaUI).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Arena)

local useStore = require(Shared.UI.Hooks.useStore)

local ArenaController = require(script.Parent.Parent.ArenaController)
local Finale = require(script.Parent.Finale)
local Hud = require(script.Parent.Hud)
local Intro = require(script.Parent.Intro)
local Replay = require(script.Parent.Replay)

local e = React.createElement

local function useArena(): ArenaController.State
	return useStore(ArenaController.Store, function(current)
		return current
	end)
end

-- Vorstellung: erst die Titelkarte (während der Kamerafahrt), dann der Versus-Screen
local function IntroLayer(props: { State: ArenaController.State })
	local state = props.State
	local now = Hud.useServerTime(0.1)
	local flight = if state.introFlight > 0 then state.introFlight else Config.Match.Flight
	local start = state.introUntil - Config.Match.Intro
	local versusAt = start + flight
	if now < versusAt then
		return e(Intro.TitleCard, { key = "Title", State = state, Length = math.max(0.5, versusAt - now) })
	end
	return e(Intro.Versus, { key = "Versus", State = state, Length = math.max(0.5, state.introUntil - now) })
end

local function Menus()
	local state = useArena()
	local replaying = Replay.useActive()
	if not state.active then
		return nil
	end
	local phase = state.phase
	local counting = phase == "Countdown"
		or (phase == "Playing" and workspace:GetServerTimeNow() - state.goAt < 1.5)
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Waiting = phase == "Waiting" and e(Intro.Waiting, { State = state }),
		Intro = phase == "Intro" and e(IntroLayer, { State = state }),
		-- (nach dem "Los!" nicht mehr eingehängt: sonst zählte es die ganze Runde mit)
		Count = counting and e(Hud.Countdown, { State = state }),
		Banner = (phase == "Playing" or phase == "Countdown") and e(Hud.Banner),
		-- (reicht die Aufnahme nicht für die Wiederholung, bleibt das Standbild stehen)
		End = (phase == "Ending" or (phase == "Replay" and not replaying))
			and e(Finale.EndSlam, { State = state }),
		Replay = e(Replay.Root, { State = state }),
		Podium = phase == "Podium" and e(Finale.Podium, { State = state }),
		-- ("Highlight ansehen": das Ergebnis bleibt eingehängt und blendet sich nur aus)
		Result = phase == "Results" and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = not replaying,
		}, {
			Screen = e(Finale.Results, { State = state }),
		}),
		Flash = e(Hud.Flash),
	})
end

return {
	Hud = Hud.Root,
	Menus = Menus,
}
