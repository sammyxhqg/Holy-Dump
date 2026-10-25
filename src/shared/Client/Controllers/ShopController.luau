--!strict
-- Shop auf dem Client: hält, was der Server zuletzt gemeldet hat (Pässe, Besitz, Sperren),
-- schickt Wünsche und holt die Robux-Preise von Roblox. Entschieden wird alles auf dem
-- Server (ShopService) – auch, ob sich ein Kauf-Fenster von Roblox öffnet.
--
-- Die wechselnden Angebote rechnet der Client selbst aus (Gameplay.ShopCore, mit der Uhr
-- des Servers): sie sind für alle gleich, der Server prüft beim Kauf mit seiner Uhr nach.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Shop)
local Net = require(Shared.Net)
local ShopCore = require(Shared.Gameplay.ShopCore)
local Store = require(Shared.Util.Store)

local AudioController = require(script.Parent.AudioController)
local ToastController = require(script.Parent.ToastController)

export type State = {
	loaded: boolean,
	passes: { [string]: boolean }, -- Game Pass -> besitzt ihn
	bought: { [string]: number },
	unlocked: { [string]: boolean }, -- Kosmetik
	selected: { [string]: string }, -- angelegte Kosmetik je Art
	deco: { [string]: boolean }, -- besondere Insel-Deko
	random: boolean, -- bezahlter Zufall ist für diesen Spieler gesperrt
	trading: boolean, -- bezahlte Sternwesen dürfen nicht getauscht werden
	-- Robux-Preise, sobald Roblox sie geliefert hat ("Product:<Schlüssel>" / "Pass:<Schlüssel>")
	prices: { [string]: number },
	-- der letzte gelungene Kauf (für die kleine Feier im Shop); Serial zählt jeden Kauf hoch
	celebration: Celebration?,
}

-- Kind: "Offer" (Angebot für Sternenstaub) | "Halloween" (Kürbisnacht) | "Product" | "Pass"
export type Celebration = {
	Serial: number,
	Kind: string,
	Key: string,
	Reward: { [string]: any }?,
	At: number, -- os.clock() beim Eintreffen
}

local ShopController = {}

ShopController.Store = Store.new({
	loaded = false,
	passes = {},
	bought = {},
	unlocked = {},
	selected = {},
	deco = {},
	-- bis der Server antwortet, gilt die strenge Auskunft
	random = true,
	trading = true,
	prices = {},
} :: State)

local pricesRequested = false
local celebrations = 0

local function act(payload: { [string]: any })
	Net.event(Net.Events.ShopAction):FireServer(payload)
end

-- Uhr des Servers (Unix-Sekunden, UTC) – für Angebote und Saison-Ende
function ShopController.now(): number
	return workspace:GetServerTimeNow()
end

-- Die Sperren in der Form, die ShopCore erwartet
function ShopController.limits(): ShopCore.Limits
	local state = ShopController.Store:get()
	return { Random = state.random, Trading = state.trading }
end

-- Besitz in der Form, die ShopCore.owns erwartet
function ShopController.ownership(state: State): any
	return { Arena = { Unlocked = state.unlocked }, Live = { Deco = state.deco } }
end

-- Preise aller angelegten Produkte und Pässe holen (einmal; scheitert eine Abfrage, steht
-- dort eben kein Preis – das Kauf-Fenster von Roblox zeigt ihn dann trotzdem – und beim
-- nächsten Öffnen wird es noch einmal versucht)
local function loadPrices()
	if pricesRequested then
		return
	end
	pricesRequested = true
	local function fetch(name: string, id: number, kind: Enum.InfoType)
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(id, kind)
			end)
			local price = if ok and type(info) == "table" then info.PriceInRobux else nil
			if type(price) == "number" then
				local prices = table.clone(ShopController.Store:get().prices)
				prices[name] = price
				ShopController.Store:set({ prices = prices })
			elseif not ok then
				-- (z. B. gedrosselt: beim nächsten Öffnen noch einmal versuchen)
				pricesRequested = false
			end
		end)
	end
	for key, def in Config.Products do
		if def.Id ~= 0 then
			fetch("Product:" .. key, def.Id, Enum.InfoType.Product)
		end
	end
	for key, def in Config.Passes do
		if def.Id ~= 0 then
			fetch("Pass:" .. key, def.Id, Enum.InfoType.GamePass)
		end
	end
end

-- Der Shop (oder der Sternenpass) wurde geöffnet: Stand und Preise holen
function ShopController.open(countAsVisit: boolean?)
	act({ Type = "Sync", Opened = countAsVisit == true })
	loadPrices()
end

-- Angebot der Rotation für Sternenstaub kaufen
function ShopController.buy(offerKey: string)
	act({ Type = "Buy", Key = offerKey })
end

-- Developer Product: der Server prüft und öffnet dann das Kauf-Fenster von Roblox
function ShopController.prompt(productKey: string)
	act({ Type = "Prompt", Key = productKey })
end

function ShopController.promptPass(passKey: string)
	act({ Type = "PromptPass", Key = passKey })
end

-- Kosmetik anlegen (id = "" legt ab)
function ShopController.wear(slot: string, id: string)
	act({ Type = "Wear", Slot = slot, Id = id })
end

-- Ein Kauf ist angekommen: der Shop zeigt (falls offen) eine kleine Feier. Rein fürs Auge –
-- gutgeschrieben hat der Server schon.
function ShopController.celebrate(kind: string, key: unknown, reward: unknown)
	if type(key) ~= "string" then
		return
	end
	local valid = type(reward) == "table" and type((reward :: any).Kind) == "string"
	celebrations += 1
	ShopController.Store:set({
		celebration = {
			Serial = celebrations,
			Kind = kind,
			Key = key,
			Reward = if valid then reward :: any else nil,
			At = os.clock(),
		},
	})
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "State" then
		ShopController.Store:set({
			loaded = true,
			passes = if type(payload.Passes) == "table" then payload.Passes else {},
			bought = if type(payload.Bought) == "table" then payload.Bought else {},
			unlocked = if type(payload.Unlocked) == "table" then payload.Unlocked else {},
			selected = if type(payload.Selected) == "table" then payload.Selected else {},
			deco = if type(payload.Deco) == "table" then payload.Deco else {},
			random = payload.Random ~= false,
			trading = payload.Trading ~= false,
		})
	elseif kind == "Bought" then
		AudioController.play("Sparkle")
		ToastController.show("shop.bought")
		ShopController.celebrate("Offer", payload.Key, payload.Reward)
	elseif kind == "Purchased" then
		AudioController.play("Fanfare")
		ToastController.show("shop.purchased")
		ShopController.celebrate("Product", payload.Key)
	elseif kind == "PassOwned" then
		AudioController.play("Fanfare")
		ToastController.show("shop.passOwned")
		ShopController.celebrate("Pass", payload.Key)
	elseif kind == "Error" and type(payload.Key) == "string" then
		ToastController.show(payload.Key)
	end
end

function ShopController.start()
	Net.event(Net.Events.ShopState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
	-- falls der Stand schon vor dem Start unterwegs war: noch einmal anfordern
	act({ Type = "Sync" })
end

return ShopController
