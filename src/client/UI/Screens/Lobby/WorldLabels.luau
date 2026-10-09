--!strict
-- Schwebende Namensschilder über den Lobby-Bereichen (BillboardGuis per Portal).
-- Texte kommen lokalisiert aus Config.LobbyAreas.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local LobbyAreas = require(ReplicatedStorage.Shared.Config.LobbyAreas)
local Theme = require(ReplicatedStorage.Shared.Theme)

local useApp = require(script.Parent.Parent.Parent.Hooks.useApp)
local useWorld = require(script.Parent.Parent.Parent.Hooks.useWorld)

local e = React.createElement

local function findAnchor(area: Instance): BasePart?
	local anchor = area:FindFirstChild("LabelAnchor", true) or area:FindFirstChild("PromptAnchor", true)
	if anchor and anchor:IsA("BasePart") then
		return anchor
	end
	if area:IsA("Model") and area.PrimaryPart then
		return area.PrimaryPart
	end
	return nil
end

local function AreaLabel(props: { Area: Instance })
	local t = useApp.useLocale()
	local id = props.Area:GetAttribute("AreaId")
	local def = type(id) == "string" and LobbyAreas.ById[id]
	local anchor = findAnchor(props.Area)
	if not def or not anchor then
		return nil
	end
	local accent = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Star

	return e("BillboardGui", {
		Adornee = anchor,
		Size = UDim2.fromScale(16, 5),
		StudsOffsetWorldSpace = Vector3.new(0, 3, 0),
		LightInfluence = 0,
		MaxDistance = 160,
		ResetOnSpawn = false,
	}, {
		Name = e("TextLabel", {
			BackgroundTransparency = 1,
			Text = t(def.NameKey),
			FontFace = Theme.Fonts.Display,
			TextScaled = true,
			TextColor3 = accent,
			Size = UDim2.fromScale(1, 0.62),
		}, {
			Stroke = e("UIStroke", { Color = Theme.Colors.Outline, Thickness = 3 }),
		}),
		Soon = def.Status == "ComingSoon" and e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.25,
			Size = UDim2.fromScale(0.62, 0.32),
			Position = UDim2.fromScale(0.5, 0.66),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Stroke = e("UIStroke", { Color = accent, Thickness = 2 }),
			Text = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = t("common.comingSoon"),
				FontFace = Theme.Fonts.Display,
				TextScaled = true,
				TextColor3 = Theme.Colors.StarPale,
				Size = UDim2.fromScale(0.86, 0.7),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
	})
end

local function WorldLabels()
	local areas = useWorld.useTagged("SF_Area")
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- BillboardGuis direkt unter PlayerGui, damit sie zuverlässig rendern
	local labels = {}
	for index, area in areas do
		labels["SF_AreaLabel_" .. index] = e(AreaLabel, { Area = area })
	end

	return ReactRoblox.createPortal(labels, playerGui)
end

return WorldLabels
