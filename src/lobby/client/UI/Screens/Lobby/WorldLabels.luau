--!strict
-- Schwebende Namensschilder über den Lobby-Bereichen (BillboardGuis per Portal).
-- Kleine Emaille-Plakette mit Messingrand, darunter ein Messing-Schild
-- "Coming soon". Texte kommen lokalisiert aus Config.LobbyAreas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local LobbyAreas = require(ReplicatedStorage.Shared.Config.LobbyAreas)
local Theme = require(ReplicatedStorage.Shared.Theme)

local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useWorld = require(ReplicatedStorage.Shared.UI.Hooks.useWorld)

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
	-- Streaming: der Anker kann nach dem Bereich ankommen – dann neu zeichnen
	local _, bump = React.useState(0)
	React.useEffect(function()
		if anchor then
			return
		end
		local connection = props.Area.DescendantAdded:Connect(function(child)
			if child.Name == "LabelAnchor" or child.Name == "PromptAnchor" then
				bump(function(value: number)
					return value + 1
				end)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end, { anchor ~= nil, props.Area } :: { any })
	if not def or not anchor then
		return nil
	end

	return e("BillboardGui", {
		Adornee = anchor,
		Size = UDim2.fromScale(13, 4.6),
		StudsOffsetWorldSpace = Vector3.new(0, 3, 0),
		LightInfluence = 0,
		MaxDistance = 160,
		ResetOnSpawn = false,
	}, {
		Plate = e("Frame", {
			BackgroundColor3 = Theme.Colors.Enamel,
			BackgroundTransparency = 0.08,
			Size = UDim2.fromScale(1, 0.62),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Brass, Thickness = 2 }),
			Name = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = t(def.NameKey),
				FontFace = Theme.Fonts.Display,
				TextScaled = true,
				TextColor3 = Theme.Colors.Cream,
				Size = UDim2.fromScale(0.86, 0.66),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
		Soon = def.Status == "ComingSoon" and e("Frame", {
			BackgroundColor3 = Theme.Colors.Brass,
			Size = UDim2.fromScale(0.5, 0.28),
			Position = UDim2.fromScale(0.5, 0.7),
			AnchorPoint = Vector2.new(0.5, 0),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Text = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = t("common.comingSoon"),
				FontFace = Theme.Fonts.Display,
				TextScaled = true,
				TextColor3 = Theme.Colors.TextDark,
				Size = UDim2.fromScale(0.84, 0.66),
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
