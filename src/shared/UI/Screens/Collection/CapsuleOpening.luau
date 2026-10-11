--!strict
-- Die Kapsel-Öffnung: die Kapsel wackelt und glüht in der Farbe dessen, was drin steckt,
-- platzt auf – und das Sternwesen erscheint. Tippen (oder A / Leertaste) geht weiter,
-- "Überspringen" zeigt sofort alles. Bei mehreren Kapseln folgt am Ende die Übersicht.
-- Das Ergebnis steht längst fest (Server); hier wird es nur gezeigt.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local CapsuleMenu = require(script.Parent.CapsuleMenu)
local Common = require(script.Parent.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local CreatureView = require(ReplicatedStorage.Shared.UI.Components.CreatureView)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Pressable = require(ReplicatedStorage.Shared.UI.Components.Pressable)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)

local e = React.createElement

type Result = CreatureController.OpenResult
type Stage = "Shake" | "Reveal" | "Summary"

local CENTER = Vector2.new(0.5, 0.5)
local BURST = AssetIds.Images.fx_burst or AssetIds.Images.fx_star or ""
local NOVA = Color3.fromRGB(255, 236, 160)
-- je seltener, desto länger die Spannung
local SHAKE: { [string]: number } = {
	Common = 1.2,
	Rare = 1.5,
	Epic = 1.9,
	Legendary = 2.5,
	Season = 1.9,
	BlackStar = 2.6,
}

local function image(name: string): string
	local def = Icons[name]
	return if def and def.Image then def.Image else ""
end

local function shakeTime(kind: string): number
	local def = Creatures.ById[kind]
	return if def then SHAKE[def.Rarity] or 1.4 else 1.4
end

local function Shake(props: { Capsule: string, Kind: string, Nova: boolean })
	local clock = useMotion.useClock()
	local duration = shakeTime(props.Kind)
	local color = if props.Nova then NOVA else Common.rarityColor(props.Kind)
	local function progress(t: number): number
		return math.clamp(t / duration, 0, 1)
	end
	return e(React.Fragment, nil, {
		Glow = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image("Glow"),
			ImageColor3 = color,
			ImageTransparency = clock:map(function(t: number)
				return 1 - progress(t) ^ 2 * 0.9
			end),
			Size = clock:map(function(t: number)
				local size = 280 + progress(t) * 360
				return UDim2.fromOffset(size, size)
			end),
			Position = UDim2.fromScale(0.5, 0.48),
			AnchorPoint = CENTER,
		}),
		Capsule = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(270, 270),
			AnchorPoint = CENTER,
			Position = clock:map(function(t: number)
				local k = progress(t)
				return UDim2.new(
					0.5,
					math.sin(t * 41) * k * 9,
					0.48,
					-math.abs(math.sin(t * 9)) * (4 + k * 14)
				)
			end),
			Rotation = clock:map(function(t: number)
				return math.sin(t * 27) * (3 + progress(t) * 13)
			end),
		}, {
			Scale = e("UIScale", {
				Scale = clock:map(function(t: number)
					return 1 + progress(t) * 0.18 + math.sin(t * 20) * 0.015
				end),
			}),
			View = e(CreatureView, {
				Kind = props.Capsule,
				Model = "StarCapsule",
				Recolor = CapsuleMenu.recolor(props.Capsule),
			}),
		}),
	})
end

