--!strict
-- Sternschmiede: drei gleiche Sternwesen derselben Stufe verschmelzen zu einem der
-- nächsten Stufe (stärkere Fähigkeit, heller). Mit kleiner Chance wird es eine Supernova –
-- die Chance steht dabei. Links die Stapel, rechts das Rezept.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local CreatureCore = require(ReplicatedStorage.Shared.Gameplay.CreatureCore)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Trading = require(ReplicatedStorage.Shared.Config.Trading)

local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Common = require(script.Parent.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local CreatureView = require(ReplicatedStorage.Shared.UI.Components.CreatureView)
local Icon = require(ReplicatedStorage.Shared.UI.Components.Icon)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local VirtualGrid = require(ReplicatedStorage.Shared.UI.Components.VirtualGrid)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)
local CapsuleCore = require(ReplicatedStorage.Shared.Gameplay.CapsuleCore)
local EventController = require(ReplicatedStorage.Shared.Client.Controllers.EventController)

local e = React.createElement

local SIDE = 360
local CELL = Vector2.new(92, 92)
local Rifts = require(ReplicatedStorage.Shared.Config.Rifts)
local NEED = Trading.Forge.Need
local NOVA = Color3.fromRGB(255, 236, 160)

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

type Group = {
	Key: string,
	Kind: string,
	Level: number,
	Total: number,
	Uuids: { string }, -- verschmelzbar, in der Reihenfolge, in der sie genommen werden
}

type Made = { Kind: string, Level: number, Nova: boolean }

local function image(name: string): string
	local def = Icons[name]
	return if def and def.Image then def.Image else ""
end

-- Gleiche Sternwesen derselben Stufe zu Stapeln zusammenfassen
local function groups(state: CreatureController.CreatureState): { Group }
	local byKey: { [string]: Group } = {}
	local list: { Group } = {}
	for uuid, creature in state.creatures do
		if Creatures.ById[creature.Kind] and creature.Level < Creatures.MaxLevel then
			local key = creature.Kind .. ":" .. creature.Level
			local group = byKey[key]
			if not group then
				group = { Key = key, Kind = creature.Kind, Level = creature.Level, Total = 0, Uuids = {} }
				byKey[key] = group
				table.insert(list, group)
			end
			group.Total += 1
			if not creature.Locked then
				table.insert(group.Uuids, uuid)
			end
		end
	end
	for _, group in list do
		-- zuerst die, die man am wenigsten vermisst: nicht ausgerüstet, keine Supernova
		table.sort(group.Uuids, function(a: string, b: string)
			local ca, cb = state.creatures[a], state.creatures[b]
			local ea, eb = table.find(state.equipped, a) ~= nil, table.find(state.equipped, b) ~= nil
			if (ca.Nova == true) ~= (cb.Nova == true) then
				return cb.Nova == true
			elseif ea ~= eb then
				return eb
			end
			return a < b
		end)
	end
	table.sort(list, function(a: Group, b: Group)
		local fa, fb = #a.Uuids >= NEED, #b.Uuids >= NEED
		if fa ~= fb then
			return fa
		end
		local ra = Creatures.Rarities[Creatures.ById[a.Kind].Rarity].Order
		local rb = Creatures.Rarities[Creatures.ById[b.Kind].Rarity].Order
		if ra ~= rb then
			return ra > rb
		elseif a.Kind ~= b.Kind then
			return a.Kind < b.Kind
		end
		return a.Level > b.Level
	end)
	return list
end

