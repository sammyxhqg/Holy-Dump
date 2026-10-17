--!strict
-- Bausteine des Admin-Panels: dichte Zeilen, kleine Knöpfe (auf Wunsch mit Sicherheitsfrage),
-- Auswahl-Leisten, Eingabefelder und kopierbare Textfelder. Bewusst enger als die Menüs der
-- Spieler – es ist ein Werkzeug –, aber aus denselben Farben und Schriften (Theme).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Pressable = require(ReplicatedStorage.Shared.UI.Components.Pressable)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)

local e = React.createElement

local ROW = 46
local CONTROL = 36
local DISARM = 4 -- Sekunden, nach denen ein scharfer Knopf wieder entschärft

local Parts = {}

-- Warnfarbe des Panels (Streifen, Reiter, gefährliche Knöpfe)
Parts.Accent = Theme.Colors.Danger
Parts.ControlHeight = CONTROL

export type Option = { Value: string, Label: string }

-- Scrollende Liste, die ihren Platz ausfüllt
function Parts.Scroll(props: { Size: UDim2?, Position: UDim2?, LayoutOrder: number?, children: any? })
	return e("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = props.Size or UDim2.fromScale(1, 1),
		Position = props.Position,
		LayoutOrder = props.LayoutOrder,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Parts.Accent,
		ScrollBarImageTransparency = 0.3,
		Selectable = false,
	}, {
		Layout = e("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 4),
		}),
		Padding = e("UIPadding", {
			PaddingRight = UDim.new(0, 12),
			PaddingBottom = UDim.new(0, 8),
		}),
		Content = e(React.Fragment, nil, props.children),
	})
end

-- Abschnitts-Überschrift: Text in der Warnfarbe, darunter eine feine Linie
function Parts.Section(props: { Text: string, LayoutOrder: number })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = props.LayoutOrder,
	}, {
		Text = e(Label, {
			Text = string.upper(props.Text),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Parts.Accent,
			XAlignment = Enum.TextXAlignment.Left,
			YAlignment = Enum.TextYAlignment.Bottom,
			Size = UDim2.new(1, 0, 1, -5),
		}),
		Line = e("Frame", {
			BackgroundColor3 = Parts.Accent,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
		}),
	})
end

-- Zeile: Beschriftung links, Bedienelemente (children) rechts nebeneinander
function Parts.Row(props: { Label: string, LayoutOrder: number, LabelWidth: number?, children: any? })
	local share = props.LabelWidth or 0.3
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, ROW),
		LayoutOrder = props.LayoutOrder,
	}, {
		Name = e(Label, {
			Text = props.Label,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Cream,
			XAlignment = Enum.TextXAlignment.Left,
			Wrapped = true,
			Size = UDim2.fromScale(share, 1),
		}),
		Controls = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1 - share, 1),
			Position = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(1, 0),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			Content = e(React.Fragment, nil, props.children),
		}),
	})
end

-- Kleiner Knopf. Confirm: löst erst beim zweiten Drücken aus (wird dazwischen rot und fragt
-- nach); Danger: schon vorher in der Warnfarbe umrandet.
function Parts.Button(
	props: {
		Text: string,
		Width: number?,
		LayoutOrder: number?,
		Disabled: boolean?,
		Danger: boolean?,
		Confirm: boolean?,
		ConfirmText: string?,
		Active: boolean?, -- hervorgehoben (gewählter Eintrag einer Liste)
		Left: boolean?, -- Text linksbündig (Listen)
		Fill: boolean?, -- so breit wie der Platz (Listen)
		OnActivated: () -> (),
	}
)
	local t = useApp.useLocale()
	local armed, setArmed = React.useState(false)
	React.useEffect(function()
		if not armed then
			return
		end
		local thread = task.delay(DISARM, setArmed, false)
		return function()
			task.cancel(thread)
		end
	end, { armed })

	local press = Pressable.usePressable({
		Disabled = props.Disabled,
		OnActivated = function()
			if props.Confirm and not armed then
				setArmed(true)
				return
			end
			setArmed(false)
			props.OnActivated()
		end,
	})
	local accent = if props.Danger or props.Confirm then Parts.Accent else Theme.Colors.Brass
	local fixed = props.Fill == true or props.Width ~= nil
	local filled = armed or props.Active == true
	local fill = if props.Disabled
		then Theme.Colors.EnamelDeep
		elseif armed then Parts.Accent
		elseif props.Active then Theme.Colors.Brass
		else Theme.Colors.Enamel
	local buttonProps: { [any]: any } = {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = if press.hovered and not filled then Theme.Colors.EnamelLight else fill,
		Size = if props.Fill
			then UDim2.new(1, 0, 0, CONTROL)
			else UDim2.fromOffset(props.Width or 0, CONTROL),
		AutomaticSize = if fixed then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
		Selectable = not props.Disabled,
		SelectionImageObject = Pressable.NoSelectionImage,
		ref = press.ref,
	}
	for key, handler in press.events do
		buttonProps[key] = handler
	end
	return e("TextButton", buttonProps, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = if press.selected then Theme.Colors.Cream else accent,
			Thickness = if press.selected then 3 else 1.5,
			Transparency = if props.Disabled then 0.75 else 0.15,
		}),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
		Scale = e("UIScale", { Scale = press.scale }),
		Text = e(Label, {
			Text = if armed then (props.ConfirmText or t("admin.confirm")) else props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny + 1,
			TextColor3 = if props.Disabled
				then Theme.Colors.CreamMuted
				elseif filled then Theme.Colors.TextDark
				else Theme.Colors.Cream,
			XAlignment = if props.Left then Enum.TextXAlignment.Left else nil,
			Size = if fixed then UDim2.fromScale(1, 1) else UDim2.fromScale(0, 1),
			AutomaticSize = if fixed then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		}),
	})