local function Reveal(
	props: { Result: Result, Name: string, Line: string, NewText: string?, NovaText: string? }
)
	local clock = useMotion.useClock()
	local mounted = useMotion.useMounted()
	local pop = useMotion.useAnimatedValue(if mounted then 1 else 0.25, Theme.Motion.Pop)
	local color = Common.rarityColor(props.Result.Kind)
	return e(React.Fragment, nil, {
		Rays = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = BURST,
			ImageColor3 = if props.Result.Nova then NOVA else color,
			ImageTransparency = 0.5,
			Size = UDim2.fromOffset(640, 640),
			Position = UDim2.fromScale(0.5, 0.44),
			AnchorPoint = CENTER,
			Rotation = clock:map(function(t: number)
				return t * 22
			end),
		}),
		Glow = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image("Glow"),
			ImageColor3 = color,
			ImageTransparency = 0.25,
			Size = UDim2.fromOffset(520, 520),
			Position = UDim2.fromScale(0.5, 0.44),
			AnchorPoint = CENTER,
		}),
		Creature = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(310, 310),
			Position = UDim2.fromScale(0.5, 0.42),
			AnchorPoint = CENTER,
		}, {
			Scale = e("UIScale", { Scale = pop }),
			View = e(CreatureView, {
				Kind = props.Result.Kind,
				Nova = props.Result.Nova,
				Spin = true,
			}),
		}),
		Nova = props.NovaText and e(Label, {
			Text = props.NovaText,
			Font = Theme.Fonts.Title,
			TextSize = 54,
			TextColor3 = NOVA,
			Stroke = Theme.Colors.StarShadow,
			StrokeThickness = 3,
			Size = UDim2.new(1, 0, 0, 60),
			Position = UDim2.new(0.5, 0, 0.42, -214),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = clock:map(function(t: number)
				return math.sin(t * 5) * 3
			end),
		}),
		New = props.NewText and e("Frame", {
			BackgroundColor3 = Theme.Colors.Pink,
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			Position = UDim2.new(0.5, 150, 0.42, -120),
			AnchorPoint = CENTER,
			Rotation = 10,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
			Text = e(Label, {
				Text = props.NewText,
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Small + 2,
				TextColor3 = Theme.Colors.TextDark,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
			}),
		}),
		Name = e(Label, {
			Text = props.Name,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1,
			TextColor3 = color,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.new(0.5, 0, 0.42, 196),
			AnchorPoint = CENTER,
		}),
		Line = e(Label, {
			Text = props.Line,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.Cream,
			Soft = true,
			Size = UDim2.new(1, 0, 0, 30),
			Position = UDim2.new(0.5, 0, 0.42, 236),
			AnchorPoint = CENTER,
		}),
		-- weißer Blitz beim Aufplatzen
		Flash = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			ZIndex = 5,
			BackgroundTransparency = clock:map(function(t: number)
				return math.clamp(0.1 + t / 0.45, 0, 1)
			end),
		}),
	})
end

local function Summary(props: {
	Results: { Result },
	Title: string,
	NewText: string,
	DoneText: string,
	OnDone: () -> (),
})
	local cells: { [string]: any } = {}
	for index, result in props.Results do
		cells[result.Uuid] = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(112, 112),
			LayoutOrder = index,
		}, {
			Cell = e(CreatureCell, {
				Kind = result.Kind,
				Nova = result.Nova,
				Mark = if result.New then props.NewText else nil,
			}),
		})
	end
	return e(React.Fragment, nil, {
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1,
			TextColor3 = Theme.Colors.Brass,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.new(0.5, 0, 0.5, -200),
			AnchorPoint = CENTER,
		}),
		Grid = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(5 * 112 + 4 * Theme.Spacing.M, 2 * 112 + Theme.Spacing.M),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = CENTER,
		}, {
			Layout = e("UIGridLayout", {
				CellSize = UDim2.fromOffset(112, 112),
				CellPadding = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Cells = e(React.Fragment, nil, cells),
		}),
		Done = e(Button, {
			Text = props.DoneText,
			Variant = "Primary",
			Size = UDim2.fromOffset(240, 64),
			Position = UDim2.new(0.5, 0, 0.5, 200),
			AnchorPoint = CENTER,
			AutoSelect = true,
			OnActivated = props.OnDone,
		}),
	})
end

