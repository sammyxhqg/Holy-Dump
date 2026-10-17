--!strict
-- Client-Fehler sammeln und gebündelt an den Server melden (Remote "Report",
-- { Type = "ClientError", Errors = { { Message, Trace, Count } }, Platform }); der Server
-- (ErrorLog) prüft, zählt gleiche zusammen und legt sie für das Admin-Panel ab.
--   * gleiche Fehler werden hier schon zusammengezählt
--   * höchstens BATCH Fehler je Sendung, eine Sendung alle SEND_INTERVAL Sekunden, und pro
--     Sitzung nur SESSION_LIMIT – ein Fehler in jeder Frame flutet so weder Remote noch Log
--   * mit jedem Fehler geht nur die Eingabeart mit (Touch / Gamepad / Tastatur), sonst nichts
-- Außerdem schickt der Controller die Bug-Meldung aus den Einstellungen los (sendBug); die
-- Antwort des Servers zeigt der AdminController als Hinweis.
-- Der Sammler wirft nie selbst einen Fehler (er würde sich sonst selbst melden).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ScriptContext = game:GetService("ScriptContext")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)

local AppStore = require(script.Parent.Parent.Stores.AppStore)

local SEND_INTERVAL = 20
local BATCH = 5
local SESSION_LIMIT = 40 -- gemeldete Fehler je Sitzung
local PER_ERROR = 3 -- so oft wird derselbe Fehler höchstens erneut gemeldet
local PENDING_LIMIT = 20 -- so viele verschiedene Fehler warten höchstens aufs Abschicken
local MESSAGE_LENGTH = 500
local TRACE_LENGTH = 1000

type Pending = { Message: string, Trace: string, Count: number }

local ErrorReportController = {}

local pending: { [string]: Pending } = {}
local order: { string } = {}
local sends: { [string]: number } = {} -- Fehler -> wie oft schon gemeldet
local reported = 0
local busy = false

local function platform(): string
	return AppStore:get().input
end

local function collect(message: string, trace: string)
	if reported >= SESSION_LIMIT then
		return
	end
	local text = string.sub(message, 1, MESSAGE_LENGTH)
	local stack = string.sub(trace, 1, TRACE_LENGTH)
	local key = text .. "\n" .. (string.match(stack, "^[^\n]*") or "")
	local entry = pending[key]
	if entry then
		entry.Count += 1
		return
	end
	-- (und nie mehr als PENDING_LIMIT verschiedene auf einmal vormerken: ein Fehler, der jeden
	-- Frame mit anderem Text kommt, füllte die Liste sonst schneller, als sie abgeschickt wird)
	if (sends[key] or 0) >= PER_ERROR or #order >= PENDING_LIMIT then
		return
	end
	pending[key] = { Message = text, Trace = stack, Count = 1 }
	table.insert(order, key)
end

local function flush()
	if #order == 0 then
		return
	end
	local batch: { Pending } = {}
	while #order > 0 and #batch < BATCH and reported < SESSION_LIMIT do
		local key = table.remove(order, 1) :: string
		local entry = pending[key]
		pending[key] = nil
		if entry then
			table.insert(batch, entry)
			sends[key] = (sends[key] or 0) + 1
			reported += 1
		end
	end
	if reported >= SESSION_LIMIT then
		-- Grenze der Sitzung erreicht: der Rest wird nie mehr gemeldet, also weg damit
		table.clear(pending)
		table.clear(order)
	end
	if #batch > 0 then
		Net.event(Net.Events.Report)
			:FireServer({ Type = "ClientError", Errors = batch, Platform = platform() })
	end
end

-- Bug-Meldung eines Spielers (Einstellungen > "Bug melden"). Der Server filtert den Text,
-- begrenzt die Zahl der Meldungen und antwortet über AdminState ({ Type = "Report" }).
function ErrorReportController.sendBug(text: string)
	Net.event(Net.Events.Report):FireServer({ Type = "Bug", Text = text, Platform = platform() })
end

function ErrorReportController.start()
	ScriptContext.Error:Connect(function(message: string, trace: string)
		if busy then
			return
		end
		busy = true
		pcall(collect, tostring(message), tostring(trace))
		busy = false
	end)
	task.spawn(function()
		while true do
			task.wait(SEND_INTERVAL)
			pcall(flush)
		end
	end)
end

return ErrorReportController
