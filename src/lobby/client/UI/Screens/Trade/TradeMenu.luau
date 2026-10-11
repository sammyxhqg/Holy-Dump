--!strict
-- Trading-Platz. Ohne laufenden Tausch: Spieler in der Sternwarte anfragen, Anfragen
-- annehmen, Verlauf ansehen. Mit Tausch: beide Angebote nebeneinander, darunter das
-- eigene Inventar zum Hineinlegen. Zwei Schritte bis zum Tausch (Bereit -> Bestätigen ->
-- Countdown); jede Änderung setzt beide zurück. Alles Entscheidende prüft der Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Trading = require(ReplicatedStorage.Shared.Config.Trading)

local Avatar = require(ReplicatedStorage.Shared.UI.Components.Avatar)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local Common = require(ReplicatedStorage.Shared.UI.Screens.Collection.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)
local Toggle = require(ReplicatedStorage.Shared.UI.Components.Toggle)
local TradeController = require(script.Parent.Parent.Parent.Parent.Controllers.TradeController)
local VirtualGrid = require(ReplicatedStorage.Shared.UI.Components.VirtualGrid)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)

local e = React.createElement

local SIDE = 330
local SLOT = 70
local CELL = Vector2.new(78, 78)
local PER_ROW = Trading.MaxOffer / 2

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

type Translate = (key: string) -> string

-- Andere Spieler auf diesem Server
local function useOthers(): { Player }
	local list, setList = React.useState({} :: { Player })
	React.useEffect(function()
		local function refresh()
			local others = {}
			for _, player in Players:GetPlayers() do
				if player ~= Players.LocalPlayer then
					table.insert(others, player)
				end
			end
			table.sort(others, function(a: Player, b: Player)
				return a.DisplayName < b.DisplayName
			end)
			setList(others)
		end
		refresh()
		local added = Players.PlayerAdded:Connect(refresh)
		local removed = Players.PlayerRemoving:Connect(function()
			task.defer(refresh)
		end)
		return function()
			added:Disconnect()
			removed:Disconnect()
		end
	end, {})
	return list
end

local names: { [number]: string } = {}

-- Anzeigename zu einer UserId (für den Verlauf; wird einmal nachgeschlagen)
local function useNames(ids: { number }): { [number]: string }
	local _, bump = React.useState(0)
	React.useEffect(function()
		local alive = true
		for _, id in ids do
			if names[id] == nil then
				names[id] = ""
				task.spawn(function()
					local ok, name = pcall(Players.GetNameFromUserIdAsync, Players, id)
					names[id] = if ok and type(name) == "string" then name else "?"
					if alive then
						bump(function(value: number)
							return value + 1
						end)
					end
				end)
			end
		end
		return function()
			alive = false
		end
	end, { table.concat(ids, ",") })
	return names
end

local function describe(t: Translate, list: { { Kind: string, Level: number, Nova: boolean? } }): string
	if #list == 0 then
		return t("trade.nothing")
	end
	local parts = {}
	for _, item in list do
		local text = t("creature." .. item.Kind .. ".name")
		if item.Level > 1 then
			text ..= " Lv " .. item.Level
		end
		if item.Nova then
			text ..= " (" .. t("rarity.nova") .. ")"
		end
		table.insert(parts, text)
	end
	return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- Ohne Tausch: Spieler, Anfragen, Verlauf
---------------------------------------------------------------------------

