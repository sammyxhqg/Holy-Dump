--!strict
-- Wartet, bis das Level vollständig beim Client angekommen ist.
-- Der Server lädt das Level als workspace.Level und schreibt die Anzahl seiner
-- Teile ins Attribut "DescendantCount". Über das Netzwerk kommen die Teile
-- in mehreren Paketen an – wer zu früh nach Tags sucht, findet nur einen Teil
-- der Hindernisse. Darum registrieren alle Controller erst über onReady.

local RunService = game:GetService("RunService")

local TIMEOUT = 30

local LevelReady = {}

local callbacks: { (level: Model) -> () } = {}
local readyLevel: Model? = nil

local function isComplete(level: Model): boolean
	local expected = level:GetAttribute("DescendantCount")
	return type(expected) == "number" and #level:GetDescendants() >= expected
end

local function watch(level: Model)
	local deadline = os.clock() + TIMEOUT
	-- mitzählen statt jedes Bild GetDescendants() (Tausende Einträge, solange das Level lädt);
	-- erst wenn die Zählung reicht, einmal richtig nachsehen
	local count = #level:GetDescendants()
	local added = level.DescendantAdded:Connect(function()
		count += 1
	end)
	local removing = level.DescendantRemoving:Connect(function()
		count -= 1
	end)
	while level.Parent == workspace and os.clock() < deadline do
		local expected = level:GetAttribute("DescendantCount")
		if type(expected) == "number" and count >= expected and isComplete(level) then
			break
		end
		RunService.Heartbeat:Wait()
	end
	added:Disconnect()
	removing:Disconnect()
	if level.Parent ~= workspace then
		return
	end
	if not isComplete(level) then
		warn("[LevelReady] Level nach", TIMEOUT, "Sekunden nicht vollständig – starte trotzdem")
	end
	-- einen Frame warten, damit Tags und Attribute der letzten Teile gesetzt sind
	RunService.Heartbeat:Wait()
	readyLevel = level
	for _, callback in callbacks do
		task.spawn(callback, level)
	end
end

-- Ruft callback für jedes vollständig geladene Level auf (auch für ein schon fertiges).
function LevelReady.onReady(callback: (level: Model) -> ())
	table.insert(callbacks, callback)
	if readyLevel and readyLevel.Parent == workspace then
		task.spawn(callback, readyLevel)
	end
end

-- Wartet auf das aktuelle Level (nil nach Timeout).
function LevelReady.wait(timeout: number?): Model?
	local deadline = os.clock() + (timeout or TIMEOUT)
	while os.clock() < deadline do
		if readyLevel and readyLevel.Parent == workspace then
			return readyLevel
		end
		RunService.Heartbeat:Wait()
	end
	return nil
end

function LevelReady.start()
	workspace.ChildAdded:Connect(function(child)
		if child.Name == "Level" and child:IsA("Model") then
			readyLevel = nil
			task.spawn(watch, child)
		end
	end)
	local existing = workspace:FindFirstChild("Level")
	if existing and existing:IsA("Model") then
		task.spawn(watch, existing)
	end
end

return LevelReady
