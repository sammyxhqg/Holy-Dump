--!strict
-- Neues Abzeichen (ein Erfolg ist erreicht, LiveController: "Reached"): eine kleine Karte oben
-- rechts (Screens.BadgeUnlock) – nacheinander, nie mehrere gleichzeitig. Hier steht die
-- Schlange und wann gezeigt wird; die Karte selbst ist nur Darstellung.
--
-- Gewartet wird, solange die Karte stören würde oder nicht zu sehen wäre: Titelbild und
-- Übergang, Laden und Reisen, ein offenes Menü, eine Cutscene, die ausgeblendete Oberfläche
-- (InterfaceHider). Geht während der Anzeige ein Menü auf o. Ä., gleitet die Karte sofort
-- hinaus; war sie erst ganz kurz zu sehen, kommt sie danach noch einmal.
--
-- Testen (Client, Play-Modus):
--   require(game.ReplicatedStorage.Shared.Client.Controllers.BadgeUnlockController).push("Galaxy")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Achievements = require(Shared.Config.Achievements)
local BadgeCore = require(Shared.Gameplay.BadgeCore)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(script.Parent.AudioController)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local ShopController = require(script.Parent.ShopController)

export type Entry = { Id: string, Serial: number }
export type State = {
	current: Entry?, -- gerade gezeigtes Abzeichen (bleibt beim Hinausgleiten gesetzt)
	visible: boolean,
}

-- So lange bleibt eine Karte stehen; Pause zwischen zwei Karten (Hinausgleiten inklusive)
local SHOW_TIME = 5
local GAP = 0.7
-- So viele warten höchstens (der Rest eines großen Schwungs: push liefert false)
local MAX_QUEUE = 4
-- Kürzer zu sehen gewesen (Sekunden) und dann verdrängt: kommt noch einmal
local SEEN_ENOUGH = 1.5
local POLL = 0.25

local BadgeUnlockController = {}

BadgeUnlockController.Store = Store.new({ current = nil, visible = false } :: State)

local queue: { string } = {}
local running = false
local serial = 0

-- Gerade ungünstig für die Karte?
function BadgeUnlockController.blocked(): boolean
	local app = AppStore:get()
	return app.phase == "Title"
		or app.phase == "Transition"
		or app.phase == "Loading"
		or app.travel ~= nil
		or app.modal ~= nil
		or app.uiHidden
		or CutsceneStore:get().active ~= nil
end

local function run()
	while #queue > 0 do
		while BadgeUnlockController.blocked() do
			task.wait(POLL)
		end
		local id = table.remove(queue, 1) :: string
		serial += 1
		BadgeUnlockController.Store:set({ current = { Id = id, Serial = serial }, visible = true })
		AudioController.play("Sparkle")
		local shownAt = os.clock()
		while os.clock() - shownAt < SHOW_TIME and BadgeUnlockController.Store:get().visible do
			if BadgeUnlockController.blocked() then
				if os.clock() - shownAt < SEEN_ENOUGH then
					table.insert(queue, 1, id)
				end
				break
			end
			task.wait(POLL)
		end
		BadgeUnlockController.Store:set({ visible = false })
		task.wait(GAP)
	end
	BadgeUnlockController.Store:set({ current = Store.None, visible = false })
	running = false
end

-- Abzeichen in die Schlange (unbekannt, schon dran oder Schlange voll: false)
function BadgeUnlockController.push(id: string): boolean
	if not Achievements.ById[id] or table.find(queue, id) then
		return false
	end
	local current = BadgeUnlockController.Store:get().current
	if current and current.Id == id and BadgeUnlockController.Store:get().visible then
		return false
	end
	if #queue >= MAX_QUEUE then
		return false
	end
	table.insert(queue, id)
	if not running then
		running = true
		task.spawn(run)
	end
	return true
end

-- Karte vorzeitig hinausgleiten lassen
function BadgeUnlockController.dismiss()
	BadgeUnlockController.Store:set({ visible = false })
end

-- Trägt der Spieler dieses Abzeichen schon über dem Kopf? (Attribut vom Server)
function BadgeUnlockController.isWorn(player: Player, id: string): boolean
	return player:GetAttribute(BadgeCore.Attribute) == BadgeCore.achievementValue(id)
end

-- "Zeigen": gleich über dem Kopf tragen (derselbe Weg wie im Logbuch)
function BadgeUnlockController.wear(id: string)
	ShopController.wear("Badge", BadgeCore.achievementValue(id))
end

return BadgeUnlockController