local function PersonRow(props: {
	UserId: number,
	Name: string,
	Order: number,
	Note: string?,
	Primary: string?,
	OnPrimary: (() -> ())?,
	Secondary: string?,
	OnSecondary: (() -> ())?,
	Highlight: boolean?,
	AutoSelect: boolean?,
})
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = if props.Highlight then 0 else 0.3,
		Size = UDim2.new(1, 0, 0, 68),
		LayoutOrder = props.Order,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
		Rim = e("UIStroke", {
			Color = if props.Highlight then Theme.Colors.Mint else Theme.Colors.Brass,
			Thickness = if props.Highlight then 2 else 1.5,
			Transparency = if props.Highlight then 0 else 0.7,
		}),
		Avatar = e(Avatar, {
			UserId = props.UserId,
			Size = 50,
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
		}),
		Name = e(Common.Text, {
			Text = props.Name,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 1,
			Left = true,
			Size = UDim2.new(1, -330, 0, 26),
			Position = UDim2.fromOffset(70, if props.Note then 10 else 21),
		}),
		Note = props.Note and e(Common.Text, {
			Text = props.Note,
			TextSize = Theme.TextSize.Tiny,
			Color = Theme.Colors.CreamMuted,
			Left = true,
			Size = UDim2.new(1, -330, 0, 18),
			Position = UDim2.fromOffset(70, 38),
		}),
		Secondary = props.Secondary and props.OnSecondary and e(Button, {
			Text = props.Secondary,
			Variant = "Secondary",
			TextSize = Theme.TextSize.Tiny + 2,
			Size = UDim2.fromOffset(118, 50),
			Position = UDim2.new(1, -138, 0.5, -3),
			AnchorPoint = Vector2.new(1, 0.5),
			OnActivated = props.OnSecondary,
		}),
		Primary = props.Primary and e(Button, {
			Text = props.Primary,
			Variant = "Primary",
			TextSize = Theme.TextSize.Tiny + 2,
			Size = UDim2.fromOffset(124, 50),
			Position = UDim2.new(1, -8, 0.5, -3),
			AnchorPoint = Vector2.new(1, 0.5),
			Disabled = props.OnPrimary == nil,
			AutoSelect = props.AutoSelect,
			OnActivated = props.OnPrimary or function() end,
		}),
	})
end

