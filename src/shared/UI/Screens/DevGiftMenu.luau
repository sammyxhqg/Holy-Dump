--!strict
-- Entwickler: Geschenke verteilen (Einstellungen > Entwickler). Empfänger wählen – alle,
-- die gerade online sind, alle auf diesem Server, ein Spieler von hier oder ein Name –,
-- dann Sternenstaub, Kapseln oder ein Sternwesen. Der Knopf löst erst beim zweiten
-- Drücken aus. Geprüft und verteilt wird auf dem Server (DevService, Config.DevGifts).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Capsules = require(ReplicatedStorage.Shared.Config.Capsules)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local DevGifts = require(ReplicatedStorage.Shared.Config.DevGifts)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Common = require(script.Parent.Collection.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local DevController = require(ReplicatedStorage.Shared.Client.Controllers.DevController)
local MenuRows = require(ReplicatedStorage.Shared.UI.Components.MenuRows)
local Modal = require(ReplicatedStorage.Shared.UI.Components.Modal)
local Selector = require(ReplicatedStorage.Shared.UI.Components.Selector)
local Toggle = require(ReplicatedStorage.Shared.UI.Components.Toggle)
local VirtualGrid = require(ReplicatedStorage.Shared.UI.Components.VirtualGrid)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

local CELL = Vector2.new(86, 86)
local KINDS = { "Stardust", "Capsule", "Creature" }

type Entry = { UserId: number, Name: string }

-- Spieler auf diesem Server (auch man selbst), nach Namen sortiert
local function usePlayers(): { Entry }
	local list, setList = React.useState({} :: { Entry })
	React.useEffect(function()
		local function refresh()
			local entries: { Entry } = {}
			for _, player in Players:GetPlayers() do
				table.insert(entries, { UserId = player.UserId, Name = player.Name })
			end
			table.sort(entries, function(a, b)
				return string.lower(a.Name) < string.lower(b.Name)
			end)
			setList(entries)
		end
		refresh()
		local added = Players.PlayerAdded:Connect(refresh)
		-- beim Entfernen steht der Spieler noch in der Liste: einen Moment später nachsehen
		local removing = Players.PlayerRemoving:Connect(function()
			task.defer(refresh)
		end)
		return function()
			added:Disconnect()
			removing:Disconnect()
		end
	end, {})
	return list
end

local function numberOptions(values: { number }, suffix: string?): { Selector.Option }
	local options = {}
	for _, value in values do
		-- Tausender mit Punkt, damit große Mengen lesbar bleiben
		local text = string.reverse((string.gsub(string.reverse(tostring(value)), "(%d%d%d)", "%1.")))
		text = string.gsub(text, "^%.", "")
		table.insert(options, { Value = tostring(value), Label = text .. (suffix or "") })
	end
	return options
end

-- Eingabefeld für einen Roblox-Namen
local function NameBox(props: { Text: string, Placeholder: string, OnChange: (text: string) -> () })
	return e("TextBox", {
		Text = props.Text,
		PlaceholderText = props.Placeholder,
		PlaceholderColor3 = Theme.Colors.CreamMuted,
		ClearTextOnFocus = false,
		FontFace = Theme.Fonts.Body,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Cream,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundColor3 = Theme.Colors.EnamelDeep,
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(250, 44),
		[React.Change.Text] = function(box: TextBox)
			-- nur, was in einem Roblox-Namen stehen kann
			local text = string.sub((string.gsub(box.Text, "[^%w_]", "")), 1, DevGifts.NameLength)
			if text ~= box.Text then
				box.Text = text
			end
			props.OnChange(text)
		end,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 22) }),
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
	})
end

export type Props = {
	Visible: boolean,
	OnClose: () -> (),
}