end

-- Auswahl aus wenigen Möglichkeiten: Knöpfe nebeneinander, der gewählte ist gefüllt
function Parts.Choice(props: {
	Options: { Option },
	Value: string,
	LayoutOrder: number?,
	OnChange: (value: string) -> (),
})
	local buttons: { [string]: any } = {}
	for index, option in props.Options do
		buttons[option.Value] = e(Parts.Button, {
			Text = option.Label,
			Active = option.Value == props.Value,
			LayoutOrder = index,
			OnActivated = function()
				props.OnChange(option.Value)
			end,
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, CONTROL),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
		Buttons = e(React.Fragment, nil, buttons),
	})
end

-- Eingabefeld. Strip: Muster der Zeichen, die nicht erlaubt sind (z. B. "%D" = nur Ziffern)
function Parts.Input(
	props: {
		Text: string,
		Placeholder: string,
		Width: number?, -- nil: volle Breite
		Height: number?,
		MaxLength: number,
		Strip: string?,
		LayoutOrder: number?,
		OnChange: (text: string) -> (),
	}
)
	local tall = (props.Height or CONTROL) > CONTROL
	return e("TextBox", {
		Text = props.Text,
		PlaceholderText = props.Placeholder,
		PlaceholderColor3 = Theme.Colors.CreamMuted,
		ClearTextOnFocus = false,
		MultiLine = false,
		TextWrapped = tall,
		FontFace = Theme.Fonts.Body,
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Colors.Cream,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = if tall then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.1,
		Size = if props.Width
			then UDim2.fromOffset(props.Width, props.Height or CONTROL)
			else UDim2.new(1, 0, 0, props.Height or CONTROL),
		LayoutOrder = props.LayoutOrder,
		[React.Change.Text] = function(box: TextBox)
			-- eine Zeile, nur erlaubte Zeichen, höchstens MaxLength Zeichen
			local clean = string.gsub(box.Text, "[\r\n\t]", " ")
			if props.Strip then
				clean = string.gsub(clean, props.Strip, "")
			end
			local cut = utf8.offset(clean, props.MaxLength + 1)
			if cut then
				clean = string.sub(clean, 1, cut - 1)
			end
			if clean ~= box.Text then
				box.Text = clean
			end
			props.OnChange(clean)
		end,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
		Rim = e("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Color = Theme.Colors.Brass,
			Thickness = 1.5,
			Transparency = 0.45,
		}),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, if tall then 8 else 0),
			PaddingBottom = UDim.new(0, if tall then 8 else 0),
		}),
	})
end

-- Textfeld nur zum Lesen: der Inhalt lässt sich markieren und kopieren (Fehler, Meldungen)
function Parts.CopyBox(props: { Text: string, LayoutOrder: number?, Color: Color3? })
	return e("TextBox", {
		Text = props.Text,
		TextEditable = false,
		ClearTextOnFocus = false,
		MultiLine = true,
		TextWrapped = true,
		Selectable = false,
		FontFace = Theme.Fonts.Body,
		TextSize = Theme.TextSize.Tiny,
		TextColor3 = props.Color or Theme.Colors.Cream,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		BackgroundColor3 = Theme.Colors.NightDeep,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, Theme.Radius.S) }),
		Padding = e("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
		}),
	})
end

-- Hinweistext über die volle Breite, so hoch wie nötig
function Parts.Note(props: { Text: string, LayoutOrder: number?, Color: Color3?, Bold: boolean? })
	return e(Label, {
		Text = props.Text,
		Font = if props.Bold then Theme.Fonts.BodyBold else Theme.Fonts.Body,
		TextSize = Theme.TextSize.Tiny + 1,
		TextColor3 = props.Color or Theme.Colors.CreamMuted,
		XAlignment = Enum.TextXAlignment.Left,
		YAlignment = Enum.TextYAlignment.Top,
		Wrapped = true,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = props.LayoutOrder,
	})
end

-- Ganze Zahl mit Tausenderpunkten: 1234567 -> "1.234.567"
function Parts.number(value: number): string
	local whole = math.floor(value + 0.5)
	local text = string.reverse((string.gsub(string.reverse(tostring(math.abs(whole))), "(%d%d%d)", "%1.")))
	text = string.gsub(text, "^%.", "")
	return if whole < 0 then "-" .. text else text
end

-- Zeitpunkt (Unix-Sekunden) in Ortszeit: "13.10. 18:42"
function Parts.stamp(at: number): string
	if at <= 0 then
		return "-"
	end
	return os.date("%d.%m. %H:%M", at) :: string
end

-- Dauer in Worten: "45 s", "12 min", "3 h 20 min", "2 d 4 h"
function Parts.span(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	if whole < 60 then
		return `{whole} s`
	elseif whole < 3600 then
		return `{whole // 60} min`
	elseif whole < 86400 then
		return `{whole // 3600} h {whole % 3600 // 60} min`
	end
	return `{whole // 86400} d {whole % 86400 // 3600} h`
end

return Parts