local function Lobby(props: {
	t: Translate,
	Trade: TradeController.TradeState,
	Collection: CreatureController.CreatureState,
})
	local t = props.t
	local others = useOthers()
	local allowed = useApp.useSetting(Trading.SettingId) ~= false
	local unlocked = props.Collection.tradeUnlocked

	local partners = {}
	for _, entry in props.Collection.trades do
		if not table.find(partners, entry.With) then
			table.insert(partners, entry.With)
		end
	end
	local known = useNames(partners)

	local rows: { [string]: any } = {}
	for index, person in props.Trade.incoming do
		rows["In" .. person.UserId] = e(PersonRow, {
			UserId = person.UserId,
			Name = person.Name,
			Order = index,
			Note = t("trade.request.wants"),
			Highlight = true,
			Primary = t("trade.accept"),
			OnPrimary = function()
				TradeController.accept(person.UserId)
			end,
			Secondary = t("trade.decline"),
			OnSecondary = function()
				TradeController.decline(person.UserId)
			end,
			AutoSelect = index == 1,
		})
	end
	local outgoing = props.Trade.outgoing
	for index, player in others do
		local asked = outgoing ~= nil and outgoing.UserId == player.UserId
		local pending = false
		for _, person in props.Trade.incoming do
			pending = pending or person.UserId == player.UserId
		end
		if not pending then
			rows["P" .. player.UserId] = e(PersonRow, {
				UserId = player.UserId,
				Name = player.DisplayName,
				Order = 100 + index,
				Note = if asked then t("trade.request.sent") else nil,
				Primary = if asked then t("trade.request.waiting") else t("trade.request.button"),
				OnPrimary = if unlocked and outgoing == nil
					then function()
						TradeController.request(player.UserId)
					end
					else nil,
				AutoSelect = index == 1 and #props.Trade.incoming == 0,
			})
		end
	end

	local history: { [string]: any } = {}
	for index, entry in props.Collection.trades do
		local name = known[entry.With]
		history[entry.Id] = e(Common.Text, {
			Text = string.format(
				t("trade.history.entry"),
				if name and name ~= "" then name else "…",
				describe(t, entry.Gave),
				describe(t, entry.Got)
			),
			TextSize = Theme.TextSize.Tiny,
			Color = Theme.Colors.Cream,
			Left = true,
			Wrapped = true,
			Auto = true,
			RichText = true,
			Size = UDim2.new(1, 0, 0, 18),
			LayoutOrder = index,
		})
	end

	local result = props.Trade.result
	local minutes = math.ceil(props.Collection.tradeAfter / 60)

	return e(React.Fragment, nil, {
		Left = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(SIDE + Theme.Spacing.M), 1, 0),
		}, {
			Result = result and e("Frame", {
				BackgroundColor3 = if result.Success then Theme.Colors.Mint else Theme.Colors.Coral,
				Size = UDim2.new(1, 0, 0, 40),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
				Text = e(Common.Text, {
					Text = t("trade.closed." .. result.Reason),
					Font = Theme.Fonts.BodyBold,
					Color = Theme.Colors.TextDark,
					Size = UDim2.fromScale(1, 1),
				}),
			}),
			Title = e(Common.Text, {
				Text = if unlocked then t("trade.players") else string.format(t("trade.locked"), minutes),
				Font = Theme.Fonts.Display,
				Color = if unlocked then Theme.Colors.Brass else Theme.Colors.Coral,
				Wrapped = true,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.fromOffset(0, if result then 46 else 0),
			}),
			List = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, if result then -82 else -36),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
			}, {
				Empty = next(rows) == nil and e(Common.Text, {
					Text = t("trade.alone"),
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Size = UDim2.new(1, -40, 1, 0),
					Position = UDim2.fromOffset(20, 0),
				}),
				Scroll = e("ScrollingFrame", {
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Size = UDim2.new(1, -8, 1, -8),
					Position = UDim2.fromOffset(4, 4),
					CanvasSize = UDim2.new(),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ScrollingDirection = Enum.ScrollingDirection.Y,
					ScrollBarThickness = 4,
					ScrollBarImageColor3 = Theme.Colors.Brass,
					Selectable = false,
				}, {
					Layout = e("UIListLayout", {
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, 6),
					}),
					Padding = e("UIPadding", {
						PaddingLeft = UDim.new(0, 4),
						PaddingRight = UDim.new(0, 8),
						PaddingTop = UDim.new(0, 4),
						PaddingBottom = UDim.new(0, 4),
					}),
					Rows = e(React.Fragment, nil, rows),
				}),
			}),
		}),

		Side = e(Common.Well, {
			Size = UDim2.new(0, SIDE, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = Theme.Colors.Mint,
		}, {
			Rules = e(Common.Text, {
				Text = t("trade.rules"),
				TextSize = Theme.TextSize.Tiny + 1,
				Color = Theme.Colors.StarPale,
				Left = true,
				Wrapped = true,
				Size = UDim2.new(1, -24, 0, 132),
				Position = UDim2.fromOffset(12, 8),
			}),
			AllowLabel = e(Common.Text, {
				Text = t("settings.tradeRequests"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 2,
				Left = true,
				Size = UDim2.new(1, -150, 0, 36),
				Position = UDim2.fromOffset(12, 144),
			}),
			Allow = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(130, 36),
				Position = UDim2.new(1, -10, 0, 144),
				AnchorPoint = Vector2.new(1, 0),
			}, {
				Layout = e("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Right }),
				Toggle = e(Toggle, {
					Value = allowed,
					OnLabel = t("settings.on"),
					OffLabel = t("settings.off"),
					OnChange = function(value: boolean)
						SettingsStore.set(Trading.SettingId, value)
					end,
				}),
			}),
			HistoryTitle = e(Common.Text, {
				Text = t("trade.history"),
				Font = Theme.Fonts.Display,
				Color = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 28),
				Position = UDim2.fromOffset(0, 188),
			}),
			History = e("ScrollingFrame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Size = UDim2.new(1, -16, 1, -226),
				Position = UDim2.fromOffset(10, 218),
				CanvasSize = UDim2.new(),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ScrollingDirection = Enum.ScrollingDirection.Y,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = Theme.Colors.Brass,
				Selectable = false,
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 8),
				}),
				Padding = e("UIPadding", { PaddingRight = UDim.new(0, 8) }),
				Empty = #props.Collection.trades == 0 and e(Common.Text, {
					Text = t("trade.history.empty"),
					TextSize = Theme.TextSize.Tiny + 1,
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Size = UDim2.new(1, 0, 0, 40),
				}),
				Rows = e(React.Fragment, nil, history),
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Laufender Tausch
---------------------------------------------------------------------------