local function DevGiftMenu(props: Props)
	local t = useApp.useLocale()
	local players = usePlayers()

	local target, setTarget = React.useState("All")
	local name, setName = React.useState("")
	local kind, setKind = React.useState("Stardust")
	local stardust, setStardust = React.useState("1000")
	local capsule, setCapsule = React.useState(Capsules.List[1].Id)
	local capsuleCount, setCapsuleCount = React.useState("1")
	local creature, setCreature = React.useState(Creatures.List[1].Id)
	local creatureCount, setCreatureCount = React.useState("1")
	local nova, setNova = React.useState(false)

	-- Empfänger: feste Auswahl, dann die Spieler dieses Servers
	local targets: { Selector.Option } = {
		{ Value = "All", Label = t("dev.gift.target.all") },
		{ Value = "Server", Label = t("dev.gift.target.server") },
		{ Value = "Name", Label = t("dev.gift.target.name") },
	}
	local chosen: Entry? = nil
	for _, entry in players do
		local value = "P:" .. entry.UserId
		table.insert(targets, { Value = value, Label = entry.Name })
		if value == target then
			chosen = entry
		end
	end
	-- der gewählte Spieler ist gegangen: zurück auf "alle"
	local current = if chosen
			or target == "All"
			or target == "Server"
			or target == "Name"
		then target
		else "All"

	local kinds: { Selector.Option } = {}
	for _, id in KINDS do
		table.insert(kinds, { Value = id, Label = t("dev.gift.kind." .. id) })
	end
	local capsules: { Selector.Option } = {}
	for _, def in Capsules.List do
		table.insert(capsules, { Value = def.Id, Label = t("capsule." .. def.Id .. ".name") })
	end

	-- Was gleich verschenkt wird, in Worten (steht neben dem Knopf)
	local giftText: string
	local item: string? = nil
	local amount: number
	if kind == "Stardust" then
		amount = tonumber(stardust) or DevGifts.Stardust[1]
		giftText = `{amount} {t("dev.gift.kind.Stardust")}`
	elseif kind == "Capsule" then
		amount = tonumber(capsuleCount) or 1
		item = capsule
		giftText = amount .. " × " .. t("capsule." .. capsule .. ".name")
	else
		amount = tonumber(creatureCount) or 1
		item = creature
		giftText = amount .. " × " .. t("creature." .. creature .. ".name")
		if nova then
			giftText ..= " (" .. t("rarity.nova") .. ")"
		end
	end
	local targetText = if current == "Name"
		then (if name ~= "" then name else "?")
		elseif chosen then chosen.Name
		else t("dev.gift.target." .. string.lower(current))
	local ready = current ~= "Name" or #name >= 3

	local function send()
		local gift: DevController.Gift = {
			Scope = "All",
			Kind = kind :: any,
			Item = item,
			Amount = amount,
			Nova = kind == "Creature" and nova,
		}
		if current == "Server" then
			gift.Scope = "Server"
		elseif current == "Name" then
			gift.Scope = "Name"
			gift.Name = name
		elseif chosen then
			gift.Scope = "User"
			gift.UserId = chosen.UserId
		end
		DevController.gift(gift)
	end

	local children: { [string]: any } = {
		Header_Target = e(MenuRows.SectionHeader, {
			Text = t("dev.gift.section.target"),
			First = true,
			LayoutOrder = 1,
		}),
		Row_Target = e(MenuRows.ControlRow, { Label = t("dev.gift.target"), LayoutOrder = 2 }, {
			Widget = e(Selector, { Value = current, Options = targets, OnChange = setTarget }),
		}),
		Row_Name = current == "Name"
			and e(MenuRows.ControlRow, { Label = t("dev.gift.name"), LayoutOrder = 3 }, {
				Widget = e(NameBox, {
					Text = name,
					Placeholder = t("dev.gift.name.placeholder"),
					OnChange = setName,
				}),
			}),
		Header_Gift = e(MenuRows.SectionHeader, {
			Text = t("dev.gift.section.gift"),
			First = false,
			LayoutOrder = 10,
		}),
		Row_Kind = e(MenuRows.ControlRow, { Label = t("dev.gift.kind"), LayoutOrder = 11 }, {
			Widget = e(Selector, { Value = kind, Options = kinds, OnChange = setKind }),
		}),
		Row_Send = e(MenuRows.ConfirmRow, {
			Label = `{giftText} → {targetText}`,
			ButtonText = t("dev.gift.send"),
			ConfirmText = t("settings.dev.reset.confirm"),
			LayoutOrder = 30,
			Disabled = not ready,
			OnConfirmed = send,
		}),
	}

	if kind == "Stardust" then
		children.Row_Amount = e(MenuRows.ControlRow, { Label = t("dev.gift.amount"), LayoutOrder = 12 }, {
			Widget = e(Selector, {
				Value = stardust,
				Options = numberOptions(DevGifts.Stardust),
				OnChange = setStardust,
			}),
		})
	elseif kind == "Capsule" then
		children.Row_Capsule = e(MenuRows.ControlRow, { Label = t("dev.gift.capsule"), LayoutOrder = 12 }, {
			Widget = e(Selector, { Value = capsule, Options = capsules, OnChange = setCapsule }),
		})
		children.Row_Amount = e(MenuRows.ControlRow, { Label = t("dev.gift.amount"), LayoutOrder = 13 }, {
			Widget = e(Selector, {
				Value = capsuleCount,
				Options = numberOptions(DevGifts.CapsuleCounts),
				OnChange = setCapsuleCount,
			}),
		})
	else
		local def = Creatures.ById[creature]
		children.Row_Creature = e(MenuRows.ControlRow, { Label = t("dev.gift.creature"), LayoutOrder = 12 }, {
			Widget = e(Common.Text, {
				Text = t("creature." .. creature .. ".name") .. " · " .. t("rarity." .. def.Rarity),
				Font = Theme.Fonts.BodyBold,
				Color = Common.rarityColor(creature),
				Size = UDim2.fromOffset(250, 24),
			}),
		})
		-- nur sichtbar aufbauen: jede Zelle ist eine 3D-Vorschau
		children.Grid = e(Common.Well, { Size = UDim2.new(1, 0, 0, 204), LayoutOrder = 13 }, {
			Cells = props.Visible and e(VirtualGrid, {
				Count = #Creatures.List,
				Cell = CELL,
				KeyOf = function(index: number)
					return Creatures.List[index].Id
				end,
				Render = function(index: number)
					local id = Creatures.List[index].Id
					return e(CreatureCell, {
						Kind = id,
						Nova = nova,
						Selected = id == creature,
						OnActivated = function()
							setCreature(id)
						end,
					})
				end,
			}),
		})
		children.Row_Nova = e(MenuRows.ControlRow, { Label = t("rarity.nova"), LayoutOrder = 14 }, {
			Widget = e(Toggle, {
				Value = nova,
				OnLabel = t("settings.on"),
				OffLabel = t("settings.off"),
				OnChange = setNova,
			}),
		})
		children.Row_Amount = e(MenuRows.ControlRow, { Label = t("dev.gift.amount"), LayoutOrder = 15 }, {
			Widget = e(Selector, {
				Value = creatureCount,
				Options = numberOptions(DevGifts.CreatureCounts),
				OnChange = setCreatureCount,
			}),
		})
	end

	return e(Modal, {
		Visible = props.Visible,
		Title = t("dev.gift.title"),
		Accent = Theme.Colors.Star,
		OnClose = props.OnClose,
	}, children)
end

return DevGiftMenu
