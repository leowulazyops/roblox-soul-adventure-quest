--!strict
-- Names of the attributes and remotes the server and clients share.
-- The server is the only one that sets these attributes; clients just read them.

local CombatState = {
	-- On the Player: current stamina (number)
	STAMINA = "Stamina",
	-- On the character model: true while the character has i-frames (boolean)
	INVULNERABLE = "Invulnerable",
	-- On the character model: the latest accepted action ("Roll", "Backstep",
	-- "Attack1", "Attack2", "Attack3") and when it started (workspace:GetServerTimeNow()).
	-- Every client reads these to draw other players' procedural motion.
	ACTION = "Action",
	ACTION_STARTED_AT = "ActionStartedAt",

	-- On any BasePart: damage dealt on touch, and seconds before it can hit the same player again
	CONTACT_DAMAGE = "ContactDamage",
	CONTACT_DAMAGE_COOLDOWN = "ContactDamageCooldown",
	-- On a marker BasePart: a training dummy spawns (and respawns) here
	TRAINING_DUMMY_SPAWN = "TrainingDummySpawn",

	-- RemoteEvents, in a folder in ReplicatedStorage
	REMOTES_FOLDER = "CombatRemotes",
	DODGE_REMOTE = "DodgeRequest", -- client -> server: (kind: "Roll" | "Backstep")
	ATTACK_REMOTE = "AttackRequest", -- client -> server: ()
	HIT_REMOTE = "AttackHit", -- server -> attacker: (hitPosition: Vector3)
}

-- Use this from any damage code: skip damage while it returns true.
function CombatState.isInvulnerable(character: Model?): boolean
	return character ~= nil and character:GetAttribute(CombatState.INVULNERABLE) == true
end

function CombatState.isAttackAction(action: unknown): boolean
	return typeof(action) == "string" and string.sub(action, 1, 6) == "Attack"
end

return CombatState
