--!strict
-- One lock per player shared by every action (dodges, attacks, later more).
-- An action locks the player for the part of it that can't be interrupted:
--   dodge  -> its whole timeline (can't attack or dodge during a roll or its recovery)
--   attack -> startup + active (its recovery can be cancelled into a roll or next swing)
-- It also announces each action on the character so clients can animate it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatState = require(ReplicatedStorage.Shared.CombatState)

-- Requests can arrive a little closer together than they were sent, because of
-- network jitter. Allow this much slack so honest players are not rejected.
local TIMING_TOLERANCE = 0.1

local ActionState = {}

local lockedUntil: { [Player]: number } = {}
local currentAction: { [Player]: string } = {}

function ActionState.isFree(player: Player): boolean
	return os.clock() >= (lockedUntil[player] or 0) - TIMING_TOLERANCE
end

-- The latest action this player started ("Roll", "Attack2", ...), or nil.
function ActionState.current(player: Player): string?
	return currentAction[player]
end

function ActionState.begin(player: Player, character: Model, action: string, lockDuration: number)
	lockedUntil[player] = os.clock() + lockDuration
	currentAction[player] = action
	character:SetAttribute(CombatState.ACTION, action)
	character:SetAttribute(CombatState.ACTION_STARTED_AT, workspace:GetServerTimeNow())
end

Players.PlayerRemoving:Connect(function(player)
	lockedUntil[player] = nil
	currentAction[player] = nil
end)

return ActionState
