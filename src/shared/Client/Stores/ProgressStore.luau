--!strict
-- Fortschritt des lokalen Spielers (Level, Geheimausgänge, Cutscenes, Weltkarte).
-- Der Server spiegelt ihn als JSON-Attribut "Progress" (DataService);
-- loaded = false heißt: das Profil lädt noch – dann nichts als gesperrt anzeigen.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progress = require(Shared.Gameplay.Progress)
local Store = require(Shared.Util.Store)

export type ProgressState = {
	loaded: boolean,
	snapshot: Progress.Snapshot,
}

local ATTRIBUTE = "Progress"

local ProgressStore = Store.new({
	loaded = false,
	snapshot = Progress.empty(),
} :: ProgressState)

local function read()
	local raw = Players.LocalPlayer:GetAttribute(ATTRIBUTE)
	if type(raw) ~= "string" then
		return
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(decoded) ~= "table" then
		return
	end
	local snapshot = Progress.empty()
	for key in snapshot do
		if type(decoded[key]) == "table" then
			(snapshot :: any)[key] = decoded[key]
		end
	end
	ProgressStore:set({ loaded = true, snapshot = snapshot })
end

Players.LocalPlayer:GetAttributeChangedSignal(ATTRIBUTE):Connect(read)
read()

return ProgressStore
