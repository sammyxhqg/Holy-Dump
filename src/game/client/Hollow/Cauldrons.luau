--!strict
-- Hexenkessel (Tag Cauldron): die Zone über dem Kessel trägt zugleich den Tag Updraft – den
-- Aufwind selbst rechnet der ObstacleController wie beim Pollenstrom. Hier nur, was man hört
-- und sieht: das Blubbern (Schleife am Kessel) und Blasen, die stärker steigen, solange man
-- im Aufwind schwebt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)

local Common = require(script.Parent.Common)

type Pot = { part: BasePart, emitters: { ParticleEmitter }, rates: { number }, boosted: boolean }

local Cauldrons = {}

local pots: { [Instance]: Pot } = {}

function Cauldrons.add(instance: Instance)
	if not instance:IsA("BasePart") or pots[instance] then
		return
	end
	local emitters, rates = {}, {}
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			table.insert(emitters, descendant)
			table.insert(rates, descendant.Rate)
		end
	end
	pots[instance] = { part = instance, emitters = emitters, rates = rates, boosted = false }
	AudioController.loopAt("HwCauldron", instance, 50)
end

function Cauldrons.remove(instance: Instance)
	pots[instance] = nil
end

function Cauldrons.clear()
	table.clear(pots)
end

function Cauldrons.update(frame: Common.Frame)
	for _, pot in pots do
		local inside = frame.root ~= nil and Common.boxDistance(pot.part, frame.position) <= 0
		if inside ~= pot.boosted then
			pot.boosted = inside
			for index, emitter in pot.emitters do
				emitter.Rate = pot.rates[index] * (if inside then 2.2 else 1)
			end
		end
	end
end

return Cauldrons
