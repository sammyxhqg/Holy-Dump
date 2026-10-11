--!strict
-- Tauschanfrage im HUD der Sternwarte: wer fragt an, Annehmen / Ablehnen. Erscheint nur,
-- solange kein Menü offen ist (im Trading-Menü stehen die Anfragen in der Liste).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Avatar = require(ReplicatedStorage.Shared.UI.Components.Avatar)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Plaque = require(ReplicatedStorage.Shared.UI.Components.Plaque)
local TradeController = require(script.Parent.Parent.Parent.Parent.Controllers.TradeController)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

local e = React.createElement

local function TradeRequestCard()
	local t = useApp.useLocale()
	local request = useStore(TradeController.Store, function(state: TradeController.TradeState)
		return state.incoming[1]
	end)
	local shown = request ~= nil
	local progress = useMotion.useAnimatedValue(if shown then 1 else 0, Theme.Motion.Slide)
	local render = useMotion.useDelayedUnmount(shown, Theme.Motion.Slide.Time)
	-- beim Ausblenden bleibt der letzte Inhalt stehen
	local last = React.useRef(request)
	if request then
		last.current = request
	end
	local person = last.current
	if not render or not person then
		return nil
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(380, 132),
		Position = progress:map(function(value: number)
			-- über der Karte des Bereichs, vor dem man gerade steht
			return UDim2.new(0.5, 0, 1, -128 + (1 - value) * 340)
		end),
		AnchorPoint = Vector2.new(0.5, 1),
		ZIndex = Theme.ZIndex.Hud + 5,
	}, {
		Plaque = e(Plaque, { Radius = 28 }),
		Avatar = e(Avatar, {
			UserId = person.UserId,
			Size = 50,
			Position = UDim2.fromOffset(16, 12),
		}),
		Name = e(Label, {
			Text = person.Name,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 2,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -92, 0, 26),
			Position = UDim2.fromOffset(78, 12),
		}),
		Text = e(Label, {
			Text = t("trade.request.wants"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -92, 0, 20),
			Position = UDim2.fromOffset(78, 38),
		}),
		Decline = e(Button, {
			Text = t("trade.decline"),
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(164, 50),
			Position = UDim2.new(0, 16, 1, -12),
			AnchorPoint = Vector2.new(0, 1),
			OnActivated = function()
				TradeController.decline(person.UserId)
			end,
		}),
		Accept = e(Button, {
			Text = t("trade.accept"),
			Variant = "Primary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(164, 50),
			Position = UDim2.new(1, -16, 1, -12),
			AnchorPoint = Vector2.new(1, 1),
			OnActivated = function()
				TradeController.accept(person.UserId)
			end,
		}),
	})
end

return TradeRequestCard
