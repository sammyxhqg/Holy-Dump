--!strict
-- HUD auf einer Himmelsinsel (liegt über dem Lobby-HUD, solange man auf einer Insel steht):
--   oben in der Mitte: wessen Insel, Stufe, Likes
--   unten in der Mitte: die Knöpfe – auf der eigenen Insel Einsammeln, Bauen, Ausbauen,
--     Besuchen, Zurück; auf einer fremden Gefällt mir, Besuchen, Zurück
--   darüber ein Hinweis, wenn ein Sockel oder das Sternenstaub-Glas in der Nähe ist
--   im Bau-Modus: der Katalog (Reiter + Karten) bzw. die drei Knöpfe für das getragene
--     Objekt (Drehen, Abstellen, Abbrechen) – groß genug für den Daumen
-- Alle Knöpfe schicken nur Wünsche; der Server (IslandService) entscheidet.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Config = require(Shared.Config.Island)
local Deco = require(Shared.Config.IslandDeco)
local IslandCore = require(Shared.Gameplay.IslandCore)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local Button = require(Shared.UI.Components.Button)
local Common = require(Shared.UI.Screens.Collection.Common)
local Label = require(Shared.UI.Components.Label)
local ModelView = require(Shared.UI.Components.ModelView)
local Plaque = require(Shared.UI.Components.Plaque)
local Pressable = require(Shared.UI.Components.Pressable)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)
local useViewport = require(Shared.UI.Hooks.useViewport)

local IslandController = require(script.Parent.Parent.Parent.Parent.Controllers.IslandController)

local e = React.createElement

local BAR_HEIGHT = 64
local MAIN_WIDTH = 650 -- breiteste Knopfleiste
local CATALOG_WIDTH = 760
local TOUCH_RESERVE = 400 -- Platz für Stick (links) und Sprung-Knöpfe (rechts) auf dem Handy
local CARD = Vector2.new(104, 128)
local PROMPT_ACTION = "SF_IslePrompt"
local BUILD_ACTIONS = { "SF_IsleRotate", "SF_IslePlace", "SF_IsleCancel" }

local function thousands(value: number): string
	local text = string.reverse((string.gsub(string.reverse(tostring(math.floor(value))), "(%d%d%d)", "%1.")))
	return (string.gsub(text, "^%.", ""))
end

-- Sternenstaub, der gerade bereitliegt (zählt sichtbar weiter)
local function usePending(): number
	local value, setValue = React.useState(IslandController.pending())
	React.useEffect(function()
		local alive = true
		task.spawn(function()
			while alive do
				setValue(math.floor(IslandController.pending()))
				task.wait(1)
			end
		end)
		return function()
			alive = false
		end
	end, {})
	return value
end

local function Bar(props: { Width: number, Order: number?, children: any })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(props.Width, BAR_HEIGHT),
		LayoutOrder = props.Order or 10,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, Theme.Spacing.S),
		}),
		Items = e(React.Fragment, nil, props.children),
	})
end

-- Karte eines Deko-Objekts im Katalog
local function DecoCard(props: {
	Def: Deco.DecoDef,
	Locked: boolean,
	Affordable: boolean,
	LayoutOrder: number,
	OnActivated: () -> (),
})
	local t = useApp.useLocale()
	local press = Pressable.usePressable({ OnActivated = props.OnActivated })
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = if press.hovered then 0 else 0.2,
		Size = UDim2.fromOffset(CARD.X, CARD.Y),
		LayoutOrder = props.LayoutOrder,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 14) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected then Theme.Colors.Cream else Theme.Colors.Brass,
			Thickness = if press.selected then 3 else 1.5,
			Transparency = if press.selected then 0 else 0.5,
		}),
		Scale = e("UIScale", { Scale = press.scale }),
		View = e(ModelView, {
			Folder = "IslandDeco",
			Name = props.Def.Model or props.Def.Id,
			Size = UDim2.new(1, -8, 0, 74),
			Position = UDim2.fromOffset(4, 4),
		}),
		Name = e(Label, {
			Text = t("deco." .. props.Def.Id),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Cream,
			TextTransparency = if props.Locked then 0.5 else 0,
			Wrapped = true,
			Size = UDim2.new(1, -8, 0, 26),
			Position = UDim2.fromOffset(4, 78),
		}),
		Price = e(Label, {
			Text = if props.Locked
				then string.format(t("island.build.level"), props.Def.Level or 1)
				else thousands(props.Def.Price),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if props.Locked
				then Theme.Colors.CreamMuted
				elseif props.Affordable then Theme.Colors.Star
				else Theme.Colors.Danger,
			Size = UDim2.new(1, 0, 0, 20),
			Position = UDim2.new(0, 0, 1, -22),
		}),
	})
