--!strict
-- Namen und Bilder der Controller-Tasten, passend zum angeschlossenen Controller:
-- Xbox nennt sie A/B/X/Y, LB/RB/LT/RT – PlayStation Kreuz/Kreis/Quadrat/Dreieck, L1/R1/L2/R2.
-- Texte tragen Platzhalter wie {pad:A} oder {pad:R2} (immer nach der Xbox-Lage benannt);
-- Gamepad.format setzt den richtigen Namen ein. Für Tasten-Hinweise in der UI gibt
-- Gamepad.image das Bild, das Roblox für die Taste dieses Controllers mitliefert.

local UserInputService = game:GetService("UserInputService")

local Gamepad = {}

-- Kurzname im Platzhalter -> Taste
local KEYS: { [string]: Enum.KeyCode } = {
	A = Enum.KeyCode.ButtonA,
	B = Enum.KeyCode.ButtonB,
	X = Enum.KeyCode.ButtonX,
	Y = Enum.KeyCode.ButtonY,
	L1 = Enum.KeyCode.ButtonL1,
	R1 = Enum.KeyCode.ButtonR1,
	L2 = Enum.KeyCode.ButtonL2,
	R2 = Enum.KeyCode.ButtonR2,
	Select = Enum.KeyCode.ButtonSelect,
}

local XBOX: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonL1] = "LB",
	[Enum.KeyCode.ButtonR1] = "RB",
	[Enum.KeyCode.ButtonL2] = "LT",
	[Enum.KeyCode.ButtonR2] = "RT",
	[Enum.KeyCode.ButtonSelect] = "View",
}

local PLAYSTATION: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.ButtonA] = "✕",
	[Enum.KeyCode.ButtonB] = "○",
	[Enum.KeyCode.ButtonX] = "□",
	[Enum.KeyCode.ButtonY] = "△",
	[Enum.KeyCode.ButtonL1] = "L1",
	[Enum.KeyCode.ButtonR1] = "R1",
	[Enum.KeyCode.ButtonL2] = "L2",
	[Enum.KeyCode.ButtonR2] = "R2",
	[Enum.KeyCode.ButtonSelect] = "Touchpad",
}

-- Hängt ein PlayStation-Controller dran? (Roblox meldet dann "ButtonCross" statt "ButtonA")
function Gamepad.isPlayStation(): boolean
	local ok, name = pcall(function()
		return UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA)
	end)
	return ok and name == "ButtonCross"
end

-- Name der Taste auf dem angeschlossenen Controller, z. B. "A" oder "✕"
function Gamepad.name(keyCode: Enum.KeyCode): string
	local names = if Gamepad.isPlayStation() then PLAYSTATION else XBOX
	return names[keyCode] or keyCode.Name
end

-- Bild der Taste (für Tasten-Hinweise); leer, wenn Roblox keines hat
function Gamepad.image(keyCode: Enum.KeyCode): string
	local ok, image = pcall(function()
		return UserInputService:GetImageForKeyCode(keyCode)
	end)
	return if ok and type(image) == "string" then image else ""
end

-- Ersetzt {pad:A}, {pad:R2} ... durch die Namen des angeschlossenen Controllers
function Gamepad.format(text: string): string
	if not string.find(text, "{pad:", 1, true) then
		return text
	end
	return (
		string.gsub(text, "{pad:(%w+)}", function(short: string)
			local keyCode = KEYS[short]
			return if keyCode then Gamepad.name(keyCode) else short
		end)
	)
end

-- Spielt hier jemand an einer Konsole bzw. nur mit Controller?
function Gamepad.isConsole(): boolean
	local GuiService = game:GetService("GuiService")
	return GuiService:IsTenFootInterface()
		or (
			UserInputService.GamepadEnabled
			and not UserInputService.KeyboardEnabled
			and not UserInputService.TouchEnabled
		)
end

return Gamepad
