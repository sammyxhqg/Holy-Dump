--!strict
-- Cutscenes im Koop (Gameplay-Place):
--   * Hat mindestens ein Spieler der Gruppe eine Cutscene noch nicht gesehen, spielt
--     sie für alle (open liefert true und merkt sich, wer sie zum ersten Mal sieht).
--   * Überspringen per Abstimmung: wer die Szene kennt, stimmt mit seinem
--     Überspringen-Knopf ab. Übersprungen wird für alle, wenn alle zugestimmt haben
--     und niemand dabei ist, der sie zum ersten Mal sieht.
--   * Wer sie zum ersten Mal sieht, überspringt nur für sich (das macht sein Client).
--   * Jeder Client meldet das Ende seiner Szene (CutsceneVote id "Done") – auch wenn sie
--     übersprungen wurde oder gar nicht spielen konnte. Wer fertig ist, schaut nicht mehr
--     zu: er zählt weder als Erstseher noch bei der Abstimmung. So blockiert niemand,
--     der für sich übersprungen hat, gegangen ist oder erst später dazukam.
-- Allein gilt wie bisher: die Szene spielt beim ersten Mal und lässt sich überspringen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cutscenes = require(Shared.Config.Cutscenes)
local Net = require(Shared.Net)

local CutsceneService = require(ServerScriptService:WaitForChild("Shared").CutsceneService)

type Scene = {
	watching: { [Player]: boolean }, -- schauen die Szene gerade (noch nicht fertig gemeldet)
	first: { [Player]: boolean }, -- sehen die Szene zum ersten Mal
	votes: { [Player]: boolean },
	skipped: boolean,
}

local SceneService = {}

-- (es läuft immer nur eine gemeinsame Szene: open verwirft die vorige)
local scenes: { [string]: Scene } = {}

local function publish(id: string, scene: Scene)
	if scenes[id] ~= scene then
		return
	end
	local needed, count, blocked = 0, 0, false
	for player in scene.watching do
		if scene.first[player] then
			blocked = true
		else
			needed += 1
			if scene.votes[player] then
				count += 1
			end
		end
	end
	Net.event(Net.Events.CutsceneSync):FireAllClients({
		Type = "Votes",
		Id = id,
		Count = count,
		Needed = needed,
		Blocked = blocked,
	})
	if not blocked and needed > 0 and count >= needed and not scene.skipped then
		scene.skipped = true
		Net.event(Net.Events.CutsceneSync):FireAllClients({ Type = "Skip", Id = id })
	end
end

-- Ein Spieler schaut nicht mehr zu (fertig, übersprungen, gegangen)
local function release(id: string, scene: Scene, player: Player)
	if not scene.watching[player] then
		return
	end
	scene.watching[player] = nil
	scene.first[player] = nil
	scene.votes[player] = nil
	if next(scene.watching) == nil then
		-- alle sind durch: die Szene ist vorbei
		if scenes[id] == scene then
			scenes[id] = nil
		end
	elseif not scene.skipped then
		publish(id, scene)
	end
end

-- Eine Szene steht an. Liefert, ob sie gespielt wird (jemand kennt sie noch nicht),
-- und beginnt eine neue Abstimmung. players: wer sie zu sehen bekommt (Standard: alle
-- im Server). Verwirft jede vorige Szene – auch ohne id (Level-Wechsel, Neustart).
function SceneService.open(id: string?, players: { Player }?): boolean
	table.clear(scenes)
	if not id or not Cutscenes.ById[id] then
		return false
	end
	local scene: Scene = { watching = {}, first = {}, votes = {}, skipped = false }
	local anyone = false
	for _, player in players or Players:GetPlayers() do
		if not player.Parent then
			continue
		end
		scene.watching[player] = true
		if not CutsceneService.hasSeen(player, id) then
			scene.first[player] = true
			anyone = true
		end
	end
	if anyone then
		scenes[id] = scene
	end
	return anyone
end

function SceneService.start()
	Net.on(Net.Events.CutsceneVote, function(player, id, kind)
		if type(id) ~= "string" then
			return
		end
		local scene = scenes[id]
		if kind == "Done" then
			if scene then
				release(id, scene, player)
			end
			return
		end
		if scene and scene.skipped then
			return
		end
		-- Keine gemeinsame Abstimmung für ihn (Szene läuft nur bei ihm, er schaut nicht
		-- mit, oder er sieht sie laut Spielstand zum ersten Mal): er überspringt für sich
		if not scene or not scene.watching[player] or scene.first[player] then
			Net.event(Net.Events.CutsceneSync):FireClient(player, { Type = "Skip", Id = id })
			return
		end
		scene.votes[player] = true
		publish(id, scene)
	end)
	Players.PlayerRemoving:Connect(function(player)
		for id, scene in scenes do
			-- (nicht sofort: release kann die Szene aus der Tabelle nehmen)
			task.defer(release, id, scene, player)
		end
	end)
end

return SceneService