local function StatusChip(props: { Text: string, Color: Color3 })
	return e("Frame", {
		BackgroundColor3 = props.Color,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = UDim2.new(1, -8, 0, 6),
		AnchorPoint = Vector2.new(1, 0),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 11) }),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.Heavy,
			TextSize = 13,
			TextColor3 = Theme.Colors.TextDark,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
		}),
	})
end

-- Eine Seite des Tauschs: acht Plätze
local function OfferPanel(props: {
	Title: string,
	Items: { TradeController.Offered },
	Status: string?,
	StatusColor: Color3?,
	Flash: boolean?,
	FlashText: string?,
	Position: UDim2,
	AnchorPoint: Vector2?,
	OnRemove: ((uuid: string) -> ())?,
})
	local cells: { [string]: any } = {}
	for index = 1, Trading.MaxOffer do
		local item = props.Items[index]
		cells["S" .. index] = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.5,
			Size = UDim2.fromOffset(SLOT, SLOT),
			LayoutOrder = index,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.M) }),
			Cell = item and e(CreatureCell, {
				key = item.Uuid,
				Kind = item.Kind,
				Level = item.Level,
				Nova = item.Nova,
				OnActivated = if props.OnRemove
					then function()
						(props.OnRemove :: any)(item.Uuid)
					end
					else nil,
			}),
		})
	end
	return e(Common.Well, {
		Size = UDim2.new(0.5, -4, 1, 0),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		Color = if props.Flash then Theme.Colors.Coral else props.StatusColor,
	}, {
		Title = e(Common.Text, {
			Text = if props.Flash and props.FlashText then props.FlashText else props.Title,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			Color = if props.Flash then Theme.Colors.Coral else Theme.Colors.Brass,
			Left = true,
			Size = UDim2.new(1, -130, 0, 26),
			Position = UDim2.fromOffset(12, 4),
		}),
		Status = props.Status and e(StatusChip, {
			Text = props.Status,
			Color = props.StatusColor or Theme.Colors.Mint,
		}),
		Slots = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 1, -34),
			Position = UDim2.fromOffset(0, 32),
		}, {
			Layout = e("UIGridLayout", {
				CellSize = UDim2.fromOffset(SLOT, SLOT),
				CellPadding = UDim2.fromOffset(6, 6),
				FillDirectionMaxCells = PER_ROW,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Cells = e(React.Fragment, nil, cells),
		}),
	})
end

local function Countdown(props: { Until: number, Text: string })
	local clock = useMotion.useClock()
	return e(Label, {
		Text = clock:map(function()
			local left = math.max(0, math.ceil(props.Until - workspace:GetServerTimeNow()))
			return string.format(props.Text, left)
		end),
		Font = Theme.Fonts.Title,
		TextSize = Theme.TextSize.H2,
		TextColor3 = Theme.Colors.Star,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 2,
	})
end