-- Das Ergebnis: das neue Sternwesen im Strahlenkranz
local function Result(props: {
	Made: Made,
	Name: string,
	Line: string,
	NovaText: string?,
	DoneText: string,
	OnDone: () -> (),
})
	local clock = useMotion.useClock()
	local mounted = useMotion.useMounted()
	local pop = useMotion.useAnimatedValue(if mounted then 1 else 0.3, Theme.Motion.Pop)
	local color = Common.rarityColor(props.Made.Kind)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
	}, {
		Rays = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image("Shine"),
			ImageColor3 = if props.Made.Nova then NOVA else color,
			ImageTransparency = 0.55,
			Size = UDim2.fromOffset(520, 520),
			Position = UDim2.fromScale(0.5, 0.4),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = clock:map(function(t: number)
				return t * 22
			end),
		}),
		Creature = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(240, 240),
			Position = UDim2.fromScale(0.5, 0.4),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Scale = e("UIScale", { Scale = pop }),
			View = e(CreatureView, { Kind = props.Made.Kind, Nova = props.Made.Nova, Spin = true }),
		}),
		Nova = props.NovaText and e(Label, {
			Text = props.NovaText,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1,
			TextColor3 = NOVA,
			Stroke = Theme.Colors.StarShadow,
			StrokeThickness = 3,
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.new(0.5, 0, 0, 6),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
		Name = e(Label, {
			Text = props.Name,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H2,
			TextColor3 = color,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.new(1, 0, 0, 40),
			Position = UDim2.new(0.5, 0, 1, -142),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
		Line = e(Common.Text, {
			Text = props.Line,
			Font = Theme.Fonts.Display,
			Color = Theme.Colors.StarPale,
			TextSize = Theme.TextSize.Body,
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.new(0, 0, 1, -102),
		}),
		Done = e(Button, {
			Text = props.DoneText,
			Variant = "Primary",
			Size = UDim2.fromOffset(240, 60),
			Position = UDim2.new(0.5, 0, 1, -2),
			AnchorPoint = Vector2.new(0.5, 1),
			AutoSelect = true,
			OnActivated = props.OnDone,
		}),
	})
end

local function ForgeMenu(props: Props)
	local t = useApp.useLocale()
	local language = useApp.useAppState(function(state)
		return state.language
	end)
	local state: CreatureController.CreatureState = useStore(
		CreatureController.Store,
		function(value: CreatureController.CreatureState)
			return value
		end
	)
	local selected, setSelected = React.useState(nil :: string?)
	local busy, setBusy = React.useState(false)
	-- Sicherung gegen eine ausbleibende Antwort (eine alte darf ein späteres Schmieden nicht
	-- freigeben)
	local unlockRef = React.useRef(nil :: thread?)
	local useSplinter, setUseSplinter = React.useState(false)
	-- Live-Events (Meteorschauer, Supernova-Regen): die Anzeige rechnet mit denselben
	-- Faktoren wie der Server
	local modifiers = useStore(EventController.Store, function(value)
		return value.modifiers
	end)
	local splinters = state.splinters or 0
	local made, setMade = React.useState(nil :: Made?)

	local list = React.useMemo(function()
		return groups(state)
	end, { state.creatures, state.equipped } :: { any })

	local group: Group? = nil
	for _, entry in list do
		if entry.Key == selected then
			group = entry
		end
	end
	if not group and list[1] and #list[1].Uuids >= NEED then
		group = list[1]
	end

	React.useEffect(function()
		return function()
			if unlockRef.current then
				task.cancel(unlockRef.current)
				unlockRef.current = nil
			end
		end
	end, {})

	React.useEffect(function()
		local forged = CreatureController.Forged:Connect(
			function(_uuid: string, kind: string, level: number, nova: boolean)
				AudioController.play(if nova then "RevealNova" else "ForgeDone")
				setBusy(false)
				setMade({ Kind = kind, Level = level, Nova = nova })
			end
		)
		local failed = CreatureController.Failed:Connect(function()
			setBusy(false)
		end)
		return function()
			forged:Disconnect()
			failed:Disconnect()
		end
	end, {})

	-- beim Schließen aufräumen
	React.useEffect(function()
		if not props.Visible then
			setMade(nil)
			setBusy(false)
		end
	end, { props.Visible })

	local chosen: { string } = {}
	local keepsNova, takesSlot = false, false
	if group and #group.Uuids >= NEED then
		for index = 1, NEED do
			local uuid = group.Uuids[index]
			chosen[index] = uuid
			keepsNova = keepsNova or state.creatures[uuid].Nova == true
			takesSlot = takesSlot or table.find(state.equipped, uuid) ~= nil
		end
	end
	local ready = #chosen == NEED

	local ingredients: { [string]: any } = {}
	if group then
		for index = 1, NEED do
			local uuid = chosen[index]
			local creature = if uuid then state.creatures[uuid] else nil
			ingredients["I" .. index] = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(84, 84),
				LayoutOrder = index,
			}, {
				Cell = e(CreatureCell, {
					Kind = group.Kind,
					Level = group.Level,
					Nova = creature ~= nil and creature.Nova == true,
					Slot = if uuid then table.find(state.equipped, uuid) else nil,
					Dimmed = creature == nil,
				}),
			})
		end
	end

	local notes = {}
	if group then
		table.insert(
			notes,
			string.format(t("forge.bonus"), math.floor(Creatures.LevelBonus * 100 + 0.5), group.Level + 1)
		)
		table.insert(
			notes,
			if keepsNova
				then t("forge.novaKept")
				else string.format(
					t("forge.nova"),
					Common.percent(
						CapsuleCore.novaChance(
							if useSplinter then Rifts.SplinterNovaChance else Trading.Forge.NovaChance,
							modifiers.NovaChance
						),
						language
					)
				)
		)
		if takesSlot then
			table.insert(notes, t("forge.takesSlot"))
		end
		if not ready then
			table.insert(
				notes,
				if group.Total >= NEED then t("forge.lockedHint") else string.format(t("forge.need"), NEED)
			)
		end
	end

	local preview: CreatureCore.Creature? = if group
		then { Kind = group.Kind, Level = group.Level + 1, Origin = "Forge", At = 0 }
		else nil
	local def = if group then Creatures.ById[group.Kind] else nil
	if preview and def then
		for _, ability in def.Abilities do
			table.insert(notes, 1, "• " .. Common.abilityText(t, ability, preview))
		end
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("forge.title"),
		Accent = Theme.Colors.Coral,
		Width = 1020,
		Height = 620,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Result = made and e(Result, {
			Made = made,
			Name = t("creature." .. made.Kind .. ".name"),
			Line = string.format(t("forge.result"), made.Level),
			NovaText = if made.Nova then t("capsule.novaBang") else nil,
			DoneText = t("capsule.done"),
			OnDone = function()
				setMade(nil)
			end,
		}),

		Left = not made and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(SIDE + Theme.Spacing.M), 1, 0),
		}, {
			Hint = e(Common.Text, {
				Text = string.format(t("forge.hint"), NEED),
				Color = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 44),
			}),
			Grid = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, -50),
				Position = UDim2.fromOffset(0, 50),
			}, {
				Empty = #list == 0 and e(Common.Text, {
					Text = t("forge.empty"),
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Size = UDim2.new(1, -40, 1, 0),
					Position = UDim2.fromOffset(20, 0),
				}),
				Cells = #list > 0 and e(VirtualGrid, {
					Count = #list,
					Cell = CELL,
					KeyOf = function(index: number)
						return list[index].Key
					end,
					Render = function(index: number)
						local entry = list[index]
						return e(CreatureCell, {
							Kind = entry.Kind,
							Level = entry.Level,
							Mark = "x" .. entry.Total,
							Dimmed = #entry.Uuids < NEED,
							Selected = group ~= nil and entry.Key == group.Key,
							AutoSelect = index == 1,
							OnActivated = function()
								setSelected(entry.Key)
							end,
						})
					end,
				}),
			}),
		}),

		Recipe = not made and e(Common.Well, {
			Size = UDim2.new(0, SIDE, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = Theme.Colors.Coral,
		}, {
			Nothing = not group and e(Common.Text, {
				Text = t("forge.pick"),
				Color = Theme.Colors.CreamMuted,
				Wrapped = true,
				Size = UDim2.new(1, -40, 1, 0),
				Position = UDim2.fromOffset(20, 0),
			}),
			Ingredients = group and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 84),
				Position = UDim2.fromOffset(0, 12),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					Padding = UDim.new(0, Theme.Spacing.S),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Cells = e(React.Fragment, nil, ingredients),
			}),
			Arrow = group and e(Icon, {
				Name = "Down",
				Color = Theme.Colors.Coral,
				Tint = true,
				Size = UDim2.fromOffset(22, 22),
				Position = UDim2.new(0.5, 0, 0, 101),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
			Outcome = group and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(112, 112),
				Position = UDim2.new(0.5, 0, 0, 126),
				AnchorPoint = Vector2.new(0.5, 0),
			}, {
				Cell = e(CreatureCell, {
					Kind = group.Kind,
					Level = group.Level + 1,
					Nova = keepsNova,
					Dimmed = not ready,
				}),
			}),
			Name = group and e(Common.Text, {
				Text = t("creature." .. group.Kind .. ".name")
					.. "  ·  "
					.. string.format(t("inventory.level"), group.Level + 1),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Body,
				Color = Common.rarityColor(group.Kind),
				Size = UDim2.new(1, 0, 0, 28),
				Position = UDim2.fromOffset(0, 242),
			}),
			-- (endet über Splitter-Chip und Knopf; lange Hinweise werden kleiner statt
			-- darüberzulaufen)
			Notes = group and e("TextLabel", {
				BackgroundTransparency = 1,
				Text = table.concat(notes, "\n"),
				FontFace = Theme.Fonts.Body,
				TextSize = Theme.TextSize.Tiny + 1,
				TextScaled = true,
				TextWrapped = true,
				TextColor3 = Theme.Colors.StarPale,
				TextYAlignment = Enum.TextYAlignment.Top,
				Size = UDim2.new(1, -28, 1, -(272 + (if splinters > 0 then 124 else 78))),
				Position = UDim2.fromOffset(14, 272),
			}, {
				Limit = e(
					"UITextSizeConstraint",
					{ MaxTextSize = Theme.TextSize.Tiny + 1, MinTextSize = 10 }
				),
			}),
			-- Riss-Splitter einsetzen (nur sichtbar, wenn einer da ist)
			Splinter = group and splinters > 0 and e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -28, 0, 38),
				Position = UDim2.new(0, 14, 1, -118),
			}, {
				Chip = e(Common.Chip, {
					Text = string.format(t("forge.splinter"), splinters),
					Active = useSplinter,
					Color = Theme.Colors.Violet,
					OnActivated = function()
						setUseSplinter(not useSplinter)
					end,
				}),
			}),
			Forge = group and e(Button, {
				Text = if busy then t("forge.working") else t("forge.button"),
				Icon = "Hammer",
				Variant = "Primary",
				Size = UDim2.new(1, -28, 0, 60),
				Position = UDim2.new(0.5, 0, 1, -10),
				AnchorPoint = Vector2.new(0.5, 1),
				Disabled = not ready or busy,
				Sound = "ForgeHammer",
				OnActivated = function()
					setBusy(true)
					CreatureController.forge(chosen, useSplinter and splinters > 0)
					setUseSplinter(false)
					-- falls keine Antwort kommt, bleibt der Knopf nicht für immer gesperrt
					if unlockRef.current then
						task.cancel(unlockRef.current)
					end
					unlockRef.current = task.delay(4, function()
						unlockRef.current = nil
						setBusy(false)
					end)
				end,
			}),
		}),
	})
end

return ForgeMenu
