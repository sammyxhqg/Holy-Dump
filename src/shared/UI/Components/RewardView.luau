--!strict
-- Große Vorschau einer Belohnung (Shared.Gameplay.RewardCore) – für Sternenpass und Shop.
-- Wo es geht in 3D: Pips Aufmachung an Pips Modell, Sternwesen-Looks am Sternwesen, Kapseln
-- und Insel-Deko als Modell. Auren, Spuren und Farben als Farbmuster, Titel als Schriftzug.
--
--   RewardView.View       die Vorschau (füllt Size)
--   RewardView.name       angezeigter Name ("250 Sternenstaub", "2x Glühwiesen-Kapsel", "Kometenschweif")
--   RewardView.kind       Art als kurzer Text ("Aura", "Spur", "Insel-Deko" ...)
--   RewardView.color      Leitfarbe (Rand der Karte, Farbtupfer in engen Rastern)
--   RewardView.icon       passendes Icon (Config.Icons), auch je Kosmetik-Art

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local AssetIds = require(Shared.Config.AssetIds)
local Capsules = require(Shared.Config.Capsules)
local IslandDeco = require(Shared.Config.IslandDeco)
local PipOutfit = require(Shared.Client.PipOutfit)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Seasons = require(Shared.Config.Seasons)
local Theme = require(Shared.Theme)

local CreatureView = require(script.Parent.CreatureView)
local Icon = require(script.Parent.Icon)
local IconStage = require(script.Parent.IconStage)
local ModelView = require(script.Parent.ModelView)
local useApp = require(Shared.UI.Hooks.useApp)

local e = React.createElement

local FOV = 28

export type Props = {
	Reward: RewardCore.Reward,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	LayoutOrder: number?,
	Spin: boolean?, -- 3D-Vorschau dreht sich langsam
}

-- Kappenfarbe je Kapsel (feste Tabellen, damit CreatureView nicht bei jedem Render neu baut)
local capsuleColors: { [string]: { [string]: Color3 } } = {}
for _, capsule in Capsules.List do
	capsuleColors[capsule.Id] = { CoCapA = (Theme.Colors :: any)[capsule.Accent] or Theme.Colors.Cyan }
end

---------------------------------------------------------------------------
-- 3D: ein Modell, das eine Funktion baut, in einem ViewportFrame
---------------------------------------------------------------------------

local function Stage(props: { Build: () -> Model?, Token: string, Spin: boolean? })
	local ref = React.useRef(nil :: ViewportFrame?)

	React.useEffect(function()
		local frame = ref.current
		local model = if frame then props.Build() else nil
		if not frame or not model then
			return
		end
		for _, item in model:GetDescendants() do
			if item:IsA("Light") or item:IsA("ParticleEmitter") or item:IsA("BillboardGui") then
				item:Destroy()
			end
		end
		model:PivotTo(CFrame.new())
		model.Parent = frame

		local box, size = model:GetBoundingBox()
		local radius = math.max(size.X, size.Y, size.Z) * 0.66
		local distance = radius / math.tan(math.rad(FOV / 2))
		local camera = Instance.new("Camera")
		camera.FieldOfView = FOV
		-- leicht von schräg oben auf die Vorderseite (die Modelle schauen nach -Z)
		camera.CFrame =
			CFrame.lookAt(box.Position + Vector3.new(0.38, 0.22, -1).Unit * distance, box.Position)
		camera.Parent = frame
		frame.CurrentCamera = camera

		local connection: RBXScriptConnection? = nil
		if props.Spin then
			local center = box.Position
			connection = RunService.RenderStepped:Connect(function(dt)
				model:PivotTo(
					CFrame.new(center)
						* CFrame.Angles(0, dt * 0.8, 0)
						* CFrame.new(-center)
						* model:GetPivot()
				)
			end)
		end
		return function()
			if connection then
				connection:Disconnect()
			end
			model:Destroy()
			camera:Destroy()
		end
	end, { props.Token, props.Spin == true } :: { any })

	return e("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(190, 186, 214),
		LightColor = Color3.fromRGB(255, 250, 236),
		LightDirection = Vector3.new(-0.6, -1, 0.9),
		ref = ref,
	})
end

