--!strict
-- Tuning numbers for combat. The server and the client both read this module,
-- so a change here affects the rules (server) and the feel (client) together.
-- All times are in seconds, all distances in studs.

export type DodgeSpec = {
	Startup: number, -- wind-up before the character starts moving
	Duration: number, -- moving phase
	Recovery: number, -- after moving: can walk, but can't dodge or jump yet
	Distance: number, -- total distance travelled
	-- How front-loaded the movement is: 1 = constant speed, 2 = starts at 2x average
	-- speed and slows to a stop, higher = even snappier start and longer glide.
	SpeedFalloff: number,
	IFrameStart: number, -- i-frames begin this long after the button press
	IFrameDuration: number,
}

export type AttackSwing = {
	Startup: number, -- wind-up: can't be cancelled
	Active: number, -- the hitbox is live: can't be cancelled
	Recovery: number, -- follow-through: can be cancelled into a roll or the next swing
	Damage: number,
	Lunge: number, -- studs stepped forward during the active frames
	-- Animation asset for this swing, e.g. "rbxassetid://1234567". When set, it plays
	-- instead of the procedural swing (timings, hitbox and damage stay the same).
	AnimationId: string,
}

local CombatConfig = {
	Health = {
		Max = 100,
	},

	Stamina = {
		Max = 100,
		RegenPerSecond = 20, -- stamina gained per second while regenerating
		RegenDelay = 1, -- seconds after spending stamina before regen starts
		TickRate = 0.1, -- how often the server updates stamina (lower = smoother, more network traffic)
	},

	Dodge = {
		StaminaCost = 20,
		-- Souls-style: you can roll as long as you have ANY stamina left; it clamps at 0.
		-- Set to true to require the full cost instead.
		RequireFullCost = false,

		-- Roll animation asset, e.g. "rbxassetid://1234567". When set, it plays instead
		-- of the procedural tumble (movement, i-frames and timings stay the same).
		-- The backstep stays procedural.
		AnimationId = "",

		-- Moving roll (when the player is steering).
		Roll = {
			Startup = 0.05,
			Duration = 0.45,
			Recovery = 0.15,
			Distance = 15,
			SpeedFalloff = 2.2,
			IFrameStart = 0.07, -- early-middle of the roll...
			IFrameDuration = 0.3, -- ...until 0.37s, before the roll ends at 0.5s
		} :: DodgeSpec,

		-- Backstep (when the player isn't steering).
		Backstep = {
			Startup = 0.03,
			Duration = 0.25,
			Recovery = 0.12,
			Distance = 10,
			SpeedFalloff = 2,
			IFrameStart = 0.03,
			IFrameDuration = 0.15,
		} :: DodgeSpec,

		-- Procedural tumble (only used when AnimationId is empty).
		FlipDegrees = 360, -- full forward roll
		TuckDepth = 1.2, -- how far the body dips toward the ground mid-roll
		BackstepLeanDegrees = 15, -- backward lean during a backstep
		BackstepHopHeight = 1.5, -- peak height of the backstep hop (0 = slide along the ground)

		CameraFovKick = 5, -- degrees of extra field of view during a roll (0 to disable)
	},

	Attack = {
		StaminaCost = 0, -- 0 = free: attacks work at any stamina and don't pause regen
		RequireFullCost = false, -- same rule as Dodge.RequireFullCost
		-- After a swing's recovery ends, you have this long to press again and continue
		-- the combo. Pressing during recovery chains immediately; pressing during
		-- startup/active is remembered and chains as soon as recovery begins.
		ComboWindow = 0.35,
		-- false: you can walk (and jump) as soon as a swing's active frames end.
		-- true: you're rooted until recovery ends (roll or next swing still allowed).
		RootDuringRecovery = false,
		FriendlyFire = false, -- false: player attacks don't hurt other players

		-- The hitbox is a box in front of the HumanoidRootPart, live during Active.
		Hitbox = {
			Size = Vector3.new(6, 5, 6),
			Forward = 3.5, -- distance from the root to the box's center
		},

		-- The 3-hit combo, in order. After the third swing it starts again at the first.
		Swings = {
			{ Startup = 0.24, Active = 0.18, Recovery = 0.45, Damage = 12, Lunge = 1.5, AnimationId = "" },
			{ Startup = 0.21, Active = 0.18, Recovery = 0.45, Damage = 12, Lunge = 1.5, AnimationId = "" },
			{ Startup = 0.39, Active = 0.21, Recovery = 0.68, Damage = 20, Lunge = 2.5, AnimationId = "" },
		} :: { AttackSwing },
		-- After the last swing's hit (end of its active frames), attacking is blocked this
		-- long, so the combo can't restart straight away. Moving and rolling are still allowed.
		ComboEndDelay = 0.5,

		-- Feedback on the attacker's screen when a swing lands.
		HitFeedback = {
			HitstopTime = 0.05, -- the swing freezes this long on impact
			ShakeStrength = 0.2, -- camera shake, in studs
			ShakeDuration = 0.12,
			SparkCount = 14,
			HitSoundId = "rbxassetid://101309544882556", -- "Sword Impact Hit 1" (free, Creator Store)
			HitSoundVolume = 0.8,
		},
	},

	Dummy = {
		MaxHealth = 150,
		RespawnTime = 3, -- seconds after dying before a new dummy appears
	},

	Hud = {
		ChipDelay = 0.6, -- after a hit, the light "chip" bar waits this long...
		ChipDrainPerSecond = 0.6, -- ...then drains at this fraction of the full bar per second
	},
}

return CombatConfig