local function Session(props: {
	t: Translate,
	Session: TradeController.Session,
	Collection: CreatureController.CreatureState,
})
	local t = props.t
	local session = props.Session
	local state = props.Collection
	local mine, theirs = session.Mine, session.Theirs
	local partner = session.Partner.Name

	-- "Angebot geändert": ein paar Sekunden lang hervorheben
	local flash, setFlash = React.useState(false)
	React.useEffect(function()
		if session.ChangedBy ~= session.Partner.UserId then
			setFlash(false)
			return
		end
		setFlash(true)
		local thread = task.delay(Trading.ChangeLock + 2, function()
			setFlash(false)
		end)
		return function()
			pcall(task.cancel, thread)
		end
	end, { session.ChangedAt, session.ChangedBy } :: { any })

	local function name(kind: string): string
		return t("creature." .. kind .. ".name")
	end
	local entries = React.useMemo(function()
		return Common.entries(state.creatures, "Rarity", name)
	end, { state.creatures, t } :: { any })

	local myItems: { TradeController.Offered } = {}
	for _, uuid in mine.Offer do
		local creature = state.creatures[uuid]
		if creature then
			table.insert(
				myItems,
				{ Uuid = uuid, Kind = creature.Kind, Level = creature.Level, Nova = creature.Nova == true }
			)
		end
	end

	local frozen = session.Executing == true or session.CountdownEnd ~= nil
	local function toggle(uuid: string)
		if frozen then
			return
		end
		local offer = table.clone(mine.Offer)
		local index = table.find(offer, uuid)
		if index then
			table.remove(offer, index)
		elseif #offer < Trading.MaxOffer then
			table.insert(offer, uuid)
		else
			return
		end
		TradeController.setOffer(offer)
	end

	local function status(side: { Ready: boolean, Confirmed: boolean }): (string?, Color3?)
		if side.Confirmed then
			return t("trade.status.confirmed"), Theme.Colors.Star
		elseif side.Ready then
			return t("trade.status.ready"), Theme.Colors.Mint
		end
		return nil, nil
	end
	local myStatus, myColor = status(mine)
	local theirStatus, theirColor = status(theirs)

	local warnings: { [string]: any } = {}
	for index, warning in session.Warnings do
		warnings[warning] = e(Common.Text, {
			Text = "! " .. t("trade.warning." .. warning),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			Color = Theme.Colors.Danger,
			Wrapped = true,
			Auto = true,
			Size = UDim2.new(1, 0, 0, 18),
			LayoutOrder = 10 + index,
		})
	end

	-- Schritt und Knopf
	local both = mine.Ready and theirs.Ready
	local headline: string
	local primary: string? = nil
	local onPrimary: (() -> ())? = nil
	local back = false
	if session.Executing then
		headline = t("trade.step.executing")
	elseif session.CountdownEnd then
		headline = ""
	elseif not mine.Ready then
		headline = t("trade.step.offer")
		primary = t("trade.ready")
		if not flash then
			onPrimary = function()
				TradeController.setReady(true)
			end
		end
	elseif not both then
		headline = string.format(t("trade.step.waitReady"), partner)
		back = true
	elseif not mine.Confirmed then
		headline = t("trade.step.confirm")
		primary = t("trade.confirm")
		onPrimary = TradeController.confirm
		back = true
	else
		headline = string.format(t("trade.step.waitConfirm"), partner)
		back = true
	end

	return e(React.Fragment, nil, {
		Left = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -(SIDE - 50 + Theme.Spacing.M), 1, 0),
		}, {
			Offers = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 190),
			}, {
				Mine = e(OfferPanel, {
					Title = t("trade.youGive"),
					Items = myItems,
					Status = myStatus,
					StatusColor = myColor,
					Position = UDim2.fromScale(0, 0),
					OnRemove = if frozen then nil else toggle,
				}),
				Theirs = e(OfferPanel, {
					Title = string.format(t("trade.youGet"), partner),
					Items = theirs.Offer,
					Status = theirStatus,
					StatusColor = theirColor,
					Flash = flash,
					FlashText = t("trade.changed"),
					Position = UDim2.fromScale(1, 0),
					AnchorPoint = Vector2.new(1, 0),
				}),
			}),
			Inventory = e(Common.Well, {
				Size = UDim2.new(1, 0, 1, -198),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
			}, {
				Cells = e(VirtualGrid, {
					Count = #entries,
					Cell = CELL,
					KeyOf = function(index: number)
						return entries[index].Uuid
					end,
					Render = function(index: number)
						local entry = entries[index]
						local offered = table.find(mine.Offer, entry.Uuid) ~= nil
						local locked = entry.Creature.Locked == true
						return e(CreatureCell, {
							Kind = entry.Creature.Kind,
							Level = entry.Creature.Level,
							Nova = entry.Creature.Nova,
							Locked = locked,
							Slot = table.find(state.equipped, entry.Uuid),
							Selected = offered,
							Dimmed = locked or (frozen and not offered),
							AutoSelect = index == 1,
							OnActivated = if locked
								then nil
								else function()
									toggle(entry.Uuid)
								end,
						})
					end,
				}),
			}),
		}),

		Side = e(Common.Well, {
			Size = UDim2.new(0, SIDE - 50, 1, 0),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
			Color = Theme.Colors.Mint,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, 12),
				PaddingRight = UDim.new(0, 12),
				PaddingTop = UDim.new(0, 10),
				PaddingBottom = UDim.new(0, 10),
			}),
			Info = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 1, -136),
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 6),
				}),
				Headline = headline ~= "" and e(Common.Text, {
					Text = headline,
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					Color = Theme.Colors.Cream,
					Wrapped = true,
					Auto = true,
					Size = UDim2.new(1, 0, 0, 24),
					LayoutOrder = 1,
				}),
				Countdown = session.CountdownEnd and not session.Executing and e(Countdown, {
					Until = session.CountdownEnd,
					Text = t("trade.countdown"),
				}),
				Warnings = e(React.Fragment, nil, warnings),
				Final = e(Common.Text, {
					Text = t("trade.final"),
					TextSize = Theme.TextSize.Tiny,
					Color = Theme.Colors.CreamMuted,
					Wrapped = true,
					Auto = true,
					Size = UDim2.new(1, 0, 0, 18),
					LayoutOrder = 30,
				}),
			}),
			Primary = primary and e(Button, {
				Text = primary,
				Variant = "Primary",
				TextSize = Theme.TextSize.Small + 2,
				Size = UDim2.new(1, 0, 0, 60),
				Position = UDim2.new(0, 0, 1, -66),
				AnchorPoint = Vector2.new(0, 1),
				Disabled = onPrimary == nil,
				OnActivated = onPrimary or function() end,
			}),
			Back = back and not primary and not frozen and e(Button, {
				Text = t("trade.notReady"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 60),
				Position = UDim2.new(0, 0, 1, -66),
				AnchorPoint = Vector2.new(0, 1),
				OnActivated = function()
					TradeController.setReady(false)
				end,
			}),
			Cancel = not session.Executing and e(Button, {
				Text = t("trade.cancel"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.new(1, 0, 0, 56),
				Position = UDim2.fromScale(0, 1),
				AnchorPoint = Vector2.new(0, 1),
				OnActivated = TradeController.cancel,
			}),
		}),
	})
end

local function TradeMenu(props: Props)
	local t = useApp.useLocale()
	local trade: TradeController.TradeState = useStore(
		TradeController.Store,
		function(value: TradeController.TradeState)
			return value
		end
	)
	local collection: CreatureController.CreatureState = useStore(
		CreatureController.Store,
		function(value: CreatureController.CreatureState)
			return value
		end
	)
	local session = trade.session

	return e(Modal, {
		Visible = props.Visible,
		Title = t("trade.title"),
		Accent = Theme.Colors.Mint,
		Width = 1060,
		Height = 620,
		Scroll = false,
		Sticky = session ~= nil,
		OnClose = function()
			-- Schließen während eines Tauschs bricht ihn ab
			if session and not session.Executing then
				TradeController.cancel()
			end
			TradeController.clearResult()
			props.OnClose()
		end,
	}, {
		Session = session and e(Session, { t = t, Session = session, Collection = collection }),
		Lobby = not session and e(Lobby, { t = t, Trade = trade, Collection = collection }),
	})
end

return TradeMenu