local function CapsuleOpening()
	local t = useApp.useLocale()
	local run, setRun = React.useState(nil :: { Capsule: string, Results: { Result } }?)
	local index, setIndex = React.useState(1)
	local stage, setStage = React.useState("Shake" :: Stage)
	local catcher = React.useRef(nil :: GuiButton?)
	local advanceRef = React.useRef(nil :: (() -> ())?)

	React.useEffect(function()
		local connection = CreatureController.Opened:Connect(function(capsule: string, results: { Result })
			if #results > 0 then
				setIndex(1)
				setStage("Shake")
				setRun({ Capsule = capsule, Results = results })
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	local result = if run then run.Results[index] else nil

	-- Ablauf: wackeln -> aufplatzen (von selbst oder per Tipp)
	React.useEffect(function()
		if not run or not result then
			return
		end
		if stage == "Shake" then
			AudioController.play("CapsuleShake")
			local thread = task.delay(shakeTime(result.Kind), function()
				setStage("Reveal")
			end)
			return function()
				pcall(task.cancel, thread)
			end
		elseif stage == "Reveal" then
			local def = Creatures.ById[result.Kind]
			local order = if def then Creatures.Rarities[def.Rarity].Order else 1
			AudioController.play("CapsuleOpen")
			AudioController.play(
				if result.Nova then "RevealNova" elseif order >= 3 then "RevealRare" else "Reveal"
			)
		end
		return
	end, { run, index, stage } :: { any })

	local function close()
		setRun(nil)
	end

	advanceRef.current = function()
		if not run then
			return
		end
		if stage == "Shake" then
			setStage("Reveal")
		elseif stage == "Reveal" then
			if index < #run.Results then
				setIndex(index + 1)
				setStage("Shake")
			elseif #run.Results > 1 then
				setStage("Summary")
			else
				close()
			end
		end
	end

	-- Tastatur und Controller: weiter mit Leertaste/Enter/A, B überspringt
	local active = run ~= nil
	React.useEffect(function()
		if not active then
			return
		end
		local previous = GuiService.SelectedObject
		if AppStore:get().input == "Gamepad" and catcher.current then
			GuiService.SelectedObject = catcher.current
		end
		ContextActionService:BindActionAtPriority(
			"SF_CapsuleNext",
			function(_, state: Enum.UserInputState, input: InputObject)
				if state == Enum.UserInputState.Begin then
					if input.KeyCode == Enum.KeyCode.ButtonB then
						setStage(function(current: Stage): Stage
							return if current == "Summary" then current else "Summary"
						end)
					elseif advanceRef.current then
						advanceRef.current()
					end
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 10,
			Enum.KeyCode.Space,
			Enum.KeyCode.Return,
			Enum.KeyCode.ButtonB
		)
		return function()
			ContextActionService:UnbindAction("SF_CapsuleNext")
			if previous and previous:IsDescendantOf(game) then
				GuiService.SelectedObject = previous
			end
		end
	end, { active })

	if not run then
		return nil
	end

	local def = if result then Creatures.ById[result.Kind] else nil
	local many = #run.Results > 1

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Theme.ZIndex.Modal + 20,
	}, {
		Catch = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.05,
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			SelectionImageObject = Pressable.NoSelectionImage,
			ref = catcher,
			[React.Event.Activated] = function()
				if stage ~= "Summary" and advanceRef.current then
					advanceRef.current()
				end
			end,
		}),
		Stage = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Interactable = stage == "Summary",
		}, {
			Shake = stage == "Shake" and result and e(Shake, {
				key = "Shake" .. index,
				Capsule = run.Capsule,
				Kind = result.Kind,
				Nova = result.Nova,
			}),
			Reveal = stage == "Reveal" and result and def and e(Reveal, {
				key = "Reveal" .. index,
				Result = result,
				Name = t("creature." .. result.Kind .. ".name"),
				Line = t("rarity." .. def.Rarity),
				NewText = if result.New then t("capsule.newBang") else nil,
				NovaText = if result.Nova then t("capsule.novaBang") else nil,
			}),
			Summary = stage == "Summary" and e(Summary, {
				Results = run.Results,
				Title = t("capsule.summary"),
				NewText = t("capsule.new"),
				DoneText = t("capsule.done"),
				OnDone = close,
			}),
		}),
		Count = many and stage ~= "Summary" and e(Label, {
			Text = index .. " / " .. #run.Results,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.fromOffset(200, 30),
			Position = UDim2.new(0.5, 0, 0, Theme.Spacing.L),
			AnchorPoint = Vector2.new(0.5, 0),
		}),
		Hint = stage ~= "Summary" and e(Label, {
			Text = t("capsule.tap"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.new(0.5, 0, 1, -Theme.Spacing.L),
			AnchorPoint = Vector2.new(0.5, 1),
		}),
		Skip = many and stage ~= "Summary" and e(Button, {
			Text = t("capsule.skip"),
			Variant = "Secondary",
			TextSize = Theme.TextSize.Small,
			Size = UDim2.fromOffset(190, 54),
			Position = UDim2.new(1, -Theme.Spacing.L, 0, Theme.Spacing.L),
			AnchorPoint = Vector2.new(1, 0),
			OnActivated = function()
				setStage("Summary")
			end,
		}),
	})
end

return CapsuleOpening
