--!strict
-- Kometenjagd: Anzeige während der Runde (Widget im HUD des Rahmens).
--   links     Rangliste aller acht: Platz, Name, abgelieferter Staub, getragener Schweif. Wer
--             überholt, rutscht weich an seinen neuen Platz; neue Punkte springen kurz auf
--   oben      laufendes Ereignis (Meteorschauer, Sonnensturm, Doppel-Loch) bzw. das Finale
--   unten     der eigene Schweif als leuchtende Leiste (voll = langsamer, abliefern!), daneben
--             der Schub (füllt sich nach dem Einsatz wieder), in den ersten Sekunden die Tasten

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometCore = require(Shared.Gameplay.CometCore)
local Store = require(Shared.Util.Store)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local Types = require(script.Parent.Parent.Types)
local Session = require(script.Parent.Session)

local e = React.createElement
local Tuning = CometCore.Tuning

local ROW = 36
local GAP = 5
-- (noch keine Sitzung: ein leerer Store, damit der Hook immer gleich aufgerufen wird)
local EMPTY = Store.new({} :: { [string]: any })
local MEDALS = { Theme.Colors.Star, Color3.fromRGB(214, 222, 240), Color3.fromRGB(226, 150, 96) }

local function corner(radius: number?)
	return e("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Radius.S) })
end

type RowProps = {
	Id: number,
	Rank: number,
	Name: string,
	Banked: number,
	Carry: number,
	Mine: boolean,
	Width: number,
	Compact: boolean,
}

-- eine Zeile; die Lage (Platz) gleitet weich, neue Punkte springen auf
local function Row(props: RowProps)
	local y = useMotion.useAnimatedValue((props.Rank - 1) * (ROW + GAP), Theme.Motion.Slide)
	local punch = React.useRef(nil :: UIScale?)
	local lastBanked = React.useRef(props.Banked)
	React.useEffect(function()
		if props.Banked > (lastBanked.current :: number) and punch.current then
			local scale = punch.current :: UIScale
			scale.Scale = 1.35
			game:GetService("TweenService")
				:Create(
					scale,
					TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1 }
				)
				:Play()
		end
		lastBanked.current = props.Banked
	end, { props.Banked })

	local medal = MEDALS[props.Rank]
	local fill = math.clamp(props.Carry / Tuning.Cap, 0, 1)
	return e("Frame", {
		Size = UDim2.fromOffset(props.Width, ROW),
		Position = y:map(function(value: number)
			return UDim2.fromOffset(0, value)
		end),
		BackgroundColor3 = if props.Mine then Theme.Colors.EnamelLight else Theme.Colors.NightDeep,
		BackgroundTransparency = if props.Mine then 0.08 else 0.25,
		ZIndex = if props.Mine then 3 else 2,
	}, {
		Corner = corner(),
		Stroke = e("UIStroke", {
			Color = if props.Mine then Theme.Colors.Star else Theme.Colors.NightLift,
			Thickness = if props.Mine then 2.5 else 1.5,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		Rank = e("Frame", {
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(0, 5, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundColor3 = medal or Theme.Colors.Enamel,
		}, {
			Corner = corner(13),
			Text = e(Label, {
				Text = tostring(props.Rank),
				Font = Theme.Fonts.Display,
				TextSize = 18,
				TextColor3 = if medal then Theme.Colors.TextDark else Theme.Colors.Cream,
				Size = UDim2.fromScale(1, 1),
			}),
		}),
		Name = e(Label, {
			Text = props.Name,
			Font = Theme.Fonts.BodyBold,
			TextSize = if props.Compact then 15 else 17,
			TextColor3 = if props.Mine then Theme.Colors.Star else Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -110, 1, 0),
			Position = UDim2.fromOffset(37, 0),
			Soft = true,
		}),
		-- getragener Schweif: kleine Leuchtleiste unter dem Namen
		Tail = if props.Carry > 0
			then e("Frame", {
				Size = UDim2.new(fill * 0.55, 6, 0, 3),
				Position = UDim2.new(0, 37, 1, -6),
				BackgroundColor3 = Theme.Colors.StarPale,
				BorderSizePixel = 0,
			}, {
				Corner = corner(2),
				Glow = e("UIGradient", {
					Color = ColorSequence.new(Theme.Colors.StarWhite, Theme.Colors.Violet),
				}),
			})
			else nil,
		Carry = if props.Carry > 0
			then e(Label, {
				Text = `+{props.Carry}`,
				Font = Theme.Fonts.Display,
				TextSize = 14,
				TextColor3 = Theme.Colors.StarPale,
				XAlignment = Enum.TextXAlignment.Right,
				Size = UDim2.fromOffset(34, ROW),
				Position = UDim2.new(1, -92, 0, 0),
				Soft = true,
			})
			else nil,
		Banked = e(Label, {
			Text = tostring(props.Banked),
			Font = Theme.Fonts.Display,
			TextSize = 22,
			TextColor3 = if props.Mine then Theme.Colors.Star else Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.fromOffset(52, ROW),
			Position = UDim2.new(1, -58, 0, 0),
			Soft = true,
		}, {
			Punch = e("UIScale", { ref = punch }),
		}),
	})
end

type BoardProps = {
	Live: { [string]: any },
	State: Types.State,
	Ctx: Types.Ctx,
	Compact: boolean,
}

local function Board(props: BoardProps)
	local rows = {}
	local riders = props.Live.R
	if type(riders) == "table" then
		for _, row in riders do
			if type(row) == "table" and type(row[1]) == "number" then
				table.insert(rows, { Id = row[1], Banked = row[2] or 0, Carry = row[3] or 0 })
			end
		end
	end
	-- (dieselbe Reihenfolge wie die Wertung auf dem Server)
	table.sort(rows, function(a, b)
		if a.Banked ~= b.Banked then
			return a.Banked > b.Banked
		elseif a.Carry ~= b.Carry then
			return a.Carry > b.Carry
		end
		return a.Id < b.Id
	end)
	local width = if props.Compact then 190 else 236
	local children: { [string]: any } = {}
	for rank, row in rows do
		local member = props.State.members[row.Id]
		-- (Schlüssel = Id: die Zeile bleibt dieselbe und gleitet an ihren neuen Platz)
		children["R" .. row.Id] = e(Row, {
			Id = row.Id,
			Rank = rank,
			Name = if member then member.Name else "?",
			Banked = row.Banked,
			Carry = row.Carry,
			Mine = row.Id == props.Ctx.You,
			Width = width,
			Compact = props.Compact,
		})
	end
	return e("Frame", {
		Size = UDim2.fromOffset(width, 30 + #rows * (ROW + GAP)),
		Position = UDim2.fromOffset(14, if props.Compact then 86 else 104),
		BackgroundTransparency = 1,
	}, {
		Title = e(Label, {
			Text = props.Ctx.text("arena.CometChase.hud.board"),
			Font = Theme.Fonts.Display,
			TextSize = 17,
			TextColor3 = Theme.Colors.StarPale,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -30, 0, 24),
			Position = UDim2.fromOffset(30, 0),
			Soft = true,
		}),
		TitleIcon = e(Icon, {
			Name = "Stardust",
			Size = UDim2.fromOffset(24, 24),
		}),
		List = e("Frame", {
			Size = UDim2.new(1, 0, 1, -30),
			Position = UDim2.fromOffset(0, 30),
			BackgroundTransparency = 1,
		}, children),
	})
end

-- laufendes Ereignis oben in der Mitte
local function EventChip(props: BoardProps)
	local live = props.Live
	local name = if type(live.E) == "string" then live.E else ""
	local finale = live.F == true
	local untilAt = if name ~= "" and type(live.EU) == "number" then live.EU else props.State.endAt
	local clock = useMotion.useClock(name ~= "" or finale)
	if name == "" and not finale then
		return nil
	end
	local key = if name ~= "" then "arena.CometChase.phenomenon." .. name else "arena.CometChase.hud.finale"
	local color = if name == "SolarStorm"
		then Theme.Colors.Coral
		elseif name == "MeteorShower" then Theme.Colors.Cyan
		else Theme.Colors.Star
	local text = props.Ctx.text(key)
	return e("Frame", {
		Size = UDim2.fromOffset(if props.Compact then 250 else 300, 38),
		Position = UDim2.new(0.5, 0, 0, 96),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.15,
	}, {
		Corner = corner(19),
		Stroke = e("UIStroke", {
			Color = color,
			Thickness = 2.5,
			Transparency = clock:map(function(t: number)
				return 0.15 + 0.35 * (0.5 + 0.5 * math.sin(t * 6))
			end),
		}),
		Text = e(Label, {
			Text = clock:map(function()
				local left = math.max(0, math.ceil(untilAt - workspace:GetServerTimeNow()))
				return `{text}  ·  {left}`
			end),
			Font = Theme.Fonts.Display,
			TextSize = 19,
			TextColor3 = color,
			Size = UDim2.fromScale(1, 1),
			Soft = true,
		}),
	})
end

-- eigener Schweif und Schub unten in der Mitte
local function OwnTail(props: { Ctx: Types.Ctx, Compact: boolean })
	local active = Session.Active.current
	local store = if active then active.Store else nil
	local own = useStore(store or EMPTY, function(value)
		return value
	end) :: any
	local clock = useMotion.useClock(store ~= nil)
	if not store then
		return nil
	end
	local carry = own.carry or 0
	local fill = math.clamp(carry / Tuning.Cap, 0, 1)
	local width = if props.Compact then 240 else 320
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local hintKey = if touch
		then "arena.CometChase.hint.touch"
		elseif UserInputService.GamepadEnabled then "arena.CometChase.hint.pad"
		else "arena.CometChase.hint.keys"
	return e("Frame", {
		Size = UDim2.fromOffset(width + 70, 90),
		Position = UDim2.new(0.5, 0, 1, -20),
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
	}, {
		Hint = if own.hint
			then e(Label, {
				Text = props.Ctx.text(hintKey),
				Font = Theme.Fonts.BodyBold,
				TextSize = if props.Compact then 14 else 17,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.new(1, 60, 0, 24),
				Position = UDim2.fromScale(0.5, 0),
				AnchorPoint = Vector2.new(0.5, 0),
				Soft = true,
			})
			else nil,
		Bar = e("Frame", {
			Size = UDim2.fromOffset(width, 30),
			Position = UDim2.new(0, 0, 1, -6),
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.2,
		}, {
			Corner = corner(15),
			Stroke = e("UIStroke", {
				Color = if fill >= 0.75 then Theme.Colors.Star else Theme.Colors.NightLift,
				Thickness = 2,
			}),
			Fill = e("Frame", {
				Size = UDim2.fromScale(math.max(fill, 0.02), 1),
				BackgroundColor3 = Theme.Colors.Star,
				BackgroundTransparency = clock:map(function(t: number)
					return if fill >= 0.75 then 0.1 + 0.2 * (0.5 + 0.5 * math.sin(t * 8)) else 0.1
				end),
			}, {
				Corner = corner(15),
				Gradient = e("UIGradient", {
					Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Theme.Colors.Violet),
						ColorSequenceKeypoint.new(0.6, Theme.Colors.Star),
						ColorSequenceKeypoint.new(1, Theme.Colors.StarWhite),
					}),
				}),
			}),
			Text = e(Label, {
				Text = if carry > 0
					then props.Ctx.text("arena.CometChase.hud.tail", { value = carry })
					else props.Ctx.text("arena.CometChase.hud.empty"),
				Font = Theme.Fonts.Display,
				TextSize = 18,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.fromScale(1, 1),
				Soft = true,
			}),
		}),
		-- Schub: Ring füllt sich nach dem Einsatz wieder
		Boost = e("Frame", {
			Size = UDim2.fromOffset(52, 52),
			Position = UDim2.fromScale(1, 1),
			AnchorPoint = Vector2.new(1, 1),
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.15,
		}, {
			Corner = corner(26),
			Stroke = e("UIStroke", {
				Thickness = 3,
				Color = clock:map(function()
					local ready = workspace:GetServerTimeNow() >= (own.boostReady or 0)
					return if ready then Theme.Colors.Mint else Theme.Colors.NightLift
				end),
			}),
			Charge = e("Frame", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.fromScale(0.5, 1),
				Size = clock:map(function()
					local left = (own.boostReady or 0) - workspace:GetServerTimeNow()
					local charge = 1 - math.clamp(left / Tuning.BoostCooldown, 0, 1)
					return UDim2.fromScale(1, charge)
				end),
				BackgroundColor3 = Theme.Colors.Mint,
				BackgroundTransparency = 0.55,
			}, { Corner = corner(26) }),
			Glyph = e(Icon, {
				Name = "Sprint",
				Size = UDim2.fromOffset(30, 30),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
				Color = Theme.Colors.Cream,
			}),
		}),
	})
end

local function Widget(props: Types.WidgetProps)
	return e("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, {
		Board = e(
			Board,
			{ Live = props.Live, State = props.State, Ctx = props.Ctx, Compact = props.Compact }
		),
		Event = e(
			EventChip,
			{ Live = props.Live, State = props.State, Ctx = props.Ctx, Compact = props.Compact }
		),
		Tail = e(OwnTail, { Ctx = props.Ctx, Compact = props.Compact }),
	})
end

return Widget
