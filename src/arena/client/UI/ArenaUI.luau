--!strict
-- Gemeinsame Oberflächen-API der Arena (Client) – für den Rahmen und die Client-Modi:
--   ArenaUI.banner(key, args, style)   große Ansage in der Bildmitte (Warteschlange: eine nach
--                                      der anderen, gleiche Ansage ersetzt die laufende)
--   ArenaUI.feed(key, args, options)   Zeile im Ereignis-Feed (Sternenband rechts oben)
--   ArenaUI.text(key, args)            übersetzen und "{name}" einsetzen
-- Texte stehen in Locale (Arena2: "arena.<Modus>.*"). args: { name = Wert } – Zahlen und
-- Texte werden eingesetzt, unbekannte Platzhalter bleiben stehen (fällt sofort auf).
-- ArenaApp zeichnet beides aus ArenaUI.Store.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gamepad = require(Shared.Client.Gamepad)
local Locale = require(Shared.Locale)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)

local Feel = require(script.Parent.Parent.Feel)
local Types = require(script.Parent.Parent.Modes.Types)

export type Banner = {
	Id: number,
	Key: string,
	Text: string,
	Sub: string?,
	Style: Types.BannerStyle,
	At: number, -- os.clock, zu der sie erscheint
	Until: number,
}

local ArenaUI = {}

local FEED_MAX = 5
local FEED_LIFE = 7 -- Sekunden, die eine Zeile stehen bleibt
local BANNER_TIME = 2.2

ArenaUI.FeedLife = FEED_LIFE

ArenaUI.Store = Store.new({
	banner = nil, -- die laufende Ansage
	feed = {}, -- { Types.FeedLine }
} :: any)

local serial = 0
local queue: { Banner } = {}

-- Übersetzen und Platzhalter einsetzen
function ArenaUI.text(key: string, args: { [string]: any }?): string
	local language = AppStore:get().language or "en"
	local text = Gamepad.format(Locale.get(language, key))
	if args then
		text = (
			string.gsub(text, "{(%w+)}", function(name: string): string?
				local value = args[name]
				if type(value) == "number" then
					return if value == math.floor(value)
						then tostring(value)
						else string.format("%.1f", value)
				elseif type(value) == "string" then
					return value
				end
				return nil
			end)
		)
	end
	return text
end

-- Gibt es den Schlüssel? (Locale.get liefert sonst den Schlüssel selbst)
function ArenaUI.has(key: string): boolean
	local language = AppStore:get().language or "en"
	return Locale.get(language, key) ~= key
end

local function showNext()
	local current = ArenaUI.Store:get().banner
	local clock = os.clock()
	if current and current.Until > clock then
		return
	end
	local nextBanner = table.remove(queue, 1)
	if not nextBanner then
		if current then
			ArenaUI.Store:set({ banner = Store.None })
		end
		return
	end
	local duration = nextBanner.Until - nextBanner.At
	nextBanner.At = clock
	nextBanner.Until = clock + duration
	ArenaUI.Store:set({ banner = nextBanner })
	local style = nextBanner.Style
	if style.Sound ~= false then
		Feel.sound(if type(style.Sound) == "string" then style.Sound else "Ar2Banner", "Sparkle")
	end
	if style.Shake then
		Feel.shake(style.Shake, 0.45)
	end
	local id = nextBanner.Id
	task.delay(duration, function()
		local shown = ArenaUI.Store:get().banner
		if shown and shown.Id == id then
			ArenaUI.Store:set({ banner = Store.None })
		end
		showNext()
	end)
end

function ArenaUI.banner(key: string, args: { [string]: any }?, style: Types.BannerStyle?)
	local own = style or {}
	serial += 1
	local duration = own.Duration or BANNER_TIME
	local banner: Banner = {
		Id = serial,
		Key = key,
		Text = ArenaUI.text(key, args),
		Sub = if own.Sub then ArenaUI.text(own.Sub, own.SubArgs or args) else nil,
		Style = own,
		At = 0,
		Until = duration,
	}
	-- dieselbe Ansage noch einmal (z. B. zweimal hintereinander ein Tor): ersetzen statt anstellen
	local current = ArenaUI.Store:get().banner
	if current and current.Key == key then
		ArenaUI.Store:set({ banner = Store.None })
	end
	for index = #queue, 1, -1 do
		if queue[index].Key == key then
			table.remove(queue, index)
		end
	end
	-- höchstens drei warten: was danach käme, wäre schon vorbei
	if #queue < 3 then
		table.insert(queue, banner)
	end
	showNext()
end

function ArenaUI.feed(key: string, args: { [string]: any }?, options: Types.FeedOptions?)
	local text = ArenaUI.text(key, args)
	serial += 1
	local list = table.clone(ArenaUI.Store:get().feed)
	table.insert(list, {
		Id = serial,
		Text = text,
		Color = options and options.Color,
		Icon = options and options.Icon,
		Mine = options ~= nil and options.Mine == true,
		At = os.clock(),
	})
	while #list > FEED_MAX do
		table.remove(list, 1)
	end
	ArenaUI.Store:set({ feed = list })
	-- (abgelaufene Zeilen verschwinden auch ohne neue Meldung)
	local id = serial
	task.delay(FEED_LIFE + 0.5, function()
		local now = ArenaUI.Store:get().feed
		for index, line in now do
			if line.Id == id then
				local copy = table.clone(now)
				table.remove(copy, index)
				ArenaUI.Store:set({ feed = copy })
				return
			end
		end
	end)
end

function ArenaUI.clear()
	table.clear(queue)
	ArenaUI.Store:set({ banner = Store.None, feed = {} })
end

return ArenaUI