end

-- Katalog im Bau-Modus
local function Catalog(props: { Own: IslandController.Own, Stardust: number })
	local t = useApp.useLocale()
	local category, setCategory = React.useState("Light")

	local chips: { [string]: any } = {}
	for index, id in Deco.Categories do
		chips[id] = e(Common.Chip, {
			Text = t("island.category." .. id),
			Active = category == id,
			Color = Theme.Colors.Mint,
			LayoutOrder = index,
			OnActivated = function()
				setCategory(id)
			end,
		})
	end

	local cards: { [string]: any } = {}
	local count = 0
	for _, def in Deco.List do
		-- besondere Deko (Sternenpass, Shop) steht erst im Katalog, wenn sie freigeschaltet ist
		if def.Category == category and (not def.Exclusive or props.Own.Unlocked[def.Id]) then
			count += 1
			local locked = (def.Level or 1) > props.Own.Level
			cards[def.Id] = e(DecoCard, {
				Def = def,
				Locked = locked,
				Affordable = props.Stardust >= def.Price,
				LayoutOrder = count,
				OnActivated = function()
					if not locked then
						IslandController.carryNew(def.Id)
					end
				end,
			})
		end
	end

	local limit = props.Own.DecoLimit or Config.Levels[props.Own.Level].DecoLimit
	local placed = 0
	for _ in props.Own.Deco do
		placed += 1
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CATALOG_WIDTH, 224),
		LayoutOrder = 10,
	}, {
		Plaque = e(Plaque, { Radius = 22 }),
		Chips = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -150, 0, 40),
			Position = UDim2.fromOffset(16, 12),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
			}),
			Items = e(React.Fragment, nil, chips),
		}),
		Count = e(Label, {
			Text = string.format(t("island.build.count"), placed, limit),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if placed >= limit then Theme.Colors.Danger else Theme.Colors.CreamMuted,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(130, 40),
			Position = UDim2.new(1, -16, 0, 12),
			AnchorPoint = Vector2.new(1, 0),
		}),
		Cards = e("ScrollingFrame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.new(1, -32, 0, CARD.Y + 14),
			Position = UDim2.fromOffset(16, 62),
			CanvasSize = UDim2.fromOffset(count * (CARD.X + 8), 0),
			ScrollingDirection = Enum.ScrollingDirection.X,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.Colors.Brass,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Items = e(React.Fragment, nil, cards),
		}),
	})
end

-- Kleiner Hinweis über der Leiste ("Sockel 2 – Sternwesen wählen")
local function Prompt(props: { Text: string, ButtonText: string, OnActivated: () -> () })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(460, 60),
		LayoutOrder = 5,
	}, {
		Plaque = e(Plaque, { Radius = 28 }),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -220, 1, 0),
			Position = UDim2.fromOffset(22, 0),
		}),
		Go = e(Button, {
			Text = props.ButtonText,
			Variant = "Primary",
			TextSize = Theme.TextSize.Tiny + 2,
			Size = UDim2.fromOffset(180, 44),
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			OnActivated = props.OnActivated,
		}),
	})
end

