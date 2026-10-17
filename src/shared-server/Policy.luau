--!strict
-- Richtlinien von Roblox je Spieler (PolicyService): Was darf diesem Spieler in seinem Land
-- und mit seinem Alter angeboten werden? Shop und Tausch fragen hier nach.
--
--   Policy.limits(player)   -> { Random = bezahlter Zufall gesperrt, Trading = Handel mit
--                               bezahlten Gegenständen gesperrt } – wartet nie
--   Policy.fetch(player)    -> dasselbe, wartet aber auf die Antwort von Roblox
--
-- Solange Roblox nicht geantwortet hat (oder die Abfrage scheitert), gilt die strenge
-- Antwort: beides gesperrt. Lieber einem Spieler kurz ein Paket nicht zeigen, als es jemandem
-- anzubieten, dem es nicht angeboten werden darf. Eine gescheiterte Abfrage wird später
-- noch einmal versucht.

local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShopCore = require(Shared.Gameplay.ShopCore)
local Signal = require(Shared.Util.Signal)

local RETRY_AFTER = 30

local STRICT: ShopCore.Limits = table.freeze({ Random = true, Trading = true })

local Policy = {}

-- (Spieler, Sperren) – die Antwort von Roblox ist da
Policy.Loaded = Signal.new() :: Signal.Signal<Player, ShopCore.Limits>

local known: { [Player]: ShopCore.Limits } = {}
local pending: { [Player]: boolean } = {}
local failedAt: { [Player]: number } = {}
local started = false

local function load(player: Player)
	if pending[player] or known[player] then
		return
	end
	pending[player] = true
	local ok, info = pcall(function()
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	pending[player] = nil
	if player.Parent ~= Players then
		return
	end
	if ok and type(info) == "table" then
		local limits: ShopCore.Limits = table.freeze({
			-- fehlt ein Feld, gilt wieder die strenge Antwort
			Random = info.ArePaidRandomItemsRestricted ~= false,
			Trading = info.IsPaidItemTradingAllowed ~= true,
		})
		known[player] = limits
		failedAt[player] = nil
		Policy.Loaded:Fire(player, limits)
	else
		failedAt[player] = os.clock()
		warn(`[Policy] Richtlinien für {player.Name} nicht abrufbar: {info}`)
	end
end

-- Sperren dieses Spielers; wartet nie. Unbekannt = streng (und die Abfrage läuft an).
function Policy.limits(player: Player): ShopCore.Limits
	local limits = known[player]
	if limits then
		return limits
	end
	local failed = failedAt[player]
	if not pending[player] and (not failed or os.clock() - failed > RETRY_AFTER) then
		task.spawn(load, player)
	end
	return STRICT
end

-- Wie limits, wartet aber (höchstens timeout Sekunden) auf die Antwort
function Policy.fetch(player: Player, timeout: number?): ShopCore.Limits
	local deadline = os.clock() + (timeout or 5)
	Policy.limits(player)
	while not known[player] and pending[player] and player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	return known[player] or STRICT
end

-- Ist die Antwort von Roblox schon da?
function Policy.isKnown(player: Player): boolean
	return known[player] ~= nil
end

function Policy.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function(player)
		task.spawn(load, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		known[player] = nil
		pending[player] = nil
		failedAt[player] = nil
	end)
end

return Policy
