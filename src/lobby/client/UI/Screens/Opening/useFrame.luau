--!strict
-- Bindungen an die Werte der Eröffnung, die sich jedes Bild ändern (Opening.State.Frame):
-- Szenenzeit, Schwarz, Weiß, Wischer, Vignette, Wasserlinie (Teaser). Kein Neuzeichnen pro Bild.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local OpeningState = require(script.Parent.Parent.Parent.Parent.Opening.State)

export type Bindings = {
	t: any,
	white: any,
	black: any,
	whip: any,
	vignette: any,
	water: any,
	under: any,
	drops: any,
}

local function useFrame(): Bindings
	local frame = OpeningState.Frame
	local t, setT = React.useBinding(frame.t)
	local white, setWhite = React.useBinding(frame.white)
	local black, setBlack = React.useBinding(frame.black)
	local whip, setWhip = React.useBinding(frame.whip)
	local vignette, setVignette = React.useBinding(frame.vignette)
	local water, setWater = React.useBinding(frame.water)
	local under, setUnder = React.useBinding(frame.under)
	local drops, setDrops = React.useBinding(frame.drops)
	React.useEffect(function()
		return OpeningState.listen(function(current)
			setT(current.t)
			setWhite(current.white)
			setBlack(current.black)
			setWhip(current.whip)
			setVignette(current.vignette)
			setWater(current.water)
			setUnder(current.under)
			setDrops(current.drops)
		end)
	end, {})
	return {
		t = t,
		white = white,
		black = black,
		whip = whip,
		vignette = vignette,
		water = water,
		under = under,
		drops = drops,
	}
end

return useFrame