-- Pip mit Aufmachung. In einem ViewportFrame gibt es keine SurfaceGuis: das Gesicht kommt
-- deshalb als Decal auf dieselbe Fläche.
local function buildPip(cosmetic: Seasons.Cosmetic): Model?
	local characters = ReplicatedStorage:FindFirstChild("Characters")
	local template = characters and characters:FindFirstChild("Pip")
	if not template or not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	local face = model:FindFirstChild("Face")
	local gui = face and face:FindFirstChildOfClass("SurfaceGui")
	if face and gui then
		local set = model:GetAttribute("FaceSet")
		local image = (AssetIds.Images :: any)[(if type(set) == "string" then set else "face_") .. "happy"]
		if image then
			local decal = Instance.new("Decal")
			decal.Face = gui.Face
			decal.Texture = image
			decal.Parent = face
		end
	end
	PipOutfit.dress(model, cosmetic)
	return model
end

-- Sternwesen in seinem besonderen Look (dieselbe Färbung wie beim Begleiter in der Welt)
local function buildSkin(cosmetic: Seasons.Cosmetic): Model?
	local library = ReplicatedStorage:FindFirstChild("Creatures")
	local template = library and library:FindFirstChild(cosmetic.Creature or "")
	if not template or not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Color = if item.Material == Enum.Material.Neon
				then cosmetic.Color or item.Color
				else item.Color:Lerp(cosmetic.Tint or item.Color, 0.7)
		end
	end
	return model
end

---------------------------------------------------------------------------
-- Farbmuster für Kosmetik ohne Modell
---------------------------------------------------------------------------

local function sparkle(color: Color3, x: number, y: number, size: number, turn: number)
	return e(Icon, {
		Name = "Sparkle",
		Color = color,
		Tint = true,
		Size = UDim2.fromScale(size, size),
		Position = UDim2.fromScale(x, y),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Rotation = turn,
	})
end

-- Aura: weicher Farbkreis mit Funken drumherum
local function AuraSwatch(props: { Cosmetic: Seasons.Cosmetic })
	local color = props.Cosmetic.Color or Theme.Colors.Star
	local color2 = props.Cosmetic.Color2 or color
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Ratio = e("UIAspectRatioConstraint", { AspectRatio = 1 }),
		Glow = e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.25,
			Size = UDim2.fromScale(0.56, 0.56),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Fill = e("UIGradient", { Color = ColorSequence.new(color, color2), Rotation = 55 }),
			Rim = e("UIStroke", { Color = color2, Thickness = 3, Transparency = 0.35 }),
		}),
		A = sparkle(color, 0.2, 0.26, 0.24, 0),
		B = sparkle(color2, 0.82, 0.2, 0.18, 20),
		C = sparkle(color2, 0.16, 0.78, 0.16, -15),
		D = sparkle(color, 0.84, 0.76, 0.26, 10),
		E = sparkle(Theme.Colors.StarWhite, 0.5, 0.5, 0.2, 0),
	})
end

-- Spur: ein Band, das nach hinten ausläuft, vorn ein Stern
local function TrailSwatch(props: { Cosmetic: Seasons.Cosmetic })
	local color = props.Cosmetic.Color or Theme.Colors.Star
	local color2 = props.Cosmetic.Color2 or color
	local dotted = props.Cosmetic.Style ~= "Ribbon"
	local function band(y: number, height: number, length: number, from: Color3, to: Color3)
		return e("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(length, height),
			Position = UDim2.fromScale(0.74, y),
			AnchorPoint = Vector2.new(1, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Fade = e("UIGradient", {
				Color = ColorSequence.new(to, from),
				Transparency = NumberSequence.new(1, 0.1),
			}),
		})
	end
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Ratio = e("UIAspectRatioConstraint", { AspectRatio = 1 }),
		Tilt = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Rotation = -14,
		}, {
			Wide = band(0.5, if dotted then 0.07 else 0.2, 0.66, color, color2),
			Upper = not dotted and band(0.36, 0.06, 0.44, color2, color),
			Lower = not dotted and band(0.64, 0.06, 0.5, color2, color),
			DotA = dotted and sparkle(color, 0.5, 0.4, 0.16, 12),
			DotB = dotted and sparkle(color2, 0.34, 0.6, 0.13, -8),
			DotC = dotted and sparkle(color, 0.2, 0.44, 0.1, 20),
			Head = e(Icon, {
				Name = if props.Cosmetic.Style == "Sparks" then "Sparkle" else "Star",
				Color = color,
				Tint = true,
				Size = UDim2.fromScale(0.3, 0.3),
				Position = UDim2.fromScale(0.8, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}),
		}),
	})
