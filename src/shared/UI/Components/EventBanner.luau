--!strict
-- Kleine Event-Anzeige fürs HUD: was gerade läuft (Symbol, Name, Restzeit) – und wenn nichts
-- läuft, was als Nächstes kommt ("in 12:40"). Laufen mehrere Events, wechselt die Anzeige alle
-- paar Sekunden. Feste Größe und feste Plätze für Text und Zeit: nichts springt, wenn die
-- Sekunden laufen oder der Name wechselt. Liest nur den Store des EventControllers.
--   Slim      einzeilig und schmaler (für Level, wo oben wenig Platz ist)
--   Visible   false: nichts anzeigen (Standard true)
-- Ist weder etwas am Laufen noch etwas angekündigt, zeigt die Komponente nichts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)
local Theme = require(Shared.Theme)

local EventController = require(Shared.Client.Controllers.EventController)
local Icon = require(Shared.UI.Components.Icon)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local e = React.createElement

local CYCLE_SECONDS = 5 -- so lange bleibt ein Event stehen, wenn mehrere laufen
local MAX_UPCOMING = 2 -- so viele Ankündigungen wechseln sich ab, wenn nichts läuft

export type Props = {
	Slim: boolean?,
	Visible: boolean?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
}

type Item = { Type: string, Seconds: number, Active: boolean }

-- 760 -> "12:40", ab einer Stunde "1:05:20"
local function clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	if whole >= 3600 then
		return string.format("%d:%02d:%02d", whole // 3600, whole % 3600 // 60, whole % 60)
	end
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- Zeit des Event-Kalenders in ganzen Sekunden (rendert nur neu, wenn die Sekunde wechselt)
local function useEventSeconds(): number
	local now, setNow = React.useState(math.floor(EventController.now()))
	React.useEffect(function()
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.25 then
				elapsed = 0
				setNow(math.floor(EventController.now()))
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})
	return now
end

local function EventBanner(props: Props)
	local t = useApp.useLocale()
	local state: EventController.State = useStore(EventController.Store, function(current)
		return current
	end)
	local now = useEventSeconds()

	local items: { Item } = {}
	for _, event in state.active do
		local def = Events.Types[event.Type]
		-- (Saison-Events laufen tagelang im Hintergrund: sie stehen nicht in dieser Anzeige)
		if def and not def.Ambient and event.EndsAt > now then
			table.insert(items, { Type = event.Type, Seconds = event.EndsAt - now, Active = true })
		end
	end
	if #items == 0 then
		for _, entry in state.upcoming do
			local def = Events.Types[entry.Type]
			if def and not def.Quiet and not def.Ambient and entry.At > now and #items < MAX_UPCOMING then
				table.insert(items, { Type = entry.Type, Seconds = entry.At - now, Active = false })
			end
		end
	end
	if props.Visible == false or #items == 0 then
		return nil
	end

	local item = items[(now // CYCLE_SECONDS) % #items + 1]
	local def = Events.Types[item.Type]
	local accent: Color3 = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Star
	local slim = props.Slim == true

	local height = if slim then 38 else 54
	local width = if slim then 248 else 340
	local timeWidth = if slim then 88 else 112
	local iconSize = height - (if slim then 12 else 16)
	local textLeft = iconSize + 16
	local time = if item.Active
		then clock(item.Seconds)
		else string.format(t("event.banner.in"), clock(item.Seconds))

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(width, height),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		-- laufendes Event: feiner Rand in seiner Farbe; Ankündigung: ohne
		Rim = e("UIStroke", {
			Color = accent,
			Thickness = 2,
			Transparency = if item.Active then 0.25 else 1,
		}),
		Symbol = e(Icon, {
			Name = def.Icon,
			Color = accent,
			Size = UDim2.fromOffset(iconSize, iconSize),
			Position = UDim2.new(0, 8, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Transparency = if item.Active then 0 else 0.25,
		}),
		Name = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = t(def.NameKey),
			FontFace = Theme.Fonts.Display,
			TextSize = if slim then Theme.TextSize.Small - 1 else Theme.TextSize.Small + 1,
			TextColor3 = if item.Active then Theme.Colors.Cream else Theme.Colors.CreamMuted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -(textLeft + timeWidth + 6), 0, if slim then height else 24),
			Position = UDim2.fromOffset(textLeft, if slim then 0 else 6),
		}),
		-- zweite Zeile: was das Event bringt bzw. dass es erst kommt
		Caption = not slim and e("TextLabel", {
			BackgroundTransparency = 1,
			Text = if item.Active then t(def.HintKey) else t("event.banner.soon"),
			FontFace = Theme.Fonts.BodyBold,
			TextSize = 13,
			TextColor3 = Theme.Colors.TextMuted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Size = UDim2.new(1, -(textLeft + timeWidth + 6), 0, 16),
			Position = UDim2.fromOffset(textLeft, 30),
		}),
		Time = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = time,
			FontFace = Theme.Fonts.Display,
			TextSize = if slim then Theme.TextSize.Small else Theme.TextSize.Body,
			TextColor3 = if item.Active then accent else Theme.Colors.CreamMuted,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextYAlignment = Enum.TextYAlignment.Center,
			Size = UDim2.new(0, timeWidth, 1, 0),
			Position = UDim2.new(1, -Theme.Spacing.M, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
		}),
	})
end

return EventBanner
