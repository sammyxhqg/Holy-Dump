--!strict
-- Sternwesen für einen Sockel der eigenen Himmelsinsel wählen. Zeigt die Sammlung (ohne die
-- ausgerüsteten Begleiter – die fliegen mit dem Spieler) mit dem Ertrag pro Stunde; was schon
-- auf einem anderen Sockel steht, zieht um. "Sockel räumen" nimmt das Wesen wieder herunter.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local IslandCore = require(Shared.Gameplay.IslandCore)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local CreatureCell = require(Shared.UI.Components.CreatureCell)
local CreatureController = require(Shared.Client.Controllers.CreatureController)
local Label = require(Shared.UI.Components.Label)
local Modal = require(Shared.UI.Components.Modal)
local VirtualGrid = require(Shared.UI.Components.VirtualGrid)
local useApp = require(Shared.UI.Hooks.useApp)
local useStore = require(Shared.UI.Hooks.useStore)

local IslandController = require(script.Parent.Parent.Parent.Parent.Controllers.IslandController)

local e = React.createElement

local CELL = Vector2.new(92, 112)

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function PedestalMenu(props: Props)
	local t = useApp.useLocale()
	local island: IslandController.State = useStore(IslandController.Store, function(state)
		return state
	end)
	local collection = useStore(CreatureController.Store, function(state)
		return state
	end)
	-- der Sockel, an dem das Menü geöffnet wurde (bleibt, auch wenn man sich bewegt)
	local slot, setSlot = React.useState(nil :: number?)
	React.useEffect(function()
		if props.Visible then
			setSlot(IslandController.Store:get().nearPedestal)
		end
	end, { props.Visible })

	local own = island.own
	local creatures: { [string]: any } = collection.creatures or {}
	local equipped: { string } = collection.equipped or {}

	-- wählbar: alles außer den Begleitern; das Ertragreichste zuerst. Nur neu aufbauen, wenn
	-- sich Sammlung oder Sockel ändern – das Menü bleibt eingehängt und rendert bei jeder
	-- Änderung der Insel (z. B. welcher Sockel gerade nah ist), auch geschlossen.
	local pedestals: { [string]: string }? = if own then own.Pedestals else nil
	local entries = React.useMemo(function()
		local list: { { Uuid: string, Kind: string, Level: number, Nova: boolean, Rate: number, On: string? } } =
			{}
		if pedestals then
			local displayed: { [string]: string } = {}
			for pedestal, uuid in pedestals do
				displayed[uuid] = pedestal
			end
			for uuid, creature in creatures do
				if not table.find(equipped, uuid) then
					table.insert(list, {
						Uuid = uuid,
						Kind = creature.Kind,
						Level = creature.Level,
						Nova = creature.Nova == true,
						Rate = IslandCore.rateOf(creature),
						On = displayed[uuid],
					})
				end
			end
			table.sort(list, function(a, b)
				if a.Rate ~= b.Rate then
					return a.Rate > b.Rate
				end
				return a.Uuid < b.Uuid
			end)
		end
		return list
	end, { creatures, equipped, pedestals or false } :: { any })

	local current = if own and slot then own.Pedestals[tostring(slot)] else nil

	return e(Modal, {
		Visible = props.Visible,
		Title = if slot then string.format(t("island.pedestal.title"), slot) else t("island.pedestal.choose"),
		Accent = Theme.Colors.Star,
		Width = 760,
		Height = 560,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Hint = e(Label, {
			Text = t("island.pedestal.hint"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 2,
			TextColor3 = Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.new(1, -230, 0, 44),
		}),
		Clear = e(Button, {
			Text = t("island.pedestal.clear"),
			Variant = "Secondary",
			TextSize = Theme.TextSize.Tiny + 2,
			Size = UDim2.fromOffset(210, 44),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Disabled = current == nil,
			OnActivated = function()
				if slot then
					IslandController.setPedestal(slot, nil)
				end
				props.OnClose()
			end,
		}),
		Grid = e(Common.Well, {
			Size = UDim2.new(1, 0, 1, -54),
			Position = UDim2.fromOffset(0, 54),
			Color = Theme.Colors.Star,
		}, {
			Empty = #entries == 0 and e(Common.Text, {
				Text = t("island.pedestal.empty"),
				Color = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.new(1, -40, 1, 0),
				Position = UDim2.fromOffset(20, 0),
			}),
			Cells = #entries > 0 and e(VirtualGrid, {
				Count = #entries,
				Cell = CELL,
				KeyOf = function(index: number)
					return entries[index].Uuid
				end,
				Render = function(index: number)
					local entry = entries[index]
					return e(CreatureCell, {
						Kind = entry.Kind,
						Level = entry.Level,
						Nova = entry.Nova,
						Selected = entry.Uuid == current,
						Mark = if entry.On then string.format(t("island.pedestal.on"), entry.On) else nil,
						Caption = string.format(t("island.rate"), math.floor(entry.Rate * 10 + 0.5) / 10),
						OnActivated = function()
							if slot then
								IslandController.setPedestal(slot, entry.Uuid)
							end
							props.OnClose()
						end,
					})
				end,
			}),
		}),
	})
end

return PedestalMenu
