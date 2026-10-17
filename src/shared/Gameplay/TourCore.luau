--!strict
-- Regeln der Runde mit Pip (Config.Onboarding), gleich für Server und Client:
-- wann sie beginnt, welcher Schritt läuft, woran ein Schritt als geschafft gilt.
-- Der Stand ist eine Zahl im Spielstand (Live.Onboarding.Tour):
--    0 = noch nicht begonnen, n >= 1 = Schritt n läuft, -1 = beendet oder übersprungen.

local Onboarding = require(script.Parent.Parent.Config.Onboarding)

-- Was beide Seiten über den Spieler wissen müssen, um "Capsule" und "Equipped" zu prüfen
export type Facts = {
	Opened: boolean, -- hat schon eine Kapsel geöffnet
	Equipped: boolean, -- hat ein Sternwesen ausgerüstet
}

local TourCore = {}

TourCore.Done = -1

-- Braucht dieser Spieler die Runde noch? (neu, erstes Level geschafft, Runde nie begonnen)
function TourCore.wants(onboarding: any, levels: { [string]: any }): boolean
	local first = levels[Onboarding.FirstLevel]
	return onboarding.Tour == 0
		and onboarding.Funnel.Veteran ~= true
		and type(first) == "table"
		and first.Completed == true
end

function TourCore.isRunning(tour: number): boolean
	return tour >= 1 and Onboarding.Steps[tour] ~= nil
end

-- Der laufende Schritt (nil = keine Runde)
function TourCore.step(tour: number): Onboarding.Step?
	return if tour >= 1 then Onboarding.Steps[tour] else nil
end

-- Stand nach dem Abschluss von Schritt index
function TourCore.after(index: number): number
	return if index >= #Onboarding.Steps then TourCore.Done else index + 1
end

-- Fakten aus dem Spielstand (Server)
function TourCore.facts(data: any): Facts
	local equipped = false
	for _, uuid in data.Equipped do
		if uuid ~= "" and data.Creatures[uuid] ~= nil then
			equipped = true
		end
	end
	return {
		Opened = data.Collection.Capsules >= 1,
		Equipped = equipped,
	}
end

-- Ist der Schritt nach den Fakten geschafft? nil = das weiß nur der Client ("Place", "Menu")
function TourCore.met(step: Onboarding.Step, facts: Facts): boolean?
	if step.Check == "Capsule" then
		return facts.Opened
	elseif step.Check == "Equipped" then
		return facts.Equipped
	end
	return nil
end

return table.freeze(TourCore)
