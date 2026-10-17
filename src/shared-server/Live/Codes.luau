--!strict
-- Codes einlösen (Server). Ablauf: Eingabe vereinheitlichen, gegen Config.Codes prüfen
-- (unbekannt, abgelaufen, schon eingelöst), bei Codes mit Limit einen Platz im globalen
-- Zähler holen, dann vergeben. Jede Antwort geht als { Type = "Code", Ok, Key | Rewards }
-- an den Client; die Texte sind freundlich und unterscheiden die Fälle.
--
--   * Schutz gegen Durchprobieren: Config.Codes.Tries Versuche pro Fenster, dann eine Pause
--   * globales Limit: Zähler im DataStore "SF_Codes_v1" (UpdateAsync – atomar über alle
--     Server). Ist der Zähler nicht erreichbar, wird NICHT vergeben ("später noch einmal"):
--     lieber einmal zu wenig als ein Limit überzogen.
--   * während ein Code geprüft wird, nimmt der Server von diesem Spieler keinen zweiten an

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CodeCore = require(Shared.Gameplay.CodeCore)
local Config = require(Shared.Config.Codes)
local Places = require(Shared.Config.Places)

local SharedServer = script.Parent.Parent
local Analytics = require(SharedServer.Analytics)
local DataService = require(SharedServer.Data.DataService)
local Rewards = require(SharedServer.Rewards)

local Outbox = require(script.Parent.Outbox)

local STORE_NAME = "SF_Codes_v1"

local Codes = {}

type Attempts = { Count: number, Since: number, Blocked: number }

local attempts: { [Player]: Attempts } = {}
local busy: { [Player]: boolean } = {}
local store: DataStore? = nil
-- Wegwerf-Spielstand im Studio: der Zähler lebt nur in diesem Server
local mockCounts: { [string]: number } = {}

local function reply(player: Player, key: string)
	Outbox.send(player, { Type = "Code", Ok = false, Key = key })
end

-- Darf dieser Spieler gerade einen Code versuchen? (zählt den Versuch mit)
local function allowed(player: Player): boolean
	local now = os.clock()
	local state = attempts[player]
	if not state then
		state = { Count = 0, Since = now, Blocked = 0 }
		attempts[player] = state
	end
	if now < state.Blocked then
		return false
	end
	if now - state.Since > Config.Window then
		state.Count = 0
		state.Since = now
	end
	state.Count += 1
	if state.Count > Config.Tries then
		state.Blocked = now + Config.Cooldown
		state.Count = 0
		state.Since = now
		return false
	end
	return true
end

-- Einen Platz im globalen Zähler holen. "Taken": Platz bekommen, "Full": Limit erreicht,
-- "Failed": der Zähler war nicht erreichbar.
local function takeSlot(code: string, limit: number): "Taken" | "Full" | "Failed"
	if RunService:IsStudio() and Places.StudioMockData then
		local used = mockCounts[code] or 0
		if used >= limit then
			return "Full"
		end
		mockCounts[code] = used + 1
		return "Taken"
	end
	local taken = false
	local ok, err = pcall(function()
		local target = store or DataStoreService:GetDataStore(STORE_NAME)
		store = target
		target:UpdateAsync(code, function(old)
			local used = if type(old) == "number" then old else 0
			-- (die Funktion kann bei gleichzeitigen Zugriffen mehrmals laufen: jedes Mal neu entscheiden)
			taken = used < limit
			if not taken then
				return nil
			end
			return used + 1
		end)
	end)
	if not ok then
		warn(`[Codes] Zähler für {code} nicht erreichbar: {err}`)
		return "Failed"
	end
	return if taken then "Taken" else "Full"
end

-- Einen Platz zurückgeben (der Spieler ist während des Wartens gegangen)
local function returnSlot(code: string)
	if RunService:IsStudio() and Places.StudioMockData then
		mockCounts[code] = math.max(0, (mockCounts[code] or 1) - 1)
		return
	end
	pcall(function()
		local target = store or DataStoreService:GetDataStore(STORE_NAME)
		target:UpdateAsync(code, function(old)
			if type(old) ~= "number" or old <= 0 then
				return nil
			end
			return old - 1
		end)
	end)
end

function Codes.redeem(player: Player, text: unknown)
	if type(text) ~= "string" or #text > 200 then
		return
	end
	if busy[player] then
		return
	end
	if not allowed(player) then
		return reply(player, "code.error.wait")
	end
	local data = DataService.get(player)
	if not data then
		return reply(player, "code.error.busy")
	end

	local code = CodeCore.normalise(text)
	local status, found = CodeCore.check(code, data.Live.Codes, os.time())
	local def = found
	if status == "Empty" then
		return reply(player, "code.error.empty")
	elseif status == "Unknown" or not def then
		return reply(player, "code.error.unknown")
	elseif status == "Used" then
		return reply(player, "code.error.used")
	elseif status == "Expired" then
		return reply(player, "code.error.expired")
	end
	if not Rewards.canTake(player, def.Rewards) then
		return reply(player, "reward.full")
	end

	if def.Limit then
		busy[player] = true
		local slot = takeSlot(code, def.Limit)
		busy[player] = nil
		if slot == "Full" then
			return reply(player, "code.error.limit")
		elseif slot == "Failed" then
			return reply(player, "code.error.busy")
		end
		-- während des Wartens kann der Spieler gegangen sein
		local current = DataService.get(player)
		if not current or current.Live.Codes[code] ~= nil or not Rewards.canTake(player, def.Rewards) then
			task.spawn(returnSlot, code)
			if current then
				reply(player, "code.error.busy")
			end
			return
		end
	end

	-- erst vermerken, dann vergeben: so gibt es denselben Code nie zweimal
	local marked = DataService.update(player, function(current)
		current.Live.Codes[code] = os.time()
	end)
	if not marked then
		return
	end
	local granted = Rewards.grantAll(player, def.Rewards, "Code:" .. code)
	Analytics.custom(player, "CodeRedeemed", 1, { code })
	-- ein richtiger Code zählt nicht gegen das Versuchs-Limit
	local state = attempts[player]
	if state then
		state.Count = math.max(0, state.Count - 1)
	end
	Outbox.send(player, { Type = "Code", Ok = true, Code = code, Rewards = granted })
	Outbox.changed(player)
end

function Codes.forget(player: Player)
	attempts[player] = nil
	busy[player] = nil
end

return Codes
