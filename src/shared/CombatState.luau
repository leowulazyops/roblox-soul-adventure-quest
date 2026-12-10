--!strict
-- Names of the attributes the server writes and everyone else reads.
-- The server is the only one that sets these; clients just display them.

local CombatState = {
	-- On the Player: current stamina (number)
	STAMINA = "Stamina",
	-- On the character model: true while the character has i-frames (boolean)
	INVULNERABLE = "Invulnerable",
	-- On the character model: the kind of the latest accepted dodge ("Roll" or "Backstep")
	-- and when it started (workspace:GetServerTimeNow()). Every client reads these
	-- to draw other players' rolls.
	DODGE_KIND = "DodgeKind",
	DODGE_STARTED_AT = "DodgeStartedAt",

	-- On any BasePart: damage dealt on touch, and seconds before it can hit the same player again
	CONTACT_DAMAGE = "ContactDamage",
	CONTACT_DAMAGE_COOLDOWN = "ContactDamageCooldown",

	-- Name of the folder in ReplicatedStorage that holds combat RemoteEvents
	REMOTES_FOLDER = "CombatRemotes",
	DODGE_REMOTE = "DodgeRequest",
}

-- Use this from any damage code: skip damage while it returns true.
function CombatState.isInvulnerable(character: Model?): boolean
	return character ~= nil and character:GetAttribute(CombatState.INVULNERABLE) == true
end

return CombatState
