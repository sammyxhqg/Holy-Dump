--!strict
-- Anzeige einer Event-Währung (Config.Events.Currencies), z. B. der Kürbislichter. Dieselbe
-- flache Pille wie der StardustCounter, in der Farbe der Währung. Liest das Spieler-Attribut
-- "SF_Currency_<Währung>" (der Server spiegelt den Stand dorthin) und zählt Änderungen weich hoch.
--   Currency   Währung, z. B. "Pumpkin"
--   Event      nur anzeigen, solange ein Event dieses Typs läuft (z. B. "Halloween"); ohne
--              Angabe immer
--   Compact    niedriger, ohne Beschriftung (für enge Stellen im HUD)
-- Gibt es die Währung nicht oder läuft das Event nicht, zeigt die Komponente nichts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)
local Theme = require(Shared.Theme)

local EventController = require(Shared.Client.Controllers.EventController)
local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useWorld = require(Shared.UI.Hooks.useWorld)

local e = React.createElement

export type Props = {
	Currency: string,
	Event: string?,
	Compact: boolean?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	ZIndex: number?,
}

local function formatNumber(language: string, value: number): string
	local text = tostring(math.floor(value + 0.5))
	local separator = if language == "de" then "." else ","
	local formatted = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1" .. separator)))
	return (string.gsub(formatted, "^[%.,]", ""))
end

local function CurrencyCounter(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local wanted = props.Event
	local running = useStore(EventController.Store, function(state: EventController.State)
		if not wanted then
			return true
		end
		for _, event in state.active do
			if event.Type == wanted then
				return true
			end
		end
		return false
	end)
	local amount = useWorld.usePlayerAttribute("SF_Currency_" .. props.Currency, 0)
	local shown =
		useMotion.useAnimatedValue(if type(amount) == "number" then amount else 0, Theme.Motion.Gentle)

	local def = Events.Currencies[props.Currency]
	if not def or not running then
		return nil
	end
	local color: Color3 = (Theme.Colors :: any)[def.Color] or Theme.Colors.Star
	local compact = props.Compact == true
	local height = if compact then 40 else 52

	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(0, height),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
		ZIndex = props.ZIndex,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Rim = e("UIStroke", { Color = color, Thickness = 2, Transparency = 0.45 }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, if compact then Theme.Spacing.M else Theme.Spacing.L),
		}),
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, Theme.Spacing.S),
		}),
		-- vollfarbiges Icon der Währung (ohne Bild: in der Farbe der Währung eingefärbt)
		Symbol = e(Icon, {
			Name = def.Icon,
			Color = color,
			Tint = true,
			Art = true,
			Size = UDim2.fromOffset(height - 8, height - 8),
			LayoutOrder = 1,
		}),
		Texts = e("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 2,
		}, {
			Caption = not compact and e(Label, {
				Text = t(def.NameKey),
				Font = Theme.Fonts.Heavy,
				TextSize = 12,
				TextColor3 = Theme.Colors.TextMuted,
				XAlignment = Enum.TextXAlignment.Left,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 14),
				Position = UDim2.fromOffset(0, 7),
			}),
			Value = e(Label, {
				Text = shown:map(function(value: number)
					return formatNumber(language, value)
				end),
				Font = Theme.Fonts.Display,
				TextSize = if compact then Theme.TextSize.Body else Theme.TextSize.H3,
				TextColor3 = color,
				XAlignment = Enum.TextXAlignment.Left,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, if compact then height else 26),
				Position = UDim2.fromOffset(0, if compact then 0 else 20),
			}),
		}),
	})
end

return CurrencyCounter
