--!strict
-- Ablauf des Dialogs ohne Zeichnen: welche Sprecher ("Auftritt": Porträt und Namensschild)
-- und welche Zeilen gerade zu sehen sind, kommen und gehen.
--   neue Zeile, anderer Sprecher   der alte Auftritt blendet aus, der neue springt herein
--                                   (Überblendung)
--   neue Zeile, selber Sprecher     Porträt und Schild bleiben, nur der Text wechselt (der alte
--                                   schwebt nach oben weg) – auch nach einer kurzen Lücke
--   keine Zeile mehr                der Auftritt blendet aus und sinkt dabei ein Stück
-- Pro Bild (tick): wie weit jede Zeile getippt ist, ob die Figur gerade spricht, Hüpfer bei
-- ! ? … (nur wenn der Buchstabe wirklich getippt wird, nicht beim Aufblättern).

local Speakers = require(script.Parent.Speakers)
local TextLayout = require(script.Parent.TextLayout)

export type Line = {
	Id: any, -- neue Id = neue Zeile
	Speaker: string,
	Text: string, -- fertig übersetzt
	Face: string?, -- Bild des Ausdrucks (leer/nil: aus Speaker und Expression)
	Expression: string?,
	Typed: any?, -- Binding: schon getippte Zeichen (Bruch erlaubt); nil = gleich ganz
}

export type Entry = {
	key: number,
	id: any,
	line: Line,
	layout: TextLayout.Layout?, -- vom Zeichnen gesetzt
	v: number, -- getippte Zeichen (pro Bild)
	bornAt: number,
	goneAt: number?,
	hits: { [number]: boolean },
}

export type Run = {
	key: number,
	speaker: string,
	face: string,
	faceAt: number, -- Ausdruck gewechselt (kleines Nicken)
	bornAt: number,
	goneAt: number?,
	backAt: number?, -- kam während des Ausblendens zurück
	backFrom: number,
	entries: { Entry },
	bounceAt: number,
	talk: number, -- 0..1 spricht gerade (geglättet)
}

export type State = {
	runs: { Run },
	serial: number,
	lastTick: number,
}

local Model = {}

Model.TEXT_EXIT = 0.28 -- abgelöste Zeile blendet aus
Model.RUN_DELAY = 0.08 -- Auftritt wartet kurz (kommt gleich die nächste Zeile derselben Figur?)
Model.RUN_EXIT = 0.38
-- bis zu diesem Ausblend-Stand kehrt der Auftritt zurück, statt neu hereinzuspringen (auch über
-- die kurzen Lücken der Eröffnung zwischen zwei Zeilen derselben Figur)
Model.REVIVE = 0.8

local function span(t: number, start: number, length: number): number
	return math.clamp((t - start) / length, 0, 1)
end

function Model.new(): State
	return { runs = {}, serial = 0, lastTick = os.clock() }
end

-- 0 = da, 1 = ganz ausgeblendet
function Model.runExit(run: Run, now: number): number
	if run.goneAt then
		return span(now, run.goneAt + Model.RUN_DELAY, Model.RUN_EXIT)
	end
	if run.backAt then
		return run.backFrom * (1 - span(now, run.backAt, 0.22))
	end
	return 0
end

function Model.entryExit(entry: Entry, now: number): number
	return if entry.goneAt then span(now, entry.goneAt, Model.TEXT_EXIT) else 0
end

local function faceOf(line: Line): string
	if line.Face and line.Face ~= "" then
		return line.Face
	end
	return Speakers.face(line.Speaker, line.Expression)
end

local function newEntry(state: State, line: Line, now: number): Entry
	state.serial += 1
	return {
		key = state.serial,
		id = line.Id,
		line = line,
		layout = nil,
		v = if line.Typed then math.max(0, line.Typed:getValue()) else math.huge,
		bornAt = now,
		goneAt = nil,
		hits = {},
	}
end

