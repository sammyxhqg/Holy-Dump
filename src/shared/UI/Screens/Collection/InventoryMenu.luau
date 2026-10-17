--!strict
-- Inventar der Sternwesen: Raster mit 3D-Vorschau, Filter nach Seltenheit, Sortierung
-- und Suche; rechts die Einzelansicht mit Fähigkeiten, Ausrüsten (drei Plätze) und Sperren.
-- Entschieden wird alles auf dem Server – hier werden nur Wünsche geschickt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Common = require(script.Parent.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local CreatureView = require(ReplicatedStorage.Shared.UI.Components.CreatureView)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local VirtualGrid = require(ReplicatedStorage.Shared.UI.Components.VirtualGrid)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

local e = React.createElement

local DETAIL = 300
local CELL = Vector2.new(92, 92)
local FILTERS = { "All", "Common", "Rare", "Epic", "Legendary", "Special" }
local SORTS: { Common.SortMode } = { "Rarity", "Level", "Newest", "Name" }

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function matches(filter: string, kind: string): boolean
	local def = Creatures.ById[kind]
	if not def or filter == "All" then
		return def ~= nil
	elseif filter == "Special" then
		return def.Rarity == "Season" or def.Rarity == "BlackStar"
	end
	return def.Rarity == filter
end

-- Die drei ausgerüsteten Plätze
local function Slots(props: {
	State: CreatureController.CreatureState,
	Choosing: boolean,
	Selected: string?,
	OnSlot: (slot: number, uuid: string) -> (),
})
	local cells: { [string]: any } = {}
	-- drei Plätze, mit dem Game Pass "Vierter Begleiter" vier (dann etwas kleiner)
	local count = props.State.maxEquipped or Creatures.MaxEquipped
	local size = if count > 3 then 60 else 72
	for slot = 1, count do
		local uuid = props.State.equipped[slot] or ""
		local creature = props.State.creatures[uuid]
		cells["Slot" .. slot] = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			BackgroundTransparency = 0.3,
			Size = UDim2.fromOffset(size, size),
			LayoutOrder = slot,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
			Rim = not creature and e("UIStroke", {
				Color = if props.Choosing then Theme.Colors.Mint else Theme.Colors.Brass,
				Thickness = 2,
				Transparency = if props.Choosing then 0 else 0.6,
			}),
			Number = not creature and e(Common.Text, {
				Text = tostring(slot),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.H3,
				Color = Theme.Colors.CreamMuted,
				Size = UDim2.fromScale(1, 1),
			}),
			Cell = creature and e(CreatureCell, {
				Kind = creature.Kind,
				Level = creature.Level,
				Nova = creature.Nova,
				Slot = slot,
				Selected = props.Choosing or props.Selected == uuid,
				OnActivated = function()
					props.OnSlot(slot, uuid)
				end,
			}),
			-- leerer Platz: nur beim Auswählen antippbar
			Pick = not creature and props.Choosing and e("TextButton", {
				Text = "",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				[React.Event.Activated] = function()
					props.OnSlot(slot, "")
				end,
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 72),
		LayoutOrder = 2,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, if count > 3 then Theme.Spacing.S else Theme.Spacing.M),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Cells = e(React.Fragment, nil, cells),
	})
end

