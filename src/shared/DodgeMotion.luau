--!strict
-- Pure math for the dodge timeline: how fast the character moves and how the body
-- is rotated at a given time `t` (seconds since the button press).
-- The server uses totalTime() and the client uses the rest, so both agree.

local CombatConfig = require(script.Parent.CombatConfig)

type DodgeSpec = CombatConfig.DodgeSpec

local Config = CombatConfig.Dodge

local DodgeMotion = {}

export type Kind = "Roll" | "Backstep"

function DodgeMotion.spec(kind: Kind): DodgeSpec
	return if kind == "Roll" then Config.Roll else Config.Backstep
end

-- Startup + moving + recovery: the whole time the player is locked in.
function DodgeMotion.totalTime(spec: DodgeSpec): number
	return spec.Startup + spec.Duration + spec.Recovery
end

-- Progress through the moving phase, 0 to 1 (0 during startup, 1 during recovery).
function DodgeMotion.progress(spec: DodgeSpec, t: number): number
	return math.clamp((t - spec.Startup) / spec.Duration, 0, 1)
end

-- Horizontal speed at time t. Distance follows 1 - (1 - u)^n, so speed is highest
-- at the start of the moving phase and eases to zero at its end.
function DodgeMotion.speedAt(spec: DodgeSpec, t: number): number
	if t < spec.Startup or t >= spec.Startup + spec.Duration then
		return 0
	end
	local u = DodgeMotion.progress(spec, t)
	local n = spec.SpeedFalloff
	return spec.Distance * n * (1 - u) ^ (n - 1) / spec.Duration
end

-- Extra rotation/offset for the Root joint at time t, in the HumanoidRootPart's space.
function DodgeMotion.rootOffsetAt(kind: Kind, t: number): CFrame
	local spec = DodgeMotion.spec(kind)
	local u = DodgeMotion.progress(spec, t)
	if u <= 0 or u >= 1 then
		return CFrame.identity
	end

	if kind == "Roll" then
		-- Spin follows the same fast-then-slow curve as the movement.
		local spin = 1 - (1 - u) ^ spec.SpeedFalloff
		local angle = math.rad(Config.FlipDegrees) * spin
		local dip = Config.TuckDepth * math.sin(math.pi * u)
		-- Negative X rotation pitches the head forward (toward the look direction).
		return CFrame.new(0, -dip, 0) * CFrame.Angles(-angle, 0, 0)
	else
		-- A short hop back: the body rises and falls in a parabola (peak halfway),
		-- leaning back slightly. Purely visual: the distance comes from speedAt.
		local height = Config.BackstepHopHeight * 4 * u * (1 - u)
		local lean = math.rad(Config.BackstepLeanDegrees) * math.sin(math.pi * u)
		return CFrame.new(0, height, 0) * CFrame.Angles(lean, 0, 0)
	end
end

return DodgeMotion
