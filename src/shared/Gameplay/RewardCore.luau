--!strict
-- Belohnungen in einer gemeinsamen Form: Kalender, Aufgaben, Erfolge, Codes, Sternenpass,
-- Events und Shop beschreiben alle so, was es gibt. Vergeben wird auf dem Server
-- (ServerScriptService.Shared.Rewards), angezeigt über Components.RewardChip.
--
--   { Kind = "Stardust", Amount = 250 }
--   { Kind = "Capsule", Id = "Meadow", Amount = 2 }          Kapsel-Id aus Config.Capsules
--   { Kind = "Creature", Id = "Twinkle", Nova = false }       Art aus Config.Creatures
--   { Kind = "Cosmetic", Id = "S1Gold" }                      Config.Seasons.CosmeticById
--   { Kind = "PassPoints", Amount = 120 }                     Sternenpass
--   { Kind = "Currency", Id = "Pumpkin", Amount = 30 }        Event-Währung (Config.Events.Currencies)
--   { Kind = "Deco", Id = "PumpkinLantern" }                  besondere Insel-Deko freischalten
--   { Kind = "Title", Id = "Explorer" }                       Titel (Schlüssel "title.<Id>")
--   { Kind = "Splinters", Amount = 2 }                        Riss-Splitter

export type Kind =
	"Stardust"
	| "Capsule"
	| "Creature"
	| "Cosmetic"
	| "PassPoints"
	| "Currency"
	| "Deco"
	| "Title"
	| "Splinters"

export type Reward = {
	Kind: Kind,
	Id: string?,
	Amount: number?,
	Nova: boolean?,
}

local RewardCore = {}

local KINDS: { [string]: boolean } = {
	Stardust = true,
	Capsule = true,
	Creature = true,
	Cosmetic = true,
	PassPoints = true,
	Currency = true,
	Deco = true,
	Title = true,
	Splinters = true,
}
-- diese Arten brauchen eine Id
local NEEDS_ID: { [string]: boolean } = {
	Capsule = true,
	Creature = true,
	Cosmetic = true,
	Currency = true,
	Deco = true,
	Title = true,
}

function RewardCore.amount(reward: Reward): number
	return math.max(1, math.floor(reward.Amount or 1))
end

-- Stimmt die Form? (für Config-Prüfungen beim Start)
function RewardCore.valid(reward: any): boolean
	return type(reward) == "table"
		and KINDS[reward.Kind] == true
		and (not NEEDS_ID[reward.Kind] or type(reward.Id) == "string")
		and (reward.Amount == nil or (type(reward.Amount) == "number" and reward.Amount >= 1))
end

-- Kapsel-Id -> eigenes Kapsel-Icon (sonst die normale Kapsel)
local CAPSULE_ICONS: { [string]: string } = {
	Meadow = "CapsuleMeadow",
	Between = "CapsuleRift",
	Halloween = "CapsuleHalloween",
}
-- Event-Währung -> Icon
local CURRENCY_ICONS: { [string]: string } = {
	Pumpkin = "Pumpkin",
}

-- Symbol (Schlüssel in Config.Icons). Kosmetik nach Art zeigt UI.Components.RewardView.icon.
function RewardCore.icon(reward: Reward): string
	if reward.Kind == "Stardust" then
		return "Stardust"
	elseif reward.Kind == "Capsule" then
		return CAPSULE_ICONS[reward.Id or ""] or "Capsule"
	elseif reward.Kind == "Creature" then
		return "Creature"
	elseif reward.Kind == "PassPoints" then
		return "PassPoints"
	elseif reward.Kind == "Splinters" then
		return "Splinter"
	elseif reward.Kind == "Deco" then
		return "Deco"
	elseif reward.Kind == "Title" then
		return "Title"
	elseif reward.Kind == "Currency" then
		return CURRENCY_ICONS[reward.Id or ""] or "Gift"
	end
	return "Gift"
end

-- Kurzer Text: "250 Sternenstaub", "2x Wiesenkapsel", "Sternengold". t = Übersetzer.
function RewardCore.text(reward: Reward, t: (key: string) -> string): string
	local amount = RewardCore.amount(reward)
	local kind = reward.Kind
	if kind == "Stardust" or kind == "PassPoints" or kind == "Splinters" then
		return amount .. " " .. t("reward." .. kind)
	elseif kind == "Currency" then
		return amount .. " " .. t("currency." .. (reward.Id :: string))
	end
	local name: string
	if kind == "Capsule" then
		name = t("capsule." .. (reward.Id :: string) .. ".name")
	elseif kind == "Creature" then
		name = t("creature." .. (reward.Id :: string) .. ".name")
	elseif kind == "Cosmetic" then
		name = t("cosmetic." .. (reward.Id :: string))
	elseif kind == "Deco" then
		name = t("deco." .. (reward.Id :: string))
	else
		-- (ältere Titel heißen "title.name.<Id>", die seit Phase 8 "title.<Id>")
		local key = "title.name." .. (reward.Id :: string)
		name = t(key)
		if name == key then
			name = t("title." .. (reward.Id :: string))
		end
	end
	return if amount > 1 then amount .. "x " .. name else name
end

return table.freeze(RewardCore)
