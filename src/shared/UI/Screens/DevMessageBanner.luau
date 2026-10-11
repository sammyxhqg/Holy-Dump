--!strict
-- Nachricht eines Entwicklers an alle (DevController.Message): Karte oben in der Mitte mit
-- Profilbild, Namen und Text. Mehrere Nachrichten erscheinen nacheinander; je länger der
-- Text, desto länger bleibt die Karte stehen (Config.DevMessages).
-- Card ist auch die Vorschau im Schreib-Menü (Screens/DevMessageMenu).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Shared = ReplicatedStorage.Shared
local DevMessages = require(Shared.Config.DevMessages)
local Theme = require(Shared.Theme)

local AudioController = require(Shared.Client.Controllers.AudioController)
local Avatar = require(Shared.UI.Components.Avatar)
local DevController = require(Shared.Client.Controllers.DevController)
local Label = require(Shared.UI.Components.Label)
local Plaque = require(Shared.UI.Components.Plaque)
local useApp = require(Shared.UI.Hooks.useApp)
local useMotion = require(Shared.UI.Hooks.useMotion)

local e = React.createElement

local WIDTH = 560
local AVATAR = 64
local PADDING = 18

type Message = DevController.Message

local function Card(
	props: {
		UserId: number,
		Display: string,
		Name: string,
		Text: string,
		Size: UDim2?, -- Standard: feste Breite, Höhe nach dem Text
		LayoutOrder: number?,
	}
)
	local t = useApp.useLocale()
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder,
	}, {
		Plaque = e(Plaque, { Radius = 28 }),
		Content = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		}, {
			Padding = e("UIPadding", {
				PaddingLeft = UDim.new(0, PADDING),
				PaddingRight = UDim.new(0, PADDING),
				PaddingTop = UDim.new(0, PADDING),
				PaddingBottom = UDim.new(0, PADDING),
			}),
			Avatar = e(Avatar, { UserId = props.UserId, Size = AVATAR, Color = Theme.Colors.Star }),
			Body = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -(AVATAR + 14), 0, AVATAR),
				Position = UDim2.fromOffset(AVATAR + 14, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
			}, {
				Layout = e("UIListLayout", {
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, 3),
				}),
				From = e(Label, {
					Text = string.upper(t("dev.message.from")),
					Font = Theme.Fonts.Display,
					TextSize = Theme.TextSize.Tiny,
					TextColor3 = Theme.Colors.Brass,
					XAlignment = Enum.TextXAlignment.Left,
					Size = UDim2.new(1, 0, 0, 16),
					LayoutOrder = 1,
				}),
				Who = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 24),
					ClipsDescendants = true,
					LayoutOrder = 2,
				}, {
					Layout = e("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
						Padding = UDim.new(0, 8),
					}),
					Display = e(Label, {
						Text = props.Display,
						Font = Theme.Fonts.BodyBold,
						TextSize = Theme.TextSize.Body,
						TextColor3 = Theme.Colors.Star,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 1,
					}),
					Name = e(Label, {
						Text = "@" .. props.Name,
						Font = Theme.Fonts.Body,
						TextSize = Theme.TextSize.Small,
						TextColor3 = Theme.Colors.CreamMuted,
						AutomaticSize = Enum.AutomaticSize.X,
						Size = UDim2.fromScale(0, 1),
						LayoutOrder = 2,
					}),
				}),
				-- Text eines Spielers: nie als RichText
				Text = e(Label, {
					Text = props.Text,
					Font = Theme.Fonts.Body,
					TextSize = Theme.TextSize.Small,
					TextColor3 = Theme.Colors.Cream,
					XAlignment = Enum.TextXAlignment.Left,
					YAlignment = Enum.TextYAlignment.Top,
					Wrapped = true,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.fromScale(1, 0),
					LayoutOrder = 3,
				}),
			}),
		}),
	})
end

local function DevMessageBanner()
	local queue = React.useRef({} :: { Message })
	local busy = React.useRef(false)
	local current, setCurrent = React.useState(nil :: Message?)
	local visible, setVisible = React.useState(false)
	local progress = useMotion.useAnimatedValue(if visible then 1 else 0, Theme.Motion.Slide)

	React.useEffect(function()
		local alive = true
		local advance: () -> ()
		advance = function()
			if not alive then
				return
			end
			local message = table.remove(queue.current, 1)
			if not message then
				busy.current = false
				setCurrent(nil)
				return
			end
			busy.current = true
			setCurrent(message)
			setVisible(true)
			AudioController.play("Notice")
			local seconds = DevMessages.ShowTime + (utf8.len(message.Text) or 0) * DevMessages.ShowPerChar
			task.delay(seconds, function()
				if alive then
					setVisible(false)
					task.delay(Theme.Motion.Slide.Time, advance)
				end
			end)
		end
		local connection = DevController.Message:Connect(function(message: Message)
			table.insert(queue.current, message)
			if not busy.current then
				advance()
			end
		end)
		return function()
			alive = false
			connection:Disconnect()
		end
	end, {})

	if not current then
		return nil
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		-- unter den kurzen Hinweisen (ToastLayer), über den Menüs
		Position = progress:map(function(value: number)
			return UDim2.new(0.5, 0, 0, Theme.Spacing.M + 72 + (value - 1) * 460)
		end),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = Theme.ZIndex.Modal + 5,
	}, {
		Card = e(Card, {
			UserId = current.UserId,
			Display = current.Display,
			Name = current.Name,
			Text = current.Text,
		}),
	})
end

return {
	Banner = DevMessageBanner,
	Card = Card,
}
