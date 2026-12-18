--!strict
-- Pure math for light-attack swings: phase timings, lunge speed, and the procedural
-- pose (waist twist + right-arm swing) at time `t` seconds since the swing started.
-- The server uses the timings, the client uses all of it.

local CombatConfig = require(script.Parent.CombatConfig)

type AttackSwing = CombatConfig.AttackSwing

local Swings = CombatConfig.Attack.Swings

local AttackMotion = {}

-- Joint rotations in degrees. Waist turns the upper body; RightShoulder moves the arm.
-- armPitch raises the arm forward (0 = hanging down, 90 = pointing forward,
-- 180 = straight up); armYaw swings it sideways (negative = to the right).
type Pose = { waistYaw: number, waistPitch: number, armPitch: number, armYaw: number }

local REST: Pose = { waistYaw = 0, waistPitch = 0, armPitch = 0, armYaw = 0 }

-- For each swing: where the wind-up ends, and where the strike ends.
local SWING_POSES: { { windup: Pose, strike: Pose } } = {
	{ -- 1: horizontal slash, right to left
		windup = { waistYaw = -35, waistPitch = 0, armPitch = 90, armYaw = -70 },
		strike = { waistYaw = 40, waistPitch = -5, armPitch = 85, armYaw = 70 },
	},
	{ -- 2: backhand slash, left to right
		windup = { waistYaw = 35, waistPitch = 0, armPitch = 90, armYaw = 70 },
		strike = { waistYaw = -40, waistPitch = -5, armPitch = 85, armYaw = -60 },
	},
	{ -- 3: overhead chop
		windup = { waistYaw = -10, waistPitch = 10, armPitch = 170, armYaw = 0 },
		strike = { waistYaw = 0, waistPitch = -20, armPitch = 40, armYaw = 0 },
	},
}

function AttackMotion.count(): number
	return #Swings
end

function AttackMotion.spec(index: number): AttackSwing
	return Swings[index]
end

-- The part of the swing that can't be cancelled (startup + active).
function AttackMotion.commitTime(spec: AttackSwing): number
	return spec.Startup + spec.Active
end

function AttackMotion.totalTime(spec: AttackSwing): number
	return spec.Startup + spec.Active + spec.Recovery
end

-- The combo step after `index`, looping back to 1 after the last swing.
function AttackMotion.nextIndex(index: number): number
	return index % #Swings + 1
end

-- Forward speed during the active frames: a quick step that eases to a stop.
function AttackMotion.lungeSpeedAt(spec: AttackSwing, t: number): number
	local u = (t - spec.Startup) / spec.Active
	if u < 0 or u >= 1 then
		return 0
	end
	return spec.Lunge * 2 * (1 - u) / spec.Active
end

local function lerpPose(a: Pose, b: Pose, alpha: number): Pose
	return {
		waistYaw = a.waistYaw + (b.waistYaw - a.waistYaw) * alpha,
		waistPitch = a.waistPitch + (b.waistPitch - a.waistPitch) * alpha,
		armPitch = a.armPitch + (b.armPitch - a.armPitch) * alpha,
		armYaw = a.armYaw + (b.armYaw - a.armYaw) * alpha,
	}
end

local function smoothstep(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Joint name -> extra rotation, to multiply into that joint's Transform.
function AttackMotion.jointOffsetsAt(index: number, t: number): { [string]: CFrame }
	local spec = Swings[index]
	local poses = SWING_POSES[index] or SWING_POSES[1]

	local pose: Pose
	if t < spec.Startup then
		local u = t / spec.Startup
		pose = lerpPose(REST, poses.windup, 1 - (1 - u) ^ 2) -- ease out into the wind-up
	elseif t < spec.Startup + spec.Active then
		local u = (t - spec.Startup) / spec.Active
		pose = lerpPose(poses.windup, poses.strike, smoothstep(u)) -- the strike
	else
		local u = (t - spec.Startup - spec.Active) / spec.Recovery
		pose = lerpPose(poses.strike, REST, smoothstep(u)) -- settle back to rest
	end

	local r = math.rad
	return {
		Waist = CFrame.fromEulerAnglesYXZ(r(pose.waistPitch), r(pose.waistYaw), 0),
		RightShoulder = CFrame.fromEulerAnglesYXZ(r(pose.armPitch), r(pose.armYaw), 0),
	}
end

return AttackMotion