-- Abgleich mit der Zeile, die gerade zu sehen sein soll (beim Zeichnen; mehrfach aufrufbar)
function Model.reconcile(state: State, line: Line?, now: number)
	local runs = state.runs
	local last = runs[#runs]
	local open = if last and last.goneAt == nil then last else nil
	local current = open and open.entries[#open.entries]
	if current and current.goneAt then
		current = nil
	end
	if not line then
		if open then
			open.goneAt = now
		end
		return
	end
	if current and current.id == line.Id then
		current.line = line
		return
	end
	local face = faceOf(line)
	local entry = newEntry(state, line, now)
	if last and last.speaker == line.Speaker and Model.runExit(last, now) < Model.REVIVE then
		-- selbe Figur: Porträt bleibt, der Text wechselt
		if last.goneAt then
			last.backFrom = Model.runExit(last, now)
			last.backAt = now
			last.goneAt = nil
			if last.backFrom > 0.4 then
				-- (war schon fast weg: kurzes Nicken beim Zurückkommen)
				last.faceAt = now
			end
		end
		local previous = last.entries[#last.entries]
		if previous and not previous.goneAt then
			previous.goneAt = now
		end
		if face ~= last.face then
			last.face = face
			last.faceAt = now
		end
		table.insert(last.entries, entry)
		return
	end
	if open then
		open.goneAt = now
	end
	state.serial += 1
	table.insert(runs, {
		key = state.serial,
		speaker = line.Speaker,
		face = face,
		faceAt = -math.huge,
		bornAt = now,
		goneAt = nil,
		backAt = nil,
		backFrom = 0,
		entries = { entry },
		bounceAt = -math.huge,
		talk = 0,
	})
end

-- Entfernt, was ganz ausgeblendet ist; liefert die Sekunden bis zum nächsten Aufräumen
function Model.prune(state: State, now: number): number?
	local soonest: number? = nil
	local function consider(remaining: number)
		if not soonest or remaining < soonest then
			soonest = remaining
		end
	end
	local runIndex = 1
	while runIndex <= #state.runs do
		local run = state.runs[runIndex]
		local runEnd = if run.goneAt then run.goneAt + Model.RUN_DELAY + Model.RUN_EXIT else nil
		if runEnd and now >= runEnd then
			table.remove(state.runs, runIndex)
		else
			if runEnd then
				consider(runEnd - now)
			end
			local index = 1
			while index < #run.entries do -- (die letzte Zeile bleibt, solange der Auftritt bleibt)
				local entry = run.entries[index]
				local entryEnd = if entry.goneAt then entry.goneAt + Model.TEXT_EXIT else nil
				if entryEnd and now >= entryEnd then
					table.remove(run.entries, index)
				else
					if entryEnd then
						consider(entryEnd - now)
					end
					index += 1
				end
			end
			runIndex += 1
		end
	end
	-- (höchstens drei Auftritte gleichzeitig – bei sehr schnellen Wechseln)
	while #state.runs > 3 do
		table.remove(state.runs, 1)
	end
	return soonest
end

-- Pro Bild: Tipp-Stand, Sprechen, Hüpfer
function Model.tick(state: State, now: number)
	local dt = math.clamp(now - state.lastTick, 0, 0.1)
	state.lastTick = now
	for _, run in state.runs do
		local talking = false
		for _, entry in run.entries do
			local layout = entry.layout
			local total = if layout then layout.Total else 0
			if entry.goneAt or run.goneAt then
				-- (wer geht, steht ganz da)
				entry.v = math.max(entry.v, total)
			else
				local typed = entry.line.Typed
				local value = if typed then typed:getValue() else total
				entry.v = math.clamp(if type(value) == "number" then value else total, 0, total)
				if entry.v < total then
					talking = true
				end
				if layout then
					for _, at in layout.Emphasis do
						if not entry.hits[at] and entry.v >= at then
							entry.hits[at] = true
							-- (beim Aufblättern auf einen Schlag kein Hüpfer)
							if entry.v - at < 3 then
								run.bounceAt = now
							end
						end
					end
				end
			end
		end
		local target = if talking then 1 else 0
		run.talk += (target - run.talk) * math.min(1, dt * 9)
	end
end

return Model