local function IslandHUD()
	local t = useApp.useLocale()
	local island: IslandController.State = useStore(IslandController.Store, function(state)
		return state
	end)
	local modal = useApp.useAppState(function(state)
		return state.modal
	end)
	local touch = useApp.useAppState(function(state)
		return state.input == "Touch"
	end)
	local canvas = useViewport.useCanvasSize()
	local stardust, setStardust = React.useState(Players.LocalPlayer:GetAttribute("Stardust") or 0)
	local pending = usePending()
	local armed, setArmed = React.useState(false)
	local viewing = island.viewing
	local shown = useMotion.useAnimatedValue(if viewing then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local player = Players.LocalPlayer
		local connection = player:GetAttributeChangedSignal("Stardust"):Connect(function()
			setStardust(player:GetAttribute("Stardust") or 0)
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	-- "Ausbauen" entschärft sich nach ein paar Sekunden wieder
	React.useEffect(function()
		if not armed then
			return
		end
		local thread = task.delay(4, setArmed, false)
		return function()
			-- (wie überall: der Faden kann schon gelaufen sein bzw. gerade laufen)
			pcall(task.cancel, thread)
		end
	end, { armed })

	local own = island.own
	local mine = viewing ~= nil and viewing.Owner == Players.LocalPlayer.UserId and not viewing.Guest
	local carry = island.carry
	local nearPedestal, nearJar = island.nearPedestal, island.nearJar

	-- Tasten: E/X für den Hinweis, im Bau-Modus R/Y drehen, F/A abstellen, Q/B abbrechen
	React.useEffect(function()
		local function openPedestal()
			AppStore:set({ modal = "IslePedestal" })
		end
		local prompt = mine and modal == nil and not island.building and (nearPedestal ~= nil or nearJar)
		if prompt then
			ContextActionService:BindAction(PROMPT_ACTION, function(_, inputState)
				if inputState == Enum.UserInputState.Begin then
					if nearPedestal then
						openPedestal()
					else
						IslandController.collect()
					end
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
		end
		if carry and modal == nil then
			local function bind(name: string, run: () -> (), ...: Enum.KeyCode)
				ContextActionService:BindAction(name, function(_, inputState)
					if inputState == Enum.UserInputState.Begin then
						run()
					end
					return Enum.ContextActionResult.Sink
				end, false, ...)
			end
			bind(BUILD_ACTIONS[1], IslandController.rotateCarry, Enum.KeyCode.R, Enum.KeyCode.ButtonY)
			bind(BUILD_ACTIONS[2], IslandController.placeCarry, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
			bind(BUILD_ACTIONS[3], IslandController.dropCarry, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
		end
		return function()
			ContextActionService:UnbindAction(PROMPT_ACTION)
			for _, name in BUILD_ACTIONS do
				ContextActionService:UnbindAction(name)
			end
		end
	end, { mine, modal, island.building, nearPedestal, nearJar, carry ~= nil } :: { any })

	if not viewing then
		return nil
	end

	-- Die untere Leiste darf weder Stick noch Sprung-Knöpfe überdecken (Handy, vor allem im
	-- Hochformat-nahen 4:3): passt sie nicht in die freie Mitte, wird sie kleiner.
	local widest = if island.building and not carry then CATALOG_WIDTH else MAIN_WIDTH
	local free = canvas.X - (if touch then TOUCH_RESERVE else Theme.Spacing.L * 2)
	local fit = math.clamp(free / widest, 0.7, 1)

	local liked = own ~= nil and table.find(own.Liked, tostring(viewing.Owner)) ~= nil
	local upgradeCost = if own then IslandCore.upgradeCost({ Level = own.Level } :: any) else nil

	local bottom: { [string]: any } = {}
	if island.building and own then
		if carry then
			local def = Deco.ById[carry.Kind]
			bottom.Carry = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(540, 46),
				LayoutOrder = 5,
			}, {
				Plaque = e(Plaque, { Radius = 22 }),
				Text = e(Label, {
					Text = t("deco." .. carry.Kind)
						.. (if carry.Id
							then ""
							else "  ·  " .. thousands(def.Price) .. " " .. t("hud.stardust"))
						.. (if carry.Valid then "" else "  ·  " .. t("island.build.invalid")),
					Font = Theme.Fonts.BodyBold,
					TextSize = Theme.TextSize.Small,
					TextColor3 = if carry.Valid then Theme.Colors.Cream else Theme.Colors.Danger,
					Size = UDim2.fromScale(1, 1),
				}),
			})
			bottom.Bar = e(Bar, { Width = 540 }, {
				Rotate = e(Button, {
					Text = t("island.build.rotate"),
					Icon = "Restart",
					Variant = "Secondary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(150, BAR_HEIGHT),
					LayoutOrder = 1,
					OnActivated = IslandController.rotateCarry,
				}),
				Place = e(Button, {
					Text = t(if carry.Id then "island.build.set" else "island.build.buy"),
					Variant = "Primary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(220, BAR_HEIGHT),
					LayoutOrder = 2,
					Disabled = not carry.Valid,
					OnActivated = IslandController.placeCarry,
				}),
				Cancel = e(Button, {
					Text = t("island.build.cancel"),
					Icon = "Close",
					Variant = "Secondary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(150, BAR_HEIGHT),
					LayoutOrder = 3,
					OnActivated = IslandController.dropCarry,
				}),
			})
		else
			local near = island.nearDeco
			local placed = near and own.Deco[near]
			if near and placed then
				local def = Deco.ById[placed.K]
				bottom.NearName = e(Label, {
					Text = t("deco." .. placed.K),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.Cream,
					Stroke = Theme.Colors.Outline,
					Size = UDim2.fromOffset(460, 30),
					LayoutOrder = 3,
				})
				bottom.Near = e(Bar, { Width = 460, Order = 4 }, {
					Take = e(Button, {
						Text = t("island.build.take"),
						Variant = "Primary",
						TextSize = Theme.TextSize.Small,
						Size = UDim2.fromOffset(200, 54),
						LayoutOrder = 2,
						OnActivated = function()
							IslandController.carryPlaced(near)
						end,
					}),
					Remove = e(Button, {
						Text = string.format(
							t("island.build.remove"),
							thousands(if def then math.floor(def.Price * Config.Refund) else 0)
						),
						Variant = "Secondary",
						TextSize = Theme.TextSize.Tiny + 2,
						Size = UDim2.fromOffset(230, 54),
						LayoutOrder = 3,
						OnActivated = function()
							IslandController.removeDeco(near)
						end,
					}),
				})
			end
			bottom.Catalog = e(Catalog, { Own = own, Stardust = stardust })
			bottom.Done = e(Bar, { Width = 480, Order = 12 }, {
				Upgrade = upgradeCost and e(Button, {
					Text = if armed
						then t("settings.dev.reset.confirm")
						else string.format(t("island.upgrade"), thousands(upgradeCost)),
					Variant = "Secondary",
					TextSize = Theme.TextSize.Tiny + 2,
					Size = UDim2.fromOffset(240, 54),
					LayoutOrder = 1,
					Disabled = stardust < upgradeCost,
					OnActivated = function()
						if armed then
							setArmed(false)
							IslandController.upgrade()
						else
							setArmed(true)
						end
					end,
				}),
				Done = e(Button, {
					Text = t("island.build.done"),
					Variant = "Primary",
					TextSize = Theme.TextSize.Small,
					Size = UDim2.fromOffset(200, 54),
					LayoutOrder = 2,
					OnActivated = IslandController.stopBuilding,
				}),
			})
		end
	elseif mine and own then
		if nearPedestal then
			bottom.Prompt = e(Prompt, {
				Text = string.format(t("island.pedestal.prompt"), nearPedestal),
				ButtonText = t("island.pedestal.choose"),
				OnActivated = function()
					AppStore:set({ modal = "IslePedestal" })
				end,
			})
		elseif nearJar and pending >= Config.CollectMin then
			bottom.Prompt = e(Prompt, {
				Text = string.format(t("island.jar.prompt"), thousands(pending)),
				ButtonText = t("island.collect"),
				OnActivated = IslandController.collect,
			})
		end
		bottom.Bar = e(Bar, { Width = MAIN_WIDTH }, {
			Collect = e(Button, {
				Text = t("island.collect") .. "  +" .. thousands(pending),
				Icon = "Stardust",
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(230, BAR_HEIGHT),
				LayoutOrder = 1,
				Disabled = pending < Config.CollectMin,
				OnActivated = IslandController.collect,
			}),
			Build = e(Button, {
				Text = t("island.build"),
				Icon = "Hammer",
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(130, BAR_HEIGHT),
				LayoutOrder = 2,
				OnActivated = IslandController.startBuilding,
			}),
			Visit = e(Button, {
				Text = t("island.visit"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(120, BAR_HEIGHT),
				LayoutOrder = 4,
				OnActivated = function()
					AppStore:set({ modal = "IsleVisit" })
				end,
			}),
			Back = e(Button, {
				Text = t("island.back"),
				Icon = "Home",
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(130, BAR_HEIGHT),
				LayoutOrder = 5,
				OnActivated = IslandController.leave,
			}),
		})
	else
		bottom.Bar = e(Bar, { Width = 540 }, {
			Like = e(Button, {
				Text = if liked then t("island.liked.done") else t("island.like"),
				Icon = "Heart",
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(230, BAR_HEIGHT),
				LayoutOrder = 1,
				Disabled = liked,
				OnActivated = IslandController.like,
			}),
			Visit = e(Button, {
				Text = t("island.visit"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(130, BAR_HEIGHT),
				LayoutOrder = 2,
				OnActivated = function()
					AppStore:set({ modal = "IsleVisit" })
				end,
			}),
			Back = e(Button, {
				Text = t("island.back"),
				Icon = "Home",
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(140, BAR_HEIGHT),
				LayoutOrder = 3,
				OnActivated = IslandController.leave,
			}),
		})
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Title = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(440, 52),
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0, Theme.Spacing.M + (value - 1) * 120)
			end),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Plaque = e(Plaque, { Radius = 26 }),
			Text = e(Label, {
				Text = (if mine then t("island.mine") else string.format(t("island.of"), viewing.OwnerName))
					.. "  ·  "
					.. string.format(t("island.level"), viewing.Level)
					.. "  ·  "
					.. string.format(t(Locale.countKey("island.likes", viewing.Likes)), viewing.Likes),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.BrassLight,
				Size = UDim2.fromScale(1, 1),
			}),
		}),
		Bottom = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 1, -Theme.Spacing.M + (1 - value) * 320)
			end),
			AnchorPoint = Vector2.new(0.5, 1),
		}, {
			Fit = e("UIScale", { Scale = fit }),
			Layout = e("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, Theme.Spacing.S),
			}),
			Items = e(React.Fragment, nil, bottom),
		}),
	})
end

return IslandHUD
