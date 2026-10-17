--!strict
-- Anzeigen der Arena außerhalb des Arena-Menüs:
--   * "Suche läuft" – kleine Leiste oben, solange man ansteht (mit Abbrechen)
--   * "Match gefunden" – Karte mit ablaufender Frist; wer nicht mit will, lehnt ab
--   * Saisonende – Karte mit dem erreichten Rang und den neuen Belohnungen

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Util.Format)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local Button = require(Shared.UI.Components.Button)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local RankBadge = require(Shared.UI.Components.RankBadge)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)
local useStore = require(Shared.UI.Hooks.useStore)

local ArenaController = require(script.Parent.Parent.Parent.Parent.Controllers.ArenaController)

local e = React.createElement

-- Serverzeit, mehrmals pro Sekunde neu (für Wartezeit und Frist)
local function useServerTime(active: boolean, shown: (now: number) -> any): number
	-- Neu gezeichnet wird nur, wenn sich das Angezeigte ändert (shown: Zeit -> was man sieht,
	-- z. B. die ganzen Sekunden) – sonst viermal pro Sekunde das ganze Element für dieselbe Zahl
	local _, setTick = React.useState(0)
	local now = workspace:GetServerTimeNow()
	local latest = React.useRef(shown)
	latest.current = shown
	local drawn = React.useRef(nil :: any)
	drawn.current = shown(now)
	React.useEffect(function()
		if not active then
			return
		end
		local elapsed = 0
		local connection = RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.25 then
				elapsed = 0
				if latest.current(workspace:GetServerTimeNow()) ~= drawn.current then
					setTick(function(value: number)
						return value + 1
					end)
				end
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { active })
	return now
end

local function QueueBanner()
	local t = useApp.useLocale()
	local state: ArenaController.State = useStore(ArenaController.Store, function(current)
		return current
	end)
	local modal = useApp.useAppState(function(app)
		return app.modal
	end)
	local queue, found, seasonEnd = state.queue, state.found, state.seasonEnd
	local now = useServerTime(queue ~= nil or found ~= nil, function(time: number)
		-- (Wartezeit in ganzen Sekunden und Frist bis zum Start)
		local waited = if queue and type(queue.Since) == "number" then math.floor(time - queue.Since) else 0
		local left = if found and type(found.Until) == "number" then math.ceil(found.Until - time) else 0
		return waited * 100000 + left
	end)
	local shown = useMotion.useAnimatedValue(if queue and modal ~= "Arena" then 1 else 0, Theme.Motion.Slide)
	local card = useMotion.useAnimatedValue(if found then 1 else 0, Theme.Motion.Slide)
	local ended = useMotion.useAnimatedValue(if seasonEnd then 1 else 0, Theme.Motion.Slide)

	local granted = {}
	for _, id in (seasonEnd and seasonEnd.Granted) or {} do
		local cosmetic = Seasons.CosmeticById[id]
		if cosmetic then
			table.insert(granted, t(cosmetic.NameKey))
		end
	end

	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		-- Suche läuft
		Search = queue and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(470, 54),
			Position = shown:map(function(value: number)
				return UDim2.new(0.5, 0, 0, Theme.Spacing.M + 62 + (value - 1) * 160)
			end),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Plaque = e(Plaque, { Radius = 27 }),
			Text = e(Label, {
				Text = string.format(
					t("arena.queue.banner"),
					t("arena.mode." .. queue.Mode),
					Format.clock(now - queue.Since)
				),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				XAlignment = Enum.TextXAlignment.Left,
				Size = UDim2.new(1, -170, 1, 0),
				Position = UDim2.fromOffset(22, 0),
			}),
			Leave = e(Button, {
				Text = t("arena.queue.leave"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Tiny + 1,
				Size = UDim2.fromOffset(130, 40),
				Position = UDim2.new(1, -8, 0.5, 0),
				AnchorPoint = Vector2.new(1, 0.5),
				OnActivated = ArenaController.leave,
			}),
		}),

		-- Match gefunden
		Found = found and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(520, 220),
			Position = card:map(function(value: number)
				return UDim2.new(0.5, 0, 0.4, (1 - value) * 60)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 5,
		}, {
			Scale = e("UIScale", {
				Scale = card:map(function(value: number)
					return 0.85 + 0.15 * value
				end),
			}),
			Plaque = e(Plaque, { Ornament = true }),
			Title = e(Label, {
				Text = t("arena.found.title"),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H2,
				TextColor3 = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 46),
				Position = UDim2.fromOffset(0, 22),
			}),
			Sub = e(Label, {
				Text = t("arena.mode." .. found.Mode) .. "  ·  " .. t(
					if found.Ranked then "arena.play.ranked" else "arena.play.casual"
				),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.new(1, 0, 0, 28),
				Position = UDim2.fromOffset(0, 70),
			}),
			Count = e(Label, {
				Text = string.format(t("arena.found.start"), math.max(0, math.ceil(found.Until - now))),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Body,
				TextColor3 = Theme.Colors.Star,
				Size = UDim2.new(1, 0, 0, 30),
				Position = UDim2.fromOffset(0, 104),
			}),
			Decline = e(Button, {
				Text = t("arena.found.decline"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(220, 52),
				Position = UDim2.new(0.5, 0, 1, -24),
				AnchorPoint = Vector2.new(0.5, 1),
				OnActivated = ArenaController.leave,
			}),
		}),

		-- Saisonende
		Season = seasonEnd and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(580, 360),
			Position = ended:map(function(value: number)
				return UDim2.new(0.5, 0, 0.45, (1 - value) * 60)
			end),
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = 6,
		}, {
			Plaque = e(Plaque, { Ornament = true }),
			Title = e(Label, {
				Text = string.format(t("arena.seasonEnd.title"), seasonEnd.Season),
				Font = Theme.Fonts.Title,
				TextSize = Theme.TextSize.H2,
				TextColor3 = Theme.Colors.Brass,
				Size = UDim2.new(1, 0, 0, 46),
				Position = UDim2.fromOffset(0, 22),
			}),
			Badge = e(RankBadge, {
				Rank = seasonEnd.Rank,
				Division = 0,
				Season = seasonEnd.Season,
				Size = 92,
				Position = UDim2.new(0.5, 0, 0, 78),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
			Rank = e(Label, {
				Text = if seasonEnd.Rank
					then string.format(t("arena.seasonEnd.rank"), t("rank." .. seasonEnd.Rank))
					else t("arena.seasonEnd.unranked"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.new(1, 0, 0, 28),
				Position = UDim2.fromOffset(0, 190),
			}),
			Rewards = e(Label, {
				Text = if #granted > 0 then table.concat(granted, "  ·  ") else t("arena.seasonEnd.none"),
				Font = Theme.Fonts.BodyBold,
				TextSize = Theme.TextSize.Tiny + 1,
				TextColor3 = Theme.Colors.Star,
				Wrapped = true,
				Size = UDim2.new(1, -60, 0, 60),
				Position = UDim2.new(0.5, 0, 0, 220),
				AnchorPoint = Vector2.new(0.5, 0),
			}),
			Ok = e(Button, {
				Text = t("arena.seasonEnd.ok"),
				Variant = "Primary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromOffset(200, 52),
				Position = UDim2.new(0.5, 0, 1, -22),
				AnchorPoint = Vector2.new(0.5, 1),
				OnActivated = ArenaController.dismissSeasonEnd,
			}),
		}),
	})
end

return QueueBanner