local function InventoryMenu(props: Props)
	local t = useApp.useLocale()
	local state: CreatureController.CreatureState = useStore(
		CreatureController.Store,
		function(value: CreatureController.CreatureState)
			return value
		end
	)
	local filter, setFilter = React.useState("All")
	local sort, setSort = React.useState("Rarity" :: Common.SortMode)
	local search, setSearch = React.useState("")
	local selected, setSelected = React.useState(nil :: string?)
	local choosing, setChoosing = React.useState(false)

	local function name(kind: string): string
		return t("creature." .. kind .. ".name")
	end

	local entries = React.useMemo(function()
		local needle = string.lower(search)
		return Common.entries(state.creatures, sort, name, function(entry: Common.Entry)
			if not matches(filter, entry.Creature.Kind) then
				return false
			end
			return needle == ""
				or string.find(string.lower(name(entry.Creature.Kind)), needle, 1, true) ~= nil
		end)
	end, { state.creatures, sort, filter, search, t } :: { any })

	-- Auswahl: bleibt, solange es das Wesen gibt – sonst das erste der Liste
	local current = if selected and state.creatures[selected] then selected else nil
	if not current and entries[1] then
		current = entries[1].Uuid
	end
	local creature = if current then state.creatures[current] else nil
	local def = if creature then Creatures.ById[creature.Kind] else nil

	local total = 0
	for _ in state.creatures do
		total += 1
	end

	local slotOf: { [string]: number } = {}
	for slot, uuid in state.equipped do
		if uuid ~= "" then
			slotOf[uuid] = slot
		end
	end
	local freeSlot = false
	for slot = 1, state.maxEquipped or Creatures.MaxEquipped do
		if (state.equipped[slot] or "") == "" then
			freeSlot = true
		end
	end

	local chips: { [string]: any } = {}
	for index, id in FILTERS do
		chips[id] = e(Common.Chip, {
			Text = if id == "All"
				then t("inventory.filter.all")
				elseif id == "Special" then t("inventory.filter.special")
				else t("rarity." .. id),
			Active = filter == id,
			Color = if id == "All" or id == "Special"
				then Theme.Colors.Brass
				else Creatures.Rarities[id :: Creatures.Rarity].Color,
			LayoutOrder = index,
			OnActivated = function()
				setFilter(id)
			end,
		})
	end

	local sortIndex = table.find(SORTS, sort) or 1

	local abilities: { [string]: any } = {}
	if creature and def then
		for index, ability in def.Abilities do
			abilities["A" .. index] = e(Common.Text, {
				Text = "• " .. Common.abilityText(t, ability, creature),
				Color = Theme.Colors.StarPale,
				TextSize = Theme.TextSize.Tiny + 1,
				Font = Theme.Fonts.BodyBold,
				Wrapped = true,
				Auto = true,
				Size = UDim2.new(1, 0, 0, 20),
				LayoutOrder = 10 + index,
			})
		end
	end

	local equipped = current ~= nil and slotOf[current] ~= nil

	return e(Modal, {
		Visible = props.Visible,
		Title = t("inventory.title"),
		Accent = Theme.Colors.Pink,
		Width = 1060,
		Height = 620,
		Scroll = false,
		OnClose = props.OnClose,
	}, {
		Left = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(DETAIL + Theme.Spacing.M), 1, 0),
		}, {
			Filters = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 44),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.X,
				ScrollingDirection = Enum.ScrollingDirection.X,
				ScrollBarThickness = 0,
				Selectable = false,
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, Theme.Spacing.S),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }),
				Chips = e(React.Fragment, nil, chips),
			}),
			Tools = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 40),
				Position = UDim2.fromOffset(0, 50),
			}, {
				Sort = e(Common.Chip, {
					Text = t("inventory.sort") .. ": " .. t("inventory.sort." .. sort),
					Active = false,
					Width = 230,
					OnActivated = function()
						setSort(SORTS[sortIndex % #SORTS + 1])
					end,
				}),
				Search = e("TextBox", {
					Text = search,
					PlaceholderText = t("inventory.search"),
					PlaceholderColor3 = Theme.Colors.CreamMuted,
					ClearTextOnFocus = false,
					FontFace = Theme.Fonts.Body,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.Cream,
					TextXAlignment = Enum.TextXAlignment.Left,
					BackgroundColor3 = Theme.Colors.EnamelDeep,
					BackgroundTransparency = 0.2,
					Size = UDim2.new(1, -(230 + 90 + Theme.Spacing.S * 2), 0, 38),
					Position = UDim2.fromOffset(230 + Theme.Spacing.S, 0),
					[React.Change.Text] = function(box: TextBox)
						-- nicht endlos lang (und nichts, was nicht in einen Namen gehört)
						local text = string.sub(box.Text, 1, 24)
						if text ~= box.Text then
							box.Text = text
						end
						setSearch(text)
					end,
				}, {
					Corner = e("UICorner", { CornerRadius = UDim.new(0, 19) }),
					Rim = e("UIStroke", {
						Color = Theme.Colors.Brass,
						Thickness = 2,
						Transparency = 0.45,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Padding = e("UIPadding", {
						PaddingLeft = UDim.new(0, 16),
						PaddingRight = UDim.new(0, 16),
					}),
				}),
				Count = e(Common.Text, {
					Text = if state.loaded then total .. " / " .. state.slots else "",
					Font = Theme.Fonts.BodyBold,
					Color = if total >= state.slots then Theme.Colors.Danger else Theme.Colors.CreamMuted,
					Size = UDim2.fromOffset(90, 38),
					Position = UDim2.fromScale(1, 0),
					AnchorPoint = Vector2.new(1, 0),
				}),
			}),
			Grid = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, -98),
				Position = UDim2.fromOffset(0, 98),
			}, {
				Empty = #entries == 0 and e(Common.Text, {
					-- (vor dem Laden der Sammlung kein falsches "noch keine Sternwesen")
					Text = if not state.loaded
						then t("inventory.loading")
						elseif total == 0 then t("inventory.empty")
						else t("inventory.noMatch"),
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
							Kind = entry.Creature.Kind,
							Level = entry.Creature.Level,
							Nova = entry.Creature.Nova,
							Locked = entry.Creature.Locked,
							Slot = slotOf[entry.Uuid],
							Selected = entry.Uuid == current,
							AutoSelect = index == 1,
							OnActivated = function()
								setChoosing(false)
								setSelected(entry.Uuid)
							end,
						})
					end,
				}),
			}),
		}),

		Right = e(Common.Well, {
			Size = UDim2.new(0, DETAIL, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = if creature then Common.rarityColor(creature.Kind) else nil,
		}, {
			-- (scrollt auf flachen Bildschirmen: sonst schnitte das Panel Ausrüsten/Sperren ab)
			Scroll = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				ScrollBarImageTransparency = 0.4,
				Selectable = false,
			}, {
				Padding = e("UIPadding", {
					PaddingLeft = UDim.new(0, Theme.Spacing.M),
					PaddingRight = UDim.new(0, Theme.Spacing.M),
					PaddingTop = UDim.new(0, Theme.Spacing.S),
					PaddingBottom = UDim.new(0, Theme.Spacing.M),
				}),
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 4),
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
				}),
				SlotsTitle = e(Common.Text, {
					Text = if choosing then t("inventory.chooseSlot") else t("inventory.equipped"),
					Font = Theme.Fonts.Display,
					Color = if choosing then Theme.Colors.Mint else Theme.Colors.Brass,
					LayoutOrder = 1,
				}),
				Slots = e(Slots, {
					State = state,
					Choosing = choosing,
					Selected = current,
					OnSlot = function(slot: number, uuid: string)
						if choosing and current then
							CreatureController.equip(current, slot)
							setChoosing(false)
						elseif uuid ~= "" then
							setSelected(uuid)
						end
					end,
				}),
				View = creature and e(CreatureView, {
					Kind = creature.Kind,
					Nova = creature.Nova,
					Spin = true,
					Size = UDim2.new(1, 0, 0, 132),
					LayoutOrder = 3,
				}),
				Name = creature and e(Common.Text, {
					Text = name(creature.Kind),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.H3,
					Color = Common.rarityColor(creature.Kind),
					Size = UDim2.new(1, 0, 0, 30),
					LayoutOrder = 4,
				}),
				Line = creature and def and e(Common.Text, {
					Text = t("rarity." .. def.Rarity) .. "  ·  " .. string.format(
						t("inventory.level"),
						creature.Level
					) .. (if creature.Nova then "  ·  " .. t("rarity.nova") else ""),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Tiny + 1,
					Color = Theme.Colors.CreamMuted,
					Size = UDim2.new(1, 0, 0, 20),
					LayoutOrder = 5,
				}),
				Abilities = e(React.Fragment, nil, abilities),
				Origin = creature and e(Common.Text, {
					Text = t("origin." .. creature.Origin),
					TextSize = Theme.TextSize.Tiny,
					Color = Theme.Colors.CreamMuted,
					Size = UDim2.new(1, 0, 0, 18),
					LayoutOrder = 20,
				}),
				Buttons = creature and current and e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 62),
					LayoutOrder = 30,
				}, {
					Equip = e(Button, {
						Text = if equipped
							then t("inventory.unequip")
							elseif choosing then t("common.back")
							else t("inventory.equip"),
						Variant = if equipped or choosing then "Secondary" else "Primary",
						TextSize = Theme.TextSize.Small + 2,
						Size = UDim2.new(0.58, -4, 0, 56),
						OnActivated = function()
							if equipped then
								CreatureController.unequip(current)
							elseif choosing then
								setChoosing(false)
							elseif freeSlot then
								CreatureController.equip(current)
							else
								-- alle Plätze belegt: einen zum Ersetzen wählen
								setChoosing(true)
							end
						end,
					}),
					Lock = e(Button, {
						Text = if creature.Locked then t("inventory.unlock") else t("inventory.lock"),
						Icon = "Lock",
						Variant = "Secondary",
						TextSize = Theme.TextSize.Tiny + 1,
						Size = UDim2.new(0.42, -4, 0, 56),
						Position = UDim2.fromScale(1, 0),
						AnchorPoint = Vector2.new(1, 0),
						OnActivated = function()
							CreatureController.setLocked(current, not creature.Locked)
						end,
					}),
				}),
				LockHint = creature and creature.Locked and e(Common.Text, {
					Text = t("inventory.lockHint"),
					TextSize = Theme.TextSize.Tiny,
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Auto = true,
					Size = UDim2.new(1, 0, 0, 18),
					LayoutOrder = 31,
				}),
				Nothing = not creature and e(Common.Text, {
					Text = t("inventory.emptyHint"),
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Size = UDim2.new(1, 0, 0, 120),
					LayoutOrder = 3,
				}),
			}),
		}),
	})
end

return InventoryMenu
