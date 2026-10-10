--!strict
-- Party aus Sicht des Clients: hält den Zustand vom Server im PartyStore und schickt
-- Wünsche (einladen, annehmen, bereit ...). Entscheiden tut immer der Server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Party)
local Net = require(Shared.Net)
local PartyCore = require(Shared.Gameplay.PartyCore)
local Store = require(Shared.Util.Store)

local AudioController = require(script.Parent.AudioController)
local PartyStore = require(script.Parent.Parent.Stores.PartyStore)
local ToastController = require(script.Parent.ToastController)
local TravelController = require(script.Parent.TravelController)

local PartyController = {}

local player = Players.LocalPlayer

local function act(action: string, argument: any?)
	Net.event(Net.Events.PartyAction):FireServer(action, argument)
end

function PartyController.invite(userId: number)
	act("Invite", userId)
end

function PartyController.accept(partyId: string)
	act("Accept", partyId)
	PartyController.dropInvite(partyId)
end

function PartyController.decline(partyId: string)
	act("Decline", partyId)
	PartyController.dropInvite(partyId)
end

function PartyController.leave()
	act("Leave")
end

function PartyController.kick(userId: number)
	act("Kick", userId)
end

function PartyController.promote(userId: number)
	act("Promote", userId)
end

function PartyController.ready(value: boolean)
	act("Ready", value)
end

function PartyController.cancel()
	act("Cancel")
end

function PartyController.rejoin(accept: boolean)
	local offer = PartyStore:get().rejoin
	PartyStore:set({ rejoin = Store.None })
	if accept and offer then
		-- wie jede Reise: erst der Ladebildschirm (er wird als Teleport-Bild angemeldet),
		-- dann die Bitte an den Server
		TravelController.begin({
			Destination = if offer.Where == "Level" then "Level" else "Lobby",
			LevelId = offer.LevelId,
		}, function()
			act("Rejoin", true)
		end)
	else
		act("Rejoin", false)
	end
end

-- Roblox-Freunde von außerhalb ins Spiel einladen (Roblox-Dialog)
function PartyController.inviteFriends()
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and can then
			pcall(function()
				SocialService:PromptGameInvite(player)
			end)
		else
			ToastController.show("party.error.noInvites")
		end
	end)
end

function PartyController.dropInvite(partyId: string)
	local remaining = {}
	for _, invite in PartyStore:get().invites do
		if invite.PartyId ~= partyId then
			table.insert(remaining, invite)
		end
	end
	PartyStore:set({ invites = remaining })
end

-- Eigener Platz (Sternfarbe) und Rolle
function PartyController.slot(): number
	local party = PartyStore:get().party
	local member = party and PartyCore.find(party, player.UserId)
	return if member then member.Slot else 1
end

function PartyController.isLeader(): boolean
	local party = PartyStore:get().party
	return party == nil or party.Leader == player.UserId
end

-- Sind gerade mindestens zwei Mitglieder zusammen unterwegs?
function PartyController.isCoop(): boolean
	local party = PartyStore:get().party
	return party ~= nil and PartyCore.onlineCount(party) >= 2
end

local function onState(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.Type
	if kind == "Party" then
		local previous = PartyStore:get().party
		local party = if payload.Party then PartyCore.deserialize(payload.Party) else nil
		PartyStore:set({ party = party or Store.None })
		if party and previous then
			-- Bereit-Ton, wenn jemand neu bereit ist; Start-Ton beim Countdown
			if party.CountdownEnd and not previous.CountdownEnd then
				AudioController.play("Notice")
			end
		end
	elseif kind == "Invite" and type(payload.PartyId) == "string" and type(payload.From) == "table" then
		PartyController.dropInvite(payload.PartyId)
		local invites = table.clone(PartyStore:get().invites)
		table.insert(invites, {
			PartyId = payload.PartyId,
			UserId = tonumber(payload.From.UserId) or 0,
			Name = tostring(payload.From.Name),
			Expires = tonumber(payload.Expires) or (workspace:GetServerTimeNow() + Config.InviteTimeout),
		})
		PartyStore:set({ invites = invites })
		AudioController.play("Notice")
	elseif kind == "InviteClosed" and type(payload.PartyId) == "string" then
		PartyController.dropInvite(payload.PartyId)
	elseif kind == "Rejoin" then
		PartyStore:set({
			rejoin = {
				Where = if payload.Where == "Level" then "Level" else "Lobby",
				LevelId = if type(payload.LevelId) == "string" then payload.LevelId else nil,
			},
		})
	elseif kind == "Notice" and type(payload.Key) == "string" then
		-- eine Reise ist gescheitert (Rückkehr zur Gruppe): Ladebildschirm wieder weg
		if string.sub(payload.Key, 1, 12) == "party.error." then
			TravelController.fail(nil)
		end
		ToastController.show(payload.Key, if type(payload.Name) == "string" then payload.Name else nil)
	end
end

-- Zusätzliche Zuhörer (z. B. die Lobby: gemeinsame Reise beginnt)
PartyController.onMessage = nil :: ((payload: any) -> ())?

function PartyController.start()
	Net.event(Net.Events.PartyState).OnClientEvent:Connect(function(payload)
		onState(payload)
		local extra = PartyController.onMessage
		if extra then
			extra(payload)
		end
	end)
end

return PartyController
