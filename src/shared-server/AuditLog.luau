--!strict
-- Protokoll für alles, was die Sammlung eines Spielers verändert: Kapsel geöffnet,
-- verschmolzen, getauscht, Belohnung erhalten. Damit lässt sich später nachvollziehen,
-- woher ein Sternwesen kam und wohin es ging.
--   * jede Zeile steht sofort im Server-Log ("[Audit] ...", im Creator Hub einsehbar)
--   * zusätzlich landen die Zeilen gesammelt im DataStore "SF_Audit_v1", ein Eintrag
--     pro Spieler und Tag (Schlüssel "<UserId>/<JJJJ-MM-TT>", höchstens MAX_PER_KEY Zeilen)
-- Geschrieben wird gebündelt, damit das DataStore-Budget für die Spielstände bleibt.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Places = require(ReplicatedStorage:WaitForChild("Shared").Config.Places)

local STORE_NAME = "SF_Audit_v1"
local FLUSH_INTERVAL = 45
local MAX_PER_KEY = 400

local AuditLog = {}

local pending: { [number]: { string } } = {}
local store: DataStore? = nil

local function getStore(): DataStore?
	if RunService:IsStudio() and Places.StudioMockData then
		return nil
	end
	if not store then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAME)
		end)
		store = if ok then result else nil
	end
	return store
end

-- Eine Zeile festhalten. kind z. B. "Capsule", "Forge", "Trade", "Grant"; details frei.
function AuditLog.write(userId: number, kind: string, details: { [string]: any })
	local line = HttpService:JSONEncode({ T = os.time(), K = kind, D = details })
	print(`[Audit] {userId} {line}`)
	local list = pending[userId]
	if not list then
		list = {}
		pending[userId] = list
	end
	table.insert(list, line)
end

local function flush()
	local target = getStore()
	local batch = pending
	pending = {}
	if not target then
		return
	end
	local day = os.date("!%Y-%m-%d")
	for userId, lines in batch do
		local ok = pcall(function()
			target:UpdateAsync(`{userId}/{day}`, function(old)
				local all = if type(old) == "table" then old else {}
				for _, line in lines do
					if #all < MAX_PER_KEY then
						table.insert(all, line)
					end
				end
				return all
			end)
		end)
		if not ok then
			-- später noch einmal versuchen (die Zeilen stehen ohnehin im Server-Log)
			local again = pending[userId] or {}
			for _, line in lines do
				-- (gedeckelt: bei einem langen DataStore-Ausfall wüchse die Liste sonst endlos)
				if #again >= MAX_PER_KEY then
					break
				end
				table.insert(again, line)
			end
			pending[userId] = again
		end
	end
end

function AuditLog.start()
	task.spawn(function()
		while true do
			task.wait(FLUSH_INTERVAL)
			flush()
		end
	end)
	game:BindToClose(flush)
end

return AuditLog
