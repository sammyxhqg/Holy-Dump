--!strict
-- Party-Zustand des Clients (kommt vom Server, Net.Events.PartyState).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PartyCore = require(Shared.Gameplay.PartyCore)
local Store = require(Shared.Util.Store)

export type Invite = {
	PartyId: string,
	UserId: number, -- wer einlädt
	Name: string,
	Expires: number, -- Serverzeit
}

export type RejoinOffer = {
	Where: string, -- "Lobby" | "Level"
	LevelId: string?,
}

export type PartyState = {
	party: PartyCore.Party?,
	invites: { Invite },
	rejoin: RejoinOffer?,
}

local PartyStore = Store.new({
	party = nil,
	invites = {},
	rejoin = nil,
} :: PartyState)

return PartyStore
