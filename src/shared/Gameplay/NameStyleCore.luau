--!strict
-- VIP-Namensstil (rein rechnerisch, ohne Roblox-Dienste): Wer den VIP-Pass hat
-- (Config.Shop, Passes mit Vip = true), färbt seinen Namen im Namensschild selbst – einfarbig
-- oder als Verlauf aus zwei bis drei Farben. Das überdeckt die Namensfarbe aus Shop und Saison.
--
--   Spielstand   NameStyle.Colors = { 0xRRGGBB, ... } (leer = kein eigener Stil)
--   Attribut     SF_NameStyle = "RRGGBB,RRGGBB" (Shared.Cosmetics, nur für VIPs gesetzt)
--
-- Der Server prüft jeden Wunsch mit sanitize: höchstens MaxStops Farben, ganze Zahlen im
-- Farbraum, nicht zu dunkel (auf der dunklen Kontur des Schilds sonst unlesbar).

local Shop = require(script.Parent.Parent.Config.Shop)

export type Preset = { Id: string, Colors: { Color3 } }

local NameStyleCore = {}

NameStyleCore.Attribute = "SF_NameStyle"
NameStyleCore.MaxStops = 3
-- Mindesthelligkeit (HSV-Wert) jeder Farbe
NameStyleCore.MinValue = 0.45

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Fertige Stile zum Antippen (Name: Locale "namestyle.preset.<Id>"). Verläufe zuerst.
NameStyleCore.Presets = table.freeze({
	{ Id = "Galaxy", Colors = { rgb(255, 214, 80), rgb(255, 104, 176), rgb(140, 110, 255) } },
	{ Id = "Sunrise", Colors = { rgb(255, 226, 102), rgb(255, 138, 99), rgb(255, 104, 176) } },
	{ Id = "Ocean", Colors = { rgb(98, 214, 255), rgb(91, 140, 255), rgb(165, 140, 255) } },
	{ Id = "Aurora", Colors = { rgb(91, 227, 176), rgb(98, 214, 255), rgb(197, 140, 255) } },
	{ Id = "Candy", Colors = { rgb(255, 154, 213), rgb(199, 168, 255), rgb(143, 227, 255) } },
	{ Id = "Fire", Colors = { rgb(255, 224, 102), rgb(255, 122, 61), rgb(255, 77, 109) } },
	{ Id = "Gold", Colors = { rgb(255, 201, 60) } },
	{ Id = "Sky", Colors = { rgb(98, 214, 255) } },
	{ Id = "Rose", Colors = { rgb(255, 122, 182) } },
	{ Id = "Mint", Colors = { rgb(91, 227, 176) } },
} :: { Preset })

-- Hat dieser Spielstand einen Pass mit VIP-Vorteilen? (wie ShopCore.hasPass)
function NameStyleCore.isVip(data: any): boolean
	local live = type(data) == "table" and data.Live or nil
	local passes = type(live) == "table" and type(live.Shop) == "table" and live.Shop.Passes or nil
	if type(passes) ~= "table" then
		return false
	end
	for key, def in Shop.Passes do
		if def.Vip == true and passes[key] == true then
			return true
		end
	end
	return false
end

-- Farbe hell genug machen (Farbton und Sättigung bleiben)
function NameStyleCore.clampColor(color: Color3): Color3
	local h, s, v = color:ToHSV()
	if v >= NameStyleCore.MinValue then
		return color
	end
	return Color3.fromHSV(h, s, NameStyleCore.MinValue)
end

function NameStyleCore.pack(color: Color3): number
	local clamped = NameStyleCore.clampColor(color)
	local r = math.clamp(math.round(clamped.R * 255), 0, 255)
	local g = math.clamp(math.round(clamped.G * 255), 0, 255)
	local b = math.clamp(math.round(clamped.B * 255), 0, 255)
	return r * 65536 + g * 256 + b
end

function NameStyleCore.unpack(value: number): Color3
	local packed = math.clamp(math.floor(value), 0, 0xFFFFFF)
	return Color3.fromRGB(math.floor(packed / 65536) % 256, math.floor(packed / 256) % 256, packed % 256)
end

-- Wunsch des Clients prüfen: Liste aus 0..MaxStops ganzen Zahlen (0xRRGGBB). Leer = eigenen
-- Stil ablegen. nil = ungültig (falscher Typ, zu viele Farben, keine Zahl im Farbraum).
-- Zu dunkle Farben werden aufgehellt (pack).
function NameStyleCore.sanitize(raw: unknown): { number }?
	if type(raw) ~= "table" then
		return nil
	end
	local list = raw :: { [any]: any }
	local count = 0
	for _ in list do
		count += 1
	end
	if count > NameStyleCore.MaxStops then
		return nil
	end
	local result: { number } = {}
	for index = 1, count do
		local value = list[index]
		if type(value) ~= "number" or value ~= value or value < 0 or value > 0xFFFFFF or value % 1 ~= 0 then
			return nil
		end
		table.insert(result, NameStyleCore.pack(NameStyleCore.unpack(value)))
	end
	return result
end

-- Gespeicherte Farben (Spielstand) ohne Prüfung auf VIP – Reparatur alter oder kaputter Werte
function NameStyleCore.stored(data: any): { number }
	local style = type(data) == "table" and data.NameStyle or nil
	local colors = type(style) == "table" and style.Colors or nil
	return NameStyleCore.sanitize(colors) or {}
end

-- Attribut-Wert für die Clients (nil: kein eigener Stil oder kein VIP)
function NameStyleCore.attribute(data: any): string?
	if not NameStyleCore.isVip(data) then
		return nil
	end
	local colors = NameStyleCore.stored(data)
	if #colors == 0 then
		return nil
	end
	local parts = {}
	for _, value in colors do
		table.insert(parts, string.format("%06X", value))
	end
	return table.concat(parts, ",")
end

-- Attribut lesen (alles Unbekannte: nil)
function NameStyleCore.parse(value: unknown): { Color3 }?
	if type(value) ~= "string" or #value > 7 * NameStyleCore.MaxStops then
		return nil
	end
	local colors: { Color3 } = {}
	for hex in string.gmatch(value, "[^,]+") do
		local number = if string.match(hex, "^%x%x%x%x%x%x$") then tonumber(hex, 16) else nil
		if not number or #colors >= NameStyleCore.MaxStops then
			return nil
		end
		table.insert(colors, NameStyleCore.unpack(number))
	end
	return if #colors > 0 then colors else nil
end

-- Farben -> Wunsch an den Server
function NameStyleCore.packAll(colors: { Color3 }): { number }
	local result: { number } = {}
	for index, color in colors do
		if index > NameStyleCore.MaxStops then
			break
		end
		table.insert(result, NameStyleCore.pack(color))
	end
	return result
end

-- Schlüssel zum Vergleichen zweier Stile ("" = keiner)
function NameStyleCore.key(colors: { Color3 }?): string
	if not colors then
		return ""
	end
	local parts = {}
	for _, value in NameStyleCore.packAll(colors) do
		table.insert(parts, string.format("%06X", value))
	end
	return table.concat(parts, ",")
end

return table.freeze(NameStyleCore)
