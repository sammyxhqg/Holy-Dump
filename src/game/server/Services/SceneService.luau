--!strict
-- Cutscenes im Koop (Gameplay-Place):
--   * Hat mindestens ein Spieler der Gruppe eine Cutscene noch nicht gesehen, spielt
--     sie für alle (open liefert true und merkt sich, wer sie zum ersten Mal sieht).
--   * Überspringen per Abstimmung: wer die Szene kennt, stimmt mit seinem
--     Überspringen-Knopf ab. Übersprungen wird für alle, wenn alle zugestimmt haben
--     und niemand dabei ist, der sie zum ersten Mal sieht.
--   * Wer sie zum ersten Mal sieht, überspringt nur für sich (das macht sein Client).
-- Allein gilt wie bisher: die Szene spielt beim ersten Mal und lässt sich überspringen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cutscenes = require(Shared.Config.Cutscenes)
local Net = require(Shared.Net)

local CutsceneService = require(ServerScriptService:WaitForChild("Shared").CutsceneService)

type Scene = {
	first: { [Player]: boolean }, -- sehen die Szene zum ersten Mal
	votes: { [Player]: boolean },
	skipped: boolean,
}

local SceneService = {}

local scenes: { [string]: Scene } = {}

local function publish(id: string, scene: Scene)
	local needed, count, blocked = 0, 0, false
	for _, player in Players:GetPlayers() do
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

-- Eine Szene steht an. Liefert, ob sie gespielt wird (jemand kennt sie noch nicht),
-- und beginnt eine neue Abstimmung.
function SceneService.open(id: string?): boolean
	if not id or not Cutscenes.ById[id] then
		return false
	end
	local scene: Scene = { first = {}, votes = {}, skipped = false }
	local anyone = false
	for _, player in Players:GetPlayers() do
		if not CutsceneService.hasSeen(player, id) then
			scene.first[player] = true
			anyone = true
		end
	end
	scenes[id] = scene
	return anyone
end

function SceneService.start()
	Net.on(Net.Events.CutsceneVote, function(player, id)
		if type(id) ~= "string" then
			return
		end
		local scene = scenes[id]
		-- nur wer die Szene kennt, stimmt ab
		if not scene or scene.skipped or scene.first[player] then
			return
		end
		scene.votes[player] = true
		publish(id, scene)
	end)
	Players.PlayerRemoving:Connect(function(player)
		for id, scene in scenes do
			scene.first[player] = nil
			scene.votes[player] = nil
			if not scene.skipped then
				task.defer(publish, id, scene)
			end
		end
	end)
end

return SceneService
