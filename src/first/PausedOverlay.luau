--!strict
-- Ersetzt die Roblox-Anzeige "Gameplay paused" (StreamingEnabled: der Client wartet auf
-- Inhalte) durch eine eigene kleine Pille mit hüpfendem Pip-Stern: "Welt lädt …".
-- Läuft die ganze Sitzung (das Skript in ReplicatedFirst bleibt bestehen; nach einem
-- Teleport startet der Ziel-Place sein eigenes). Solange der Beitritts-Ladebildschirm
-- steht, bleibt sie aus (setSuppressed), er deckt ohnehin alles ab.
--
-- Kurze Pausen (unter SHOW_DELAY) zeigen nichts, damit nichts flackert. Unsichtbar
-- läuft kein einziger Tween.
--
-- Studio-Test: im Client-Befehlsfenster
--   game.Players.LocalPlayer:SetAttribute("SF_PausedPreview", true)   -- zeigen
--   game.Players.LocalPlayer:SetAttribute("SF_PausedPreview", nil)    -- weg

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Spinner = require(script.Parent.Spinner)
local Style = require(script.Parent.Style)

local Colors = Style.Colors
local make = Style.make

local SHOW_DELAY = 0.35
local PREVIEW_ATTRIBUTE = "SF_PausedPreview"

export type PausedOverlay = {
	setSuppressed: (suppressed: boolean) -> (),
	setText: (text: string) -> (), -- Sprache gewechselt
}

local PausedOverlay = {}

-- Player.GameplayPaused vorsichtig lesen (fehlt die Eigenschaft, gilt "nicht pausiert")
local function isPaused(player: Player): boolean
	local ok, value = pcall(function()
		return (player :: any).GameplayPaused
	end)
	return ok and value == true
end

function PausedOverlay.start(playerGui: Instance, text: string): PausedOverlay
	local player = Players.LocalPlayer
	-- die eingebaute Roblox-Meldung abschalten (wir zeigen unsere eigene)
	pcall(function()
		(GuiService :: any):SetGameplayPausedNotificationEnabled(false)
	end)

	local gui = make("ScreenGui", {
		Name = "SF_Paused",
		DisplayOrder = 95, -- über HUD und Cutscenes, unter dem Reise-Ladebildschirm
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	})
	local dim = make("Frame", {
		Name = "Dim",
		BackgroundColor3 = Colors.NightDeep,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, gui)
	local pill = make("CanvasGroup", {
		Name = "Pill",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		GroupTransparency = 1,
		Size = UDim2.fromOffset(304, 68),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 2,
	}, gui)
	local scale = make("UIScale", { Scale = 1 }, pill)
	-- Fläche mit Messingrand etwas eingerückt: die CanvasGroup schneidet am Rand ab
	local plate = Style.blob({
		Name = "Plate",
		BackgroundColor3 = Colors.Panel,
		BackgroundTransparency = 0.08,
		Size = UDim2.new(1, -6, 1, -6),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}, 0.5, pill)
	make("UIStroke", { Color = Colors.Brass, Thickness = 2, Transparency = 0.2 }, plate)
	local spinner = Spinner.new(32, {
		Name = "Pip",
		ZIndex = 2,
		Position = UDim2.new(0, 22, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
	}, pill)
	local label = make("TextLabel", {
		Name = "Text",
		ZIndex = 2,
		BackgroundTransparency = 1,
		FontFace = Style.Fonts.Display,
		TextSize = 22,
		TextColor3 = Colors.Cream,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		Size = UDim2.new(1, -80, 1, 0),
		Position = UDim2.fromOffset(66, 0),
	}, pill)
	-- Pille an die Bildschirmgröße anpassen (wie die übrige UI)
	local function layout()
		scale.Scale = Style.scaleFor(gui.AbsoluteSize)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	gui.Parent = playerGui
	layout()

	local fadeInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local showPill = TweenService:Create(pill, fadeInfo, { GroupTransparency = 0 })
	local hidePill = TweenService:Create(pill, fadeInfo, { GroupTransparency = 1 })
	local showDim = TweenService:Create(dim, fadeInfo, { BackgroundTransparency = 0.55 })
	local hideDim = TweenService:Create(dim, fadeInfo, { BackgroundTransparency = 1 })

	local suppressed = false
	local shown = false
	local pending: thread? = nil
	local hideThread: thread? = nil

	local function wanted(): boolean
		if suppressed then
			return false
		end
		if isPaused(player) then
			return true
		end
		return RunService:IsStudio() and player:GetAttribute(PREVIEW_ATTRIBUTE) == true
	end

	local function show()
		if shown then
			return
		end
		shown = true
		if hideThread then
			task.cancel(hideThread)
			hideThread = nil
		end
		hidePill:Cancel()
		hideDim:Cancel()
		gui.Enabled = true
		spinner:play()
		showPill:Play()
		showDim:Play()
	end

	local function hide()
		if not shown then
			return
		end
		shown = false
		showPill:Cancel()
		showDim:Cancel()
		hidePill:Play()
		hideDim:Play()
		hideThread = task.delay(fadeInfo.Time, function()
			hideThread = nil
			gui.Enabled = false
			spinner:stop()
		end)
	end

	local function update()
		if wanted() then
			if not shown and not pending then
				pending = task.delay(SHOW_DELAY, function()
					pending = nil
					if wanted() then
						show()
					end
				end)
			end
		else
			if pending then
				task.cancel(pending)
				pending = nil
			end
			hide()
		end
	end

	pcall(function()
		player:GetPropertyChangedSignal("GameplayPaused" :: any):Connect(update)
	end)
	player:GetAttributeChangedSignal(PREVIEW_ATTRIBUTE):Connect(update)

	return {
		setSuppressed = function(value: boolean)
			suppressed = value
			update()
		end,
		setText = function(value: string)
			label.Text = value
		end,
	}
end

return PausedOverlay