end

-- Namensfarbe / Titel: so sieht der Schriftzug über dem Kopf aus
local function TextSwatch(props: { Text: string, Color: Color3, Note: string? })
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Plate = e("Frame", {
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = 0.25,
			Size = UDim2.new(1, -12, 0.42, 0),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
			Rim = e("UIStroke", { Color = props.Color, Thickness = 2, Transparency = 0.4 }),
			Text = e("TextLabel", {
				BackgroundTransparency = 1,
				Text = props.Text,
				FontFace = Theme.Fonts.Display,
				TextScaled = true,
				TextColor3 = props.Color,
				Size = UDim2.new(1, -16, 1, -12),
				Position = UDim2.fromScale(0.5, 0.5),
				AnchorPoint = Vector2.new(0.5, 0.5),
			}, {
				Limit = e("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 10 }),
			}),
		}),
	})
end

-- Großes Symbol (Sternenstaub, Punkte, Splitter, Sternbild-Farbe) auf einem weichen Lichthof.
-- Mit Color wird die einfärbbare Fassung in dieser Farbe gezeigt (Farbmuster).
local function BigIcon(props: { Name: string, Color: Color3?, Accent: Color3? })
	return e("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, {
		Stage = e(IconStage, {
			Name = if props.Color then nil else props.Name,
			Shape = "Bare",
			Accent = props.Accent or props.Color or Theme.Colors.Star,
			IconScale = 0.78,
			Size = UDim2.fromScale(0.86, 0.86),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
		Tinted = props.Color and e(Icon, {
			Name = props.Name,
			Color = props.Color,
			Tint = true,
			Size = UDim2.fromScale(0.66, 0.66),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
		}),
	})
end

---------------------------------------------------------------------------

-- Leitfarbe einer Belohnung (Rand der Karte, Lichthof, Farbtupfer)
local function rewardColor(reward: RewardCore.Reward): Color3
	local id = reward.Id or ""
	if reward.Kind == "Cosmetic" then
		local cosmetic = Seasons.CosmeticById[id]
		return (cosmetic and (cosmetic.Color or cosmetic.Tint)) or Theme.Colors.Pink
	elseif reward.Kind == "Capsule" then
		local capsule = Capsules.ById[id]
		return (capsule and (Theme.Colors :: any)[capsule.Accent]) or Theme.Colors.Cyan
	elseif reward.Kind == "Deco" then
		local def = IslandDeco.ById[id]
		return (def and (def.Tint or def.Light)) or Theme.Colors.Mint
	elseif reward.Kind == "Stardust" then
		return Theme.Colors.Star
	elseif reward.Kind == "Currency" then
		return Theme.Colors.Coral
	elseif reward.Kind == "Title" then
		return Theme.Colors.Brass
	end
	return Theme.Colors.Violet
end

local function content(reward: RewardCore.Reward, spin: boolean?, t: (key: string) -> string): any
	local id = reward.Id or ""
	if reward.Kind == "Cosmetic" then
		local cosmetic = Seasons.CosmeticById[id]
		if not cosmetic then
			return e(BigIcon, { Name = "Sparkle" })
		end
		if cosmetic.Kind == "PipOutfit" then
			return e(Stage, {
				Token = "Pip:" .. id,
				Spin = spin,
				Build = function()
					return buildPip(cosmetic)
				end,
			})
		elseif cosmetic.Kind == "Skin" then
			return e(Stage, {
				Token = "Skin:" .. id,
				Spin = spin,
				Build = function()
					return buildSkin(cosmetic)
				end,
			})
		elseif cosmetic.Kind == "Aura" then
			return e(AuraSwatch, { Cosmetic = cosmetic })
		elseif cosmetic.Kind == "Trail" then
			return e(TrailSwatch, { Cosmetic = cosmetic })
		elseif cosmetic.Kind == "NameColor" then
			return e(TextSwatch, {
				Text = Players.LocalPlayer.DisplayName,
				Color = cosmetic.Color or Theme.Colors.Cream,
			})
		elseif cosmetic.Kind == "Title" then
			return e(TextSwatch, { Text = t(cosmetic.NameKey), Color = Theme.Colors.Cream })
		elseif cosmetic.Kind == "StarColor" then
			return e(BigIcon, { Name = "Constellation", Color = cosmetic.Color })
		end
		return e(BigIcon, { Name = "Sparkle", Color = cosmetic.Color })
	elseif reward.Kind == "Capsule" then
		return e(CreatureView, {
			Kind = id,
			Model = "StarCapsule",
			Recolor = capsuleColors[id],
			Spin = spin,
		})
	elseif reward.Kind == "Creature" then
		return e(CreatureView, { Kind = id, Nova = reward.Nova, Spin = spin })
	elseif reward.Kind == "Deco" then
		local def = IslandDeco.ById[id]
		return e(ModelView, { Folder = "IslandDeco", Name = (def and def.Model) or id })
	end
	return e(BigIcon, { Name = RewardCore.icon(reward), Accent = rewardColor(reward) })
end

local RewardView = {}

-- Kosmetik-Art -> Icon (für Pillen, enge Raster und überall, wo keine 3D-Vorschau passt)
local COSMETIC_ICONS: { [string]: string } = {
	Title = "Title",
	NameColor = "Brush",
	StarColor = "Palette",
	Aura = "Aura",
	Badge = "Medal",
	Skin = "Skin",
	Trail = "Trail",
	PipOutfit = "Hat",
}

-- Symbol einer Belohnung (Schlüssel in Config.Icons): wie RewardCore.icon, Kosmetik nach Art,
-- Abzeichen mit dem Rang, den sie zeigen
function RewardView.icon(reward: RewardCore.Reward): string
	if reward.Kind == "Cosmetic" then
		local cosmetic = Seasons.CosmeticById[reward.Id or ""]
		if cosmetic and cosmetic.Kind == "Badge" and cosmetic.Rank then
			return "Rank" .. cosmetic.Rank
		end
		return (cosmetic and COSMETIC_ICONS[cosmetic.Kind]) or "Gift"
	end
	return RewardCore.icon(reward)
end

-- Leitfarbe einer Belohnung
RewardView.color = rewardColor

-- Angezeigter Name (mit Menge, wo es mehr als eins gibt)
function RewardView.name(reward: RewardCore.Reward, t: (key: string) -> string): string
	local amount = RewardCore.amount(reward)
	local id = reward.Id or ""
	local name: string
	if reward.Kind == "Cosmetic" then
		local cosmetic = Seasons.CosmeticById[id]
		name = t(if cosmetic then cosmetic.NameKey else "cosmetic." .. id)
	elseif reward.Kind == "Capsule" then
		name = t("capsule." .. id .. ".name")
	elseif reward.Kind == "Creature" then
		name = t("creature." .. id .. ".name")
	elseif reward.Kind == "Deco" then
		name = t("deco." .. id)
	else
		return RewardCore.text(reward, t)
	end
	return if amount > 1 then `{amount}x {name}` else name
end

-- Art als kurzer Text ("Aura", "Spur", "Kapsel" ...)
function RewardView.kind(reward: RewardCore.Reward, t: (key: string) -> string): string
	if reward.Kind == "Cosmetic" then
		local cosmetic = Seasons.CosmeticById[reward.Id or ""]
		return t("shop.kind." .. (if cosmetic then cosmetic.Kind else "Cosmetic"))
	end
	return t("reward." .. reward.Kind)
end

-- Die Art von Kosmetik (für "Anlegen"): Platz in Seasons.Slots, sonst nil
function RewardView.slot(reward: RewardCore.Reward): string?
	if reward.Kind ~= "Cosmetic" then
		return nil
	end
	local cosmetic = Seasons.CosmeticById[reward.Id or ""]
	return if cosmetic then cosmetic.Kind else nil
end

function RewardView.View(props: Props)
	local t = useApp.useLocale()
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		LayoutOrder = props.LayoutOrder,
	}, {
		Content = content(props.Reward, props.Spin, t),
	})
end

return RewardView
